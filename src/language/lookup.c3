module yun::language;

import std::atomic::types;
import tree_sitter;
import yun::grammar;

fn String path_extension(String path)
{
	sz dot = -1;
	for (sz i = (sz)path.len; i > 0; i--)
	{
		char c = path[(usz)(i - 1)];
		if (c == '.')
		{
			dot = i - 1;
			break;
		}
		if (c == '/' || c == '\\') break;
	}
	if (dot < 0) return "";
	return path[(usz)dot:path.len - (usz)dot];
}

fn Language language_for_path(String path)
{
	String ext = path_extension(path);
	if (ext.len == 0) return Language.NONE;
	for (int i = 1; i < LANGUAGE_COUNT; i++)
	{
		foreach (String candidate : LANGUAGES[i].extensions)
		{
			if (ext.compare_to(candidate) == 0) return (Language)i;
		}
	}
	return Language.NONE;
}

TSLanguage*[LANGUAGE_COUNT] grammar_cache;
void*[LANGUAGE_COUNT] grammar_handles;
Atomic{bool}[LANGUAGE_COUNT] grammar_loaded;

fn void shutdown_grammars()
{
	for (int i = 0; i < LANGUAGE_COUNT; i++)
	{
		if (!grammar_cache[i] && !grammar_handles[i]) continue;
		grammar::unload_grammar(grammar_handles[i]);
		grammar_handles[i] = null;
		grammar_cache[i] = null;
		grammar_loaded[i].store(false);
	}
}

fn TSLanguage* grammar_language(Language language)
{
	int index = (int)language;
	if (index <= 0 || index >= LANGUAGE_COUNT) return null;
	if (grammar_loaded[index].load()) return grammar_cache[index];
	grammar::LoadedGrammar loaded = grammar::load(LANGUAGES[index].lib, LANGUAGES[index].symbol);
	grammar_handles[index] = loaded.handle;
	grammar_cache[index] = loaded.language;
	grammar_loaded[index].store(true);
	return grammar_cache[index];
}

fn String grammar_query_path(Language language)
{
	int index = (int)language;
	if (index <= 0 || index >= LANGUAGE_COUNT) return "";
	return LANGUAGES[index].highlights_path;
}

fn String highlights_path_for_name(String name)
{
	foreach (LanguageSpec spec : LANGUAGES)
	{
		if (spec.name.compare_to(name) == 0) return spec.highlights_path;
	}
	return "";
}

fn String injections_query_path(Language language)
{
	int index = (int)language;
	if (index <= 0 || index >= LANGUAGE_COUNT) return "";
	return LANGUAGES[index].injections_path;
}

fn char lower_ascii(char c)
{
	if (c >= 'A' && c <= 'Z') return (char)(c + 32);
	return c;
}

fn bool name_equals(String a, String b)
{
	if (a.len != b.len) return false;
	for (usz i = 0; i < a.len; i++)
	{
		if (lower_ascii(a[i]) != lower_ascii(b[i])) return false;
	}
	return true;
}

fn Language language_for_name(String name)
{
	usz start = 0;
	usz end   = name.len;
	while (start < end
		&& (name[start] == ' ' || name[start] == '\t' || name[start] == '\n' || name[start] == '\r')) start++;
	while (end > start
		&& (name[end - 1] == ' ' || name[end - 1] == '\t' || name[end - 1] == '\n' || name[end - 1] == '\r')) end--;
	String trimmed = name[start:end - start];
	if (trimmed.len == 0) return Language.NONE;

	for (int i = 1; i < LANGUAGE_COUNT; i++)
	{
		if (name_equals(LANGUAGES[i].name, trimmed)) return (Language)i;
	}
	if (name_equals(trimmed, "js")) return Language.JAVASCRIPT;
	if (name_equals(trimmed, "ts")) return Language.TYPESCRIPT;
	if (name_equals(trimmed, "py")) return Language.PYTHON;
	if (name_equals(trimmed, "rs")) return Language.RUST;
	if (name_equals(trimmed, "rb")) return Language.RUBY;
	if (name_equals(
		trimmed,
		"cs"
	) || name_equals(trimmed, "c#") || name_equals(trimmed, "csharp")) return Language.C_SHARP;
	if (name_equals(trimmed, "c++")) return Language.CPP;
	if (name_equals(trimmed, "golang")) return Language.GO;
	if (name_equals(trimmed, "hs")) return Language.HASKELL;
	if (name_equals(trimmed, "erl")) return Language.ERLANG;
	if (name_equals(trimmed, "ex") || name_equals(trimmed, "exs")) return Language.ELIXIR;
	if (name_equals(trimmed, "md")) return Language.MARKDOWN;
	if (name_equals(
		trimmed,
		"sh"
	) || name_equals(
		trimmed,
		"shell"
	) || name_equals(trimmed, "zsh") || name_equals(trimmed, "console")) return Language.BASH;
	if (name_equals(
		trimmed,
		"psql"
	) || name_equals(trimmed, "postgres") || name_equals(trimmed, "postgresql")) return Language.SQL;
	if (name_equals(trimmed, "yml")) return Language.YAML;
	if (name_equals(trimmed, "jsonc")) return Language.JSON;
	if (name_equals(trimmed, "docker")) return Language.DOCKERFILE;
	if (name_equals(trimmed, "patch")) return Language.DIFF;
	if (name_equals(trimmed, "terraform") || name_equals(trimmed, "tf")) return Language.HCL;
	if (name_equals(trimmed, "gql")) return Language.GRAPHQL;
	if (name_equals(trimmed, "tex")) return Language.LATEX;
	if (name_equals(trimmed, "svg")) return Language.XML;
	if (name_equals(trimmed, "dosini")) return Language.INI;
	if (name_equals(trimmed, "regexp")) return Language.REGEX;
	if (name_equals(trimmed, "msl")) return Language.METAL;
	return Language.NONE;
}

fn String import_query_text(Language language)
{
	int index = (int)language;
	if (index <= 0 || index >= LANGUAGE_COUNT) return "";
	return LANGUAGES[index].import_query;
}

fn String module_query_text(Language language)
{
	int index = (int)language;
	if (index <= 0 || index >= LANGUAGE_COUNT) return "";
	return LANGUAGES[index].module_query;
}

fn String symbols_query_text(Language language)
{
	int index = (int)language;
	if (index <= 0 || index >= LANGUAGE_COUNT) return "";
	return LANGUAGES[index].symbols_query;
}