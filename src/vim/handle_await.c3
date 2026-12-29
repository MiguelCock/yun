module yun::vim;

import yun::text;

fn bool State.repeat_find_motion(
	&self,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	bool same_direction,
	int count,
	double now
)
{
	if (self.last_find_char == 0)
	{
		if (self.pending != Pending.NONE)
		{
			self.pending = Pending.NONE;
			self.pending_count = 0;
			self.count = 0;
		}
		self.register_name = 0;
		self.register_armed = false;
		return false;
	}
	bool forward = same_direction ? self.last_find_forward : !self.last_find_forward;
	bool till    = self.last_find_till;
	if (count < 1) count = 1;
	if (self.pending != Pending.NONE)
	{
		Pending op    = self.pending;
		int total     = count * (self.pending_count > 0 ? self.pending_count : 1);
		Motion motion = motion_find(table, *cursor, self.last_find_char, total, forward, till);
		return self.apply_pending_motion(table, history, cursor, anchor, motion, op, now);
	}
	Motion motion = motion_find(table, *cursor, self.last_find_char, count, forward, till);
	return self.execute_motion(table, history, cursor, anchor, motion, now);
}

fn bool State.handle_await(
	&self,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	KeyEvent event,
	double now
)
{
	if (self.awaiting == AwaitKind.FIND_FORWARD || self.awaiting == AwaitKind.FIND_BACKWARD
		|| self.awaiting == AwaitKind.TILL_FORWARD
		|| self.awaiting == AwaitKind.TILL_BACKWARD)
	{
		if (event.kind == KeyKind.ESC)
		{
			self.cancel_pending_state(cursor, anchor);
			return false;
		}
		if (event.kind != KeyKind.CHAR)
		{
			self.cancel_pending_state(cursor, anchor);
			return false;
		}
		bool forward = self.awaiting == AwaitKind.FIND_FORWARD || self.awaiting == AwaitKind.TILL_FORWARD;
		bool till    = self.awaiting == AwaitKind.TILL_FORWARD || self.awaiting == AwaitKind.TILL_BACKWARD;
		int count    = self.await_count > 0 ? self.await_count : 1;
		self.awaiting = AwaitKind.NONE;
		self.await_count = 0;
		self.last_find_char = event.codepoint;
		self.last_find_forward = forward;
		self.last_find_till = till;
		if (self.pending != Pending.NONE)
		{
			Pending op    = self.pending;
			int total     = count * (self.pending_count > 0 ? self.pending_count : 1);
			Motion motion = motion_find(table, *cursor, event.codepoint, total, forward, till);
			return self.apply_pending_motion(table, history, cursor, anchor, motion, op, now);
		}
		Motion motion = motion_find(table, *cursor, event.codepoint, count, forward, till);
		return self.execute_motion(table, history, cursor, anchor, motion, now);
	}
	if (self.awaiting == AwaitKind.REPLACE_CHAR)
	{
		if (event.kind == KeyKind.ESC)
		{
			self.cancel_pending_state(cursor, anchor);
			return false;
		}
		if (event.kind != KeyKind.CHAR)
		{
			self.awaiting = AwaitKind.NONE;
			self.await_count = 0;
			return false;
		}
		int count = self.await_count > 0 ? self.await_count : 1;
		self.awaiting = AwaitKind.NONE;
		self.await_count = 0;
		(void)self.take_register_selection();
		return replace_char_op(self, table, history, cursor, anchor, event.codepoint, count, now);
	}
	if (self.awaiting == AwaitKind.REGISTER)
	{
		if (event.kind == KeyKind.ESC)
		{
			self.awaiting = AwaitKind.NONE;
			self.register_name = 0;
			self.register_armed = false;
			return false;
		}
		if (event.kind != KeyKind.CHAR)
		{
			self.awaiting = AwaitKind.NONE;
			return false;
		}
		int c = event.codepoint;
		self.awaiting = AwaitKind.NONE;
		if (c == '"')
		{
			self.register_name = 0;
			self.register_armed = true;
		}
		else if (c == '+' || c == '*' || c == '_' || c == '0' || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z'))
		{
			self.register_name = c;
			self.register_armed = true;
		}
		else
		{
			self.register_name = 0;
			self.register_armed = false;
		}
		return false;
	}
	if (self.awaiting == AwaitKind.TEXT_OBJECT)
	{
		if (event.kind == KeyKind.ESC)
		{
			self.awaiting = AwaitKind.NONE;
			self.text_object_around = false;
			self.count = 0;
			if (self.pending != Pending.NONE)
			{
				self.pending = Pending.NONE;
				self.pending_count = 0;
				self.register_name = 0;
				self.register_armed = false;
			}
			return false;
		}
		if (event.kind != KeyKind.CHAR)
		{
			self.awaiting = AwaitKind.NONE;
			self.text_object_around = false;
			self.pending = Pending.NONE;
			self.pending_count = 0;
			self.count = 0;
			return false;
		}
		int object_cp = event.codepoint;
		bool around   = self.text_object_around;
		int raw_count = self.take_count_raw();
		int total     = raw_count > 0 ? raw_count : 1;
		self.awaiting = AwaitKind.NONE;
		self.text_object_around = false;
		if (self.pending != Pending.NONE)
		{
			Pending op = self.pending;
			if (self.pending_count > 0) total *= self.pending_count;
			self.pending = Pending.NONE;
			self.pending_count = 0;
			Range range = text_object_with_count(table, *cursor, object_cp, around, total);
			if (!range.valid)
			{
				self.register_name = 0;
				self.register_armed = false;
				return false;
			}
			return apply_operator(self, table, history, cursor, anchor, op, range, now);
		}
		if (self.mode == Mode.VISUAL || self.mode == Mode.VISUAL_LINE)
		{
			Range range = text_object_with_count(table, *cursor, object_cp, around, total);
			if (range.valid)
			{
				if (range.linewise)
				{
					self.mode = Mode.VISUAL_LINE;
					*anchor = range.start;
					usz target = range.end > range.start ? table.prev_boundary(range.end - 1) : range.start;
					*cursor = clamp_normal_cursor(table, target);
				}
				else
				{
					self.mode = Mode.VISUAL;
					*anchor = range.start;
					usz target = range.end > range.start ? table.prev_boundary(range.end - 1) : range.start;
					*cursor = clamp_normal_cursor(table, target);
				}
			}
			return false;
		}
		return false;
	}
	if (self.awaiting == AwaitKind.MACRO_RECORD)
	{
		if (event.kind == KeyKind.CHAR && event.codepoint >= 'a' && event.codepoint <= 'z')
		{
			int index = event.codepoint - 'a';
			self.macros[index].events.clear();
			self.macros[index].valid = false;
			self.macro_record_index = index;
			self.macro_recording = true;
		}
		self.awaiting = AwaitKind.NONE;
		return false;
	}
	if (self.awaiting == AwaitKind.MACRO_PLAY)
	{
		if (event.kind == KeyKind.ESC)
		{
			self.awaiting = AwaitKind.NONE;
			return false;
		}
		if (event.kind != KeyKind.CHAR)
		{
			self.awaiting = AwaitKind.NONE;
			return false;
		}
		int index = -1;
		if (event.codepoint == '@')
		{
			index = self.last_macro_index;
		}
		else if (event.codepoint >= 'a' && event.codepoint <= 'z')
		{
			index = event.codepoint - 'a';
		}
		int count = self.await_count > 0 ? self.await_count : 1;
		self.awaiting = AwaitKind.NONE;
		self.await_count = 0;
		if (index < 0 || index >= 26 || !self.macros[index].valid) return false;
		self.last_macro_index = index;
		bool changed = false;
		for (int i = 0; i < count; i++)
		{
			if (self.play_macro(index, table, history, cursor, anchor, now)) changed = true;
		}
		return changed;
	}
	return false;
}