module yun::vim;

import std::core::dstring;
import std::core::mem::alloc;
import yun::text;

struct ExRange
{
	bool present;
	bool percent;
	int start_line;
	int end_line;
}

struct ExSubstitution
{
	String pattern;
	String replacement;
	bool global;
}

fn bool ex_parse_line_spec(String text, usz* pos, int* out_line)
{
	if (*pos >= text.len) return false;
	char c = text[*pos];
	if (c == '.')
	{
		*out_line = 0;
		*pos += 1;
		return true;
	}
	if (c == '$')
	{
		*out_line = -1;
		*pos += 1;
		return true;
	}
	if (c >= '1' && c <= '9')
	{
		int value = 0;
		while (*pos < text.len && text[*pos] >= '0' && text[*pos] <= '9')
		{
			value = value * 10 + (int)(text[*pos] - '0');
			if (value > 1000000) return false;
			*pos += 1;
		}
		*out_line = value;
		return true;
	}
	return false;
}

fn bool ex_parse_range(String text, usz* pos, ExRange* out)
{
	out.present = false;
	out.percent = false;
	out.start_line = 0;
	out.end_line = 0;
	usz i = *pos;
	while (i < text.len && (text[i] == ' ' || text[i] == '\t')) i++;
	if (i >= text.len)
	{
		*pos = i;
		return true;
	}
	if (text[i] == '%')
	{
		out.present = true;
		out.percent = true;
		out.start_line = 1;
		out.end_line = -1;
		*pos = i + 1;
		return true;
	}
	usz start = i;
	int first;
	if (!ex_parse_line_spec(text, &i, &first))
	{
		*pos = start;
		return true;
	}
	int last = first;
	if (i < text.len && (text[i] == ',' || text[i] == ';'))
	{
		i++;
		if (!ex_parse_line_spec(text, &i, &last)) return false;
	}
	out.present = true;
	out.percent = false;
	out.start_line = first;
	out.end_line = last;
	*pos = i;
	return true;
}

fn usz ex_resolve_line_spec(int spec, usz cursor_line, usz line_count)
{
	if (line_count == 0) return 0;
	usz last = line_count - 1;
	if (spec == 0) return cursor_line > last ? last : cursor_line;
	if (spec < 0) return last;
	usz line = (usz)spec - 1;
	return line > last ? last : line;
}

fn bool ex_range_resolve(ExRange range, usz cursor_line, usz line_count, usz* out_first, usz* out_last)
{
	if (line_count == 0)
	{
		*out_first = 0;
		*out_last = 0;
		return false;
	}
	usz last = line_count - 1;
	if (cursor_line > last) cursor_line = last;
	if (!range.present)
	{
		*out_first = cursor_line;
		*out_last = cursor_line;
		return true;
	}
	usz first;
	usz end;
	if (range.percent)
	{
		first = 0;
		end = last;
	}
	else
	{
		first = ex_resolve_line_spec(range.start_line, cursor_line, line_count);
		end = ex_resolve_line_spec(range.end_line, cursor_line, line_count);
	}
	if (first > end)
	{
		usz tmp = first;
		first = end;
		end = tmp;
	}
	*out_first = first;
	*out_last = end;
	return true;
}

fn bool ex_parse_delimited(
	String body,
	usz* pos,
	char delimiter,
	Allocator allocator,
	String* out_text,
	bool* out_closed
)
{
	DString out;
	out.init(allocator, 32);
	while (*pos < body.len)
	{
		char c = body[*pos];
		if (c == '\\' && *pos + 1 < body.len && body[*pos + 1] == delimiter)
		{
			out.append_char(delimiter);
			*pos += 2;
			continue;
		}
		if (c == delimiter)
		{
			*pos += 1;
			*out_closed = true;
			*out_text = out.str_view().copy(allocator);
			out.free();
			return true;
		}
		out.append_char(c);
		*pos += 1;
	}
	*out_closed = false;
	*out_text = out.str_view().copy(allocator);
	out.free();
	return true;
}

fn bool ex_parse_substitute(String body, Allocator allocator, ExSubstitution* out)
{
	out.pattern = "";
	out.replacement = "";
	out.global = false;
	if (body.len == 0) return false;
	char delimiter = body[0];
	if (delimiter == '\\' || delimiter == ' ' || delimiter == '\t' || delimiter == '\n') return false;
	usz pos                 = 1;
	String pattern;
	String replacement;
	bool pattern_closed     = false;
	bool replacement_closed = false;
	if (!ex_parse_delimited(body, &pos, delimiter, allocator, &pattern, &pattern_closed)) return false;
	if (!pattern_closed) return false;
	if (!ex_parse_delimited(body, &pos, delimiter, allocator, &replacement, &replacement_closed))
	{
		return false;
	}
	(void)replacement_closed;
	bool global = false;
	while (pos < body.len)
	{
		char c = body[pos];
		if (c == ' ' || c == '\t')
		{
			pos++;
			continue;
		}
		if (c == 'g')
		{
			global = true;
			pos++;
			continue;
		}
		return false;
	}
	out.pattern = pattern;
	out.replacement = replacement;
	out.global = global;
	return true;
}

fn bool ex_line_match_at(PieceTable* table, usz pos, usz line_end, String pattern)
{
	if (pattern.len == 0 || pos + pattern.len > line_end) return false;
	for (usz i = 0; i < pattern.len; i++)
	{
		if (table.byte_at(pos + i) != pattern[i]) return false;
	}
	return true;
}

fn int ex_substitute(
	PieceTable* table,
	History* history,
	usz* cursor,
	ExRange range,
	String pattern,
	String replacement,
	bool global,
	double now,
	Allocator allocator
)
{
	if (pattern.len == 0 || table.length() == 0) return 0;
	usz first_line;
	usz last_line;
	if (!ex_range_resolve(range, table.line_of(*cursor), table.line_count(), &first_line, &last_line))
	{
		return 0;
	}
	DString out;
	out.init(allocator, (sz)(table.length() + 16));
	int count = 0;
	for (usz line = first_line; line <= last_line; line++)
	{
		usz line_start = table.line_start(line);
		usz line_end   = line_break(table, line);
		usz p          = line_start;
		while (p < line_end)
		{
			if (ex_line_match_at(table, p, line_end, pattern))
			{
				out.append_string(replacement);
				count++;
				p += pattern.len;
				if (!global)
				{
					while (p < line_end)
					{
						out.append_char(table.byte_at(p));
						p++;
					}
				}
			}
			else
			{
				out.append_char(table.byte_at(p));
				p++;
			}
		}
		if (line < last_line) out.append_char('\n');
	}
	if (count == 0)
	{
		out.free();
		return 0;
	}
	String result = out.str_view().copy(allocator);
	out.free();
	usz start = table.line_start(first_line);
	usz end   = line_break(table, last_line);
	history.break_coalescing();
	(void)history.replace(table, start, end - start, result, now);
	*cursor = clamp_normal_cursor(table, *cursor);
	return count;
}
fn int State.apply_substitution(
	&self,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	ExRange range,
	String pattern,
	String replacement,
	bool global,
	double now,
	Allocator allocator
)
{
	self.begin_group(history);
	int count = ex_substitute(table, history, cursor, range, pattern, replacement, global, now, allocator);
	self.end_group(history);
	if (count > 0)
	{
		self.capture_cancel();
		self.enter_normal(cursor, anchor);
		self.skip_repeat = true;
	}
	return count;
}