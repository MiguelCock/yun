module yun::vim;

import std::core::mem::alloc;
import yun::text;

fn String trimmed_line_block(PieceTable* table, usz start, usz end, Allocator allocator)
{
	String text = table.slice(start, end - start, allocator);
	while (text.len > 0 && (text[text.len - 1] == '\n' || text[text.len - 1] == '\r'))
	{
		text = text[0:text.len - 1];
	}
	return text.copy(allocator);
}

fn void yank_lines(State* state, PieceTable* table, usz cursor, int count)
{
	usz line     = table.line_of(cursor);
	usz last     = table.line_count() > 0 ? table.line_count() - 1 : 0;
	usz start    = table.line_start(line);
	usz end_line = line + (usz)(count > 1 ? count - 1 : 0);
	if (end_line > last) end_line = last;
	usz end = end_line + 1 < table.line_count() ? table.line_start(end_line + 1) : table.length();
	if (end < start) end = start;
	@pool()
	{
		String text = trimmed_line_block(table, start, end, tmem);
		state.set_register(text, true);
	};
}

fn bool delete_lines(State* state, PieceTable* table, History* history, usz* cursor, usz* anchor, int count, double now)
{
	usz line     = table.line_of(*cursor);
	usz last     = table.line_count() > 0 ? table.line_count() - 1 : 0;
	usz start    = table.line_start(line);
	usz end_line = line + (usz)(count > 1 ? count - 1 : 0);
	if (end_line > last) end_line = last;
	usz end = end_line + 1 < table.line_count() ? table.line_start(end_line + 1) : table.length();
	if (end <= start) return false;
	@pool()
	{
		String text = trimmed_line_block(table, start, end, tmem);
		state.set_register(text, true);
	};
	(void)history.replace(table, start, end - start, "", now);
	if (start > table.length()) start = table.length();
	*cursor = start;
	*anchor = start;
	return true;
}

fn bool delete_chars(State* state, PieceTable* table, History* history, usz* cursor, usz* anchor, int count, double now)
{
	usz line  = table.line_of(*cursor);
	usz end   = line_break(table, line);
	usz start = *cursor;
	usz stop  = start;
	for (int i = 0; i < count && stop < end; i++) stop = table.next_boundary(stop);
	if (stop > end) stop = end;
	if (stop <= start) return false;
	@pool()
	{
		String text = table.slice(start, stop - start, tmem);
		state.set_register(text, false);
	};
	(void)history.replace(table, start, stop - start, "", now);
	if (start > table.length()) start = table.length();
	*cursor = start;
	*anchor = start;
	return true;
}

fn void visual_range(PieceTable* table, usz anchor, usz cursor, usz* start, usz* end)
{
	usz len = table.length();
	if (len == 0)
	{
		*start = 0;
		*end = 0;
		return;
	}
	if (cursor < anchor)
	{
		*start = cursor;
		usz stop = anchor < len ? table.next_boundary(anchor) : len;
		*end = stop > len ? len : stop;
	}
	else
	{
		*start = anchor;
		usz stop = cursor < len ? table.next_boundary(cursor) : len;
		*end = stop > len ? len : stop;
	}
}

fn bool visual_delete(
	State* state,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	bool change,
	double now
)
{
	usz start;
	usz end;
	visual_range(table, *anchor, *cursor, &start, &end);
	if (end <= start) return false;
	@pool()
	{
		String text = table.slice(start, end - start, tmem);
		state.set_register(text, false);
	};
	(void)history.replace(table, start, end - start, "", now);
	if (start > table.length()) start = table.length();
	*cursor = start;
	*anchor = start;
	if (change)
	{
		state.enter_insert(cursor, anchor);
	}
	else
	{
		state.enter_normal(cursor, anchor);
	}
	return true;
}

fn bool paste_register(
	State* state,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	int count,
	bool before,
	double now
)
{
	if (!state.register_valid) return false;
	if (state.register_linewise)
	{
		for (int i = 0; i < count; i++)
		{
			if (before)
			{
				usz line  = table.line_of(*cursor);
				usz start = table.line_start(line);
				@pool()
				{
					String payload = string::format(tmem, "%s\n", state.register_text);
					(void)history.replace(table, start, 0, payload, now);
				};
				*cursor = start;
				*anchor = start;
			}
			else
			{
				usz line = table.line_of(*cursor);
				usz end  = line_break(table, line);
				@pool()
				{
					String payload = string::format(tmem, "\n%s", state.register_text);
					(void)history.replace(table, end, 0, payload, now);
				};
				*cursor = end + 1;
				*anchor = *cursor;
			}
		}
		return true;
	}

	for (int i = 0; i < count; i++)
	{
		usz at = *cursor;
		if (!before && at < table.length()) at = table.next_boundary(at);
		usz after = history.replace(table, at, 0, state.register_text, now);
		*cursor = after;
		*anchor = after;
	}
	return true;
}