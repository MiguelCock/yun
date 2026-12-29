module yun::highlight;

import raylib6::rl;
import std::core::dstring;
import std::core::mem;
import std::io::file;
import tree_sitter;
import yun::language;

fn char[] load_query_text(Allocator allocator, String rel)
{
	if (file::exists(rel))
	{
		char[]? text = file::load(allocator, rel);
		if (catch err = text) return { };
		return text;
	}
	@pool()
	{
		String exe    = rl::get_application_directory().str_view();
		String joined = string::format(tmem, "%s%s", exe, rel);
		if (file::exists(joined))
		{
			char[]? text = file::load(allocator, joined);
			if (catch err = text) return { };
			return text;
		}
	};
	return { };
}

fn String query_first_line(String text)
{
	usz i = 0;
	while (i < text.len && (text[i] == '\n' || text[i] == '\r' || text[i] == ' ' || text[i] == '\t')) i++;
	usz start = i;
	while (i < text.len && text[i] != '\n' && text[i] != '\r') i++;
	return text[start:i - start];
}

fn void append_query_with_inherits(Allocator allocator, DString* out, String text, int depth)
{
	if (depth > 4) return;
	String first = query_first_line(text);
	if (first.starts_with("; inherits:"))
	{
		String rest = first[11:first.len - 11];
		usz i       = 0;
		while (i < rest.len)
		{
			while (i < rest.len && (rest[i] == ' ' || rest[i] == '\t' || rest[i] == ',')) i++;
			usz start = i;
			while (i < rest.len && rest[i] != ',' && rest[i] != ' ' && rest[i] != '\t') i++;
			if (i > start)
			{
				String name = rest[start:i - start];
				String path = language::highlights_path_for_name(name);
				if (path.len > 0)
				{
					char[] parent = load_query_text(allocator, path);
					if (parent.len > 0)
					{
						append_query_with_inherits(allocator, out, (String)parent, depth + 1);
					}
				}
			}
		}
	}
	out.append_string(text);
	out.append_char('\n');
}

fn TSQuery* build_query(language::Language language)
{
	String rel = language::grammar_query_path(language);
	if (rel.len == 0) return null;
	TSLanguage* lang = language::grammar_language(language);
	if (!lang) return null;

	TSQuery* result = null;
	@pool()
	{
		char[] text = load_query_text(tmem, rel);
		if (text.len != 0)
		{
			DString combined;
			combined.init(tmem, text.len + 512);
			append_query_with_inherits(tmem, &combined, (String)text, 0);
			String query_text = combined.str_view();

			uint offset        = 0;
			TSQueryError error = TS_QUERY_ERROR_NONE;
			result = tree_sitter::ts_query_new(lang, (char*)query_text.ptr, (uint)query_text.len, &offset, &error);
			if (result && error != TS_QUERY_ERROR_NONE) result = null;
			combined.free();
		}
	};
	return result;
}

fn TSQuery* query_for(language::Language language)
{
	int index = (int)language;
	if (index <= 0 || index >= language::LANGUAGE_COUNT) return null;
	if (query_loaded[index]) return query_cache[index];
	query_loaded[index] = true;
	query_cache[index] = build_query(language);
	return query_cache[index];
}

TSQuery*[language::LANGUAGE_COUNT] injection_cache;
bool[language::LANGUAGE_COUNT] injection_loaded;
TSParser*[language::LANGUAGE_COUNT] injection_parsers;

const int MAX_INJECTION_DEPTH = 3;

fn TSQuery* build_injection_query(language::Language language)
{
	String rel = language::injections_query_path(language);
	if (rel.len == 0) return null;
	TSLanguage* lang = language::grammar_language(language);
	if (!lang) return null;

	TSQuery* result = null;
	@pool()
	{
		char[] text = load_query_text(tmem, rel);
		if (text.len != 0)
		{
			uint offset        = 0;
			TSQueryError error = TS_QUERY_ERROR_NONE;
			result = tree_sitter::ts_query_new(lang, (char*)text.ptr, (uint)text.len, &offset, &error);
			if (result && error != TS_QUERY_ERROR_NONE) result = null;
		}
	};
	return result;
}

fn TSQuery* injection_query_for(language::Language language)
{
	int index = (int)language;
	if (index <= 0 || index >= language::LANGUAGE_COUNT) return null;
	if (injection_loaded[index]) return injection_cache[index];
	injection_loaded[index] = true;
	injection_cache[index] = build_injection_query(language);
	return injection_cache[index];
}

fn TSParser* injection_parser_for(language::Language language)
{
	int index = (int)language;
	if (index <= 0 || index >= language::LANGUAGE_COUNT) return null;
	if (injection_parsers[index]) return injection_parsers[index];
	TSLanguage* ts = language::grammar_language(language);
	if (!ts) return null;
	TSParser* parser = tree_sitter::ts_parser_new();
	if (!parser) return null;
	if (!tree_sitter::ts_parser_set_language(parser, ts))
	{
		tree_sitter::ts_parser_delete(parser);
		return null;
	}
	injection_parsers[index] = parser;
	return parser;
}

fn String query_capture_name(TSQuery* query, uint index)
{
	uint length = 0;
	char* name  = tree_sitter::ts_query_capture_name_for_id(query, index, &length);
	if (!name || length == 0) return "";
	return (String)name[0:length];
}

fn String query_string_value(TSQuery* query, uint index)
{
	uint length = 0;
	char* value = tree_sitter::ts_query_string_value_for_id(query, index, &length);
	if (!value || length == 0) return "";
	return (String)value[0:length];
}

fn String capture_text(TSQueryMatch* match, uint capture_id, String source)
{
	for (ushort i = 0; i < match.capture_count; i++)
	{
		TSQueryCapture capture = match.captures[i];
		if (capture.index != capture_id) continue;
		uint start = tree_sitter::ts_node_start_byte(capture.node);
		uint end   = tree_sitter::ts_node_end_byte(capture.node);
		if (end <= start || (usz)end > source.len) return "";
		return source[start:end - start];
	}
	return "";
}

fn bool eval_predicate(
	TSQuery* query,
	String name,
	TSQueryPredicateStep* steps,
	uint start,
	uint end,
	TSQueryMatch* match,
	String source
)
{
	if (name.compare_to("set!") == 0) return true;
	bool positive = name.compare_to("eq?") == 0 || name.compare_to("any-of?") == 0;
	bool negative = name.compare_to("not-eq?") == 0 || name.compare_to("not-any-of?") == 0;
	if (!positive && !negative) return false;
	if (start >= end) return false;
	if (steps[start].type != TSQueryPredicateStepType.TS_PREDICATE_STEP_TYPE_CAPTURE) return false;

	String value = capture_text(match, steps[start].value_id, source);
	bool matched = false;
	for (uint i = start + 1; i < end; i++)
	{
		String arg = "";
		if (steps[i].type == TSQueryPredicateStepType.TS_PREDICATE_STEP_TYPE_STRING)
		{
			arg = query_string_value(query, steps[i].value_id);
		}
		else if (steps[i].type == TSQueryPredicateStepType.TS_PREDICATE_STEP_TYPE_CAPTURE)
		{
			arg = capture_text(match, steps[i].value_id, source);
		}
		if (arg.len > 0 && value.compare_to(arg) == 0)
		{
			matched = true;
			break;
		}
	}
	return positive ? matched : !matched;
}

fn bool eval_predicates(TSQuery* query, TSQueryMatch* match, String source)
{
	uint step_count             = 0;
	TSQueryPredicateStep* steps = tree_sitter::ts_query_predicates_for_pattern(query, match.pattern_index, &step_count);
	if (!steps || step_count == 0) return true;

	uint i = 0;
	while (i < step_count)
	{
		if (steps[i].type != TSQueryPredicateStepType.TS_PREDICATE_STEP_TYPE_STRING)
		{
			i++;
			continue;
		}
		String name = query_string_value(query, steps[i].value_id);
		i++;
		uint args_start = i;
		while (i < step_count && steps[i].type != TSQueryPredicateStepType.TS_PREDICATE_STEP_TYPE_DONE) i++;
		if (!eval_predicate(query, name, steps, args_start, i, match, source)) return false;
		if (i < step_count) i++;
	}
	return true;
}