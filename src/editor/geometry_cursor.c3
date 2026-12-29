module yun::editor;

import yun::input;
import yun::text;

fn void selection_range(usz anchor, usz cursor, usz* start, usz* end)
{
	if (anchor < cursor)
	{
		*start = anchor;
		*end = cursor;
	}
	else
	{
		*start = cursor;
		*end = anchor;
	}
}

fn bool has_selection(usz anchor, usz cursor)
{
	return anchor != cursor;
}

fn bool word_char(char c)
{
	return input::word_class(c) == input::WordClass.WORD;
}

fn void word_range(PieceTable* table, usz offset, usz* start, usz* end)
{
	usz length = table.length();
	if (length == 0)
	{
		*start = 0;
		*end = 0;
		return;
	}
	if (offset > length) offset = length;

	usz s = offset;
	while (s > 0)
	{
		usz prev = table.prev_boundary(s - 1);
		if (!word_char(table.byte_at(prev))) break;
		s = prev;
	}
	usz e = offset;
	while (e < length)
	{
		if (!word_char(table.byte_at(e))) break;
		e = table.next_boundary(e);
	}
	if (s == e)
	{
		if (offset < length)
		{
			e = table.next_boundary(offset);
		}
		else if (offset > 0)
		{
			s = table.prev_boundary(offset);
		}
	}
	*start = s;
	*end = e;
}

fn usz advance_columns(String text, usz from, usz to, int tabs, usz col)
{
	usz pos = from;
	while (pos < to)
	{
		char c = text[pos];
		if (c == '\t')
		{
			col += (usz)tabs;
		}
		else if (((int)c & 0xC0) != 0x80)
		{
			col++;
		}
		pos++;
	}
	return col;
}

fn usz cursor_prev(PieceTable* table, usz cursor)
{
	if (cursor == 0) return 0;
	return table.prev_boundary(cursor - 1);
}

fn usz cursor_next(PieceTable* table, usz cursor)
{
	if (cursor >= table.length()) return table.length();
	return table.next_boundary(cursor);
}

fn usz cursor_word_left(PieceTable* table, usz cursor)
{
	usz length = table.length();
	if (cursor > length) cursor = length;
	usz pos = cursor;
	while (pos > 0)
	{
		usz prev = table.prev_boundary(pos - 1);
		if (input::word_class(table.byte_at(prev)) != input::WordClass.SPACE) break;
		pos = prev;
	}
	if (pos == 0) return 0;
	usz prev             = table.prev_boundary(pos - 1);
	input::WordClass cls = input::word_class(table.byte_at(prev));
	while (pos > 0)
	{
		prev = table.prev_boundary(pos - 1);
		if (input::word_class(table.byte_at(prev)) != cls) break;
		pos = prev;
	}
	return pos;
}

fn usz cursor_word_right(PieceTable* table, usz cursor)
{
	usz length = table.length();
	if (cursor >= length) return length;
	input::WordClass cls = input::word_class(table.byte_at(cursor));
	usz pos              = cursor;
	while (pos < length && input::word_class(table.byte_at(pos)) == cls)
	{
		pos = table.next_boundary(pos);
	}
	return pos;
}

fn void word_delete_range(PieceTable* table, usz cursor, bool back, usz* start, usz* length)
{
	if (back)
	{
		*start = cursor_word_left(table, cursor);
		*length = cursor - *start;
	}
	else
	{
		*start = cursor;
		*length = cursor_word_right(table, cursor) - cursor;
	}
}

fn usz cursor_home(PieceTable* table, usz cursor)
{
	return table.line_start(table.line_of(cursor));
}

fn usz smart_home(PieceTable* table, usz cursor)
{
	usz line  = table.line_of(cursor);
	usz start = table.line_start(line);
	usz end   = start + line_length_bytes(table, line);
	usz first = start;
	while (first < end)
	{
		char c = table.byte_at(first);
		if (c != ' ' && c != '\t') break;
		first++;
	}
	if (first == end || first == start) return start;
	if (cursor == first) return start;
	return first;
}

fn usz cursor_end(PieceTable* table, usz cursor)
{
	usz line = table.line_of(cursor);
	return table.line_start(line) + line_length_bytes(table, line);
}

fn usz offset_for_column(PieceTable* table, usz line, usz column)
{
	usz start = table.line_start(line);
	usz end   = start + line_length_bytes(table, line);
	usz pos   = start;
	usz col   = 0;
	int tabs  = tab_columns();
	while (pos < end)
	{
		if (col >= column) break;
		if (table.byte_at(pos) == '\t')
		{
			if (col + (usz)tabs > column) break;
			col += (usz)tabs;
		}
		else
		{
			col++;
		}
		pos = table.next_boundary(pos);
	}
	return pos;
}

fn usz cursor_up(PieceTable* table, usz cursor, usz desired_column, usz* out_column)
{
	usz line = table.line_of(cursor);
	if (line == 0)
	{
		*out_column = column_for_offset(table, line, cursor);
		return cursor;
	}
	usz target = offset_for_column(table, line - 1, desired_column);
	*out_column = column_for_offset(table, line - 1, target);
	return target;
}

fn usz cursor_down(PieceTable* table, usz cursor, usz desired_column, usz* out_column)
{
	usz line       = table.line_of(cursor);
	usz line_count = table.line_count();
	if (line + 1 >= line_count)
	{
		*out_column = column_for_offset(table, line, cursor);
		return cursor;
	}
	usz target = offset_for_column(table, line + 1, desired_column);
	*out_column = column_for_offset(table, line + 1, target);
	return target;
}

fn usz cursor_page(PieceTable* table, usz cursor, sz delta_lines, usz desired_column, usz* out_column)
{
	usz line       = table.line_of(cursor);
	usz line_count = table.line_count();
	sz target      = (sz)line + delta_lines;
	if (target < 0) target = 0;
	if ((usz)target >= line_count) target = (sz)(line_count - 1);
	usz offset = offset_for_column(table, (usz)target, desired_column);
	*out_column = column_for_offset(table, (usz)target, offset);
	return offset;
}