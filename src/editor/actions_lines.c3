module yun::editor;

import std::core::dstring;
import yun::text;

fn usz map_line_up(usz line, usz first, usz last)
{
	if (line >= first && line <= last) return line - 1;
	if (line == first - 1) return last;
	return line;
}

fn usz map_line_down(usz line, usz first, usz last)
{
	if (line >= first && line <= last) return line + 1;
	if (line == last + 1) return first;
	return line;
}

fn bool move_lines_up(PieceTable* table, History* history, usz* cursor, usz* anchor, Allocator allocator, double now)
{
	LineSelection sel = selected_lines(table, *anchor, *cursor);
	if (sel.first_line == 0) return false;
	usz first       = sel.first_line;
	usz last        = sel.last_line;
	usz block_start = sel.start;
	usz block_end   = sel.end;
	usz prev_start  = table.line_start(first - 1);
	usz cursor_line = table.line_of(*cursor);
	usz anchor_line = table.line_of(*anchor);
	usz cursor_col  = line_byte_column(table, cursor_line, *cursor);
	usz anchor_col  = line_byte_column(table, anchor_line, *anchor);
	usz old_cursor  = *cursor;
	usz old_anchor  = *anchor;
	bool block_nl   = block_end > block_start && table.byte_at(block_end - 1) == '\n';
	DString out;
	out.init(allocator, (sz)((block_end - prev_start) + 2));
	if (block_nl)
	{
		append_table_bytes(table, block_start, block_end, &out);
		append_table_bytes(table, prev_start, block_start, &out);
	}
	else
	{
		append_table_bytes(table, block_start, block_end, &out);
		out.append_char('\n');
		append_table_bytes(table, prev_start, block_start - 1, &out);
	}
	history.break_coalescing();
	(void)history.replace(table, prev_start, block_end - prev_start, out.str_view(), now);
	history.break_coalescing();
	usz moved_end = prev_start + (block_end - block_start);
	if (old_cursor == block_end)
	{
		*cursor = moved_end;
	}
	else
	{
		*cursor = offset_for_line_byte_column(table, map_line_up(cursor_line, first, last), cursor_col);
	}
	if (old_anchor == block_end)
	{
		*anchor = moved_end;
	}
	else
	{
		*anchor = offset_for_line_byte_column(table, map_line_up(anchor_line, first, last), anchor_col);
	}
	out.free();
	return true;
}

fn bool move_lines_down(PieceTable* table, History* history, usz* cursor, usz* anchor, Allocator allocator, double now)
{
	LineSelection sel = selected_lines(table, *anchor, *cursor);
	if (sel.last_line + 1 >= table.line_count()) return false;
	usz first       = sel.first_line;
	usz last        = sel.last_line;
	usz block_start = sel.start;
	usz block_end   = sel.end;
	usz next_end    = last + 2 < table.line_count() ? table.line_start(last + 2) : table.length();
	usz cursor_line = table.line_of(*cursor);
	usz anchor_line = table.line_of(*anchor);
	usz cursor_col  = line_byte_column(table, cursor_line, *cursor);
	usz anchor_col  = line_byte_column(table, anchor_line, *anchor);
	usz old_cursor  = *cursor;
	usz old_anchor  = *anchor;
	bool next_nl    = next_end > block_end && table.byte_at(next_end - 1) == '\n';
	DString out;
	out.init(allocator, (sz)((next_end - block_start) + 2));
	if (next_nl)
	{
		append_table_bytes(table, block_end, next_end, &out);
		append_table_bytes(table, block_start, block_end, &out);
	}
	else
	{
		append_table_bytes(table, block_end, next_end, &out);
		out.append_char('\n');
		append_table_bytes(table, block_start, block_end - 1, &out);
	}
	history.break_coalescing();
	usz new_end = history.replace(table, block_start, next_end - block_start, out.str_view(), now);
	history.break_coalescing();
	if (old_cursor == block_end)
	{
		*cursor = new_end;
	}
	else
	{
		*cursor = offset_for_line_byte_column(table, map_line_down(cursor_line, first, last), cursor_col);
	}
	if (old_anchor == block_end)
	{
		*anchor = new_end;
	}
	else
	{
		*anchor = offset_for_line_byte_column(table, map_line_down(anchor_line, first, last), anchor_col);
	}
	out.free();
	return true;
}

fn bool duplicate_lines(PieceTable* table, History* history, usz* cursor, usz* anchor, Allocator allocator, double now)
{
	LineSelection sel = selected_lines(table, *anchor, *cursor);
	usz block_len     = sel.end - sel.start;
	if (block_len == 0) return false;
	usz first       = sel.first_line;
	usz last        = sel.last_line;
	usz count       = last - first + 1;
	usz cursor_line = table.line_of(*cursor);
	usz anchor_line = table.line_of(*anchor);
	usz cursor_col  = line_byte_column(table, cursor_line, *cursor);
	usz anchor_col  = line_byte_column(table, anchor_line, *anchor);
	bool block_nl   = table.byte_at(sel.end - 1) == '\n';
	DString out;
	out.init(allocator, (sz)(block_len + 2));
	if (!block_nl) out.append_char('\n');
	append_table_bytes(table, sel.start, sel.end, &out);
	history.break_coalescing();
	(void)history.replace(table, sel.end, 0, out.str_view(), now);
	history.break_coalescing();
	usz new_cursor_line = cursor_line >= first ? cursor_line + count : cursor_line;
	usz new_anchor_line = anchor_line >= first ? anchor_line + count : anchor_line;
	*cursor = offset_for_line_byte_column(table, new_cursor_line, cursor_col);
	*anchor = offset_for_line_byte_column(table, new_anchor_line, anchor_col);
	out.free();
	return true;
}

fn bool delete_lines(PieceTable* table, History* history, usz* cursor, usz* anchor, double now)
{
	if (table.length() == 0) return false;
	LineSelection sel = selected_lines(table, *anchor, *cursor);
	usz start         = sel.start;
	usz end           = sel.end;
	if (end == table.length() && sel.first_line > 0 && (end == start || table.byte_at(end - 1) != '\n'))
	{
		start = table.line_start(sel.first_line) - 1;
	}
	usz removed = end - start;
	if (removed == 0) return false;
	history.break_coalescing();
	(void)history.replace(table, start, removed, "", now);
	history.break_coalescing();
	if (start > table.length()) start = table.length();
	*cursor = start;
	*anchor = start;
	return true;
}

fn bool join_lines(PieceTable* table, History* history, usz* cursor, usz* anchor, Allocator allocator, double now)
{
	if (table.length() == 0) return false;
	usz first;
	usz last;
	if (*anchor != *cursor)
	{
		LineSelection sel = selected_lines(table, *anchor, *cursor);
		first = sel.first_line;
		last = sel.last_line;
		if (last == first && last + 1 < table.line_count()) last++;
	}
	else
	{
		first = table.line_of(*cursor);
		if (first + 1 >= table.line_count()) return false;
		last = first + 1;
	}
	if (last <= first || last >= table.line_count()) return false;
	usz start = table.line_start(first);
	usz end   = table.line_start(last) + line_length_bytes(table, last);
	DString out;
	out.init(allocator, (sz)(end - start));
	char last_char = 0;
	usz out_len    = 0;
	for (usz line = first; line <= last; line++)
	{
		usz lstart = table.line_start(line);
		usz len    = line_length_bytes(table, line);
		usz a      = lstart;
		usz b      = lstart + len;
		if (line > first)
		{
			while (a < b && (table.byte_at(a) == ' ' || table.byte_at(a) == '\t')) a++;
		}
		while (b > a && (table.byte_at(b - 1) == ' ' || table.byte_at(b - 1) == '\t')) b--;
		if (b <= a) continue;
		if (out_len > 0)
		{
			char next_first = table.byte_at(a);
			bool need_space = true;
			if (last_char == '(' || last_char == '[' || last_char == '{' || last_char == '.') need_space = false;
			if (next_first == ')' || next_first == ']' || next_first == '}' || next_first == ',' || next_first == ';'
				|| next_first == '.') need_space = false;
			if (need_space)
			{
				out.append_char(' ');
				out_len++;
			}
		}
		usz p = a;
		while (p < b)
		{
			char ch = table.byte_at(p);
			out.append_char(ch);
			last_char = ch;
			out_len++;
			p++;
		}
	}
	history.break_coalescing();
	(void)history.replace(table, start, end - start, out.str_view(), now);
	history.break_coalescing();
	*cursor = start + out_len;
	*anchor = *cursor;
	out.free();
	return true;
}