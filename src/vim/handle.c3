module yun::vim;

import yun::text;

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