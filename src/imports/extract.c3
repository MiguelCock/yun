module yun::imports;

import std::collections::list;
import std::core::dstring;
import std::core::mem::alloc;
import std::io::file;
import tree_sitter;
import yun::language;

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
		if (!child_type || ((ZString)child_type).str_view().compare_to("identifier") != 0) continue;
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
	bool* out_is_test,
	language::Language language = language::Language.NONE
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
					*out_is_test = text[dstart:dend - dstart].contains("@test");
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
		const int MAX_MATCH_PATHS = 16;
		tree_sitter::ts_query_cursor_exec(cursor, import_query, root);
		TSQueryMatch match;
		while (tree_sitter::ts_query_cursor_next_match(cursor, &match))
		{
			String fn_name  = "";
			String prefix   = "";
			bool has_prefix = false;
			String[MAX_MATCH_PATHS] raw_paths;
			bool[MAX_MATCH_PATHS] owned_paths;
			bool[MAX_MATCH_PATHS] angled_paths;
			usz[MAX_MATCH_PATHS] path_lines;
			usz[MAX_MATCH_PATHS] path_columns;
			usz path_count  = 0;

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
				else if (capture_name.compare_to("prefix") == 0)
				{
					prefix = raw;
					has_prefix = true;
				}
				else if (capture_name.compare_to("path") == 0 && path_count < (usz)MAX_MATCH_PATHS)
				{
					TSPoint point   = tree_sitter::ts_node_start_point(capture.node);
					char* node_type = tree_sitter::ts_node_type(capture.node);
					String nt       = node_type ? ((ZString)node_type).str_view() : "";
					String stored   = raw;
					bool owned      = false;
					if (nt.compare_to("import_statement") == 0)
					{
						stored = import_statement_path(allocator, text, capture.node);
						owned = true;
					}
					raw_paths[path_count] = stored;
					owned_paths[path_count] = owned;
					angled_paths[path_count] = nt.compare_to("system_lib_string") == 0;
					path_lines[path_count] = point.row;
					path_columns[path_count] = point.column;
					path_count++;
				}
			}
			if (path_count == 0) continue;
			if (language == language::Language.PYTHON && has_prefix && prefix.len > 0 && !all_dots(prefix))
			{
				for (usz p = 0; p < path_count; p++)
				{
					if (owned_paths[p] && raw_paths[p].len > 0) raw_paths[p].free(allocator);
				}
				continue;
			}

			for (usz p = 0; p < path_count; p++)
			{
				String path_text = raw_paths[p];
				bool owned       = owned_paths[p];
				String specifier;
				if (owned)
				{
					specifier = path_text;
					owned_paths[p] = false;
				}
				else
				{
					String unquoted = path_text;
					if (language == language::Language.DART) unquoted = strip_dart_raw_prefix(unquoted);
					String base = strip_quotes(unquoted);
					if (has_prefix && prefix.len > 0)
					{
						if (language == language::Language.PYTHON && all_dots(prefix) && base.len > 0 && base[0] != '.')
						{
							specifier = string::format(allocator, "%s%s", prefix, base);
						}
						else if (language == language::Language.PHP)
						{
							specifier = string::format(allocator, "%s\\%s", prefix, base);
						}
						else if (language == language::Language.ELIXIR)
						{
							specifier = string::format(allocator, "%s.%s", prefix, base);
						}
						else
						{
							specifier = base.copy(allocator);
						}
					}
					else
					{
						specifier = base.copy(allocator);
					}
				}
				bool allowed = import_call_allowed(language, fn_name);
				if (language == language::Language.PYTHON && all_dots(specifier) && !has_prefix) allowed = false;
				if (language == language::Language.PHP && specifier.contains("$")) allowed = false;
				if (language == language::Language.JAVASCRIPT || language == language::Language.TYPESCRIPT
					|| language == language::Language.TSX)
				{
					if (specifier.contains("${")) allowed = false;
				}
				if (!allowed || specifier.len == 0)
				{
					specifier.free(allocator);
					continue;
				}
				String kind = fn_name.len > 0 ? canonical_import_kind(allocator, language, fn_name) : "";
				usz line    = path_lines[p];
				usz column  = path_columns[p];
				bool angled = angled_paths[p];
				if (language == language::Language.RUST)
				{
					List{String} expanded;
					expanded.init(allocator);
					rust_expand_use(allocator, specifier, &expanded);
					specifier.free(allocator);
					for (sz e = 0; e < expanded.len(); e++)
					{
						out.push(
							{
								.specifier = expanded[e],
								.target_path = "",
								.kind = kind.len > 0 ? kind.copy(allocator) : "",
								.resolved = false,
								.angled = angled,
								.line = line,
								.column = column,
							}
						);
					}
					expanded.free();
					if (kind.len) kind.free(allocator);
					continue;
				}
				if (language == language::Language.SCALA)
				{
					List{String} expanded;
					expanded.init(allocator);
					scala_expand_import(allocator, specifier, &expanded);
					specifier.free(allocator);
					for (sz e = 0; e < expanded.len(); e++)
					{
						out.push(
							{
								.specifier = expanded[e],
								.target_path = "",
								.kind = kind.len > 0 ? kind.copy(allocator) : "",
								.resolved = false,
								.angled = angled,
								.line = line,
								.column = column,
							}
						);
					}
					expanded.free();
					if (kind.len) kind.free(allocator);
					continue;
				}
				out.push(
					{
						.specifier = specifier,
						.target_path = "",
						.kind = kind,
						.resolved = false,
						.angled = angled,
						.line = line,
						.column = column,
					}
				);
			}
		}
		tree_sitter::ts_query_cursor_delete(cursor);
	}
	tree_sitter::ts_tree_delete(tree);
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
		out_is_test,
		language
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