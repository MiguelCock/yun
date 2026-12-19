module yun::vim;

import yun::text;

fn void State.begin_group(&self, History* history)
{
	if (self.group_open) return;
	history.break_coalescing();
	self.group_open = true;
	self.group_start_index = history.index;
}

fn void State.end_group(&self, History* history)
{
	if (!self.group_open) return;
	self.group_open = false;
	if (history.index > self.group_start_index)
	{
		usz count = (usz)(history.index - self.group_start_index);
		self.undo_groups.push(count);
		self.redo_groups.clear();
	}
	history.break_coalescing();
}

fn bool State.undo(&self, PieceTable* table, History* history, usz* cursor, usz* anchor, int count)
{
	if (count < 1) count = 1;
	bool changed = false;
	int groups   = 0;
	while (groups < count)
	{
		usz entries = 0;
		if (self.undo_groups.len() > 0)
		{
			entries = self.undo_groups[self.undo_groups.len() - 1];
			(void)self.undo_groups.pop();
		}
		else if (history.can_undo())
		{
			entries = 1;
		}
		else
		{
			break;
		}
		bool did_any = false;
		for (usz i = 0; i < entries; i++)
		{
			if (!history.undo(table, cursor)) break;
			did_any = true;
		}
		if (did_any)
		{
			self.redo_groups.push(entries);
			changed = true;
		}
		groups++;
	}
	if (changed)
	{
		history.break_coalescing();
		self.enter_normal(cursor, anchor);
	}
	return changed;
}

fn bool State.redo(&self, PieceTable* table, History* history, usz* cursor, usz* anchor, int count)
{
	if (count < 1) count = 1;
	bool changed = false;
	int groups   = 0;
	while (groups < count)
	{
		usz entries = 0;
		if (self.redo_groups.len() > 0)
		{
			entries = self.redo_groups[self.redo_groups.len() - 1];
			(void)self.redo_groups.pop();
		}
		else if (history.can_redo())
		{
			entries = 1;
		}
		else
		{
			break;
		}
		bool did_any = false;
		for (usz i = 0; i < entries; i++)
		{
			if (!history.redo(table, cursor)) break;
			did_any = true;
		}
		if (did_any)
		{
			self.undo_groups.push(entries);
			changed = true;
		}
		groups++;
	}
	if (changed)
	{
		history.break_coalescing();
		self.enter_normal(cursor, anchor);
	}
	return changed;
}

fn bool State.insert_undo_redo(&self, PieceTable* table, History* history, usz* cursor, usz* anchor, bool redo)
{
	Mode mode = self.mode;
	if (mode != Mode.INSERT && mode != Mode.REPLACE) return false;
	if (self.group_open) self.end_group(history);
	self.capture_cancel();
	self.clear_insert_session();
	self.clear_replace_edits();
	bool changed = redo ? self.redo(table, history, cursor, anchor, 1) : self.undo(table, history, cursor, anchor, 1);
	if (changed)
	{
		self.begin_group(history);
		if (mode == Mode.INSERT)
		{
			self.enter_insert(cursor, anchor);
		}
		else
		{
			self.enter_replace(cursor, anchor);
		}
	}
	return changed;
}

fn void State.capture_start(&self, KeyEvent event)
{
	self.capture.clear();
	self.capture_active = true;
	self.capture_changed = false;
	self.capture_repeatable = true;
	self.capture.push(event);
}

fn void State.capture_append(&self, KeyEvent event)
{
	if (self.capture_active) self.capture.push(event);
}

fn void State.capture_cancel(&self)
{
	self.capture.clear();
	self.capture_active = false;
	self.capture_changed = false;
	self.capture_repeatable = false;
}

fn void State.capture_finish_if_idle(&self)
{
	if (!self.capture_active) return;
	if (!self.is_idle_normal()) return;
	if (self.capture_changed && self.capture_repeatable && self.capture.len() > 0)
	{
		self.repeat_events.clear();
		for (sz i = 0; i < self.capture.len(); i++)
		{
			self.repeat_events.push(self.capture[i]);
		}
		self.repeat_valid = true;
	}
	self.capture.clear();
	self.capture_active = false;
	self.capture_changed = false;
	self.capture_repeatable = false;
}

fn bool State.replay_dot(
	&self,
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	int override_count,
	double now
)
{
	if (!self.repeat_valid || self.repeat_events.len() == 0) return false;
	self.replay_depth++;
	bool changed = false;
	if (override_count > 0)
	{
		char[16] digits;
		int digit_len = 0;
		sz value      = (sz)override_count;
		char[16] reverse;
		int count     = 0;
		while (value > 0 && count < 16)
		{
			reverse[count] = (char)('0' + (int)(value % 10));
			value /= 10;
			count++;
		}
		for (int i = count - 1; i >= 0; i--)
		{
			digits[digit_len] = reverse[i];
			digit_len++;
		}
		for (int i = 0; i < digit_len; i++)
		{
			KeyEvent digit_event = { .kind = KeyKind.CHAR, .codepoint = (int)digits[i] };
			(void)self.dispatch_event_step(table, history, cursor, anchor, digit_event, now);
		}
	}
	sz start = 0;
	if (override_count > 0)
	{
		while (start < self.repeat_events.len())
		{
			KeyEvent ev = self.repeat_events[start];
			if (ev.kind != KeyKind.CHAR || ev.codepoint < '0' || ev.codepoint > '9') break;
			start++;
		}
	}
	for (sz i = start; i < self.repeat_events.len(); i++)
	{
		KeyEvent ev = self.repeat_events[i];
		if (self.dispatch_event_step(table, history, cursor, anchor, ev, now))
		{
			changed = true;
		}
	}
	self.replay_depth--;
	self.skip_repeat = true;
	self.capture_cancel();
	return changed;
}

fn bool State.play_macro(&self, int index, PieceTable* table, History* history, usz* cursor, usz* anchor, double now)
{
	if (index < 0 || index >= 26) return false;
	if (!self.macros[index].valid || self.macros[index].events.len() == 0) return false;
	if (self.replay_depth >= MAX_MACRO_DEPTH) return false;
	self.replay_depth++;
	bool changed = false;
	for (sz i = 0; i < self.macros[index].events.len(); i++)
	{
		KeyEvent ev = self.macros[index].events[i];
		if (self.dispatch_event_step(table, history, cursor, anchor, ev, now))
		{
			changed = true;
		}
	}
	self.replay_depth--;
	self.skip_repeat = true;
	return changed;
}