module yun::symbols;

import raylib6::rl;
import std::atomic::types;
import std::collections::list;
import std::collections::map;
import std::core::dstring;
import std::core::mem::alloc;
import std::io::file;
import std::io::path;
import std::math::geometry;
import std::os;
import std::thread;
import std::thread::channel;
import std::time;
import tree_sitter;
import yun::card;
import yun::commands;
import yun::editor;
import yun::index_cache;
import yun::language;
import yun::lsp;
import yun::keymap;
import yun::project;
import yun::theme;
import yun::topbar;
import yun::ui;

enum SymbolKind : int
{
	FUNCTION,
	METHOD,
	CLASS,
	TYPE,
	ENUM,
	CONST,
	VARIABLE,
}

struct Symbol
{
	String name;
	SymbolKind kind;
	usz line;
	usz column;
}

struct CardSymbols
{
	String path;
	List{Symbol} symbols;
}

struct SymbolBatch
{
	String path;
	List{Symbol} symbols;
	uint generation;
}

struct SymbolWork
{
	Symbols* owner;
	String path;
	language::Language language;
	uint generation;
}

struct SymbolRef
{
	int file;
	int index;
}

struct SymbolTarget
{
	bool valid;
	String path;
	usz line;
	usz column;
}

const int MAX_SYMBOL_WORKERS = 4;
const int PUMP_BATCH_BUDGET  = 32;
const int QUERY_MAX          = 128;
const double EDIT_DEBOUNCE   = 0.15;
const int MAX_VISIBLE_ROWS   = 14;
const float TOP_MARGIN       = 24.0f;

struct Symbols
{
	Allocator allocator;
	// index
	List{CardSymbols} files;
	HashMap{String, int} file_index;
	ThreadPool pool;
	bool pool_ready;
	UnboundedChannel{SymbolBatch}* results;
	uint generation;
	usz pending;
	usz received;
	bool scanning;
	usz known_cards;
	Atomic{bool} cancel;
	bool pending_edit;
	String pending_path;
	double pending_since;
	String root;
	// overlay
	bool open;
	char[QUERY_MAX + 1] query;
	usz query_len;
	List{SymbolRef} matches;
	bool dirty;
	int selected;
	int scroll;
	bool consumed;
	ui::HoldRepeat hold;
	bool auto_scan;
	bool cache_dirty;
	double cache_dirty_at;
	ui::Motion motion;
}

fn TSQuery* make_query(language::Language language, String text)
{
	if (text.len == 0) return null;
	TSLanguage* lang = language::grammar_language(language);
	if (!lang) return null;
	uint offset        = 0;
	TSQueryError error = TS_QUERY_ERROR_NONE;
	TSQuery* query     = tree_sitter::ts_query_new(lang, (char*)text.ptr, (uint)text.len, &offset, &error);
	if (!query || error != TS_QUERY_ERROR_NONE) return null;
	return query;
}

fn bool kind_from_capture(String name, SymbolKind* out)
{
	if (name.compare_to("function") == 0)
	{
		*out = SymbolKind.FUNCTION;
		return true;
	}
	if (name.compare_to("method") == 0)
	{
		*out = SymbolKind.METHOD;
		return true;
	}
	if (name.compare_to("class") == 0)
	{
		*out = SymbolKind.CLASS;
		return true;
	}
	if (name.compare_to("type") == 0)
	{
		*out = SymbolKind.TYPE;
		return true;
	}
	if (name.compare_to("enum") == 0)
	{
		*out = SymbolKind.ENUM;
		return true;
	}
	if (name.compare_to("const") == 0)
	{
		*out = SymbolKind.CONST;
		return true;
	}
	if (name.compare_to("variable") == 0)
	{
		*out = SymbolKind.VARIABLE;
		return true;
	}
	return false;
}

fn String kind_label(SymbolKind kind)
{
	switch (kind)
	{
		case SymbolKind.FUNCTION:
			return "fn";
		case SymbolKind.METHOD:
			return "method";
		case SymbolKind.CLASS:
			return "class";
		case SymbolKind.TYPE:
			return "type";
		case SymbolKind.ENUM:
			return "enum";
		case SymbolKind.CONST:
			return "const";
		case SymbolKind.VARIABLE:
			return "var";
	}
}

fn void extract_file(Allocator allocator, String path, language::Language language, List{Symbol}* out)
{
	if (language == language::Language.NONE) return;
	@pool()
	{
		char[]? data = file::load(tmem, path);
		if (catch err = data) return;
		String text = (String)data;

		TSParser* parser = tree_sitter::ts_parser_new();
		if (!parser) return;
		if (!tree_sitter::ts_parser_set_language(parser, language::grammar_language(language)))
		{
			tree_sitter::ts_parser_delete(parser);
			return;
		}
		TSQuery* query = make_query(language, language::symbols_query_text(language));
		if (!query)
		{
			tree_sitter::ts_parser_delete(parser);
			return;
		}

		TSTree* tree = tree_sitter::ts_parser_parse_string(parser, null, (char*)text.ptr, (uint)text.len);
		if (tree)
		{
			TSNode root           = tree_sitter::ts_tree_root_node(tree);
			TSQueryCursor* cursor = tree_sitter::ts_query_cursor_new();
			if (cursor)
			{
				tree_sitter::ts_query_cursor_exec(cursor, query, root);
				TSQueryMatch match;
				uint capture_index = 0;
				uint last_match    = 0xFFFFFFFF;
				bool first         = true;
				while (tree_sitter::ts_query_cursor_next_capture(cursor, &match, &capture_index))
				{
					if (!first && match.id == last_match) continue;
					last_match = match.id;
					first = false;
					for (uint c = 0; c < match.capture_count; c++)
					{
						TSQueryCapture capture = match.captures[c];
						uint name_len = 0;
						char* capture_name = tree_sitter::ts_query_capture_name_for_id(query, capture.index, &name_len);
						if (!capture_name || name_len == 0) continue;
						SymbolKind kind;
						if (!kind_from_capture((String)capture_name[0:name_len], &kind)) continue;

						uint start = tree_sitter::ts_node_start_byte(capture.node);
						uint end   = tree_sitter::ts_node_end_byte(capture.node);
						if (end <= start || end > text.len) continue;
						TSPoint point = tree_sitter::ts_node_start_point(capture.node);
						out.push(
							{
								.name = text[start:end - start].copy(allocator),
								.kind = kind,
								.line = point.row,
								.column = point.column,
							}
						);
					}
				}
				tree_sitter::ts_query_cursor_delete(cursor);
			}
			tree_sitter::ts_tree_delete(tree);
		}
		tree_sitter::ts_query_delete(query);
		tree_sitter::ts_parser_delete(parser);
	};
}

fn void symbol_worker(void* arg)
{
	SymbolWork* work            = (SymbolWork*)arg;
	Symbols* symbols            = work.owner;
	String path                 = work.path;
	language::Language language = work.language;
	uint generation             = work.generation;

	List{Symbol} out;
	out.init(symbols.allocator);
	if (!symbols.cancel.load())
	{
		extract_file(symbols.allocator, path, language, &out);
	}
	SymbolBatch batch = { .path = path, .symbols = out, .generation = generation };
	if (symbols.results) (void)symbols.results.push(batch);
	alloc::free(symbols.allocator, work);
}

fn CardSymbols* Symbols.file_for_path(&self, String path)
{
	int*? entry = self.file_index.get_ref(path);
	if (catch err = entry) return null;
	return &self.files[*entry];
}

fn void Symbols.clear_files(&self)
{
	for (sz i = 0; i < self.files.len(); i++)
	{
		for (sz s = 0; s < self.files[i].symbols.len(); s++)
		{
			self.files[i].symbols[s].name.free(self.allocator);
		}
		self.files[i].symbols.free();
		self.files[i].path.free(self.allocator);
	}
	self.files.clear();
	self.file_index.clear();
}

fn void Symbols.clear_pending_edit(&self)
{
	if (self.pending_path.len) self.pending_path.free(self.allocator);
	self.pending_path = "";
	self.pending_edit = false;
}

fn void Symbols.init_pool(&self)
{
	int workers = os::num_cpu();
	if (workers < 2) workers = 2;
	if (workers > MAX_SYMBOL_WORKERS) workers = MAX_SYMBOL_WORKERS;
	if (catch err = self.pool.init(self.allocator, workers))
	{
		self.pool_ready = false;
		return;
	}
	UnboundedChannel{SymbolBatch}*? created = channel::create_unbounded{SymbolBatch}(self.allocator);
	if (catch err = created)
	{
		self.pool.destroy();
		self.pool_ready = false;
		return;
	}
	self.results = created;
	self.pool_ready = true;
	(void)self.pool.prewarm(workers);
}

fn void Symbols.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.files.init(allocator);
	self.file_index.init(allocator);
	self.matches.init(allocator);
	self.generation = 0;
	self.pending = 0;
	self.received = 0;
	self.scanning = false;
	self.known_cards = 0;
	self.cancel.store(false);
	self.pending_edit = false;
	self.pending_path = "";
	self.pending_since = 0.0;
	self.root = "";
	self.open = false;
	self.query_len = 0;
	self.query[0] = 0;
	self.dirty = false;
	self.selected = 0;
	self.scroll = 0;
	self.consumed = false;
	self.hold = ui::hold_repeat();
	self.auto_scan = false;
	self.cache_dirty = false;
	self.cache_dirty_at = 0.0;
	self.results = null;
	self.pool_ready = false;
	self.init_pool();
}

fn void Symbols.destroy(&self)
{
	if (self.pool_ready)
	{
		self.pool.destroy();
		self.pool_ready = false;
	}
	if (self.results)
	{
		while (true)
		{
			SymbolBatch? maybe = self.results.try_pop();
			if (catch err = maybe) break;
			SymbolBatch batch = maybe;
			self.free_batch(&batch);
		}
		self.results.destroy();
		self.results = null;
	}
	self.clear_files();
	self.clear_pending_edit();
	self.files.free();
	self.file_index.free();
	self.matches.free();
	if (self.root.len) self.root.free(self.allocator);
}

fn String Symbols.query_view(&self)
{
	return (String)self.query[0:self.query_len];
}

fn String Symbols.relative(&self, String path)
{
	if (self.root.len > 0 && path.len > self.root.len && path[0:self.root.len].compare_to(
		self.root
	) == 0 && path[self.root.len] == '/')
	{
		return path[self.root.len + 1:path.len - self.root.len - 1];
	}
	return path;
}

fn void Symbols.set_root(&self, String root)
{
	if (self.root.len) self.root.free(self.allocator);
	self.root = root.copy(self.allocator);
}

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

fn void Symbols.defer_project(&self, project::Project* project)
{
	self.clear_files();
	self.set_root((String)project.root);
	self.known_cards = (usz)project.cards.len();
	self.generation++;
	self.scanning = false;
	self.pending = 0;
	self.received = 0;
	self.dirty = true;
	self.clear_pending_edit();
	self.auto_scan = false;
	self.cache_dirty = false;
	self.cache_dirty_at = 0.0;
}

fn void Symbols.start_scan(&self, project::Project* project)
{
	self.clear_files();
	self.set_root((String)project.root);
	self.known_cards = (usz)project.cards.len();
	self.generation++;
	self.cancel.store(false);
	self.scanning = true;
	self.pending = 0;
	self.received = 0;
	self.dirty = true;
	self.clear_pending_edit();

	bool cache_ok = self.load_cache(project);
	if (!cache_ok) self.clear_files();
	self.cache_dirty = false;
	self.cache_dirty_at = 0.0;

	if (!self.pool_ready) return;

	@pool()
	{
		HashMap{String, int} seen;
		seen.init(tmem);
		for (sz i = 0; i < project.cards.len(); i++)
		{
			String path = (String)project.cards[i].path;
			if (seen.has_key(path)) continue;
			seen.set(path, 0);
			if (self.file_index.has_key(path)) continue;
			language::Language language = language::language_for_path(path);
			if (language == language::Language.NONE) continue;

			SymbolWork* work = alloc::new(self.allocator, SymbolWork);
			work.owner = self;
			work.path = path.copy(self.allocator);
			work.language = language;
			work.generation = self.generation;
			if (catch err = self.pool.add_task(&symbol_worker, work))
			{
				work.path.free(self.allocator);
				alloc::free(self.allocator, work);
				continue;
			}
			self.pending++;
		}
	};
	if (self.pending == 0) self.scanning = false;
}

fn void Symbols.sync(&self, project::Project* project)
{
	if (!self.auto_scan) return;
	if (self.known_cards != (usz)project.cards.len()) self.start_scan(project);
}

fn void Symbols.note_edit(&self, String path, double now)
{
	if (!self.auto_scan) return;
	if (self.pending_path.compare_to(path) != 0)
	{
		if (self.pending_path.len) self.pending_path.free(self.allocator);
		self.pending_path = path.copy(self.allocator);
	}
	self.pending_edit = true;
	self.pending_since = now;
}

fn SymbolKind kind_from_lsp(int kind)
{
	switch (kind)
	{
		case 5:
			return SymbolKind.CLASS;
		case 6:
		case 9:
			return SymbolKind.METHOD;
		case 10:
			return SymbolKind.ENUM;
		case 12:
		case 25:
			return SymbolKind.FUNCTION;
		case 14:
		case 22:
			return SymbolKind.CONST;
		case 13:
		case 7:
		case 8:
			return SymbolKind.VARIABLE;
		default:
			return SymbolKind.TYPE;
	}
}

fn void Symbols.merge_lsp(&self, List{lsp::LspSymbol}* symbols)
{
	if (symbols.len() == 0) return;
	@pool()
	{
		HashMap{String, int} group_index;
		group_index.init(tmem);
		List{CardSymbols} groups;
		groups.init(self.allocator);
		for (sz i = 0; i < symbols.len(); i++)
		{
			lsp::LspSymbol source = symbols.get(i);
			int*? existing        = group_index.get_ref(source.path);
			sz group              = 0;
			if (catch err = existing)
			{
				CardSymbols created;
				created.path = source.path.copy(self.allocator);
				created.symbols.init(self.allocator);
				groups.push(created);
				group = groups.len() - 1;
				group_index.set(groups[group].path, (int)group);
			}
			else
			{
				group = (sz)*existing;
			}

			CardSymbols* target = &groups[group];
			bool duplicate      = false;
			for (sz s = 0; s < target.symbols.len(); s++)
			{
				if (target.symbols[s].line == (usz)source.line && target.symbols[s].column == (usz)source.character
					&& target.symbols[s].name.compare_to(
					source.name
				) == 0)
				{
					duplicate = true;
					break;
				}
			}
			if (duplicate) continue;
			target.symbols.push(
				{
					.name = source.name.copy(self.allocator),
					.kind = kind_from_lsp(source.kind),
					.line = source.line,
					.column = source.character,
				}
			);
		}
		for (sz g = 0; g < groups.len(); g++)
		{
			CardSymbols* group = &groups[g];
			if (group.symbols.len() == 0)
			{
				group.path.free(self.allocator);
				continue;
			}
			self.store(group.path, &group.symbols);
			group.path.free(self.allocator);
		}
		groups.free();
	};
	self.dirty = true;
}

fn void Symbols.store(&self, String path, List{Symbol}* symbols)
{
	int*? existing = self.file_index.get_ref(path);
	if (catch err = existing)
	{
		CardSymbols entry;
		entry.path = path.copy(self.allocator);
		entry.symbols = *symbols;
		self.files.push(entry);
		self.file_index.set(entry.path, (int)(self.files.len() - 1));
		self.cache_dirty = true;
		self.cache_dirty_at = rl::get_time();
		return;
	}
	CardSymbols* entry = &self.files[*existing];
	for (sz i = 0; i < entry.symbols.len(); i++) entry.symbols[i].name.free(self.allocator);
	entry.symbols.free();
	entry.symbols = *symbols;
	self.cache_dirty = true;
	self.cache_dirty_at = rl::get_time();
}

fn void Symbols.flush_edits(&self, project::Project* project, double now)
{
	if (!self.pending_edit) return;
	if (now - self.pending_since < EDIT_DEBOUNCE) return;

	String path = self.pending_path;
	self.pending_path = "";
	self.pending_edit = false;

	int index = project.find_card(path);
	if (index >= 0)
	{
		language::Language language = language::language_for_path(path);
		List{Symbol} out;
		out.init(self.allocator);
		extract_file(self.allocator, path, language, &out);
		self.store(path, &out);
		self.dirty = true;
	}
	path.free(self.allocator);
}

fn void Symbols.free_batch(&self, SymbolBatch* batch)
{
	for (sz i = 0; i < batch.symbols.len(); i++) batch.symbols[i].name.free(self.allocator);
	batch.symbols.free();
	batch.path.free(self.allocator);
}

fn void Symbols.pump(&self, project::Project* project, double now)
{
	if (!self.auto_scan) return;
	self.sync(project);
	self.flush_edits(project, now);

	if (self.results)
	{
		int budget = PUMP_BATCH_BUDGET;
		while (budget-- > 0)
		{
			SymbolBatch? maybe = self.results.try_pop();
			if (catch err = maybe) break;
			SymbolBatch batch = maybe;
			if (batch.generation == self.generation)
			{
				self.received++;
				self.store(batch.path, &batch.symbols);
				batch.path.free(self.allocator);
				self.dirty = true;
			}
			else
			{
				self.free_batch(&batch);
			}
		}
	}
	if (self.scanning && self.received >= self.pending) self.scanning = false;
	if (self.cache_dirty && !self.scanning && now - self.cache_dirty_at >= 1.5)
	{
		self.save_cache(project);
		self.cache_dirty = false;
	}
}

fn void Symbols.refilter(&self)
{
	self.matches.clear();
	self.dirty = false;

	String query = self.query_view();
	for (sz f = 0; f < self.files.len(); f++)
	{
		CardSymbols* file = &self.files[f];
		for (sz s = 0; s < file.symbols.len(); s++)
		{
			if (query.len == 0)
			{
				self.matches.push({ .file = (int)f, .index = (int)s });
				continue;
			}
			usz[QUERY_MAX] positions;
			int score = commands::fuzzy_match(file.symbols[s].name, query, positions[0:QUERY_MAX]);
			if (score < 0) continue;
			self.matches.push({ .file = (int)f, .index = (int)s });
		}
	}
	if (self.selected >= (int)self.matches.len()) self.selected = (int)self.matches.len() - 1;
	if (self.selected < 0) self.selected = 0;
}

fn int Symbols.match_count(&self)
{
	return (int)self.matches.len();
}

fn Symbol* Symbols.symbol_of(&self, SymbolRef ref)
{
	return &self.files[(sz)ref.file].symbols[(sz)ref.index];
}

fn SymbolTarget Symbols.activate(&self)
{
	SymbolTarget target = { .valid = false, .path = "", .line = 0, .column = 0 };
	if (self.selected < 0 || self.selected >= (int)self.matches.len()) return target;
	SymbolRef ref = self.matches[(sz)self.selected];
	target.valid = true;
	target.path = self.files[(sz)ref.file].path;
	target.line = self.files[(sz)ref.file].symbols[(sz)ref.index].line;
	target.column = self.files[(sz)ref.file].symbols[(sz)ref.index].column;
	return target;
}

fn void Symbols.ensure_index(&self, project::Project* project)
{
	if (!self.auto_scan)
	{
		self.auto_scan = true;
		self.start_scan(project);
	}
	else if (!self.scanning && self.known_cards != (usz)project.cards.len())
	{
		self.start_scan(project);
	}
}

fn void Symbols.show(&self, project::Project* project)
{
	self.open = true;
	self.query_len = 0;
	self.query[0] = 0;
	self.selected = 0;
	self.scroll = 0;
	self.dirty = true;
	self.hold.stop();
	if (!self.auto_scan)
	{
		self.auto_scan = true;
		self.start_scan(project);
	}
	else if (self.known_cards != (usz)project.cards.len())
	{
		self.start_scan(project);
	}
}

fn void Symbols.close(&self)
{
	self.open = false;
	self.hold.stop();
}

fn void Symbols.move_selection(&self, int delta)
{
	int count = (int)self.matches.len();
	if (count == 0) return;
	int next = self.selected + delta;
	if (next < 0) next = 0;
	if (next >= count) next = count - 1;
	self.selected = next;
}

fn void Symbols.ensure_visible(&self, int visible_rows)
{
	if (visible_rows < 1) visible_rows = 1;
	if (self.selected < self.scroll) self.scroll = self.selected;
	if (self.selected >= self.scroll + visible_rows) self.scroll = self.selected - visible_rows + 1;
	if (self.scroll < 0) self.scroll = 0;
}

fn Rect Symbols.panel_rect(&self)
{
	float s      = ui::scale();
	Rect content = topbar::content_rect();
	float width  = 640.0f * s;
	if (width > content.width - 24.0f) width = content.width - 24.0f;
	int rows = (int)self.matches.len();
	if (rows > MAX_VISIBLE_ROWS) rows = MAX_VISIBLE_ROWS;
	if (rows < 1) rows = 1;
	float height = 90.0f * s + (float)rows * 22.0f * s;
	if (height > content.height - TOP_MARGIN - 24.0f) height = content.height - TOP_MARGIN - 24.0f;
	return {
		.x = content.x + (content.width - width) / 2.0f,
		.y = content.y + TOP_MARGIN,
		.width = width,
		.height = height
	};
}

fn ui::ScrollList scroll_list_for(Rect panel, int count, int scroll)
{
	float s      = ui::scale();
	float list_y = panel.y + 62.0f * s;
	float list_h = panel.y + panel.height - list_y - 10.0f * s;
	return {
		.bounds = { .x = panel.x + 2.0f, .y = list_y, .width = panel.width - 4.0f, .height = list_h },
		.row_height = 22.0f * s,
		.row_count = count,
		.scroll = scroll,
	};
}

fn ui::ScrollList Symbols.list_scroll(&self)
{
	return scroll_list_for(self.panel_rect(), (int)self.matches.len(), self.scroll);
}

fn int Symbols.visible_rows(&self)
{
	ui::ScrollList list = self.list_scroll();
	int visible         = list.visible_rows();
	if (visible < 1) visible = 1;
	return visible;
}

fn int Symbols.row_at_mouse(&self, RLVector2 mouse)
{
	ui::ScrollList list = self.list_scroll();
	return list.row_at(mouse);
}

fn SymbolTarget Symbols.update(&self, keymap::Keymap* keymap, project::Project* project, double now)
{
	SymbolTarget target = { .valid = false, .path = "", .line = 0, .column = 0 };
	if (!self.open) return target;
	self.consumed = false;

	if (keymap.pressed((int)commands::CommandId.OVERLAY_CLOSE, commands::CTX_SYMBOLS))
	{
		self.consumed = true;
		self.close();
		return target;
	}
	if (keymap.pressed_repeat((int)commands::CommandId.LIST_ACCEPT, commands::CTX_SYMBOLS))
	{
		self.consumed = true;
		self.hold.stop();
		return self.activate();
	}

	int visible    = self.visible_rows();
	bool down_held = keymap.held((int)commands::CommandId.LIST_DOWN, commands::CTX_SYMBOLS);
	bool up_held   = keymap.held((int)commands::CommandId.LIST_UP, commands::CTX_SYMBOLS);
	if (keymap.pressed((int)commands::CommandId.LIST_DOWN, commands::CTX_SYMBOLS))
	{
		self.consumed = true;
		self.move_selection(1);
		self.hold.start(1, now);
	}
	else if (keymap.pressed((int)commands::CommandId.LIST_UP, commands::CTX_SYMBOLS))
	{
		self.consumed = true;
		self.move_selection(-1);
		self.hold.start(-1, now);
	}
	else
	{
		int held = 0;
		if (self.hold.direction > 0 && down_held)
		{
			held = 1;
		}
		else if (self.hold.direction < 0 && up_held)
		{
			held = -1;
		}
		int dir = self.hold.tick(held, now);
		if (dir != 0)
		{
			self.move_selection(dir);
			self.consumed = true;
		}
		if (self.hold.direction != 0) self.consumed = true;
	}
	if (keymap.pressed((int)commands::CommandId.LIST_PAGE_DOWN, commands::CTX_SYMBOLS))
	{
		self.consumed = true;
		self.move_selection(visible);
	}
	if (keymap.pressed((int)commands::CommandId.LIST_PAGE_UP, commands::CTX_SYMBOLS))
	{
		self.consumed = true;
		self.move_selection(-visible);
	}
	self.ensure_visible(visible);

	if (rl::is_key_pressed(rl::RLKeyboardKey.BACKSPACE) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
	{
		usz before = self.query_len;
		ui::field_text_backspace_sz(&self.query[0], &self.query_len);
		if (self.query_len != before) self.dirty = true;
	}
	bool ctrl = rl::is_key_down(rl::RLKeyboardKey.LEFT_CONTROL) || rl::is_key_down(rl::RLKeyboardKey.RIGHT_CONTROL);
	if (ctrl && rl::is_key_pressed(rl::RLKeyboardKey.V))
	{
		self.consumed = true;
		ZString clip = rl::get_clipboard_text();
		if (clip)
		{
			if (ui::field_text_paste_sz(&self.query[0], &self.query_len, QUERY_MAX, clip.str_view()) > 0)
			{
				self.dirty = true;
			}
		}
		while (rl::get_char_pressed() != 0)
		{
		}
	}
	if (!ctrl)
	{
		int codepoint = rl::get_char_pressed();
		while (codepoint != 0)
		{
			if (ui::field_text_append_sz(&self.query[0], &self.query_len, QUERY_MAX, codepoint))
			{
				self.dirty = true;
			}
			codepoint = rl::get_char_pressed();
		}
	}

	if (self.dirty) self.refilter();

	RLVector2 mouse = rl::get_mouse_position();
	if (rl::is_mouse_button_pressed(rl::RLMouseButton.LEFT))
	{
		int row = self.row_at_mouse(mouse);
		if (row >= 0)
		{
			self.selected = row;
			return self.activate();
		}
	}
	return target;
}

fn void Symbols.draw(&self, RLFont font)
{
	if (!self.open)
	{
		self.motion.update(false);
		return;
	}
	self.motion.update(true);

	float s    = ui::scale();
	float ts   = ui::text_scale();
	Rect panel = self.panel_rect();
	panel.y -= self.motion.offset(ui::pxf(8.0f));
	ui::popover_draw(panel);

	String query                   = self.query_view();
	ui::TextFieldStyle field_style = ui::text_field_style();
	field_style.padding_x = 6.0f * s;
	field_style.padding_y = 7.0f * s;
	ui::TextFieldView view = {
		.text = query,
		.placeholder = "Go to symbol...",
		.caret = query.len,
		.scroll = 0.0f,
	};
	view.active = query.len > 0;
	float pad     = 10.0f * s;
	float field_h = 30.0f * s;
	Rect field    = { .x = panel.x + pad, .y = panel.y + pad, .width = panel.width - pad * 2.0f, .height = field_h };
	ui::text_field_draw(font, field, view, 15.0f * ts, ui::ControlState.FOCUSED, field_style);

	@pool()
	{
		String status = string::format(tmem, "%d symbols", (long)self.matches.len());
		ui::text_draw(
			font,
			status,
			panel.x + pad,
			field.y + field_h + 6.0f * s,
			13.0f * ts,
			theme::current().panel_dim
		);
	};

	ui::ScrollList list = scroll_list_for(panel, (int)self.matches.len(), self.scroll);
	float list_y        = list.bounds.y;
	float list_h        = list.bounds.height;
	float row_h         = list.row_height;
	ui::separator_h({ .x = panel.x + 2.0f, .y = list_y - 1.0f, .width = panel.width - 4.0f, .height = 1.0f });
	RLVector2 mouse = rl::get_mouse_position();
	int hover_row   = self.row_at_mouse(mouse);
	bool pressed    = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
	if (hover_row >= 0)
	{
		ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	}
	else if (ui::pointer_in(field, mouse))
	{
		ui::request_cursor(rl::RLMouseCursor.IBEAM, 4);
	}
	ui::ListRowStyle row_style = ui::list_row_style();
	rl::begin_scissor_mode((int)panel.x + 2, (int)list_y, (int)panel.width - 4, (int)list_h);
	int shown = self.scroll + MAX_VISIBLE_ROWS;
	if (shown > (int)self.matches.len()) shown = (int)self.matches.len();
	for (int i = self.scroll; i < shown; i++)
	{
		SymbolRef ref     = self.matches[(sz)i];
		CardSymbols* file = &self.files[(sz)ref.file];
		Symbol* symbol    = &file.symbols[(sz)ref.index];
		Rect row_rect     = list.row_rect(i);
		float y           = row_rect.y;
		ui::ControlState row_state = ui::control_state_from(
			{
				.hovered = i == hover_row && i != self.selected,
				.pressed = i == hover_row && i != self.selected && pressed,
				.selected = i == self.selected,
			}
		);
		RLColor row_fill = ui::list_row_fill(row_state, row_style);
		if (row_fill[3] != 0) ui::row(row_rect, row_fill);

		float x = panel.x + pad;
		ui::text_draw(font, symbol.name, x, y + 3.0f * s, 15.0f * ts, theme::current().panel_text);

		if (query.len > 0)
		{
			usz[QUERY_MAX] positions;
			int score = commands::fuzzy_match(symbol.name, query, positions[0:QUERY_MAX]);
			if (score >= 0)
			{
				for (usz p = 0; p < query.len; p++)
				{
					usz pos = positions[p];
					if (pos >= symbol.name.len) break;
					float mx = x + ui::measure_text(font, symbol.name[0:pos], 15.0f * ts);
					ui::text_draw(font, symbol.name[pos:1], mx, y + 3.0f * s, 15.0f * ts, theme::current().panel_match);
				}
			}
		}

		@pool()
		{
			String right  = string::format(tmem, "%s  %s", kind_label(symbol.kind), self.relative(file.path));
			float right_w = ui::measure_text(font, right, 13.0f * ts);
			ui::text_draw(
				font,
				right,
				panel.x + panel.width - pad - right_w,
				y + 4.0f * s,
				13.0f * ts,
				theme::current().panel_dim
			);
		};
	}
	rl::end_scissor_mode();
	if (query.len > 0 && self.matches.len() == 0)
	{
		ui::empty_state(
			font,
			{ .x = panel.x + 2.0f, .y = list_y, .width = panel.width - 4.0f, .height = list_h },
			"No symbols",
			"Try a different name"
		);
	}
	int visible_rows = self.visible_rows();
	if ((int)self.matches.len() > visible_rows)
	{
		Rect track = {
			.x = panel.x + panel.width - (float)ui::px(5),
			.y = list_y,
			.width = (float)ui::px(3),
			.height = list_h,
		};
		list.draw_scrollbar(track);
	}
}