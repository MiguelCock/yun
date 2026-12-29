module yun::vim;

import std::core::ascii;
import std::core::dstring;
import std::core::mem::alloc;
import yun::text;

fn void range_lines(PieceTable* table, Range range, usz* first, usz* last)
{
	if (!range.linewise)
	{
		*first = table.line_of(range.start);
		*last = *first;
		return;
	}
	usz start_line = table.line_of(range.start);
	usz end_line   = range.end > range.start ? table.line_of(range.end - 1) : start_line;
	if (end_line < start_line)
	{
		usz tmp = start_line;
		start_line = end_line;
		end_line = tmp;
	}
	*first = start_line;
	*last = end_line;
}

fn String linewise_content(PieceTable* table, usz first, usz last, Allocator allocator)
{
	usz count = table.line_count();
	if (count == 0) return "";
	if (first >= count) first = count - 1;
	if (last >= count) last = count - 1;
	if (last < first) last = first;
	usz start = table.line_start(first);
	usz end   = line_break(table, last);
	if (end < start) end = start;
	if (end == start) return "";
	return table.slice(start, end - start, allocator);
}

fn void delete_line_bounds(PieceTable* table, usz first, usz last, usz* out_start, usz* out_end)
{
	usz count = table.line_count();
	if (count == 0)
	{
		*out_start = 0;
		*out_end = 0;
		return;
	}
	if (first >= count) first = count - 1;
	if (last >= count) last = count - 1;
	if (last < first) last = first;
	if (last + 1 < count)
	{
		*out_start = table.line_start(first);
		*out_end = table.line_start(last + 1);
		return;
	}
	if (first > 0)
	{
		*out_start = table.line_start(first) - 1;
		*out_end = table.length();
		return;
	}
	*out_start = 0;
	*out_end = table.length();
}

fn void state_store_charwise(State* state, int reg, PieceTable* table, usz start, usz end, bool yank)
{
	@pool()
	{
		String text = end > start ? table.slice(start, end - start, tmem) : "";
		state.store_register(reg, text, false, yank);
	};
}

fn void state_store_linewise(State* state, int reg, PieceTable* table, usz first, usz last, bool yank)
{
	@pool()
	{
		String text = linewise_content(table, first, last, tmem);
		state.store_register(reg, text, true, yank);
	};
}

fn Range range_from_motion(PieceTable* table, usz cursor, Motion motion)
{
	if (!motion.valid) return range_invalid();
	if (motion.linewise)
	{
		usz first = table.line_of(cursor);
		usz last  = table.line_of(motion.target);
		if (first > last)
		{
			usz tmp = first;
			first = last;
			last = tmp;
		}
		return linewise_range_for_lines(table, first, last);
	}
	usz target = motion.target;
	if (motion.inclusive)
	{
		if (target >= cursor)
		{
			if (target == cursor)
			{
				if (target >= table.length() || table.byte_at(target) == '\n') return range_invalid();
			}
			usz end = target < table.length() ? table.next_boundary(target) : target;
			return range_make(cursor, end, false);
		}
		usz end = cursor < table.length() ? table.next_boundary(cursor) : cursor;
		return range_make(target, end, false);
	}
	if (target >= cursor) return range_make(cursor, target, false);
	return range_make(target, cursor, false);
}

fn bool transform_case(
	State* state,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	Range range,
	Pending op,
	double now
)
{
	if (!range.valid) return false;
	usz len   = table.length();
	usz start = range.start > len ? len : range.start;
	usz end   = range.end > len ? len : range.end;
	if (end <= start) return false;
	bool changed = false;
	@pool()
	{
		String text = table.slice(start, end - start, tmem);
		DString out;
		out.init(tmem, (sz)text.len);
		for (usz i = 0; i < text.len; i++)
		{
			char c = text[i];
			char n = c;
			if (ascii::is_lower(c))
			{
				if (op == Pending.UPPER || op == Pending.ROT13) n = ascii::to_upper(c);
			}
			else if (ascii::is_upper(c))
			{
				if (op == Pending.LOWER || op == Pending.ROT13) n = ascii::to_lower(c);
			}
			if (n != c) changed = true;
			out.append_char(n);
		}
		if (changed)
		{
			String result = out.str_view().copy(tmem);
			state.begin_group(history);
			(void)history.replace(table, start, end - start, result, now);
			*cursor = clamp_normal_cursor(table, start);
			*anchor = *cursor;
		}
		out.free();
	};
	return changed;
}

fn int outdent_width_at(PieceTable* table, usz line)
{
	usz start = table.line_start(line);
	usz br    = line_break(table, line);
	if (start >= br) return 0;
	char c = table.byte_at(start);
	if (c == '\t') return 1;
	if (c != ' ') return 0;
	int count = 0;
	while (count < 4 && start + (usz)count < br && table.byte_at(start + (usz)count) == ' ') count++;
	return count;
}

fn bool indent_lines(
	State* state,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	usz first,
	usz last,
	bool indent,
	double now
)
{
	usz count = table.line_count();
	if (count == 0) return false;
	if (first >= count) first = count - 1;
	if (last >= count) last = count - 1;
	if (last < first) last = first;
	bool changed = false;
	state.begin_group(history);
	sz line = (sz)last;
	while (line >= (sz)first)
	{
		usz start = table.line_start((usz)line);
		if (indent)
		{
			(void)history.replace(table, start, 0, "\t", now);
			changed = true;
		}
		else
		{
			int width = outdent_width_at(table, (usz)line);
			if (width > 0)
			{
				(void)history.replace(table, start, (usz)width, "", now);
				changed = true;
			}
		}
		line--;
	}
	if (changed)
	{
		*cursor = clamp_normal_cursor(table, line_first_nonblank(table, first));
		*anchor = *cursor;
	}
	return changed;
}

fn bool apply_operator(
	State* state,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	Pending op,
	Range range,
	double now
)
{
	if (!range.valid) return false;
	if (op == Pending.INDENT || op == Pending.DEDENT)
	{
		(void)state.take_register_selection();
		usz first;
		usz last;
		range_lines(table, range, &first, &last);
		return indent_lines(state, table, history, cursor, anchor, first, last, op == Pending.INDENT, now);
	}
	if (op == Pending.ROT13 || op == Pending.LOWER || op == Pending.UPPER)
	{
		(void)state.take_register_selection();
		return transform_case(state, table, history, cursor, anchor, range, op, now);
	}
	int reg = state.take_register_selection();
	if (op == Pending.YANK)
	{
		if (range.linewise)
		{
			usz first;
			usz last;
			range_lines(table, range, &first, &last);
			state_store_linewise(state, reg, table, first, last, true);
		}
		else
		{
			state_store_charwise(state, reg, table, range.start, range.end, true);
		}
		return false;
	}
	if (range.linewise)
	{
		usz first;
		usz last;
		range_lines(table, range, &first, &last);
		if (op == Pending.CHANGE)
		{
			usz start = table.line_start(first);
			usz end   = line_break(table, last);
			if (end < start) end = start;
			state_store_linewise(state, reg, table, first, last, false);
			state.begin_group(history);
			bool changed = end > start;
			if (changed) (void)history.replace(table, start, end - start, "", now);
			*cursor = start > table.length() ? table.length() : start;
			*anchor = *cursor;
			state.enter_insert(cursor, anchor);
			return changed;
		}
		usz start;
		usz end;
		delete_line_bounds(table, first, last, &start, &end);
		if (end <= start) return false;
		state_store_linewise(state, reg, table, first, last, false);
		state.begin_group(history);
		(void)history.replace(table, start, end - start, "", now);
		usz target_line = first;
		usz lines       = table.line_count();
		if (lines == 0)
		{
			target_line = 0;
		}
		else if (target_line >= lines)
		{
			target_line = lines - 1;
		}
		*cursor = clamp_normal_cursor(table, table.line_start(target_line));
		*anchor = *cursor;
		return true;
	}
	if (range.end <= range.start) return false;
	if (op == Pending.CHANGE)
	{
		state_store_charwise(state, reg, table, range.start, range.end, false);
		state.begin_group(history);
		(void)history.replace(table, range.start, range.end - range.start, "", now);
		*cursor = range.start > table.length() ? table.length() : range.start;
		*anchor = *cursor;
		state.enter_insert(cursor, anchor);
		return true;
	}
	state_store_charwise(state, reg, table, range.start, range.end, false);
	state.begin_group(history);
	(void)history.replace(table, range.start, range.end - range.start, "", now);
	*cursor = clamp_normal_cursor(table, range.start);
	*anchor = *cursor;
	return true;
}