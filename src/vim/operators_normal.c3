module yun::vim;

import std::core::ascii;
import std::core::dstring;
import yun::text;

fn bool delete_chars(State* state, PieceTable* table, History* history, usz* cursor, usz* anchor, int count, double now)
{
	usz line  = table.line_of(*cursor);
	usz end   = line_break(table, line);
	usz start = *cursor;
	usz stop  = start;
	for (int i = 0; i < count && stop < end; i++) stop = table.next_boundary(stop);
	if (stop > end) stop = end;
	if (stop <= start) return false;
	int reg = state.take_register_selection();
	state_store_charwise(state, reg, table, start, stop, false);
	state.begin_group(history);
	(void)history.replace(table, start, stop - start, "", now);
	*cursor = clamp_normal_cursor(table, start);
	*anchor = *cursor;
	return true;
}

fn bool delete_before_chars(
	State* state,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	int count,
	double now
)
{
	usz line  = table.line_of(*cursor);
	usz start = table.line_start(line);
	usz from  = *cursor;
	for (int i = 0; i < count && from > start; i++) from = table.prev_boundary(from - 1);
	if (from >= *cursor) return false;
	int reg = state.take_register_selection();
	state_store_charwise(state, reg, table, from, *cursor, false);
	state.begin_group(history);
	(void)history.replace(table, from, *cursor - from, "", now);
	*cursor = clamp_normal_cursor(table, from);
	*anchor = *cursor;
	return true;
}

fn bool substitute_chars(
	State* state,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	int count,
	double now
)
{
	usz line  = table.line_of(*cursor);
	usz end   = line_break(table, line);
	usz start = *cursor;
	usz stop  = start;
	for (int i = 0; i < count && stop < end; i++) stop = table.next_boundary(stop);
	if (stop > end) stop = end;
	bool changed = false;
	if (stop > start)
	{
		int reg = state.take_register_selection();
		state_store_charwise(state, reg, table, start, stop, false);
		state.begin_group(history);
		(void)history.replace(table, start, stop - start, "", now);
		*cursor = start > table.length() ? table.length() : start;
		changed = true;
	}
	else
	{
		(void)state.take_register_selection();
		state.begin_group(history);
	}
	state.enter_insert(cursor, anchor);
	return changed;
}

fn bool delete_to_eol(
	State* state,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	bool change,
	int count,
	double now
)
{
	if (count < 1) count = 1;
	usz line      = table.line_of(*cursor);
	usz last_line = table.line_count() > 0 ? table.line_count() - 1 : 0;
	usz target    = line + (usz)(count - 1);
	if (target > last_line) target = last_line;
	usz end = line_break(table, target);
	if (*cursor >= end)
	{
		if (change)
		{
			(void)state.take_register_selection();
			state.begin_group(history);
			state.enter_insert(cursor, anchor);
		}
		return false;
	}
	int reg = state.take_register_selection();
	state_store_charwise(state, reg, table, *cursor, end, false);
	usz start = *cursor;
	state.begin_group(history);
	(void)history.replace(table, start, end - start, "", now);
	if (change)
	{
		*cursor = start > table.length() ? table.length() : start;
		*anchor = *cursor;
		state.enter_insert(cursor, anchor);
	}
	else
	{
		*cursor = clamp_normal_cursor(table, start);
		*anchor = *cursor;
	}
	return true;
}

fn bool yank_lines_op(State* state, PieceTable* table, usz* cursor, usz* anchor, int count)
{
	usz line     = table.line_of(*cursor);
	usz lines    = table.line_count();
	usz last     = lines > 0 ? lines - 1 : 0;
	usz first    = line;
	usz end_line = line + (usz)(count > 1 ? count - 1 : 0);
	if (end_line > last) end_line = last;
	int reg = state.take_register_selection();
	state_store_linewise(state, reg, table, first, end_line, true);
	*anchor = clamp_normal_cursor(table, *cursor);
	return false;
}

fn bool change_lines_op(
	State* state,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	int count,
	double now
)
{
	usz line     = table.line_of(*cursor);
	usz lines    = table.line_count();
	usz last     = lines > 0 ? lines - 1 : 0;
	usz first    = line;
	usz end_line = line + (usz)(count > 1 ? count - 1 : 0);
	if (end_line > last) end_line = last;
	int reg = state.take_register_selection();
	state_store_linewise(state, reg, table, first, end_line, false);
	usz start = table.line_start(first);
	usz end   = line_break(table, end_line);
	if (end < start) end = start;
	state.begin_group(history);
	bool changed = end > start;
	if (changed) (void)history.replace(table, start, end - start, "", now);
	*cursor = start > table.length() ? table.length() : start;
	*anchor = *cursor;
	state.enter_insert(cursor, anchor);
	return changed;
}

fn bool replace_char_op(
	State* state,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	int codepoint,
	int count,
	double now
)
{
	usz line   = table.line_of(*cursor);
	usz end    = line_break(table, line);
	usz start  = *cursor;
	usz stop   = start;
	int actual = 0;
	for (int i = 0; i < count && stop < end; i++)
	{
		stop = table.next_boundary(stop);
		if (stop > end) stop = end;
		actual++;
	}
	if (actual < count || stop <= start) return false;
	state.begin_group(history);
	@pool()
	{
		char[4] encoded;
		int n = utf8_encode_codepoint(codepoint, &encoded[0]);
		DString out;
		out.init(tmem, (sz)((usz)n * (usz)count));
		for (int i = 0; i < count; i++)
		{
			for (int k = 0; k < n; k++) out.append_char(encoded[k]);
		}
		String payload = out.str_view().copy(tmem);
		(void)history.replace(table, start, stop - start, payload, now);
		out.free();
	};
	*cursor = clamp_normal_cursor(table, start);
	*anchor = *cursor;
	return true;
}

fn bool toggle_case_op(
	State* state,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	int count,
	double now
)
{
	usz line  = table.line_of(*cursor);
	usz end   = line_break(table, line);
	usz start = *cursor;
	usz stop  = start;
	for (int i = 0; i < count && stop < end; i++) stop = table.next_boundary(stop);
	if (stop > end) stop = end;
	if (stop <= start) return false;
	bool changed = false;
	@pool()
	{
		String text = table.slice(start, stop - start, tmem);
		DString out;
		out.init(tmem, (sz)text.len);
		for (usz i = 0; i < text.len; i++)
		{
			char c = text[i];
			char n = c;
			if (ascii::is_lower(c))
			{
				n = ascii::to_upper(c);
			}
			else if (ascii::is_upper(c))
			{
				n = ascii::to_lower(c);
			}
			if (n != c) changed = true;
			out.append_char(n);
		}
		if (changed)
		{
			String result = out.str_view().copy(tmem);
			state.begin_group(history);
			(void)history.replace(table, start, stop - start, result, now);
		}
		out.free();
	};
	*cursor = clamp_normal_cursor(table, stop);
	*anchor = *cursor;
	return changed;
}

fn bool join_lines_op(
	State* state,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	int count,
	double now
)
{
	usz lines = table.line_count();
	if (lines < 2) return false;
	usz line = table.line_of(*cursor);
	if (line + 1 >= lines) return false;
	int total = count > 1 ? count : 2;
	state.begin_group(history);
	bool changed = false;
	for (int i = 1; i < total; i++)
	{
		line = table.line_of(*cursor);
		if (line + 1 >= table.line_count()) break;
		usz br = line_break(table, line);
		if (br >= table.length() || table.byte_at(br) != '\n') break;
		usz next_start = br + 1;
		usz next_end   = line_break(table, line + 1);
		usz p          = next_start;
		while (p < next_end && (table.byte_at(p) == ' ' || table.byte_at(p) == '\t')) p++;
		bool need_space = false;
		if (br > 0 && p < next_end)
		{
			usz prev = table.prev_boundary(br - 1);
			char pc  = table.byte_at(prev);
			char nc  = table.byte_at(p);
			if (pc != ' ' && pc != '\t' && nc != ')') need_space = true;
		}
		String joiner = need_space ? " " : "";
		(void)history.replace(table, br, p - br, joiner, now);
		*cursor = clamp_normal_cursor(table, br);
		changed = true;
	}
	*anchor = *cursor;
	return changed;
}

fn bool paste_op(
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
	int reg      = state.take_register_selection();
	bool changed = false;
	@pool()
	{
		bool linewise;
		bool valid;
		String payload = state.read_register(reg, tmem, &linewise, &valid);
		if (valid && (payload.len > 0 || linewise))
		{
			DString joined;
			joined.init(tmem, (sz)(payload.len * (usz)count + (usz)count + 8));
			for (int i = 0; i < count; i++)
			{
				if (linewise && i > 0) joined.append_char('\n');
				joined.append_string(payload);
			}
			String body = joined.str_view().copy(tmem);
			if (linewise)
			{
				DString out;
				out.init(tmem, (sz)(body.len + 2));
				if (before)
				{
					out.append_string(body);
					out.append_char('\n');
				}
				else
				{
					out.append_char('\n');
					out.append_string(body);
				}
				String insert = out.str_view().copy(tmem);
				usz line      = table.line_of(*cursor);
				usz at        = before ? table.line_start(line) : line_break(table, line);
				state.begin_group(history);
				if (before)
				{
					(void)history.replace(table, at, 0, insert, now);
					*cursor = clamp_normal_cursor(table, at);
				}
				else
				{
					(void)history.replace(table, at, 0, insert, now);
					usz target = at + 1;
					if (target > table.length()) target = table.length();
					*cursor = clamp_normal_cursor(table, target);
				}
				*anchor = *cursor;
				out.free();
			}
			else
			{
				usz line = table.line_of(*cursor);
				usz end  = line_break(table, line);
				usz at   = *cursor;
				if (!before)
				{
					if (*cursor < end) at = table.next_boundary(at);
				}
				state.begin_group(history);
				usz after  = history.replace(table, at, 0, body, now);
				usz target = after > at ? table.prev_boundary(after - 1) : at;
				*cursor = clamp_normal_cursor(table, target);
				*anchor = *cursor;
			}
			joined.free();
			changed = true;
		}
	};
	return changed;
}