module yun::vim;

import yun::input;
import yun::text;

fn usz insert_vertical(PieceTable* table, usz cursor, int count, bool down)
{
	usz line = table.line_of(cursor);
	usz col  = cursor - table.line_start(line);
	usz last = table.line_count() > 0 ? table.line_count() - 1 : 0;
	if (down)
	{
		line += (usz)count;
		if (line > last) line = last;
	}
	else
	{
		if ((usz)count > line)
		{
			line = 0;
		}
		else
		{
			line -= (usz)count;
		}
	}
	return line_offset_for_column(table, line, col, true);
}

fn bool insert_text(
	State* state,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	String text,
	double now
)
{
	if (text.len == 0) return false;
	usz after = history.replace(table, *cursor, 0, text, now);
	*cursor = after > table.length() ? table.length() : after;
	*anchor = *cursor;
	(void)state;
	return true;
}

fn bool insert_delete_word_back(State* state, PieceTable* table, History* history, usz* cursor, usz* anchor, double now)
{
	if (*cursor == 0) return false;
	usz line  = table.line_of(*cursor);
	usz start = table.line_start(line);
	usz pos   = *cursor;
	while (pos > start)
	{
		usz prev = table.prev_boundary(pos - 1);
		if (input::word_class(table.byte_at(prev)) != input::WordClass.SPACE) break;
		pos = prev;
	}
	if (pos > start)
	{
		usz prev             = table.prev_boundary(pos - 1);
		input::WordClass cls = input::word_class(table.byte_at(prev));
		while (pos > start)
		{
			prev = table.prev_boundary(pos - 1);
			if (input::word_class(table.byte_at(prev)) != cls) break;
			pos = prev;
		}
	}
	if (pos >= *cursor) return false;
	(void)history.replace(table, pos, *cursor - pos, "", now);
	*cursor = pos;
	*anchor = *cursor;
	(void)state;
	return true;
}

fn bool insert_delete_to_line_start(
	State* state,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	double now
)
{
	usz line  = table.line_of(*cursor);
	usz start = table.line_start(line);
	if (*cursor <= start) return false;
	(void)history.replace(table, start, *cursor - start, "", now);
	*cursor = start;
	*anchor = *cursor;
	(void)state;
	return true;
}

fn bool insert_insert_register(
	State* state,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	int name,
	double now
)
{
	bool changed = false;
	@pool()
	{
		bool linewise;
		bool valid;
		String text = state.read_register(name, tmem, &linewise, &valid);
		if (valid && text.len > 0)
		{
			(void)linewise;
			changed = insert_text(state, table, history, cursor, anchor, text, now);
		}
	};
	return changed;
}

fn bool insert_handle(
	State* state,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	KeyEvent event,
	double now
)
{
	if (state.awaiting == AwaitKind.INSERT_REGISTER)
	{
		if (event.kind == KeyKind.CHAR)
		{
			state.awaiting = AwaitKind.NONE;
			return insert_insert_register(state, table, history, cursor, anchor, event.codepoint, now);
		}
		state.awaiting = AwaitKind.NONE;
		if (event.kind != KeyKind.ESC) return false;
	}
	if (event.kind == KeyKind.ESC)
	{
		usz line = table.line_of(*cursor);
		if (*cursor > table.line_start(line))
		{
			*cursor = table.prev_boundary(*cursor - 1);
		}
		state.enter_normal(cursor, anchor);
		return false;
	}
	if (event.kind == KeyKind.CHAR)
	{
		char[4] encoded;
		int n       = utf8_encode_codepoint(event.codepoint, &encoded[0]);
		String text = (String)encoded[0:(usz)n];
		if (state.mode == Mode.REPLACE)
		{
			usz line = table.line_of(*cursor);
			usz end  = line_break(table, line);
			if (*cursor < end)
			{
				usz next = table.next_boundary(*cursor);
				if (next > end) next = end;
				(void)history.replace(table, *cursor, next - *cursor, text, now);
				*cursor += (usz)n;
			}
			else
			{
				(void)history.replace(table, *cursor, 0, text, now);
				*cursor += (usz)n;
			}
			if (*cursor > table.length()) *cursor = table.length();
			*anchor = *cursor;
			return true;
		}
		return insert_text(state, table, history, cursor, anchor, text, now);
	}
	if (event.kind == KeyKind.ENTER)
	{
		return insert_text(state, table, history, cursor, anchor, "\n", now);
	}
	if (event.kind == KeyKind.TAB)
	{
		return insert_text(state, table, history, cursor, anchor, "\t", now);
	}
	if (event.kind == KeyKind.CTRL_R)
	{
		state.awaiting = AwaitKind.INSERT_REGISTER;
		return false;
	}
	if (event.kind == KeyKind.BACKSPACE || event.kind == KeyKind.CTRL_H)
	{
		if (state.mode == Mode.REPLACE)
		{
			if (*cursor == 0) return false;
			*cursor = table.prev_boundary(*cursor - 1);
			*anchor = *cursor;
			return false;
		}
		if (*cursor == 0) return false;
		usz prev = table.prev_boundary(*cursor - 1);
		(void)history.replace(table, prev, *cursor - prev, "", now);
		*cursor = prev;
		*anchor = *cursor;
		return true;
	}
	if (event.kind == KeyKind.DELETE)
	{
		if (*cursor >= table.length()) return false;
		usz next = table.next_boundary(*cursor);
		(void)history.replace(table, *cursor, next - *cursor, "", now);
		return true;
	}
	if (event.kind == KeyKind.LEFT)
	{
		if (*cursor > 0) *cursor = table.prev_boundary(*cursor - 1);
		*anchor = *cursor;
		return false;
	}
	if (event.kind == KeyKind.RIGHT)
	{
		if (*cursor < table.length()) *cursor = table.next_boundary(*cursor);
		*anchor = *cursor;
		return false;
	}
	if (event.kind == KeyKind.UP || event.kind == KeyKind.DOWN)
	{
		*cursor = insert_vertical(table, *cursor, 1, event.kind == KeyKind.DOWN);
		*anchor = *cursor;
		return false;
	}
	if (event.kind == KeyKind.HOME)
	{
		*cursor = table.line_start(table.line_of(*cursor));
		*anchor = *cursor;
		return false;
	}
	if (event.kind == KeyKind.END)
	{
		*cursor = line_break(table, table.line_of(*cursor));
		*anchor = *cursor;
		return false;
	}
	if (event.kind == KeyKind.CTRL_W)
	{
		return insert_delete_word_back(state, table, history, cursor, anchor, now);
	}
	if (event.kind == KeyKind.CTRL_U)
	{
		return insert_delete_to_line_start(state, table, history, cursor, anchor, now);
	}
	return false;
}