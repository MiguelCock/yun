module yun::imports;

import yun::language;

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

fn bool str_any(String value, String[] choices)
{
	for (usz i = 0; i < choices.len; i++)
	{
		if (value.compare_to_ignore_case(choices[i]) == 0) return true;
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
			return fn_name.compare_to_ignore_case("include") == 0;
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
		if (fn_name.compare_to_ignore_case("src") == 0) return "src".copy(allocator);
		if (fn_name.compare_to_ignore_case("href") == 0) return "href".copy(allocator);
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
		return s[0:s.len - suffix.len].trim(" \t\r\n");
	}
	return s;
}