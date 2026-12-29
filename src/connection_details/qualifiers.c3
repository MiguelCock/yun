module yun::connection_details;

import std::collections::list;
import std::core::mem::alloc;

fn void qualifier_push(Allocator allocator, List{String}* out, String value)
{
	String value_trimmed = trim_view(value);
	if (value_trimmed.len == 0 || value_trimmed.len > MAX_ALIAS_SEGMENT) return;
	for (sz i = 0; i < out.len(); i++)
	{
		if (out.get(i).compare_to(value_trimmed) == 0) return;
	}
	out.push(value_trimmed.copy(allocator));
}

fn void qualifiers_clear(Allocator allocator, List{String}* qualifiers)
{
	for (sz i = 0; i < qualifiers.len(); i++)
	{
		String value = qualifiers.get(i);
		if (value.len) value.free(allocator);
	}
	qualifiers.clear();
}

fn void clause_list_clear(Allocator allocator, List{ClauseName}* clauses)
{
	for (sz i = 0; i < clauses.len(); i++) clauses.get_ref(i).destroy(allocator);
	clauses.clear();
}

fn String stem_of_path(String path)
{
	usz start = 0;
	for (usz i = 0; i < path.len; i++)
	{
		if (path[i] == '/' || path[i] == '\\') start = i + 1;
	}
	usz end = path.len;
	for (usz i = path.len; i > start; i--)
	{
		if (path[i - 1] == '.')
		{
			end = i - 1;
			break;
		}
	}
	return path[start:end - start];
}

fn String first_segment(String value, char sep)
{
	for (usz i = 0; i < value.len; i++)
	{
		if (value[i] == sep) return value[0:i];
	}
	return value;
}

fn void python_import_qualifiers(Allocator allocator, String statement, List{String}* qualifiers)
{
	String text = trim_view(statement);
	if (!text.starts_with("import")) return;
	String rest = trim_view(text[6:text.len - 6]);
	usz start   = 0;
	for (usz i = 0; i <= rest.len; i++)
	{
		if (i != rest.len && rest[i] != ',') continue;
		String segment = trim_view(rest[start:i - start]);
		start = i + 1;
		if (segment.len == 0) continue;
		usz semicolon = segment.len;
		for (usz j = 0; j < segment.len; j++)
		{
			if (segment[j] == ';' || segment[j] == '\n')
			{
				semicolon = j;
				break;
			}
		}
		segment = trim_view(segment[0:semicolon]);
		if (segment.len == 0) continue;
		usz as_pos = find_word(segment, "as", 0);
		if (as_pos < segment.len)
		{
			usz at            = as_pos + 2;
			String alias_name = first_identifier(segment, &at);
			qualifier_push(allocator, qualifiers, alias_name);
		}
		else
		{
			String first = first_segment(segment, '.');
			qualifier_push(allocator, qualifiers, first);
		}
	}
}

fn void go_import_qualifier(Allocator allocator, String statement, String specifier, List{String}* qualifiers)
{
	String path_part = specifier;
	usz slash        = 0;
	bool has_slash   = false;
	for (usz i = specifier.len; i > 0; i--)
	{
		if (specifier[i - 1] == '/')
		{
			slash = i;
			has_slash = true;
			break;
		}
	}
	if (has_slash) path_part = specifier[slash:specifier.len - slash];

	usz hit = statement.len;
	for (usz i = 0; i + specifier.len <= statement.len; i++)
	{
		if (statement[i:specifier.len].compare_to(specifier) == 0)
		{
			hit = i;
			break;
		}
	}
	if (hit < statement.len)
	{
		usz before = hit;
		while (before > 0 && statement[before - 1] != '\n' && statement[before - 1] != '('
			&& statement[before - 1] != ';') before--;
		String prefix = trim_view(statement[before:hit - before]);
		while (prefix.len > 0
			&& (prefix[prefix.len - 1] == '"' || prefix[prefix.len - 1] == '`' || prefix[prefix.len - 1] == ' '
				|| prefix[prefix.len - 1] == '\t')) prefix = prefix[0:prefix.len - 1];
		String alias_name = last_identifier(prefix);
		if (alias_name.len > 0 && alias_name.compare_to(
			"import"
		) != 0 && alias_name.compare_to("_") != 0 && alias_name.compare_to(".") != 0)
		{
			qualifier_push(allocator, qualifiers, alias_name);
			return;
		}
	}
	qualifier_push(allocator, qualifiers, path_part);
}

fn void php_use_names(Allocator allocator, List{ClauseName}* out, String text)
{
	String rest = trim_view(text);
	if (!rest.starts_with("use")) return;
	rest = trim_view(rest[3:rest.len - 3]);
	if (rest.starts_with("function "))
	{
		rest = trim_view(rest[9:rest.len - 9]);
	}
	else if (rest.starts_with("const "))
	{
		rest = trim_view(rest[6:rest.len - 6]);
	}
	if (out.len() == 0) parse_segment(allocator, out, rest, false);
}

fn void dart_import_names(Allocator allocator, List{ClauseName}* out, List{ClauseName}* aliases, String text)
{
	usz as_pos = find_word(text, "as", 0);
	if (as_pos < text.len)
	{
		usz at            = as_pos + 2;
		String alias_name = first_identifier(text, &at);
		if (alias_name.len > 0) clause_push(allocator, aliases, alias_name, "");
	}
	usz show_pos = find_word(text, "show", 0);
	if (show_pos == text.len) return;
	String rest = trim_view(text[show_pos + 4:text.len - show_pos - 4]);
	usz end     = rest.len;
	for (usz i = 0; i < rest.len; i++)
	{
		if (rest[i] == ';')
		{
			end = i;
			break;
		}
	}
	rest = trim_view(rest[0:end]);
	usz hide_pos = find_word(rest, "hide", 0);
	if (hide_pos < rest.len) rest = trim_view(rest[0:hide_pos]);
	split_segments(allocator, out, rest, false);
}