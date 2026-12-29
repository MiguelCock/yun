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


fn bool source_line_bounds(String source, usz line, usz* out_start, usz* out_end, usz* out_next)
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
				*out_start = start;
				*out_end = end;
				*out_next = i;
				return true;
			}
			current++;
			start = i + 1;
		}
	}
	return false;
}

fn bool line_starts_import(String line)
{
	String[] tokens = {
		"import", "from", "use", "using", "require", "require_relative", "include", "#include",
		"#import", "source", "load", "@import", "@use", "@forward", "part", "extern", "export",
		"package", "mod", "alias_name", "open", "loadfile", "dofile", "<script", "<link", "src=", "href="
	};
	for (usz i = 0; i < tokens.len; i++)
	{
		if (line.starts_with(tokens[i])) return true;
	}
	return false;
}

fn bool line_ends_backslash(String line)
{
	return line.len > 0 && line[line.len - 1] == '\\';
}

fn void scan_line_delimiters(String line, int* depth, bool* saw_semi)
{
	bool single   = false;
	bool double_q = false;
	bool tick     = false;
	for (usz i = 0; i < line.len; i++)
	{
		char c = line[i];
		if (single)
		{
			if (c == '\\')
			{
				i++;
			}
			else if (c == '\'')
			{
				single = false;
			}
			continue;
		}
		if (double_q)
		{
			if (c == '\\')
			{
				i++;
			}
			else if (c == '"')
			{
				double_q = false;
			}
			continue;
		}
		if (tick)
		{
			if (c == '\\')
			{
				i++;
			}
			else if (c == '`')
			{
				tick = false;
			}
			continue;
		}
		if (c == '/' && i + 1 < line.len && line[i + 1] == '/') break;
		if (c == '\'')
		{
			single = true;
		}
		else if (c == '"')
		{
			double_q = true;
		}
		else if (c == '`')
		{
			tick = true;
		}
		else if (c == '(' || c == '[' || c == '{')
		{
			(*depth)++;
		}
		else if (c == ')' || c == ']' || c == '}')
		{
			(*depth)--;
		}
		else if (c == ';')
		{
			*saw_semi = true;
		}
	}
}

fn String statement_text(Allocator allocator, String source, usz import_line, usz* out_start_line, usz* out_end_line)
{
	usz start_line  = import_line;
	usz line_count  = 0;
	usz probe_start = 0;
	usz probe_end   = 0;
	usz probe_next  = 0;
	while (source_line_bounds(source, line_count, &probe_start, &probe_end, &probe_next)) line_count++;
	if (line_count == 0) return "";
	if (import_line >= line_count) import_line = line_count - 1;
	start_line = import_line;
	for (int guard = 0; guard < 64 && start_line > 0; guard++)
	{
		usz start = 0;
		usz end   = 0;
		usz next  = 0;
		if (!source_line_bounds(source, start_line, &start, &end, &next)) break;
		String line = trim_view(source[start:end - start]);
		if (line_starts_import(line)) break;
		usz pstart = 0;
		usz pend   = 0;
		usz pnext  = 0;
		if (!source_line_bounds(source, start_line - 1, &pstart, &pend, &pnext)) break;
		String prev = trim_view(source[pstart:pend - pstart]);
		if (prev.len == 0) break;
		if (prev[prev.len - 1] == ';' || prev[prev.len - 1] == '}') break;
		start_line--;
	}

	usz end_line   = start_line;
	int depth      = 0;
	bool saw_semi  = false;
	usz last_start = 0;
	usz last_end   = 0;
	usz last_next  = 0;
	for (int guard = 0; guard < 64 && start_line + (usz)guard < line_count; guard++)
	{
		usz line   = start_line + (usz)guard;
		usz lstart = 0;
		usz lend   = 0;
		usz lnext  = 0;
		if (!source_line_bounds(source, line, &lstart, &lend, &lnext)) break;
		String raw = source[lstart:lend - lstart];
		scan_line_delimiters(raw, &depth, &saw_semi);
		String trimmed = trim_view(raw);
		end_line = line;
		last_start = lstart;
		last_end = lend;
		last_next = lnext;
		if (depth <= 0)
		{
			bool ends_close = trimmed.len > 0
				&& (trimmed[trimmed.len - 1] == ')' || trimmed[trimmed.len - 1] == '}'
					|| trimmed[trimmed.len - 1] == ']');
			if (saw_semi || ends_close || !line_ends_backslash(trimmed)) break;
		}
	}
	usz start = 0;
	usz end   = 0;
	usz next  = 0;
	if (!source_line_bounds(source, start_line, &start, &end, &next)) return "";
	if (!source_line_bounds(source, end_line, &last_start, &last_end, &last_next)) return "";
	*out_start_line = start_line;
	*out_end_line = end_line;
	return source[start:last_end - start].copy(allocator);
}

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