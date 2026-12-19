module yun::symbols;

import std::collections::list;
import std::collections::map;
import std::core::dstring;
import std::io::file;
import std::io::path;
import std::time;
import yun::card;
import yun::index_cache;
import yun::language;
import yun::project;

const String SYMBOLS_CACHE_MAGIC        = "YUNSYMT1";
const ulong MAX_SYMBOLS_CACHE_BYTES     = 16777216;
const ulong MAX_CACHED_SYMBOLS_PER_FILE = 4096;

fn String cache_abs_path(Allocator allocator, String root, String relative)
{
	if (relative.len == 0) return "";
	Path? appended = ((Path)root).append(allocator, relative);
	if (catch err = appended) return "";
	return (String)appended;
}

fn String cache_rel_path(Allocator allocator, String root, String absolute)
{
	if (!project::path_is_inside(root, absolute) || absolute.len <= root.len) return "";
	return absolute[root.len + 1..].copy(allocator);
}

fn void free_symbol_list(Allocator allocator, List{Symbol}* symbols)
{
	for (sz i = 0; i < symbols.len(); i++)
	{
		if (symbols.get_ref(i).name.len) symbols.get_ref(i).name.free(allocator);
	}
	symbols.clear();
}

fn bool Symbols.load_cache(&self, project::Project* project)
{
	HashMap{String, int} card_paths;
	card_paths.init(tmem);
	for (sz i = 0; i < project.cards.len(); i++)
	{
		card_paths.set((String)project.cards[i].path, (int)i);
	}

	index_cache::CacheFile cache;
	@pool()
	{
		String dir  = string::format(tmem, "%s/.yun/cache", project.root);
		String path = string::format(tmem, "%s/symbols.bin", dir);
		long? size  = file::get_size(path);
		if (catch err = size)
		{
			card_paths.free();
			return false;
		}
		if ((ulong)size > MAX_SYMBOLS_CACHE_BYTES)
		{
			card_paths.free();
			return false;
		}
		if (!index_cache::load_file(self.allocator, path, SYMBOLS_CACHE_MAGIC, index_cache::query_stamp(), &cache))
		{
			card_paths.free();
			return false;
		}
	};

	for (uint record = 0; record < cache.records; record++)
	{
		String relative = "";
		ulong mtime_cached;
		ulong size_cached;
		char cached_language;
		ulong symbol_count;
		if (!cache.reader.string(
			self.allocator,
			&relative
		) || !cache.reader.read_u64(
			&mtime_cached
		) || !cache.reader.read_u64(
			&size_cached
		) || !cache.reader.u8(&cached_language) || !cache.reader.varint(&symbol_count))
		{
			if (relative.len) relative.free(self.allocator);
			cache.destroy(self.allocator);
			card_paths.free();
			return false;
		}
		if (symbol_count > MAX_CACHED_SYMBOLS_PER_FILE)
		{
			if (relative.len) relative.free(self.allocator);
			cache.destroy(self.allocator);
			card_paths.free();
			return false;
		}

		String absolute =  cache_abs_path(self.allocator, (String)project.root, relative);
		bool valid      =  false;
		int card_index  = -1;
		if (absolute.len > 0)
		{
			int*? found = card_paths.get_ref(absolute);
			if (try hit = found)
			{
				card_index = *hit;
				valid = card_index >= 0 && card_index < (int)project.cards.len() && !project.cards[card_index].dirty
					&& !project.cards[card_index].missing
					&& (int)cached_language == (int)language::language_for_path(
					absolute
				);
			}
		}
		if (valid)
		{
			long? size = file::get_size(absolute);
			if (catch err = size)
			{
				valid = false;
			}
			else
			{
				Time? mtime = file::last_modified(absolute);
				if (catch mtime_excuse = mtime)
				{
					valid = false;
				}
				else
				{
					valid = (ulong)mtime == mtime_cached && (ulong)size == size_cached;
				}
			}
		}

		List{Symbol} symbols;
		symbols.init(self.allocator);
		bool parsed = true;
		for (ulong s = 0; s < symbol_count; s++)
		{
			String name = "";
			char kind;
			ulong line;
			ulong column;
			if (!cache.reader.string(
				self.allocator,
				&name
			) || !cache.reader.u8(&kind) || !cache.reader.varint(&line) || !cache.reader.varint(&column))
			{
				if (name.len) name.free(self.allocator);
				parsed = false;
				break;
			}
			symbols.push(
				{
					.name = name,
					.kind = (SymbolKind)kind,
					.line = (usz)line,
					.column = (usz)column,
				}
			);
		}
		if (!parsed)
		{
			free_symbol_list(self.allocator, &symbols);
			symbols.free();
			if (absolute.len) absolute.free(self.allocator);
			if (relative.len) relative.free(self.allocator);
			cache.destroy(self.allocator);
			card_paths.free();
			return false;
		}

		if (valid)
		{
			self.store(absolute, &symbols);
		}
		else
		{
			free_symbol_list(self.allocator, &symbols);
			symbols.free();
		}
		if (absolute.len) absolute.free(self.allocator);
		if (relative.len) relative.free(self.allocator);
	}
	cache.destroy(self.allocator);
	card_paths.free();
	return true;
}

fn void Symbols.save_cache(&self, project::Project* project)
{
	HashMap{String, int} card_paths;
	card_paths.init(tmem);
	for (sz i = 0; i < project.cards.len(); i++)
	{
		card_paths.set((String)project.cards[i].path, (int)i);
	}

	DString body;
	body.init(self.allocator, 4096);
	uint count = 0;
	for (sz i = 0; i < self.files.len(); i++)
	{
		CardSymbols* file = &self.files[i];
		int*? card_index  = card_paths.get_ref(file.path);
		if (catch err = card_index) continue;
		if (*card_index < 0 || *card_index >= (int)project.cards.len()) continue;
		FileCard* card = &project.cards[*card_index];
		if (card.dirty || card.missing) continue;
		if ((ulong)file.symbols.len() > MAX_CACHED_SYMBOLS_PER_FILE) continue;
		if ((ulong)body.len() > MAX_SYMBOLS_CACHE_BYTES) break;

		String relative = cache_rel_path(self.allocator, (String)project.root, file.path);
		if (relative.len == 0) continue;
		long? size = file::get_size(file.path);
		if (catch err = size)
		{
			relative.free(self.allocator);
			continue;
		}
		Time? mtime = file::last_modified(file.path);
		if (catch mtime_excuse = mtime)
		{
			relative.free(self.allocator);
			continue;
		}
		index_cache::write_string(&body, relative);
		index_cache::write_u64(&body, (ulong)mtime);
		index_cache::write_u64(&body, (ulong)size);
		index_cache::write_u8(&body, (char)language::language_for_path(file.path));
		index_cache::write_varint(&body, (ulong)file.symbols.len());
		for (sz s = 0; s < file.symbols.len(); s++)
		{
			index_cache::write_string(&body, file.symbols[s].name);
			index_cache::write_u8(&body, (char)file.symbols[s].kind);
			index_cache::write_varint(&body, (ulong)file.symbols[s].line);
			index_cache::write_varint(&body, (ulong)file.symbols[s].column);
		}
		relative.free(self.allocator);
		count++;
	}
	if (count == 0 || (ulong)body.len() > MAX_SYMBOLS_CACHE_BYTES)
	{
		body.free();
		card_paths.free();
		return;
	}
	@pool()
	{
		String dir  = string::format(tmem, "%s/.yun/cache", project.root);
		String path = string::format(tmem, "%s/symbols.bin", dir);
		if (catch err = path::mkdir((Path)dir, recursive: true))
		{
			body.free();
			card_paths.free();
			return;
		}
		String view = body.str_view();
		(void)index_cache::save_file(
			self.allocator,
			path,
			SYMBOLS_CACHE_MAGIC,
			index_cache::query_stamp(),
			count,
			view.ptr[0:view.len]
		);
	};
	body.free();
	card_paths.free();
}