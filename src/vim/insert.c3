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

fn bool replace_char_text(
	State* state,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	String text,
	double now
)
{
	usz line        = table.line_of(*cursor);
	usz end         = line_break(table, line);
	usz removed_len = 0;
	String removed  = "";
	if (*cursor < end)
	{
		usz next = table.next_boundary(*cursor);
		if (next > end) next = end;
		removed_len = next - *cursor;
		if (removed_len > 0) removed = table.slice(*cursor, removed_len, state.allocator);
	}
	state.replace_edits.push({ .offset = *cursor, .text = removed, .inserted_len = text.len });
	(void)history.replace(table, *cursor, removed_len, text, now);
	*cursor += text.len;
	if (*cursor > table.length()) *cursor = table.length();
	*anchor = *cursor;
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

fn bool insert_selection_range(PieceTable* table, usz* cursor, usz* anchor, usz* out_start, usz* out_end)
{
	usz a = *cursor;
	usz b = *anchor;
	if (a > table.length()) a = table.length();
	if (b > table.length()) b = table.length();
	if (a > b)
	{
		usz tmp = a;
		a = b;
		b = tmp;
	}
	*out_start = a;
	*out_end = b;
	return a < b;
}

fn bool insert_replace_selection(
	History* history,
	PieceTable* table,
	usz* cursor,
	usz* anchor,
	String replacement,
	double now
)
{
	usz start = 0;
	usz end   = 0;
	if (!insert_selection_range(table, cursor, anchor, &start, &end)) return false;
	(void)history.replace(table, start, end - start, replacement, now);
	*cursor = start + replacement.len;
	if (*cursor > table.length()) *cursor = table.length();
	*anchor = *cursor;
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
			if (insert_replace_selection(history, table, cursor, anchor, text, now))
			{
				changed = true;
			}
			else
			{
				changed = insert_text(state, table, history, cursor, anchor, text, now);
			}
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
	if (state.mode == Mode.INSERT && event.kind != KeyKind.ESC && !state.insert_replaying)
	{
		state.insert_replay_events.push(event);
	}
	if (state.awaiting == AwaitKind.INSERT_REGISTER)
	{
		if (event.kind == KeyKind.CHAR)
		{
			state.awaiting = AwaitKind.NONE;
			if (state.mode == Mode.REPLACE) state.clear_replace_edits();
			return insert_insert_register(state, table, history, cursor, anchor, event.codepoint, now);
		}
		state.awaiting = AwaitKind.NONE;
		if (event.kind != KeyKind.ESC) return false;
	}
	if (event.kind == KeyKind.ESC)
	{
		if (state.mode == Mode.INSERT && state.insert_repeat_count > 1 && state.insert_replay_events.len() > 0)
		{
			int repeats = state.insert_repeat_count;
			bool saved  = state.insert_replaying;
			state.insert_replaying = true;
			for (int r = 1; r < repeats; r++)
			{
				for (sz i = 0; i < state.insert_replay_events.len(); i++)
				{
					KeyEvent replay_event = state.insert_replay_events[i];
					(void)insert_handle(state, table, history, cursor, anchor, replay_event, now);
				}
			}
			state.insert_replaying = saved;
		}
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
			usz sel_start = 0;
			usz sel_end   = 0;
			if (insert_selection_range(table, cursor, anchor, &sel_start, &sel_end))
			{
				state.clear_replace_edits();
				return insert_replace_selection(history, table, cursor, anchor, text, now);
			}
			return replace_char_text(state, table, history, cursor, anchor, text, now);
		}
		if (insert_replace_selection(history, table, cursor, anchor, text, now)) return true;
		return insert_text(state, table, history, cursor, anchor, text, now);
	}
	if (event.kind == KeyKind.ENTER)
	{
		if (state.mode == Mode.REPLACE) state.clear_replace_edits();
		if (insert_replace_selection(history, table, cursor, anchor, "\n", now)) return true;
		return insert_text(state, table, history, cursor, anchor, "\n", now);
	}
	if (event.kind == KeyKind.TAB)
	{
		if (state.mode == Mode.REPLACE)
		{
			usz sel_start = 0;
			usz sel_end   = 0;
			if (insert_selection_range(table, cursor, anchor, &sel_start, &sel_end))
			{
				state.clear_replace_edits();
				return insert_replace_selection(history, table, cursor, anchor, "\t", now);
			}
			return replace_char_text(state, table, history, cursor, anchor, "\t", now);
		}
		if (insert_replace_selection(history, table, cursor, anchor, "\t", now)) return true;
		return insert_text(state, table, history, cursor, anchor, "\t", now);
	}
	if (event.kind == KeyKind.CTRL_R)
	{
		state.awaiting = AwaitKind.INSERT_REGISTER;
		return false;
	}
	if (event.kind == KeyKind.BACKSPACE || event.kind == KeyKind.CTRL_H)
	{
		if (insert_replace_selection(history, table, cursor, anchor, "", now))
		{
			if (state.mode == Mode.REPLACE) state.clear_replace_edits();
			return true;
		}
		if (state.mode == Mode.REPLACE)
		{
			if (state.replace_edits.len() > 0)
			{
				ReplaceEdit edit = state.replace_edits[state.replace_edits.len() - 1];
				if (*cursor == edit.offset + edit.inserted_len)
				{
					(void)state.replace_edits.pop();
					(void)history.replace(table, edit.offset, edit.inserted_len, edit.text, now);
					*cursor = edit.offset > table.length() ? table.length() : edit.offset;
					*anchor = *cursor;
					if (edit.text.len) edit.text.free(state.allocator);
					return true;
				}
				state.clear_replace_edits();
			}
			if (*cursor == 0) return false;
			usz prev = table.prev_boundary(*cursor - 1);
			if (table.byte_at(prev) == '\n')
			{
				(void)history.replace(table, prev, 1, "", now);
				*cursor = prev;
				*anchor = *cursor;
				return true;
			}
			*cursor = prev;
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
		if (insert_replace_selection(history, table, cursor, anchor, "", now))
		{
			if (state.mode == Mode.REPLACE) state.clear_replace_edits();
			return true;
		}
		if (state.mode == Mode.REPLACE) state.clear_replace_edits();
		if (*cursor >= table.length()) return false;
		usz next = table.next_boundary(*cursor);
		(void)history.replace(table, *cursor, next - *cursor, "", now);
		return true;
	}
	if (event.kind == KeyKind.LEFT)
	{
		if (state.mode == Mode.REPLACE) state.clear_replace_edits();
		if (*cursor > 0) *cursor = table.prev_boundary(*cursor - 1);
		*anchor = *cursor;
		return false;
	}
	if (event.kind == KeyKind.RIGHT)
	{
		if (state.mode == Mode.REPLACE) state.clear_replace_edits();
		if (*cursor < table.length()) *cursor = table.next_boundary(*cursor);
		*anchor = *cursor;
		return false;
	}
	if (event.kind == KeyKind.UP || event.kind == KeyKind.DOWN)
	{
		if (state.mode == Mode.REPLACE) state.clear_replace_edits();
		*cursor = insert_vertical(table, *cursor, 1, event.kind == KeyKind.DOWN);
		*anchor = *cursor;
		return false;
	}
	if (event.kind == KeyKind.HOME)
	{
		if (state.mode == Mode.REPLACE) state.clear_replace_edits();
		*cursor = table.line_start(table.line_of(*cursor));
		*anchor = *cursor;
		return false;
	}
	if (event.kind == KeyKind.END)
	{
		if (state.mode == Mode.REPLACE) state.clear_replace_edits();
		*cursor = line_break(table, table.line_of(*cursor));
		*anchor = *cursor;
		return false;
	}
	if (event.kind == KeyKind.CTRL_W)
	{
		if (state.mode == Mode.REPLACE) state.clear_replace_edits();
		if (insert_replace_selection(history, table, cursor, anchor, "", now)) return true;
		return insert_delete_word_back(state, table, history, cursor, anchor, now);
	}
	if (event.kind == KeyKind.CTRL_U)
	{
		if (state.mode == Mode.REPLACE) state.clear_replace_edits();
		if (insert_replace_selection(history, table, cursor, anchor, "", now)) return true;
		return insert_delete_to_line_start(state, table, history, cursor, anchor, now);
	}
	return false;
}