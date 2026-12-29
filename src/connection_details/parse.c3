module yun::connection_details;

import std::collections::list;
import std::core::mem::alloc;

fn String line_text(String source, usz line, Allocator allocator)
{
	usz current = 0;
	usz start   = 0;
	for (usz i = 0; i <= source.len; i++)
	{
		if (i == source.len || source[i] == '\n')
		{
			if (current == line)
			{
				usz end = i;
				if (end > start && source[end - 1] == '\r') end--;
				return source[start:end - start].copy(allocator);
			}
			current++;
			start = i + 1;
		}
	}
	return "";
}

fn bool contains_identifier(String line, String name)
{
	if (name.len == 0) return false;
	for (usz i = 0; i < line.len; i++)
	{
		if (line[i] != name[0]) continue;
		if (i > 0 && is_ident_char(line[i - 1])) continue;
		if (i + name.len > line.len) continue;
		if (line[i:name.len].compare_to(name) != 0) continue;
		if (i + name.len < line.len && is_ident_char(line[i + name.len])) continue;
		return true;
	}
	return false;
}

fn usz find_word(String text, String word, usz from)
{
	if (word.len == 0) return text.len;
	for (usz i = from; i + word.len <= text.len; i++)
	{
		if (i > 0 && is_ident_char(text[i - 1])) continue;
		if (text[i:word.len].compare_to(word) != 0) continue;
		if (i + word.len < text.len && is_ident_char(text[i + word.len])) continue;
		return i;
	}
	return text.len;
}

fn String first_identifier(String text, usz* offset)
{
	usz i = *offset;
	while (i < text.len && !is_ident_start(text[i])) i++;
	usz start = i;
	while (i < text.len && is_ident_char(text[i])) i++;
	*offset = i;
	if (i == start) return "";
	return text[start:i - start];
}

fn String last_identifier(String text)
{
	String result = "";
	usz i         = 0;
	while (i < text.len)
	{
		if (!is_ident_start(text[i]))
		{
			i++;
			continue;
		}
		usz start = i;
		while (i < text.len && is_ident_char(text[i])) i++;
		result = text[start:i - start];
	}
	return result;
}

fn void clause_push(Allocator allocator, List{ClauseName}* out, String name, String local_name)
{
	if (name.len == 0 || name.compare_to("*") == 0) return;
	if (is_keyword(name)) return;
	for (sz i = 0; i < out.len(); i++)
	{
		ClauseName existing = out.get(i);
		if (existing.name.compare_to(name) == 0) return;
	}
	ClauseName entry;
	entry.name = name.copy(allocator);
	entry.local_name = local_name.len > 0 && local_name.compare_to(name) != 0 ? local_name.copy(allocator) : "";
	out.push(entry);
}

fn void parse_segment(Allocator allocator, List{ClauseName}* out, String segment, bool assignment_form)
{
	String text = trim_view(segment);
	if (text.len == 0 || text.len > MAX_ALIAS_SEGMENT) return;
	usz semicolon = text.len;
	for (usz i = 0; i < text.len; i++)
	{
		if (text[i] == ';')
		{
			semicolon = i;
			break;
		}
	}
	text = trim_view(text[0:semicolon]);

	String name       = "";
	String local_name = "";

	usz as_pos = find_word(text, "as", 0);
	usz arrow  = text.len;
	for (usz i = 0; i + 2 <= text.len; i++)
	{
		if (text[i] == '=' && text[i + 1] == '>')
		{
			arrow = i;
			break;
		}
	}
	usz eq = text.len;
	for (usz i = 0; i < text.len; i++)
	{
		if (text[i] == '=')
		{
			eq = i;
			break;
		}
	}

	if (as_pos < text.len)
	{
		name = last_identifier(text[0:as_pos]);
		usz at = as_pos + 2;
		local_name = first_identifier(text, &at);
	}
	else if (arrow < text.len)
	{
		name = last_identifier(text[0:arrow]);
		usz at = arrow + 2;
		local_name = first_identifier(text, &at);
	}
	else if (assignment_form && eq < text.len)
	{
		usz at = 0;
		local_name = first_identifier(text, &at);
		name = last_identifier(text[eq + 1:text.len - eq - 1]);
	}
	else
	{
		name = last_identifier(text);
	}
	clause_push(allocator, out, name, local_name);
}

fn void split_segments(Allocator allocator, List{ClauseName}* out, String text, bool assignment_form)
{
	usz start = 0;
	for (usz i = 0; i <= text.len; i++)
	{
		if (i == text.len || text[i] == ',')
		{
			parse_segment(allocator, out, text[start:i - start], assignment_form);
			start = i + 1;
		}
	}
}

fn void parse_braces(Allocator allocator, List{ClauseName}* out, String text)
{
	usz open = text.len;
	for (usz i = 0; i < text.len; i++)
	{
		if (text[i] == '{')
		{
			open = i;
			break;
		}
	}
	if (open == text.len) return;
	usz close = text.len;
	for (usz i = open + 1; i < text.len; i++)
	{
		if (text[i] == '}')
		{
			close = i;
			break;
		}
	}
	if (close == text.len) return;
	split_segments(allocator, out, text[open + 1:close - open - 1], false);
}

fn void parse_from_clause(Allocator allocator, List{ClauseName}* out, String text)
{
	usz at = find_word(text, "from", 0);
	if (at == text.len) return;
	usz import_at = find_word(text, "import", at + 4);
	if (import_at == text.len) return;
	String rest = trim_view(text[import_at + 6:text.len - import_at - 6]);
	if (rest.len > 0 && rest[0] == '(')
	{
		rest = rest[1:rest.len - 1];
		usz close = rest.len;
		for (usz i = 0; i < rest.len; i++)
		{
			if (rest[i] == ')')
			{
				close = i;
				break;
			}
		}
		rest = rest[0:close];
	}
	split_segments(allocator, out, rest, false);
}

fn void parse_import_default(Allocator allocator, List{ClauseName}* out, List{ClauseName}* aliases, String text)
{
	if (!text.starts_with("import")) return;
	usz from = find_word(text, "from", 0);
	if (from == text.len) return;
	String head = trim_view(text[7:from - 7]);
	if (head.len == 0) return;
	usz brace = head.len;
	for (usz i = 0; i < head.len; i++)
	{
		if (head[i] == '{' || head[i] == ',')
		{
			brace = i;
			break;
		}
	}
	head = trim_view(head[0:brace]);
	if (head.len == 0) return;
	if (head[0] == '*')
	{
		usz as_pos = find_word(head, "as", 0);
		if (as_pos < head.len)
		{
			usz at         = as_pos + 2;
			String ns_name = first_identifier(head, &at);
			clause_push(allocator, aliases, ns_name, "");
		}
		return;
	}
	usz at      = 0;
	String name = first_identifier(head, &at);
	if (name.len == 0) return;
	if (name.compare_to("type") == 0)
	{
		name = first_identifier(head, &at);
	}
	clause_push(allocator, out, name, "");
}

fn void parse_python_module_alias(Allocator allocator, List{ClauseName}* aliases, String text)
{
	if (!text.starts_with("import")) return;
	usz from = find_word(text, "from", 0);
	if (from < text.len) return;
	String rest = trim_view(text[6:text.len - 6]);
	usz as_pos  = find_word(rest, "as", 0);
	if (as_pos == rest.len) return;
	usz at         = as_pos + 2;
	String ns_name = first_identifier(rest, &at);
	clause_push(allocator, aliases, ns_name, "");
}

fn void parse_go_module_alias(Allocator allocator, List{ClauseName}* aliases, String text)
{
	if (!text.starts_with("import")) return;
	String rest = trim_view(text[6:text.len - 6]);
	if (rest.len > 0 && rest[0] == '(') return;
	usz quote = rest.len;
	for (usz i = 0; i < rest.len; i++)
	{
		if (rest[i] == '"' || rest[i] == '`')
		{
			quote = i;
			break;
		}
	}
	if (quote == rest.len) return;
	String head = trim_view(rest[0:quote]);
	if (head.len == 0) return;
	usz at         = 0;
	String ns_name = first_identifier(head, &at);
	if (ns_name.len == 0 || ns_name.compare_to("_") == 0 || ns_name.compare_to(".") == 0) return;
	clause_push(allocator, aliases, ns_name, "");
}

fn void parse_rust_clause(Allocator allocator, List{ClauseName}* out, String text)
{
	usz use_pos = find_word(text, "use", 0);
	if (use_pos == text.len) return;
	String rest = trim_view(text[use_pos + 3:text.len - use_pos - 3]);
	if (rest.len == 0 || rest[0] == '{') return;
	for (usz i = 0; i < rest.len; i++)
	{
		if (rest[i] == '*') return;
	}
	if (contains_identifier(rest, "self") && !contains_identifier(rest, "{")) return;
	parse_segment(allocator, out, rest, false);
}

fn void parse_dotted_clause(Allocator allocator, List{ClauseName}* out, String text, bool assignment_form)
{
	if (assignment_form)
	{
		parse_segment(allocator, out, text, true);
		return;
	}
	usz at      = find_word(text, "as", 0);
	String head = at < text.len ? text[0:at] : text;
	String name = last_identifier(head);
	if (name.len == 0 || name.compare_to("_") == 0) return;
	String local_name = "";
	if (at < text.len)
	{
		usz offset = at + 2;
		local_name = first_identifier(text, &offset);
	}
	clause_push(allocator, out, name, local_name);
}