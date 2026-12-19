module yun::vim;

import yun::input;
import yun::text;

fn bool is_space_at(PieceTable* table, usz offset)
{
	return input::word_class(table.byte_at(offset)) == input::WordClass.SPACE;
}

fn usz line_break(PieceTable* table, usz line)
{
	if (table.length() == 0) return 0;
	if (line + 1 >= table.line_count()) return table.length();
	usz next = table.line_start(line + 1);
	return next > 0 ? next - 1 : 0;
}

fn usz line_last(PieceTable* table, usz line)
{
	usz start = table.line_start(line);
	usz end   = line_break(table, line);
	return end > start ? end - 1 : start;
}

fn usz motion_left(PieceTable* table, usz cursor, int count)
{
	usz start = table.line_start(table.line_of(cursor));
	for (int i = 0; i < count; i++)
	{
		if (cursor <= start) break;
		cursor = table.prev_boundary(cursor - 1);
	}
	return cursor;
}

fn usz motion_right(PieceTable* table, usz cursor, int count)
{
	usz line  = table.line_of(cursor);
	usz start = table.line_start(line);
	usz end   = line_break(table, line);
	for (int i = 0; i < count; i++)
	{
		if (cursor >= end) break;
		cursor = table.next_boundary(cursor);
		if (cursor > end) cursor = end;
	}
	if (cursor < start) cursor = start;
	return cursor;
}

fn usz motion_up(PieceTable* table, usz cursor, int count)
{
	usz line = table.line_of(cursor);
	usz col  = cursor - table.line_start(line);
	if ((usz)count > line)
	{
		line = 0;
	}
	else
	{
		line -= (usz)count;
	}
	usz start = table.line_start(line);
	usz last  = line_last(table, line);
	if (last > start)
	{
		usz width = last - start;
		return start + (col < width ? col : width);
	}
	return start;
}

fn usz motion_down(PieceTable* table, usz cursor, int count)
{
	usz line      = table.line_of(cursor);
	usz col       = cursor - table.line_start(line);
	usz last_line = table.line_count() > 0 ? table.line_count() - 1 : 0;
	line += (usz)count;
	if (line > last_line) line = last_line;
	usz start = table.line_start(line);
	usz last  = line_last(table, line);
	if (last > start)
	{
		usz width = last - start;
		return start + (col < width ? col : width);
	}
	return start;
}

fn usz motion_word_forward(PieceTable* table, usz cursor, int count)
{
	usz len = table.length();
	for (int i = 0; i < count; i++)
	{
		while (cursor < len && is_space_at(table, cursor)) cursor = table.next_boundary(cursor);
		if (cursor >= len) break;
		input::WordClass cls = input::word_class(table.byte_at(cursor));
		while (cursor < len && input::word_class(table.byte_at(cursor)) == cls)
		{
			cursor = table.next_boundary(cursor);
		}
		while (cursor < len && is_space_at(table, cursor)) cursor = table.next_boundary(cursor);
	}
	return cursor;
}

fn usz motion_word_back(PieceTable* table, usz cursor, int count)
{
	for (int i = 0; i < count; i++)
	{
		if (cursor == 0) break;
		cursor = table.prev_boundary(cursor - 1);
		while (cursor > 0 && is_space_at(table, cursor)) cursor = table.prev_boundary(cursor - 1);
		if (is_space_at(table, cursor)) break;
		input::WordClass cls = input::word_class(table.byte_at(cursor));
		while (cursor > 0)
		{
			usz prev = table.prev_boundary(cursor - 1);
			if (input::word_class(table.byte_at(prev)) != cls) break;
			cursor = prev;
		}
	}
	return cursor;
}

fn usz motion_word_end(PieceTable* table, usz cursor, int count)
{
	usz len = table.length();
	for (int i = 0; i < count; i++)
	{
		if (cursor >= len) break;
		if (!is_space_at(table, cursor))
		{
			usz next = table.next_boundary(cursor);
			if (next >= len || input::word_class(table.byte_at(next)) != input::word_class(table.byte_at(cursor)))
			{
				cursor = next;
			}
		}
		while (cursor < len && is_space_at(table, cursor)) cursor = table.next_boundary(cursor);
		if (cursor >= len)
		{
			cursor = len > 0 ? len - 1 : 0;
			break;
		}
		input::WordClass cls = input::word_class(table.byte_at(cursor));
		while (true)
		{
			usz next = table.next_boundary(cursor);
			if (next >= len || input::word_class(table.byte_at(next)) != cls) break;
			cursor = next;
		}
	}
	return cursor;
}

fn usz motion_goto_line(PieceTable* table, int line)
{
	usz last   = table.line_count() > 0 ? table.line_count() - 1 : 0;
	usz target = line <= 0 ? 0 : (usz)line;
	if (target > last) target = last;
	return table.line_start(target);
}

fn bool handle_motion(State* state, PieceTable* table, int key, usz* cursor, usz* anchor)
{
	int count  = state.take_count();
	usz next   = *cursor;
	bool moved = true;
	switch (key)
	{
		case 'h':
			next = motion_left(table, *cursor, count);
		case 'l':
			next = motion_right(table, *cursor, count);
		case 'j':
			next = motion_down(table, *cursor, count);
		case 'k':
			next = motion_up(table, *cursor, count);
		case 'w':
			next = motion_word_forward(table, *cursor, count);
		case 'b':
			next = motion_word_back(table, *cursor, count);
		case 'e':
			next = motion_word_end(table, *cursor, count);
		case '0':
			next = table.line_start(table.line_of(*cursor));
		case '$':
			next = line_last(table, table.line_of(*cursor));
		default:
			moved = false;
	}
	if (!moved) return false;
	*cursor = next;
	if (state.mode != Mode.VISUAL) *anchor = *cursor;
	return true;
}