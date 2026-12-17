module yun::imports;

import std::collections::list;
import std::core::dstring;
import std::io::file;
import std::io::path;
import std::time;
import yun::card;
import yun::index_cache;
import yun::language;
import yun::project;

const String IMPORT_CACHE_MAGIC      = "YUNIMPT1";
const ulong MAX_IMPORT_CACHE_BYTES   = 33554432;
const ulong MAX_CACHED_REFS_PER_FILE = 16384;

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

fn bool ImportIndex.load_cache(&self, project::Project* project)
{
	index_cache::CacheFile cache;
	@pool()
	{
		String dir  = string::format(tmem, "%s/.yun/cache", project.root);
		String path = string::format(tmem, "%s/imports.bin", dir);
		long? size  = file::get_size(path);
		if (catch err = size) return false;
		if ((ulong)size > MAX_IMPORT_CACHE_BYTES) return false;
		if (!index_cache::load_file(
			self.allocator,
			path,
			IMPORT_CACHE_MAGIC,
			index_cache::query_stamp(),
			&cache
		)) return false;
	};

	for (uint record = 0; record < cache.records; record++)
	{
		String relative    = "";
		String module_name = "";
		ulong mtime_cached;
		ulong size_cached;
		char cached_language;
		char flags;
		ulong import_count;
		if (!cache.reader.string(
			self.allocator,
			&relative
		) || !cache.reader.read_u64(
			&mtime_cached
		) || !cache.reader.read_u64(
			&size_cached
		) || !cache.reader.u8(
			&cached_language
		) || !cache.reader.u8(
			&flags
		) || !cache.reader.string(self.allocator, &module_name) || !cache.reader.varint(&import_count))
		{
			if (relative.len) relative.free(self.allocator);
			if (module_name.len) module_name.free(self.allocator);
			cache.destroy(self.allocator);
			return false;
		}
		if (import_count > MAX_CACHED_REFS_PER_FILE)
		{
			if (relative.len) relative.free(self.allocator);
			if (module_name.len) module_name.free(self.allocator);
			cache.destroy(self.allocator);
			return false;
		}

		String absolute = cache_abs_path(self.allocator, (String)project.root, relative);
		bool valid      = absolute.len > 0 && self.card_paths.has_key(
			absolute
		) && (int)cached_language == (int)language::language_for_path(absolute);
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

		List{ImportRef} refs;
		refs.init(self.allocator);
		bool parsed = true;
		for (ulong r = 0; r < import_count; r++)
		{
			String specifier = "";
			String kind      = "";
			String target    = "";
			char ref_flags;
			ulong line;
			ulong column;
			if (!cache.reader.string(
				self.allocator,
				&specifier
			) || !cache.reader.string(
				self.allocator,
				&kind
			) || !cache.reader.string(
				self.allocator,
				&target
			) || !cache.reader.u8(&ref_flags) || !cache.reader.varint(&line) || !cache.reader.varint(&column))
			{
				if (specifier.len) specifier.free(self.allocator);
				if (kind.len) kind.free(self.allocator);
				if (target.len) target.free(self.allocator);
				parsed = false;
				break;
			}
			String target_abs = cache_abs_path(self.allocator, (String)project.root, target);
			if (target.len) target.free(self.allocator);
			refs.push(
				{
					.specifier = specifier,
					.target_path = target_abs,
					.kind = kind,
					.resolved = (ref_flags & 1) != 0,
					.angled = (ref_flags & 2) != 0,
					.line = (usz)line,
					.column = (usz)column,
				}
			);
		}

		if (!parsed)
		{
			free_refs(self.allocator, &refs);
			refs.free();
			if (absolute.len) absolute.free(self.allocator);
			if (relative.len) relative.free(self.allocator);
			if (module_name.len) module_name.free(self.allocator);
			cache.destroy(self.allocator);
			return false;
		}

		if (valid)
		{
			self.store(absolute, &refs, module_name, (flags & 1) != 0);
			module_name = "";
		}
		else
		{
			free_refs(self.allocator, &refs);
			refs.free();
			if (module_name.len) module_name.free(self.allocator);
		}
		if (absolute.len) absolute.free(self.allocator);
		if (relative.len) relative.free(self.allocator);
	}

	cache.destroy(self.allocator);
	return true;
}

fn void ImportIndex.save_cache(&self, project::Project* project)
{
	DString body;
	body.init(self.allocator, 4096);
	uint count = 0;
	for (sz i = 0; i < self.files.len(); i++)
	{
		CardImports* file = &self.files[i];
		int*? card_index  = self.card_paths.get_ref(file.path);
		if (catch err = card_index) continue;
		if (*card_index < 0 || *card_index >= (int)project.cards.len()) continue;
		FileCard* card = &project.cards[*card_index];
		if (card.dirty || card.missing) continue;
		if ((ulong)file.imports.len() > MAX_CACHED_REFS_PER_FILE) continue;
		if ((ulong)body.len() > MAX_IMPORT_CACHE_BYTES) break;

		String relative = cache_rel_path(self.allocator, (String)project.root, file.path);
		if (relative.len == 0) continue;
		long? size = file::get_size(file.path);
		if (catch err = size)
		{
			relative.free(self.allocator);
			continue;
		}
		Time? mtime = file::last_modified(file.path);
		if (catch err = mtime)
		{
			relative.free(self.allocator);
			continue;
		}
		index_cache::write_string(&body, relative);
		index_cache::write_u64(&body, (ulong)mtime);
		index_cache::write_u64(&body, (ulong)size);
		index_cache::write_u8(&body, (char)language::language_for_path(file.path));
		index_cache::write_u8(&body, file.is_test ? 1 : 0);
		index_cache::write_string(&body, file.module_name);
		index_cache::write_varint(&body, (ulong)file.imports.len());
		for (sz r = 0; r < file.imports.len(); r++)
		{
			ImportRef* ref = &file.imports[r];
			index_cache::write_string(&body, ref.specifier);
			index_cache::write_string(&body, ref.kind);
			String target = cache_rel_path(self.allocator, (String)project.root, ref.target_path);
			index_cache::write_string(&body, target);
			if (target.len) target.free(self.allocator);
			char flags = (char)((ref.resolved ? 1 : 0) | (ref.angled ? 2 : 0));
			index_cache::write_u8(&body, flags);
			index_cache::write_varint(&body, (ulong)ref.line);
			index_cache::write_varint(&body, (ulong)ref.column);
		}
		relative.free(self.allocator);
		count++;
	}
	if (count == 0 || (ulong)body.len() > MAX_IMPORT_CACHE_BYTES)
	{
		body.free();
		return;
	}
	@pool()
	{
		String dir  = string::format(tmem, "%s/.yun/cache", project.root);
		String path = string::format(tmem, "%s/imports.bin", dir);
		if (catch err = path::mkdir((Path)dir, recursive: true))
		{
			body.free();
			return;
		}
		String view = body.str_view();
		(void)index_cache::save_file(
			self.allocator,
			path,
			IMPORT_CACHE_MAGIC,
			index_cache::query_stamp(),
			count,
			view.ptr[0:view.len]
		);
	};
	body.free();
}