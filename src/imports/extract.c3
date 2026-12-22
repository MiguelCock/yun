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

fn int lua_long_bracket_level(String s)
{
	if (s.len < 4 || s[0] != '[') return -1;
	usz i = 1;
	while (i < s.len && s[i] == '=') i++;
	if (i >= s.len || s[i] != '[') return -1;
	return (int)(i - 1);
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
	int level = lua_long_bracket_level(s);
	if (level >= 0)
	{
		usz open_len  = 2 + (usz)level;
		usz close_len = open_len;
		if (s.len >= open_len + close_len)
		{
			bool closes = true;
			for (usz i = 0; i < close_len; i++)
			{
				char want = i == 0 ? ']' : (i == close_len - 1 ? ']' : '=');
				if (s[s.len - close_len + i] != want)
				{
					closes = false;
					break;
				}
			}
			if (closes) return s[open_len:s.len - open_len - close_len];
		}
	}
	return s;
}

fn bool str_ieq(String a, String b)
{
	if (a.len != b.len) return false;
	for (usz i = 0; i < a.len; i++)
	{
		char ca = a[i];
		char cb = b[i];
		if (ca >= 'A' && ca <= 'Z') ca = (char)(ca + 32);
		if (cb >= 'A' && cb <= 'Z') cb = (char)(cb + 32);
		if (ca != cb) return false;
	}
	return true;
}

fn bool str_any(String value, String[] choices)
{
	for (usz i = 0; i < choices.len; i++)
	{
		if (str_ieq(value, choices[i])) return true;
	}
	return false;
}

fn bool import_call_allowed(language::Language language, String fn_name)
{
	if (fn_name.len == 0) return true;
	switch (language)
	{
		case language::Language.JAVASCRIPT:
		case language::Language.TYPESCRIPT:
		case language::Language.TSX:
			{
				String[2] allowed = { "require", "import" };
				return str_any(fn_name, allowed[0:2]);
			}
		case language::Language.LUA:
			{
				String[3] allowed = { "require", "dofile", "loadfile" };
				return str_any(fn_name, allowed[0:3]);
			}
		case language::Language.RUBY:
			{
				String[3] allowed = { "require", "require_relative", "load" };
				return str_any(fn_name, allowed[0:3]);
			}
		case language::Language.R:
			{
				String[2] allowed = { "source", "sys.source" };
				return str_any(fn_name, allowed[0:2]);
			}
		case language::Language.JULIA:
			return str_ieq(fn_name, "include");
		case language::Language.HTML:
		case language::Language.VUE:
		case language::Language.HEEX:
			{
				String[2] allowed = { "src", "href" };
				return str_any(fn_name, allowed[0:2]);
			}
		case language::Language.BASH:
			{
				String[2] allowed = { "source", "." };
				return str_any(fn_name, allowed[0:2]);
			}
		case language::Language.ZIG:
			{
				String[2] allowed = { "@import", "import" };
				return str_any(fn_name, allowed[0:2]);
			}
		case language::Language.ELIXIR:
			{
				String[4] allowed = { "alias", "import", "require", "use" };
				return str_any(fn_name, allowed[0:4]);
			}
		default:
			return true;
	}
}

fn String canonical_import_kind(Allocator allocator, language::Language language, String fn_name)
{
	if (language == language::Language.ERLANG)
	{
		if (fn_name.contains("include_lib")) return "include_lib".copy(allocator);
		return "include".copy(allocator);
	}
	if (language == language::Language.HTML || language == language::Language.VUE
		|| language == language::Language.HEEX)
	{
		if (str_ieq(fn_name, "src")) return "src".copy(allocator);
		if (str_ieq(fn_name, "href")) return "href".copy(allocator);
	}
	return fn_name.copy(allocator);
}

fn bool is_angled(String s)
{
	return s.len >= 2 && s[0] == '<' && s[s.len - 1] == '>';
}

fn bool all_dots(String s)
{
	if (s.len == 0) return false;
	for (usz i = 0; i < s.len; i++)
	{
		if (s[i] != '.') return false;
	}
	return true;
}

fn String trim_import_ws(String s)
{
	usz start = 0;
	usz end   = s.len;
	while (start < end && (s[start] == ' ' || s[start] == '\t' || s[start] == '\r' || s[start] == '\n')) start++;
	while (end > start && (s[end - 1] == ' ' || s[end - 1] == '\t' || s[end - 1] == '\r' || s[end - 1] == '\n'))
	{
		end--;
	}
	return s[start:end - start];
}

fn String strip_dart_raw_prefix(String s)
{
	if (s.len >= 3 && (s[0] == 'r' || s[0] == 'R') && (s[1] == '\'' || s[1] == '"')) return s[1:s.len - 1];
	return s;
}

fn bool find_top_token(String s, String token, usz* out)
{
	int depth = 0;
	for (usz i = 0; i + token.len <= s.len; i++)
	{
		char c = s[i];
		if (c == '{' || c == '(' || c == '[')
		{
			depth++;
		}
		else if (c == '}' || c == ')' || c == ']')
		{
			depth--;
		}
		if (depth == 0 && s[i:token.len].compare_to(token) == 0)
		{
			*out = i;
			return true;
		}
	}
	return false;
}

fn String import_trim_end_matching(String s, String suffix)
{
	if (s.len >= suffix.len && s[s.len - suffix.len:suffix.len].compare_to(suffix) == 0)
	{
		return trim_import_ws(s[0:s.len - suffix.len]);
	}
	return s;
}

fn void rust_expand_use(Allocator allocator, String spec, List{String}* out)
{
	String s = trim_import_ws(spec);
	usz alias_pos;
	if (find_top_token(s, " as ", &alias_pos)) s = trim_import_ws(s[0:alias_pos]);
	if (s.len == 0) return;
	while (s.len > 0 && s[s.len - 1] == ';') s = trim_import_ws(s[0:s.len - 1]);
	if (s.len == 0) return;
	if (s[0] == '{' && s[s.len - 1] == '}')
	{
		String inside = s[1:s.len - 2];
		usz start     = 0;
		int depth     = 0;
		for (usz i = 0; i <= inside.len; i++)
		{
			bool split = i == inside.len;
			if (!split)
			{
				char c = inside[i];
				if (c == '{')
				{
					depth++;
				}
				else if (c == '}')
				{
					depth--;
				}
				else if (c == ',' && depth == 0)
				{
					split = true;
				}
			}
			if (!split) continue;
			String member = trim_import_ws(inside[start:i - start]);
			if (member.len > 0) rust_expand_use(allocator, member, out);
			start = i + 1;
		}
		return;
	}
	usz open = s.len;
	for (usz i = 0; i < s.len; i++)
	{
		if (s[i] == '{')
		{
			open = i;
			break;
		}
	}
	if (open < s.len && s[s.len - 1] == '}')
	{
		String prefix = trim_import_ws(s[0:open]);
		while (prefix.len >= 2 && prefix[prefix.len - 2] == ':' && prefix[prefix.len - 1] == ':')
		{
			prefix = prefix[0:prefix.len - 2];
		}
		String inside = s[open + 1:s.len - open - 2];
		usz start     = 0;
		int depth     = 0;
		for (usz i = 0; i <= inside.len; i++)
		{
			bool split = i == inside.len;
			if (!split)
			{
				char c = inside[i];
				if (c == '{')
				{
					depth++;
				}
				else if (c == '}')
				{
					depth--;
				}
				else if (c == ',' && depth == 0)
				{
					split = true;
				}
			}
			if (!split) continue;
			String member = trim_import_ws(inside[start:i - start]);
			start = i + 1;
			if (member.len == 0) continue;
			if (member.compare_to("self") == 0)
			{
				if (prefix.len > 0) rust_expand_use(allocator, prefix, out);
				continue;
			}
			if (prefix.len > 0)
			{
				String combined = string::format(allocator, "%s::%s", prefix, member);
				rust_expand_use(allocator, combined, out);
				combined.free(allocator);
			}
			else
			{
				rust_expand_use(allocator, member, out);
			}
		}
		return;
	}
	s = import_trim_end_matching(s, "::*");
	s = import_trim_end_matching(s, "::_");
	if (s.len == 0 || s.compare_to(
		"self"
	) == 0 || s.compare_to(
		"crate"
	) == 0 || s.compare_to("super") == 0 || s.compare_to("*") == 0 || s.compare_to("_") == 0) return;
	out.push(s.copy(allocator));
}

fn String strip_scala_alias(String member)
{
	usz pos;
	if (find_top_token(member, " as ", &pos)) return trim_import_ws(member[0:pos]);
	if (find_top_token(member, " => ", &pos)) return trim_import_ws(member[0:pos]);
	if (find_top_token(member, "=>", &pos)) return trim_import_ws(member[0:pos]);
	return member;
}

fn void scala_expand_import(Allocator allocator, String spec, List{String}* out)
{
	String s = trim_import_ws(spec);
	if (s.starts_with("import ")) s = trim_import_ws(s[7:s.len - 7]);
	while (s.len > 0 && s[s.len - 1] == ';') s = trim_import_ws(s[0:s.len - 1]);
	if (s.len == 0) return;
	usz start = 0;
	int depth = 0;
	for (usz i = 0; i <= s.len; i++)
	{
		bool split = i == s.len;
		if (!split)
		{
			char c = s[i];
			if (c == '{' || c == '(')
			{
				depth++;
			}
			else if (c == '}' || c == ')')
			{
				depth--;
			}
			else if (c == ',' && depth == 0)
			{
				split = true;
			}
		}
		if (!split) continue;
		String clause = trim_import_ws(s[start:i - start]);
		start = i + 1;
		if (clause.len == 0) continue;
		usz open = clause.len;
		for (usz k = 0; k < clause.len; k++)
		{
			if (clause[k] == '{')
			{
				open = k;
				break;
			}
		}
		if (open < clause.len && clause[clause.len - 1] == '}')
		{
			String prefix = trim_import_ws(clause[0:open]);
			while (prefix.len > 0 && prefix[prefix.len - 1] == '.') prefix = trim_import_ws(prefix[0:prefix.len - 1]);
			String inside = clause[open + 1:clause.len - open - 2];
			usz mstart    = 0;
			int mdepth    = 0;
			for (usz m = 0; m <= inside.len; m++)
			{
				bool msplit = m == inside.len;
				if (!msplit)
				{
					char c = inside[m];
					if (c == '{' || c == '(')
					{
						mdepth++;
					}
					else if (c == '}' || c == ')')
					{
						mdepth--;
					}
					else if (c == ',' && mdepth == 0)
					{
						msplit = true;
					}
				}
				if (!msplit) continue;
				String member = strip_scala_alias(trim_import_ws(inside[mstart:m - mstart]));
				mstart = m + 1;
				if (member.len == 0 || member.compare_to("_") == 0 || member.compare_to("*") == 0) continue;
				if (prefix.len > 0)
				{
					out.push(string::format(allocator, "%s.%s", prefix, member));
				}
				else
				{
					out.push(member.copy(allocator));
				}
			}
		}
		else
		{
			clause = strip_scala_alias(clause);
			if (clause.len == 0) continue;
			clause = import_trim_end_matching(clause, "._");
			clause = import_trim_end_matching(clause, ".*");
			if (clause.len > 0) out.push(clause.copy(allocator));
		}
	}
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
					String nt       = node_type ? cstr_to_string(node_type) : "";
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