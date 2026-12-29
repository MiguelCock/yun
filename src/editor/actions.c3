module yun::editor;

import std::core::dstring;
import yun::text;

struct LineSelection
{
	usz first_line;
	usz last_line;
	usz start;
	usz end;
}

fn bool is_pair_opener(char c)
{
	return c == '(' || c == '[' || c == '{';
}

fn char pair_close_for(char open)
{
	switch (open)
	{
		case '(':
			return ')';
		case '[':
			return ']';
		case '{':
			return '}';
		default:
			return 0;
	}
}

fn bool is_quote_char(char c)
{
	return c == '"' || c == '\'' || c == '`';
}

fn bool is_matching_pair(char open, char close)
{
	if (is_pair_opener(open)) return pair_close_for(open) == close;
	return is_quote_char(open) && open == close;
}

fn bool escaped_before(PieceTable* table, usz offset)
{
	int count = 0;
	usz pos   = offset;
	while (pos > 0)
	{
		usz prev = table.prev_boundary(pos - 1);
		if (table.byte_at(prev) != '\\') break;
		count++;
		pos = prev;
	}
	return (count & 1) != 0;
}

fn usz utf8_decode(String text, usz index, int* out)
{
	if (index >= text.len) return 0;
	int b0 = (int)text[index] & 0xFF;
	if (b0 < 0x80)
	{
		*out = b0;
		return 1;
	}
	int extra;
	int value;
	if ((b0 & 0xE0) == 0xC0)
	{
		extra = 1;
		value = b0 & 0x1F;
	}
	else if ((b0 & 0xF0) == 0xE0)
	{
		extra = 2;
		value = b0 & 0x0F;
	}
	else if ((b0 & 0xF8) == 0xF0)
	{
		extra = 3;
		value = b0 & 0x07;
	}
	else
	{
		*out = b0;
		return 1;
	}
	if (index + (usz)extra >= text.len)
	{
		*out = b0;
		return 1;
	}
	for (int k = 1; k <= extra; k++)
	{
		int b = (int)text[index + (usz)k] & 0xFF;
		if ((b & 0xC0) != 0x80)
		{
			*out = b0;
			return 1;
		}
		value = (value << 6) | (b & 0x3F);
	}
	*out = value;
	return (usz)(extra + 1);
}

fn String normalize_newlines(String text, Allocator allocator)
{
	DString out;
	out.init(allocator, (sz)(text.len + 1));
	usz i = 0;
	while (i < text.len)
	{
		char c = text[i];
		if (c == '\r')
		{
			if (i + 1 < text.len && text[i + 1] == '\n') i++;
			out.append_char('\n');
		}
		else
		{
			out.append_char(c);
		}
		i++;
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn LineSelection selected_lines(PieceTable* table, usz anchor, usz cursor)
{
	usz a      = anchor < cursor ? anchor : cursor;
	usz b      = anchor < cursor ? cursor : anchor;
	usz length = table.length();
	if (a > length) a = length;
	if (b > length) b = length;
	usz first = table.line_of(a);
	usz last  = table.line_of(b);
	usz count = table.line_count();
	if (b > a && last > first && b == table.line_start(last)) last--;
	usz start = table.line_start(first);
	usz end   = last + 1 < count ? table.line_start(last + 1) : length;
	return { .first_line = first, .last_line = last, .start = start, .end = end };
}

fn void line_copy_range(PieceTable* table, usz cursor, usz* start, usz* end)
{
	if (table.length() == 0)
	{
		*start = 0;
		*end = 0;
		return;
	}
	usz line = table.line_of(cursor);
	usz s    = table.line_start(line);
	usz e    = line + 1 < table.line_count() ? table.line_start(line + 1) : table.length();
	if (s == e && line > 0) s = table.line_start(line) - 1;
	*start = s;
	*end = e;
}

fn void line_delete_range(PieceTable* table, usz line, usz* start, usz* end)
{
	usz count = table.line_count();
	usz s     = table.line_start(line);
	usz e     = line + 1 < count ? table.line_start(line + 1) : table.length();
	if (e == table.length() && line > 0 && (e == s || table.byte_at(e - 1) != '\n'))
	{
		s = table.line_start(line) - 1;
	}
	*start = s;
	*end = e;
}

fn void select_line_range(PieceTable* table, usz offset, usz* start, usz* end)
{
	usz line = table.line_of(offset);
	*start = table.line_start(line);
	*end = *start + line_length_bytes(table, line);
}

fn usz line_byte_column(PieceTable* table, usz line, usz offset)
{
	usz start = table.line_start(line);
	return offset > start ? offset - start : 0;
}

fn usz offset_for_line_byte_column(PieceTable* table, usz line, usz column)
{
	if (line >= table.line_count()) return table.length();
	usz start = table.line_start(line);
	usz len   = line_length_bytes(table, line);
	if (column > len) column = len;
	return start + column;
}

fn void append_table_bytes(PieceTable* table, usz start, usz end, DString* out)
{
	usz pos = start;
	while (pos < end)
	{
		out.append_char(table.byte_at(pos));
		pos++;
	}
}

fn bool bytes_match(PieceTable* table, usz offset, String token)
{
	if (token.len == 0 || offset > table.length() || token.len > table.length() - offset) return false;
	for (usz i = 0; i < token.len; i++)
	{
		if (table.byte_at(offset + i) != token[i]) return false;
	}
	return true;
}

fn usz remap_block_offset(
	usz old_offset,
	usz block_start,
	usz block_end,
	usz new_block_end,
	PieceTable* table,
	usz old_line,
	usz new_col
)
{
	if (old_offset < block_start) return old_offset;
	if (old_offset >= block_end) return new_block_end + (old_offset - block_end);
	if (old_line >= table.line_count()) return new_block_end;
	usz start = table.line_start(old_line);
	usz len   = line_length_bytes(table, old_line);
	if (new_col > len) new_col = len;
	return start + new_col;
}

fn bool indent_edit(
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	bool spaces,
	int width,
	Allocator allocator,
	double now
)
{
	usz start = 0;
	usz end   = 0;
	selection_range(*anchor, *cursor, &start, &end);
	if (start == end)
	{
		String unit = indent_unit(allocator, spaces, width);
		history.break_coalescing();
		usz new_cursor = history.replace(table, *cursor, 0, unit, now);
		history.break_coalescing();
		unit.free(allocator);
		*cursor = new_cursor;
		*anchor = new_cursor;
		return true;
	}
	LineSelection sel     = selected_lines(table, *anchor, *cursor);
	String unit           = indent_unit(allocator, spaces, width);
	usz cursor_line       = table.line_of(*cursor);
	usz anchor_line       = table.line_of(*anchor);
	usz cursor_col        = line_byte_column(table, cursor_line, *cursor);
	usz anchor_col        = line_byte_column(table, anchor_line, *anchor);
	usz mapped_cursor_col = cursor_col;
	usz mapped_anchor_col = anchor_col;
	DString out;
	out.init(allocator, (sz)((sel.end - sel.start) + 16));
	bool changed = false;
	for (usz line = sel.first_line; line <= sel.last_line; line++)
	{
		usz lstart    = table.line_start(line);
		usz len       = line_length_bytes(table, line);
		bool has_nl   = line + 1 < table.line_count();
		bool modified = len > 0;
		if (modified)
		{
			out.append_bytes(unit.ptr[0:unit.len]);
			changed = true;
		}
		append_table_bytes(table, lstart, lstart + len, &out);
		if (line == cursor_line) mapped_cursor_col = modified ? cursor_col + unit.len : cursor_col;
		if (line == anchor_line) mapped_anchor_col = modified ? anchor_col + unit.len : anchor_col;
		if (has_nl) out.append_char('\n');
	}
	if (!changed)
	{
		unit.free(allocator);
		out.free();
		return false;
	}
	usz old_block_len = sel.end - sel.start;
	history.break_coalescing();
	usz new_end = history.replace(table, sel.start, old_block_len, out.str_view(), now);
	history.break_coalescing();
	*cursor = remap_block_offset(*cursor, sel.start, sel.end, new_end, table, cursor_line, mapped_cursor_col);
	*anchor = remap_block_offset(*anchor, sel.start, sel.end, new_end, table, anchor_line, mapped_anchor_col);
	unit.free(allocator);
	out.free();
	return true;
}

fn bool outdent_edit(
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	bool spaces,
	int width,
	Allocator allocator,
	double now
)
{
	usz start = 0;
	usz end   = 0;
	selection_range(*anchor, *cursor, &start, &end);
	if (start == end)
	{
		usz count = outdent_count(table, *cursor, spaces, width);
		if (count == 0) return false;
		usz line_start = table.line_start(table.line_of(*cursor));
		usz old_cursor = *cursor;
		history.break_coalescing();
		(void)history.replace(table, line_start, count, "", now);
		history.break_coalescing();
		if (old_cursor > line_start + count)
		{
			*cursor = old_cursor - count;
		}
		else
		{
			*cursor = line_start;
		}
		*anchor = *cursor;
		return true;
	}
	LineSelection sel     = selected_lines(table, *anchor, *cursor);
	usz cursor_line       = table.line_of(*cursor);
	usz anchor_line       = table.line_of(*anchor);
	usz cursor_col        = line_byte_column(table, cursor_line, *cursor);
	usz anchor_col        = line_byte_column(table, anchor_line, *anchor);
	usz mapped_cursor_col = cursor_col;
	usz mapped_anchor_col = anchor_col;
	DString out;
	out.init(allocator, (sz)(sel.end - sel.start));
	bool changed = false;
	for (usz line = sel.first_line; line <= sel.last_line; line++)
	{
		usz lstart  = table.line_start(line);
		usz len     = line_length_bytes(table, line);
		bool has_nl = line + 1 < table.line_count();
		usz removed = 0;
		if (len > 0)
		{
			char first = table.byte_at(lstart);
			if (first == '\t')
			{
				removed = 1;
			}
			else if (first == ' ')
			{
				while (removed < (usz)width && removed < len && table.byte_at(lstart + removed) == ' ')
				{
					removed++;
				}
			}
		}
		if (removed > 0) changed = true;
		append_table_bytes(table, lstart + removed, lstart + len, &out);
		if (line == cursor_line) mapped_cursor_col = cursor_col > removed ? cursor_col - removed : 0;
		if (line == anchor_line) mapped_anchor_col = anchor_col > removed ? anchor_col - removed : 0;
		if (has_nl) out.append_char('\n');
	}
	if (!changed)
	{
		out.free();
		return false;
	}
	usz old_block_len = sel.end - sel.start;
	history.break_coalescing();
	usz new_end = history.replace(table, sel.start, old_block_len, out.str_view(), now);
	history.break_coalescing();
	*cursor = remap_block_offset(*cursor, sel.start, sel.end, new_end, table, cursor_line, mapped_cursor_col);
	*anchor = remap_block_offset(*anchor, sel.start, sel.end, new_end, table, anchor_line, mapped_anchor_col);
	out.free();
	return true;
}