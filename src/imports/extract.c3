module yun::imports;

import std::collections::list;
import std::core::dstring;
import std::core::mem::alloc;
import std::io::file;
import std::thread;
import tree_sitter;
import yun::language;

TSQuery*[language::LANGUAGE_COUNT] import_query_cache;
bool[language::LANGUAGE_COUNT] import_query_loaded;
TSParser*[language::LANGUAGE_COUNT] import_parser_cache;
TSQuery*[language::LANGUAGE_COUNT] module_query_cache;
bool[language::LANGUAGE_COUNT] module_query_loaded;

const int MAX_IMPORT_EXTRACT_CACHES = 256;

tlocal ImportExtractCache* t_import_extract_cache;
tlocal ulong t_import_extract_cache_epoch;
ulong g_import_extract_cache_epoch = 1;
OnceFlag import_extract_cache_once;
Mutex import_extract_cache_mutex;
ImportExtractCache*[MAX_IMPORT_EXTRACT_CACHES] import_extract_caches;
int import_extract_cache_count;

fn void import_extract_cache_registry_init()
{
	(void)import_extract_cache_mutex.init();
}

fn void free_import_extract_cache(ImportExtractCache* cache)
{
	for (int i = 0; i < language::LANGUAGE_COUNT; i++)
	{
		if (cache.parsers[i])
		{
			tree_sitter::ts_parser_delete(cache.parsers[i]);
			cache.parsers[i] = null;
		}
		if (cache.import_queries[i])
		{
			tree_sitter::ts_query_delete(cache.import_queries[i]);
			cache.import_queries[i] = null;
		}
		if (cache.module_queries[i])
		{
			tree_sitter::ts_query_delete(cache.module_queries[i]);
			cache.module_queries[i] = null;
		}
	}
	alloc::free(cache.allocator, cache);
}

fn ImportExtractCache* import_extract_cache_for_thread()
{
	if (t_import_extract_cache && t_import_extract_cache_epoch == g_import_extract_cache_epoch)
	{
		return t_import_extract_cache;
	}
	import_extract_cache_once.call(&import_extract_cache_registry_init);
	Allocator allocator       = mem;
	ImportExtractCache* cache = alloc::new(allocator, ImportExtractCache);
	cache.allocator = allocator;
	import_extract_cache_mutex.@in_lock()
	{
		if (import_extract_cache_count < MAX_IMPORT_EXTRACT_CACHES)
		{
			import_extract_caches[import_extract_cache_count++] = cache;
		}
	};
	t_import_extract_cache = cache;
	t_import_extract_cache_epoch = g_import_extract_cache_epoch;
	return cache;
}

fn void shutdown_queries()
{
	g_import_extract_cache_epoch++;
	if (import_extract_cache_count > 0)
	{
		import_extract_cache_mutex.@in_lock()
		{
			for (int i = 0; i < import_extract_cache_count; i++)
			{
				free_import_extract_cache(import_extract_caches[i]);
				import_extract_caches[i] = null;
			}
			import_extract_cache_count = 0;
		};
	}
	for (int i = 0; i < language::LANGUAGE_COUNT; i++)
	{
		if (import_query_cache[i])
		{
			tree_sitter::ts_query_delete(import_query_cache[i]);
			import_query_cache[i] = null;
		}
		if (import_parser_cache[i])
		{
			tree_sitter::ts_parser_delete(import_parser_cache[i]);
			import_parser_cache[i] = null;
		}
		if (module_query_cache[i])
		{
			tree_sitter::ts_query_delete(module_query_cache[i]);
			module_query_cache[i] = null;
		}
		import_query_loaded[i] = false;
		module_query_loaded[i] = false;
	}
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

fn TSParser* import_parser_for(language::Language language)
{
	int index = (int)language;
	if (index <= 0 || index >= language::LANGUAGE_COUNT) return null;
	if (import_parser_cache[index]) return import_parser_cache[index];

	TSParser* parser = tree_sitter::ts_parser_new();
	if (!parser) return null;
	if (!tree_sitter::ts_parser_set_language(parser, language::grammar_language(language)))
	{
		tree_sitter::ts_parser_delete(parser);
		return null;
	}
	import_parser_cache[index] = parser;
	return parser;
}

fn TSQuery* import_query_for(language::Language language)
{
	int index = (int)language;
	if (index <= 0 || index >= language::LANGUAGE_COUNT) return null;
	if (import_query_loaded[index]) return import_query_cache[index];
	import_query_loaded[index] = true;
	import_query_cache[index] = make_query(language, language::import_query_text(language));
	return import_query_cache[index];
}

fn TSQuery* module_query_for(language::Language language)
{
	int index = (int)language;
	if (index <= 0 || index >= language::LANGUAGE_COUNT) return null;
	if (module_query_loaded[index]) return module_query_cache[index];
	module_query_loaded[index] = true;
	module_query_cache[index] = make_query(language, language::module_query_text(language));
	return module_query_cache[index];
}

fn String cstr_to_string(char* z)
{
	usz len = 0;
	while (z[len] != 0) len++;
	return (String)z[0:len];
}

fn String strip_quotes(String s)
{
	if (s.len >= 2)
	{
		char first = s[0];
		char last  = s[s.len - 1];
		if ((first == '"' && last == '"') || (first == '\'' && last == '\'') || (first == '`' && last == '`'))
		{
			return s[1:s.len - 2];
		}
	}
	return s;
}

fn bool is_angled(String s)
{
	return s.len >= 2 && s[0] == '<' && s[s.len - 1] == '>';
}

fn bool contains(String haystack, String needle)
{
	if (needle.len == 0 || haystack.len < needle.len) return false;
	for (usz i = 0; i + needle.len <= haystack.len; i++)
	{
		if (haystack[i:needle.len].compare_to(needle) == 0) return true;
	}
	return false;
}

fn String import_statement_path(Allocator allocator, String text, TSNode node)
{
	DString out;
	out.init(allocator, 32);
	bool first = true;
	uint count = tree_sitter::ts_node_named_child_count(node);
	for (uint i = 0; i < count; i++)
	{
		TSNode child     = tree_sitter::ts_node_named_child(node, i);
		char* child_type = tree_sitter::ts_node_type(child);
		if (!child_type || cstr_to_string(child_type).compare_to("identifier") != 0) continue;
		uint start = tree_sitter::ts_node_start_byte(child);
		uint end   = tree_sitter::ts_node_end_byte(child);
		if (end <= start || end > text.len) continue;
		if (!first) out.append_char('.');
		out.append_string(text[start:end - start]);
		first = false;
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn void extract_imports(
	Allocator allocator,
	TSParser* parser,
	TSQuery* import_query,
	TSQuery* module_query,
	String text,
	List{ImportRef}* out,
	String* out_module,
	bool* out_is_test
)
{
	*out_module = "";
	*out_is_test = false;
	if (!parser || !import_query) return;

	TSTree* tree = tree_sitter::ts_parser_parse_string(parser, null, (char*)text.ptr, (uint)text.len);
	if (!tree) return;
	TSNode root = tree_sitter::ts_tree_root_node(tree);

	if (module_query)
	{
		TSQueryCursor* module_cursor = tree_sitter::ts_query_cursor_new();
		if (module_cursor)
		{
			tree_sitter::ts_query_cursor_exec(module_cursor, module_query, root);
			TSQueryMatch module_match;
			uint module_capture = 0;
			if (tree_sitter::ts_query_cursor_next_capture(
				module_cursor,
				&module_match,
				&module_capture
			) && module_match.capture_count > 0)
			{
				TSNode decl = module_match.captures[0].node;
				uint dstart = tree_sitter::ts_node_start_byte(decl);
				uint dend   = tree_sitter::ts_node_end_byte(decl);
				if (dend > dstart && dend <= text.len)
				{
					*out_is_test = contains(text[dstart:dend - dstart], "@test");
				}
				TSNode path_node = tree_sitter::ts_node_child_by_field_name(decl, "path", 4);
				if (!tree_sitter::ts_node_is_null(path_node))
				{
					uint pstart = tree_sitter::ts_node_start_byte(path_node);
					uint pend   = tree_sitter::ts_node_end_byte(path_node);
					if (pend > pstart && pend <= text.len)
					{
						*out_module = text[pstart:pend - pstart].copy(allocator);
					}
				}
			}
			tree_sitter::ts_query_cursor_delete(module_cursor);
		}
	}

	TSQueryCursor* cursor = tree_sitter::ts_query_cursor_new();
	if (cursor)
	{
		tree_sitter::ts_query_cursor_exec(cursor, import_query, root);
		TSQueryMatch match;
		while (tree_sitter::ts_query_cursor_next_match(cursor, &match))
		{
			String fn_name   = "";
			String path_text = "";
			bool owned_path  = false;
			bool has_path    = false;
			bool angled      = false;
			usz line         = 0;
			usz column       = 0;

			for (uint c = 0; c < match.capture_count; c++)
			{
				TSQueryCapture capture = match.captures[c];
				uint name_len = 0;
				char* name = tree_sitter::ts_query_capture_name_for_id(import_query, capture.index, &name_len);
				if (!name || name_len == 0) continue;
				String capture_name = (String)name[0:name_len];

				uint start = tree_sitter::ts_node_start_byte(capture.node);
				uint end   = tree_sitter::ts_node_end_byte(capture.node);
				if (end <= start || end > text.len) continue;
				String raw = text[start:end - start];

				if (capture_name.compare_to("fn") == 0 || capture_name.compare_to("kind") == 0)
				{
					fn_name = raw;
				}
				else if (capture_name.compare_to("path") == 0)
				{
					has_path = true;
					TSPoint point = tree_sitter::ts_node_start_point(capture.node);
					line = point.row;
					column = point.column;
					char* node_type = tree_sitter::ts_node_type(capture.node);
					String nt       = node_type ? cstr_to_string(node_type) : "";
					if (nt.compare_to("system_lib_string") == 0)
					{
						angled = true;
					}
					if (owned_path)
					{
						path_text.free(allocator);
						owned_path = false;
					}
					if (nt.compare_to("import_statement") == 0)
					{
						path_text = import_statement_path(allocator, text, capture.node);
						owned_path = true;
					}
					else
					{
						path_text = raw;
					}
				}
			}
			if (!has_path)
			{
				if (owned_path) path_text.free(allocator);
				continue;
			}

			String specifier = owned_path ? path_text : strip_quotes(path_text).copy(allocator);
			out.push(
				{
					.specifier = specifier,
					.target_path = "",
					.kind = fn_name.len > 0 ? fn_name.copy(allocator) : "",
					.resolved = false,
					.angled = angled,
					.line = line,
					.column = column,
				}
			);
		}
		tree_sitter::ts_query_cursor_delete(cursor);
	}
	tree_sitter::ts_tree_delete(tree);
}

fn TSParser* import_parser_for_cache(ImportExtractCache* cache, language::Language language)
{
	int index = (int)language;
	if (index <= 0 || index >= language::LANGUAGE_COUNT) return null;
	if (cache.parsers[index]) return cache.parsers[index];
	TSParser* parser = tree_sitter::ts_parser_new();
	if (!parser) return null;
	if (!tree_sitter::ts_parser_set_language(parser, language::grammar_language(language)))
	{
		tree_sitter::ts_parser_delete(parser);
		return null;
	}
	cache.parsers[index] = parser;
	return parser;
}

fn TSQuery* import_query_for_cache(ImportExtractCache* cache, language::Language language)
{
	int index = (int)language;
	if (index <= 0 || index >= language::LANGUAGE_COUNT) return null;
	if (cache.import_loaded[index]) return cache.import_queries[index];
	cache.import_loaded[index] = true;
	cache.import_queries[index] = make_query(language, language::import_query_text(language));
	return cache.import_queries[index];
}

fn TSQuery* module_query_for_cache(ImportExtractCache* cache, language::Language language)
{
	int index = (int)language;
	if (index <= 0 || index >= language::LANGUAGE_COUNT) return null;
	if (cache.module_loaded[index]) return cache.module_queries[index];
	cache.module_loaded[index] = true;
	cache.module_queries[index] = make_query(language, language::module_query_text(language));
	return cache.module_queries[index];
}

fn void import_extract_source(
	Allocator allocator,
	language::Language language,
	String text,
	List{ImportRef}* out,
	String* out_module,
	bool* out_is_test
)
{
	*out_module = "";
	*out_is_test = false;
	if (language == language::Language.NONE) return;
	ImportExtractCache* cache = import_extract_cache_for_thread();
	extract_imports(
		allocator,
		import_parser_for_cache(cache, language),
		import_query_for_cache(cache, language),
		module_query_for_cache(cache, language),
		text,
		out,
		out_module,
		out_is_test
	);
}

fn void import_extract_file(
	Allocator allocator,
	String path,
	language::Language language,
	List{ImportRef}* out,
	String* out_module,
	bool* out_is_test
)
{
	*out_module = "";
	*out_is_test = false;
	@pool()
	{
		char[]? data = file::load(tmem, path);
		if (catch err = data) return;
		String text = (String)data;
		import_extract_source(allocator, language, text, out, out_module, out_is_test);
	};
}

fn void import_scan_worker(void* arg)
{
	ScanWork* work              = (ScanWork*)arg;
	ImportIndex* index          = work.index;
	String path                 = work.path;
	language::Language language = work.language;
	uint generation             = work.generation;

	List{ImportRef} refs;
	refs.init(index.allocator);
	String module_name = "";
	bool is_test       = false;
	import_extract_file(index.allocator, path, language, &refs, &module_name, &is_test);

	ScanResult result = {
		.path = path,
		.module_name = module_name,
		.is_test = is_test,
		.imports = refs,
		.generation = generation,
	};
	if (index.results) (void)index.results.push(result);
	alloc::free(index.allocator, work);
}