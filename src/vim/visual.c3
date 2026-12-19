module yun::vim;

import std::core::dstring;
import yun::text;

fn Range visual_selection_range(PieceTable* table, usz anchor, usz cursor, Mode mode)
{
	usz len = table.length();
	if (anchor > len) anchor = len;
	if (cursor > len) cursor = len;
	if (mode == Mode.VISUAL_LINE)
	{
		usz first = table.line_of(anchor);
		usz last  = table.line_of(cursor);
		if (first > last)
		{
			usz tmp = first;
			first = last;
			last = tmp;
		}
		return linewise_range_for_lines(table, first, last);
	}
	if (len == 0) return range_invalid();
	usz start = anchor < cursor ? anchor : cursor;
	usz stop  = anchor < cursor ? cursor : anchor;
	if (stop >= len) stop = len - 1;
	usz end = table.next_boundary(stop);
	if (end > len) end = len;
	return range_make(start, end, false);
}

fn void State.remember_visual(&self, PieceTable* table, usz anchor, usz cursor)
{
	if (self.mode != Mode.VISUAL && self.mode != Mode.VISUAL_LINE) return;
	usz len = table.length();
	self.last_visual_anchor = anchor > len ? len : anchor;
	self.last_visual_cursor = cursor > len ? len : cursor;
	self.last_visual_mode = self.mode;
	self.last_visual_valid = true;
}

fn bool State.enter_last_visual(&self, PieceTable* table, usz* cursor, usz* anchor)
{
	if (!self.last_visual_valid) return false;
	usz len = table.length();
	*anchor = self.last_visual_anchor > len ? len : self.last_visual_anchor;
	*cursor = clamp_normal_cursor(table, self.last_visual_cursor > len ? len : self.last_visual_cursor);
	self.mode = self.last_visual_mode == Mode.VISUAL_LINE ? Mode.VISUAL_LINE : Mode.VISUAL;
	self.pending = Pending.NONE;
	self.pending_g = false;
	self.count = 0;
	self.pending_count = 0;
	self.awaiting = AwaitKind.NONE;
	self.register_name = 0;
	self.register_armed = false;
	return true;
}

fn bool visual_operator(
	State* state,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	Pending op,
	double now
)
{
	state.remember_visual(table, *anchor, *cursor);
	Range range = visual_selection_range(table, *anchor, *cursor, state.mode);
	if (op == Pending.CHANGE)
	{
		if (!range.valid)
		{
			state.enter_normal(cursor, anchor);
			return false;
		}
		bool changed = apply_operator(state, table, history, cursor, anchor, Pending.CHANGE, range, now);
		if (state.mode != Mode.INSERT) state.enter_normal(cursor, anchor);
		return changed;
	}
	bool changed = apply_operator(state, table, history, cursor, anchor, op, range, now);
	if (op == Pending.YANK && range.valid)
	{
		*cursor = clamp_normal_cursor(table, range.start);
	}
	state.enter_normal(cursor, anchor);
	return changed;
}

fn bool visual_paste(State* state, PieceTable* table, History* history, usz* cursor, usz* anchor, double now)
{
	state.remember_visual(table, *anchor, *cursor);
	Range range = visual_selection_range(table, *anchor, *cursor, state.mode);
	if (!range.valid) return false;
	int reg      = state.take_register_selection();
	bool changed = false;
	@pool()
	{
		bool linewise;
		bool valid;
		String payload = state.read_register(reg, tmem, &linewise, &valid);
		if (valid)
		{
			String insertion = payload;
			if (range.linewise && linewise)
			{
				bool has_newline = range.end > range.start && table.byte_at(range.end - 1) == '\n';
				if (has_newline)
				{
					insertion = string::format(tmem, "%s\n", payload);
				}
			}
			DString deleted;
			deleted.init(tmem, (sz)(range.end - range.start));
			for (usz i = range.start; i < range.end; i++) deleted.append_char(table.byte_at(i));
			String removed = deleted.str_view().copy(tmem);
			deleted.free();
			state.begin_group(history);
			usz after  = history.replace(table, range.start, range.end - range.start, insertion, now);
			usz target = after > range.start ? table.prev_boundary(after - 1) : range.start;
			*cursor = clamp_normal_cursor(table, target);
			*anchor = *cursor;
			if (removed.len > 0)
			{
				state.store_register(0, removed, range.linewise, false);
			}
			changed = true;
		}
	};
	state.enter_normal(cursor, anchor);
	return changed;
}

fn bool visual_escape(State* state, PieceTable* table, usz* cursor, usz* anchor, Mode target)
{
	state.remember_visual(table, *anchor, *cursor);
	if (target == Mode.NORMAL)
	{
		state.enter_normal(cursor, anchor);
		return false;
	}
	state.mode = target;
	state.pending = Pending.NONE;
	state.pending_g = false;
	state.count = 0;
	state.pending_count = 0;
	state.awaiting = AwaitKind.NONE;
	state.register_name = 0;
	state.register_armed = false;
	return false;
}