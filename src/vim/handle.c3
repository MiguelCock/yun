module yun::vim;

import yun::text;

fn int pending_double_char(Pending op)
{
	switch (op)
	{
		case Pending.DELETE:
			return 'd';
		case Pending.CHANGE:
			return 'c';
		case Pending.YANK:
			return 'y';
		case Pending.ROT13:
			return '~';
		case Pending.LOWER:
			return 'u';
		case Pending.UPPER:
			return 'U';
		case Pending.INDENT:
			return '>';
		case Pending.DEDENT:
			return '<';
		case Pending.NONE:
			return 0;
	}
}

fn bool is_motion_key(int key)
{
	switch (key)
	{
		case 'h':
		case 'j':
		case 'k':
		case 'l':
		case 'w':
		case 'W':
		case 'b':
		case 'B':
		case 'e':
		case 'E':
		case '0':
		case '^':
		case '$':
		case 'G':
			return true;
		default:
			return false;
	}
}

fn bool State.handle(&self, PieceTable* table, History* history, usz* cursor, usz* anchor, int key, double now)
{
	KeyEvent event;
	if (key == 27)
	{
		event = { .kind = KeyKind.ESC, .codepoint = 0 };
	}
	else if (key == 18)
	{
		event = { .kind = KeyKind.CTRL_R, .codepoint = 0 };
	}
	else if (key == 8)
	{
		event = { .kind = KeyKind.CTRL_H, .codepoint = 0 };
	}
	else if (key == 23)
	{
		event = { .kind = KeyKind.CTRL_W, .codepoint = 0 };
	}
	else if (key == 21)
	{
		event = { .kind = KeyKind.CTRL_U, .codepoint = 0 };
	}
	else if (key == 9)
	{
		event = { .kind = KeyKind.TAB, .codepoint = 0 };
	}
	else if (key == 10 || key == 13)
	{
		event = { .kind = KeyKind.ENTER, .codepoint = 0 };
	}
	else if (key == 127)
	{
		event = { .kind = KeyKind.BACKSPACE, .codepoint = 0 };
	}
	else
	{
		event = { .kind = KeyKind.CHAR, .codepoint = key };
	}
	return self.handle_event(table, history, cursor, anchor, event, now);
}

fn void State.clamp_after_event(&self, PieceTable* table, usz* cursor, usz* anchor)
{
	if (*cursor > table.length()) *cursor = table.length();
	if (*anchor > table.length()) *anchor = table.length();
	if (self.mode == Mode.NORMAL || self.mode == Mode.VISUAL || self.mode == Mode.VISUAL_LINE)
	{
		*cursor = clamp_normal_cursor(table, *cursor);
		if (self.mode == Mode.NORMAL)
		{
			*anchor = *cursor;
		}
		else
		{
			*anchor = clamp_normal_cursor(table, *anchor);
		}
	}
}

fn bool State.dispatch_event_step(
	&self,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	KeyEvent event,
	double now
)
{
	bool armed_before = self.register_armed;
	bool changed      = self.dispatch_event(table, history, cursor, anchor, event, now);
	if (armed_before && self.register_armed && self.awaiting == AwaitKind.NONE && self.pending == Pending.NONE
		&& !self.pending_g
		&& self.count == 0)
	{
		self.register_name = 0;
		self.register_armed = false;
	}
	if (self.group_open && self.mode != Mode.INSERT && self.mode != Mode.REPLACE)
	{
		self.end_group(history);
	}
	self.clamp_after_event(table, cursor, anchor);
	return changed;
}

fn bool State.handle_event(
	&self,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	KeyEvent event,
	double now
)
{
	if (self.table_identity != table.identity)
	{
		self.attach_history(table.identity, history);
	}
	if (self.macro_recording && self.mode == Mode.NORMAL && self.is_idle_normal() && event.kind == KeyKind.CHAR
		&& event.codepoint == 'q')
	{
		self.macro_recording = false;
		if (self.macro_record_index >= 0 && self.macro_record_index < 26)
		{
			self.macros[self.macro_record_index].valid = true;
		}
		self.capture_cancel();
		return false;
	}
	if (self.mode == Mode.NORMAL && self.pending == Pending.NONE && !self.pending_g && self.awaiting == AwaitKind.NONE
		&& !self.register_armed
		&& event.kind == KeyKind.CHAR
		&& event.codepoint == '.'
		&& self.repeat_valid)
	{
		int override = self.count > 0 ? self.count : 0;
		self.count = 0;
		self.pending_count = 0;
		self.register_name = 0;
		self.register_armed = false;
		self.capture_cancel();
		bool changed = self.replay_dot(table, history, cursor, anchor, override, now);
		self.clamp_after_event(table, cursor, anchor);
		return changed;
	}
	if (self.macro_recording && self.replay_depth == 0)
	{
		if (self.macro_record_index >= 0 && self.macro_record_index < 26)
		{
			self.macros[self.macro_record_index].events.push(event);
		}
	}
	bool select_all_event   = event.kind == KeyKind.SELECT_ALL_CHAR || event.kind == KeyKind.SELECT_ALL_LINE;
	bool select_all_capture = self.replay_depth == 0 && select_all_event
		&& (self.mode == Mode.NORMAL || self.mode == Mode.VISUAL || self.mode == Mode.VISUAL_LINE);
	if (select_all_capture)
	{
		self.capture_cancel();
		if (!self.macro_recording) self.capture_start(event);
	}
	if (self.replay_depth == 0 && !select_all_capture)
	{
		bool idle_start = (self.mode == Mode.NORMAL || self.mode == Mode.VISUAL || self.mode == Mode.VISUAL_LINE)
			&& self.pending == Pending.NONE
			&& !self.pending_g
			&& self.awaiting == AwaitKind.NONE
			&& self.count == 0
			&& !self.register_armed
			&& self.pending_count == 0;
		if (self.capture_active)
		{
			self.capture_append(event);
		}
		else if (idle_start)
		{
			bool is_undo = self.mode == Mode.NORMAL
				&& ((event.kind == KeyKind.CHAR && event.codepoint == 'u') || event.kind == KeyKind.CTRL_R);
			if (!is_undo && !self.macro_recording) self.capture_start(event);
		}
	}
	self.skip_repeat = false;
	bool changed = self.dispatch_event_step(table, history, cursor, anchor, event, now);
	if (self.replay_depth == 0 && self.capture_active)
	{
		if (changed && !self.skip_repeat) self.capture_changed = true;
		if (self.skip_repeat) self.capture_repeatable = false;
		self.capture_finish_if_idle();
	}
	if (self.mode == Mode.NORMAL && self.group_open && self.pending == Pending.NONE && !self.pending_g
		&& self.awaiting == AwaitKind.NONE)
	{
		self.end_group(history);
	}
	return changed;
}

fn void State.cancel_pending_state(&self, usz* cursor, usz* anchor)
{
	self.pending = Pending.NONE;
	self.pending_g = false;
	self.count = 0;
	self.pending_count = 0;
	self.awaiting = AwaitKind.NONE;
	self.text_object_around = false;
	self.await_count = 0;
	self.await_char = 0;
	self.register_name = 0;
	self.register_armed = false;
	if (self.mode == Mode.NORMAL) *anchor = *cursor;
}

fn bool State.execute_motion(
	&self,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	Motion motion,
	double now
)
{
	(void)history;
	(void)now;
	if (!motion.valid)
	{
		self.register_name = 0;
		self.register_armed = false;
		return false;
	}
	*cursor = motion.target;
	*cursor = clamp_normal_cursor(table, *cursor);
	if (self.mode == Mode.NORMAL) *anchor = *cursor;
	self.register_name = 0;
	self.register_armed = false;
	return false;
}

fn bool State.apply_pending_motion(
	&self,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	Motion motion,
	Pending op,
	double now
)
{
	self.pending = Pending.NONE;
	self.pending_count = 0;
	self.count = 0;
	Range range = range_from_motion(table, *cursor, motion);
	if (!range.valid)
	{
		self.register_name = 0;
		self.register_armed = false;
		return false;
	}
	return apply_operator(self, table, history, cursor, anchor, op, range, now);
}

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

fn bool State.handle_g_prefix(
	&self,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	KeyEvent event,
	double now
)
{
	self.pending_g = false;
	if (event.kind != KeyKind.CHAR)
	{
		self.cancel_pending_state(cursor, anchor);
		return false;
	}
	int key     = event.codepoint;
	int raw     = self.take_count_raw();
	Pending op  = self.pending;
	bool has_op = op != Pending.NONE;
	if ((key == '~' || key == 'u' || key == 'U') && !has_op)
	{
		Pending case_op = key == '~' ? Pending.ROT13 : (key == 'u' ? Pending.LOWER : Pending.UPPER);
		if (self.mode == Mode.VISUAL || self.mode == Mode.VISUAL_LINE)
		{
			self.count = 0;
			return visual_operator(self, table, history, cursor, anchor, case_op, now);
		}
		self.pending = case_op;
		self.pending_count = raw > 0 ? raw : 1;
		self.count = 0;
		return false;
	}
	if (key == 'g')
	{
		Motion motion = raw > 0
			? motion_goto_count_line(table, raw)
			: motion_at(line_first_nonblank(table, 0), true, false);
		if (has_op) return self.apply_pending_motion(table, history, cursor, anchor, motion, op, now);
		self.count = 0;
		return self.execute_motion(table, history, cursor, anchor, motion, now);
	}
	if (key == 'e' || key == 'E')
	{
		int count = raw > 0 ? raw : 1;
		if (has_op) count *= self.pending_count > 0 ? self.pending_count : 1;
		usz target    = motion_word_end_back(table, *cursor, count, key == 'E');
		Motion motion = motion_at(target, false, true);
		if (has_op) return self.apply_pending_motion(table, history, cursor, anchor, motion, op, now);
		self.count = 0;
		return self.execute_motion(table, history, cursor, anchor, motion, now);
	}
	if (key == 'v' && !has_op && self.mode == Mode.NORMAL)
	{
		self.count = 0;
		self.register_name = 0;
		self.register_armed = false;
		(void)self.enter_last_visual(table, cursor, anchor);
		return false;
	}
	self.cancel_pending_state(cursor, anchor);
	return false;
}

fn bool State.handle_pending(
	&self,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	KeyEvent event,
	double now
)
{
	int key = event.codepoint;
	if (key == pending_double_char(self.pending))
	{
		int total = self.pending_count > 0 ? self.pending_count : 1;
		int raw   = self.take_count_raw();
		if (raw > 0) total *= raw;
		Pending op = self.pending;
		self.pending = Pending.NONE;
		self.pending_count = 0;
		self.count = 0;
		usz line     = table.line_of(*cursor);
		usz last     = table.line_count() > 0 ? table.line_count() - 1 : 0;
		usz end_line = line + (usz)(total > 1 ? total - 1 : 0);
		if (end_line > last) end_line = last;
		Range range = linewise_range_for_lines(table, line, end_line);
		if (!range.valid)
		{
			self.register_name = 0;
			self.register_armed = false;
			return false;
		}
		return apply_operator(self, table, history, cursor, anchor, op, range, now);
	}
	if (key == 'i' || key == 'a')
	{
		self.awaiting = AwaitKind.TEXT_OBJECT;
		self.text_object_around = key == 'a';
		return false;
	}
	if (key == 'f' || key == 'F' || key == 't' || key == 'T')
	{
		self.awaiting = key == 'f'
			? AwaitKind.FIND_FORWARD
			: (key == 'F' ? AwaitKind.FIND_BACKWARD : (key == 't' ? AwaitKind.TILL_FORWARD : AwaitKind.TILL_BACKWARD));
		int raw = self.take_count_raw();
		self.await_count = raw > 0 ? raw : 1;
		return false;
	}
	if (key == ';' || key == ',')
	{
		int raw = self.take_count_raw();
		return self.repeat_find_motion(table, history, cursor, anchor, key == ';', raw, now);
	}
	if (key == 'g')
	{
		self.pending_g = true;
		return false;
	}
	if (key == '%')
	{
		int raw       = self.take_count_raw();
		Motion motion = raw > 0 ? motion_percent_line(table, raw) : motion_matching_bracket(table, *cursor);
		return self.apply_pending_motion(table, history, cursor, anchor, motion, self.pending, now);
	}
	if (is_motion_key(key))
	{
		int raw    = self.take_count_raw();
		int base   = self.pending_count > 0 ? self.pending_count : 1;
		int total  = raw > 0 ? base * raw : base;
		Pending op = self.pending;
		Motion motion;
		if (key == 'G')
		{
			motion = motion_for_key(self, table, *cursor, key, raw);
		}
		else if (op == Pending.CHANGE && (key == 'w' || key == 'W') && !is_space_at(table, *cursor))
		{
			usz target = motion_word_end(table, *cursor, total, key == 'W');
			motion = motion_at(target, false, true);
		}
		else
		{
			motion = motion_for_key(self, table, *cursor, key, total);
		}
		return self.apply_pending_motion(table, history, cursor, anchor, motion, op, now);
	}
	self.cancel_pending_state(cursor, anchor);
	return false;
}

fn bool State.handle_visual(
	&self,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	KeyEvent event,
	double now
)
{
	int key = event.codepoint;
	if (key == 'v')
	{
		return visual_escape(self, table, cursor, anchor, self.mode == Mode.VISUAL ? Mode.NORMAL : Mode.VISUAL);
	}
	if (key == 'V')
	{
		return visual_escape(
			self,
			table,
			cursor,
			anchor,
			self.mode == Mode.VISUAL_LINE ? Mode.NORMAL : Mode.VISUAL_LINE
		);
	}
	if (key == 'o')
	{
		usz tmp = *cursor;
		*cursor = *anchor;
		*anchor = tmp;
		return false;
	}
	if (key == 'd' || key == 'x') return visual_operator(self, table, history, cursor, anchor, Pending.DELETE, now);
	if (key == 'c') return visual_operator(self, table, history, cursor, anchor, Pending.CHANGE, now);
	if (key == 'y') return visual_operator(self, table, history, cursor, anchor, Pending.YANK, now);
	if (key == 'p' || key == 'P') return visual_paste(self, table, history, cursor, anchor, now);
	if (key == '>') return visual_operator(self, table, history, cursor, anchor, Pending.INDENT, now);
	if (key == '<') return visual_operator(self, table, history, cursor, anchor, Pending.DEDENT, now);
	if (key == '~') return visual_operator(self, table, history, cursor, anchor, Pending.ROT13, now);
	if (key == 'u') return visual_operator(self, table, history, cursor, anchor, Pending.LOWER, now);
	if (key == 'U') return visual_operator(self, table, history, cursor, anchor, Pending.UPPER, now);
	if (key == '"')
	{
		self.awaiting = AwaitKind.REGISTER;
		return false;
	}
	if (key == 'g')
	{
		self.pending_g = true;
		return false;
	}
	if (key == 'i' || key == 'a')
	{
		self.awaiting = AwaitKind.TEXT_OBJECT;
		self.text_object_around = key == 'a';
		return false;
	}
	if (key == 'f' || key == 'F' || key == 't' || key == 'T')
	{
		self.awaiting = key == 'f'
			? AwaitKind.FIND_FORWARD
			: (key == 'F' ? AwaitKind.FIND_BACKWARD : (key == 't' ? AwaitKind.TILL_FORWARD : AwaitKind.TILL_BACKWARD));
		int raw = self.take_count_raw();
		self.await_count = raw > 0 ? raw : 1;
		return false;
	}
	if (key == ';' || key == ',')
	{
		int raw   = self.take_count_raw();
		int count = raw > 0 ? raw : 1;
		if (self.last_find_char == 0)
		{
			self.count = 0;
			return false;
		}
		bool forward  = key == ';' ? self.last_find_forward : !self.last_find_forward;
		Motion motion = motion_find(table, *cursor, self.last_find_char, count, forward, self.last_find_till);
		return self.execute_motion(table, history, cursor, anchor, motion, now);
	}
	if ((key == 'n' || key == 'N') && self.last_search_valid && self.search_pattern.len > 0 && self.search_word_mode)
	{
		int raw      = self.take_count_raw();
		int count    = raw > 0 ? raw : 1;
		bool forward = key == 'n' ? self.search_forward : !self.search_forward;
		usz target;
		if (search_find_word_target(table, *cursor, self.search_pattern, forward, count, &target))
		{
			*cursor = clamp_normal_cursor(table, target);
		}
		self.count = 0;
		self.register_name = 0;
		self.register_armed = false;
		return false;
	}
	if (key == ':' || key == '/' || key == '?' || key == 'n' || key == 'N')
	{
		self.remember_visual(table, *anchor, *cursor);
		self.enter_normal(cursor, anchor);
		if (key == ':')
		{
			self.request = Request.COMMAND;
		}
		else if (key == '/')
		{
			self.request = Request.SEARCH_FORWARD;
		}
		else if (key == '?')
		{
			self.request = Request.SEARCH_BACKWARD;
		}
		else if (key == 'n')
		{
			self.request = Request.SEARCH_NEXT;
		}
		else
		{
			self.request = Request.SEARCH_PREV;
		}
		return false;
	}
	if (key == '*' || key == '#')
	{
		int raw      = self.take_count_raw();
		int count    = raw > 0 ? raw : 1;
		bool forward = key == '*';
		@pool()
		{
			String word = search_word_at(table, *cursor, tmem);
			if (word.len > 0)
			{
				self.set_search_pattern(word, forward, true);
				usz target;
				if (self.search_word_move(table, *cursor, forward, count, &target))
				{
					*cursor = clamp_normal_cursor(table, target);
				}
			}
		};
		self.count = 0;
		return false;
	}
	if (is_motion_key(key) || key == '%')
	{
		int raw = self.take_count_raw();
		Motion motion;
		if (key == '%')
		{
			motion = raw > 0 ? motion_percent_line(table, raw) : motion_matching_bracket(table, *cursor);
		}
		else
		{
			motion = motion_for_key(self, table, *cursor, key, raw);
		}
		return self.execute_motion(table, history, cursor, anchor, motion, now);
	}
	self.count = 0;
	return false;
}

fn bool State.handle_normal(
	&self,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	KeyEvent event,
	double now
)
{
	int key = event.codepoint;
	switch (key)
	{
		case ':':
			self.enter_normal(cursor, anchor);
			self.request = Request.COMMAND;
			return false;
		case '/':
			self.enter_normal(cursor, anchor);
			self.request = Request.SEARCH_FORWARD;
			return false;
		case '?':
			self.enter_normal(cursor, anchor);
			self.request = Request.SEARCH_BACKWARD;
			return false;
		case 'n':
		case 'N':
			if (self.last_search_valid && self.search_pattern.len > 0 && self.search_word_mode)
			{
				int raw      = self.take_count_raw();
				int count    = raw > 0 ? raw : 1;
				bool forward = key == 'n' ? self.search_forward : !self.search_forward;
				usz target;
				if (search_find_word_target(table, *cursor, self.search_pattern, forward, count, &target))
				{
					*cursor = clamp_normal_cursor(table, target);
					*anchor = *cursor;
				}
				self.count = 0;
				self.register_name = 0;
				self.register_armed = false;
				return false;
			}
			self.enter_normal(cursor, anchor);
			self.request = key == 'n' ? Request.SEARCH_NEXT : Request.SEARCH_PREV;
			return false;
		case '*':
		case '#':
			{
				int raw      = self.take_count_raw();
				int count    = raw > 0 ? raw : 1;
				bool forward = key == '*';
				@pool()
				{
					String word = search_word_at(table, *cursor, tmem);
					if (word.len > 0)
					{
						self.set_search_pattern(word, forward, true);
						usz target;
						if (self.search_word_move(table, *cursor, forward, count, &target))
						{
							*cursor = clamp_normal_cursor(table, target);
							*anchor = *cursor;
						}
					}
				};
				self.enter_normal(cursor, anchor);
				return false;
			}
		case 'i':
			{
				int raw = self.take_count_raw();
				self.begin_group(history);
				self.enter_insert(cursor, anchor);
				self.insert_repeat_count = raw > 0 ? raw : 1;
				return false;
			}
		case 'a':
			{
				int raw  = self.take_count_raw();
				usz line = table.line_of(*cursor);
				usz end  = line_break(table, line);
				if (*cursor < end) *cursor = table.next_boundary(*cursor);
				self.begin_group(history);
				self.enter_insert(cursor, anchor);
				self.insert_repeat_count = raw > 0 ? raw : 1;
				return false;
			}
		case 'I':
			{
				int raw = self.take_count_raw();
				*cursor = line_first_nonblank(table, table.line_of(*cursor));
				self.begin_group(history);
				self.enter_insert(cursor, anchor);
				self.insert_repeat_count = raw > 0 ? raw : 1;
				return false;
			}
		case 'A':
			{
				int raw = self.take_count_raw();
				*cursor = line_break(table, table.line_of(*cursor));
				self.begin_group(history);
				self.enter_insert(cursor, anchor);
				self.insert_repeat_count = raw > 0 ? raw : 1;
				return false;
			}
		case 'o':
			{
				int raw   = self.take_count_raw();
				int count = raw > 0 ? raw : 1;
				usz line  = table.line_of(*cursor);
				usz end   = line_break(table, line);
				self.begin_group(history);
				@pool()
				{
					DString out;
					out.init(tmem, (sz)count);
					for (int i = 0; i < count; i++) out.append_char('\n');
					String payload = out.str_view().copy(tmem);
					(void)history.replace(table, end, 0, payload, now);
					out.free();
				};
				*cursor = end + 1;
				if (*cursor > table.length()) *cursor = table.length();
				*anchor = *cursor;
				self.enter_insert(cursor, anchor);
				return true;
			}
		case 'O':
			{
				int raw   = self.take_count_raw();
				int count = raw > 0 ? raw : 1;
				usz line  = table.line_of(*cursor);
				usz start = table.line_start(line);
				self.begin_group(history);
				@pool()
				{
					DString out;
					out.init(tmem, (sz)count);
					for (int i = 0; i < count; i++) out.append_char('\n');
					String payload = out.str_view().copy(tmem);
					(void)history.replace(table, start, 0, payload, now);
					out.free();
				};
				*cursor = start;
				*anchor = *cursor;
				self.enter_insert(cursor, anchor);
				return true;
			}
		case 'v':
			self.enter_visual(Mode.VISUAL, cursor, anchor);
			return false;
		case 'V':
			self.enter_visual(Mode.VISUAL_LINE, cursor, anchor);
			return false;
		case 'g':
			self.pending_g = true;
			return false;
		case 'd':
		case 'c':
		case 'y':
		case '>':
		case '<':
			{
				Pending op = key == 'd'
					? Pending.DELETE
					: (key == 'c'
						? Pending.CHANGE
						: (key == 'y' ? Pending.YANK : (key == '>' ? Pending.INDENT : Pending.DEDENT)));
				self.pending = op;
				self.pending_count = self.count > 0 ? self.count : 1;
				self.count = 0;
				self.awaiting = AwaitKind.NONE;
				return false;
			}
		case 'x':
			return delete_chars(self, table, history, cursor, anchor, self.take_count(), now);
		case 'X':
			return delete_before_chars(self, table, history, cursor, anchor, self.take_count(), now);
		case 's':
			return substitute_chars(self, table, history, cursor, anchor, self.take_count(), now);
		case 'S':
			return change_lines_op(self, table, history, cursor, anchor, self.take_count(), now);
		case 'D':
			return delete_to_eol(self, table, history, cursor, anchor, false, self.take_count(), now);
		case 'C':
			return delete_to_eol(self, table, history, cursor, anchor, true, self.take_count(), now);
		case 'Y':
			return yank_lines_op(self, table, cursor, anchor, self.take_count());
		case 'p':
			return paste_op(self, table, history, cursor, anchor, self.take_count(), false, now);
		case 'P':
			return paste_op(self, table, history, cursor, anchor, self.take_count(), true, now);
		case '~':
			return toggle_case_op(self, table, history, cursor, anchor, self.take_count(), now);
		case 'J':
			return join_lines_op(self, table, history, cursor, anchor, self.take_count(), now);
		case 'r':
			{
				int raw = self.take_count_raw();
				self.await_count = raw > 0 ? raw : 1;
				self.awaiting = AwaitKind.REPLACE_CHAR;
				self.register_name = 0;
				self.register_armed = false;
				return false;
			}
		case 'R':
			self.begin_group(history);
			self.enter_replace(cursor, anchor);
			return false;
		case 'u':
			{
				int count = self.take_count();
				self.register_name = 0;
				self.register_armed = false;
				self.skip_repeat = true;
				return self.undo(table, history, cursor, anchor, count);
			}
		case 'q':
			self.awaiting = AwaitKind.MACRO_RECORD;
			self.count = 0;
			self.register_name = 0;
			self.register_armed = false;
			return false;
		case '@':
			{
				int raw = self.take_count_raw();
				self.await_count = raw > 0 ? raw : 1;
				self.awaiting = AwaitKind.MACRO_PLAY;
				self.register_name = 0;
				self.register_armed = false;
				return false;
			}
		case '"':
			self.awaiting = AwaitKind.REGISTER;
			return false;
		case 'f':
		case 'F':
		case 't':
		case 'T':
			{
				self.awaiting = key == 'f'
					? AwaitKind.FIND_FORWARD
					: (key == 'F'
						? AwaitKind.FIND_BACKWARD
						: (key == 't' ? AwaitKind.TILL_FORWARD : AwaitKind.TILL_BACKWARD));
				int raw = self.take_count_raw();
				self.await_count = raw > 0 ? raw : 1;
				return false;
			}
		case ';':
		case ',':
			{
				int raw   = self.take_count_raw();
				int count = raw > 0 ? raw : 1;
				return self.repeat_find_motion(table, history, cursor, anchor, key == ';', count, now);
			}
		case '%':
			{
				int raw       = self.take_count_raw();
				Motion motion = raw > 0 ? motion_percent_line(table, raw) : motion_matching_bracket(table, *cursor);
				return self.execute_motion(table, history, cursor, anchor, motion, now);
			}
		case 'G':
		case 'h':
		case 'j':
		case 'k':
		case 'l':
		case 'w':
		case 'W':
		case 'b':
		case 'B':
		case 'e':
		case 'E':
		case '0':
		case '^':
		case '$':
			{
				int raw       = self.take_count_raw();
				Motion motion = motion_for_key(self, table, *cursor, key, raw);
				return self.execute_motion(table, history, cursor, anchor, motion, now);
			}
		default:
			self.count = 0;
			self.register_name = 0;
			self.register_armed = false;
			return false;
	}
}

fn bool State.dispatch_event(
	&self,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	KeyEvent event,
	double now
)
{
	if (event.kind == KeyKind.SELECT_ALL_CHAR || event.kind == KeyKind.SELECT_ALL_LINE)
	{
		if (self.mode == Mode.INSERT || self.mode == Mode.REPLACE)
		{
			self.cancel_pending_state(cursor, anchor);
			return false;
		}
		self.cancel_pending_state(cursor, anchor);
		if (self.mode == Mode.NORMAL || self.mode == Mode.VISUAL || self.mode == Mode.VISUAL_LINE)
		{
			Mode target = event.kind == KeyKind.SELECT_ALL_LINE ? Mode.VISUAL_LINE : Mode.VISUAL;
			self.enter_visual(target, cursor, anchor);
		}
		*anchor = 0;
		usz length = table.length();
		*cursor = length > 0 ? clamp_normal_cursor(table, length) : 0;
		return false;
	}
	if (self.mode == Mode.INSERT || self.mode == Mode.REPLACE)
	{
		return insert_handle(self, table, history, cursor, anchor, event, now);
	}
	if (self.awaiting != AwaitKind.NONE)
	{
		return self.handle_await(table, history, cursor, anchor, event, now);
	}
	if (event.kind == KeyKind.ESC)
	{
		if (self.mode == Mode.VISUAL || self.mode == Mode.VISUAL_LINE)
		{
			self.remember_visual(table, *anchor, *cursor);
			self.enter_normal(cursor, anchor);
		}
		else
		{
			self.cancel_pending_state(cursor, anchor);
		}
		return false;
	}
	if (event.kind == KeyKind.CTRL_R && self.mode == Mode.NORMAL)
	{
		if (self.pending != Pending.NONE || self.pending_g)
		{
			self.cancel_pending_state(cursor, anchor);
			return false;
		}
		int count = self.take_count();
		self.register_name = 0;
		self.register_armed = false;
		self.skip_repeat = true;
		return self.redo(table, history, cursor, anchor, count);
	}
	if (self.pending_g)
	{
		return self.handle_g_prefix(table, history, cursor, anchor, event, now);
	}
	if (event.kind == KeyKind.BACKSPACE || event.kind == KeyKind.CTRL_H || event.kind == KeyKind.LEFT
		|| event.kind == KeyKind.RIGHT
		|| event.kind == KeyKind.UP
		|| event.kind == KeyKind.DOWN
		|| event.kind == KeyKind.HOME
		|| event.kind == KeyKind.END)
	{
		if (self.mode != Mode.NORMAL && self.mode != Mode.VISUAL && self.mode != Mode.VISUAL_LINE)
		{
			self.cancel_pending_state(cursor, anchor);
			return false;
		}
		int motion_key        = event.kind == KeyKind.LEFT || event.kind == KeyKind.BACKSPACE
			|| event.kind == KeyKind.CTRL_H
			? 'h'
			: (event.kind == KeyKind.RIGHT
				? 'l'
				: (event.kind == KeyKind.UP
					? 'k'
					: (event.kind == KeyKind.DOWN ? 'j' : (event.kind == KeyKind.HOME ? '0' : '$'))));
		KeyEvent motion_event = { .kind = KeyKind.CHAR, .codepoint = motion_key };
		if (self.pending != Pending.NONE && self.mode == Mode.NORMAL)
		{
			return self.handle_pending(table, history, cursor, anchor, motion_event, now);
		}
		if (self.mode == Mode.VISUAL || self.mode == Mode.VISUAL_LINE)
		{
			return self.handle_visual(table, history, cursor, anchor, motion_event, now);
		}
		return self.handle_normal(table, history, cursor, anchor, motion_event, now);
	}
	if (event.kind != KeyKind.CHAR)
	{
		self.cancel_pending_state(cursor, anchor);
		return false;
	}
	int key = event.codepoint;
	if (key >= '1' && key <= '9')
	{
		self.add_digit(key - '0');
		return false;
	}
	if (key == '0' && self.count > 0)
	{
		self.add_digit(0);
		return false;
	}
	if (self.pending != Pending.NONE && self.mode == Mode.NORMAL)
	{
		return self.handle_pending(table, history, cursor, anchor, event, now);
	}
	if (self.mode == Mode.VISUAL || self.mode == Mode.VISUAL_LINE)
	{
		return self.handle_visual(table, history, cursor, anchor, event, now);
	}
	return self.handle_normal(table, history, cursor, anchor, event, now);
}