module yun::connection_details;

import std::collections::list;
import std::core::mem::alloc;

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