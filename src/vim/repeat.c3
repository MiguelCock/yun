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
		self.history_redo_base = 0;
	}
	history.break_coalescing();
}

fn usz State.undo_group_total(&self)
{
	usz total = 0;
	for (sz i = 0; i < self.undo_groups.len(); i++) total += self.undo_groups[i];
	return total;
}

fn usz State.redo_group_total(&self)
{
	usz total = 0;
	for (sz i = 0; i < self.redo_groups.len(); i++) total += self.redo_groups[i];
	return total;
}

fn sz State.begin_external_history_edit(&self, History* history)
{
	history.break_coalescing();
	return history.index;
}

fn void State.record_external_history_edit(&self, History* history, sz start_index)
{
	if (history.index <= start_index) return;
	if (self.group_open)
	{
		sz prior = start_index - self.group_start_index;
		if (prior > 0) self.undo_groups.push((usz)prior);
		self.group_open = false;
		self.group_start_index = 0;
	}
	usz count = (usz)(history.index - start_index);
	self.undo_groups.push(count);
	self.redo_groups.clear();
	self.history_redo_base = 0;
	history.break_coalescing();
	if (self.mode == Mode.INSERT || self.mode == Mode.REPLACE)
	{
		self.begin_group(history);
	}
}

fn void State.end_external_history_edit(&self, History* history, sz start_index)
{
	self.record_external_history_edit(history, start_index);
}

fn bool State.undo(&self, PieceTable* table, History* history, usz* cursor, usz* anchor, int count)
{
	if (count < 1) count = 1;
	bool changed = false;
	int groups   = 0;
	while (groups < count)
	{
		usz entries     = 0;
		sz open_entries = 0;
		if (self.group_open && history.index > self.group_start_index)
		{
			open_entries = history.index - self.group_start_index;
		}
		sz expected = self.history_base + (sz)self.undo_group_total() + open_entries;
		if (self.table_identity != 0 && history.index > expected)
		{
			entries = (usz)(history.index - expected);
			self.redo_groups.clear();
			self.history_redo_base = 0;
		}
		else if (self.undo_groups.len() > 0)
		{
			entries = self.undo_groups[self.undo_groups.len() - 1];
			(void)self.undo_groups.pop();
		}
		else if (history.can_undo())
		{
			entries = 1;
			if (history.index <= self.history_base && self.history_base > 0)
			{
				self.history_base--;
			}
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
		sz pending  = history.commands.len() - history.index;
		if (self.redo_groups.len() > 0)
		{
			entries = self.redo_groups[self.redo_groups.len() - 1];
			(void)self.redo_groups.pop();
		}
		else if (history.can_redo())
		{
			entries = 1;
			if (pending <= self.history_redo_base && self.history_redo_base > 0)
			{
				self.history_redo_base--;
			}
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

fn bool State.external_undo(&self, PieceTable* table, History* history, usz* cursor, usz* anchor)
{
	Mode mode = self.mode;
	if (!history.can_undo()) return false;
	if (self.group_open) self.end_group(history);
	if (mode == Mode.INSERT || mode == Mode.REPLACE)
	{
		self.capture_cancel();
		self.clear_insert_session();
		self.clear_replace_edits();
	}
	sz expected = self.history_base + (sz)self.undo_group_total();
	if (self.table_identity != 0 && history.index > expected)
	{
		self.redo_groups.clear();
		self.history_redo_base = 0;
	}
	else if (self.undo_groups.len() > 0)
	{
		sz top = self.undo_groups.len() - 1;
		if (self.undo_groups[top] > 1)
		{
			self.undo_groups[top] = self.undo_groups[top] - 1;
		}
		else
		{
			(void)self.undo_groups.pop();
		}
	}
	else if (history.index <= self.history_base && self.history_base > 0)
	{
		self.history_base--;
	}
	if (!history.undo(table, cursor)) return false;
	self.redo_groups.push(1);
	history.break_coalescing();
	*anchor = *cursor;
	if (mode == Mode.INSERT || mode == Mode.REPLACE)
	{
		self.begin_group(history);
		KeyEvent entry = { .kind = KeyKind.CHAR, .codepoint = mode == Mode.INSERT ? 'i' : 'R' };
		self.capture_start(entry);
	}
	return true;
}

fn bool State.external_redo(&self, PieceTable* table, History* history, usz* cursor, usz* anchor)
{
	Mode mode = self.mode;
	if (!history.can_redo()) return false;
	if (self.group_open) self.end_group(history);
	if (mode == Mode.INSERT || mode == Mode.REPLACE)
	{
		self.capture_cancel();
		self.clear_insert_session();
		self.clear_replace_edits();
	}
	sz pending  = history.commands.len() - history.index;
	sz expected = self.history_redo_base + (sz)self.redo_group_total();
	if (pending <= expected && self.redo_groups.len() > 0)
	{
		sz top = self.redo_groups.len() - 1;
		if (self.redo_groups[top] > 1)
		{
			self.redo_groups[top] = self.redo_groups[top] - 1;
		}
		else
		{
			(void)self.redo_groups.pop();
		}
	}
	else if (pending <= self.history_redo_base && self.history_redo_base > 0)
	{
		self.history_redo_base--;
	}
	if (!history.redo(table, cursor)) return false;
	self.undo_groups.push(1);
	history.break_coalescing();
	*anchor = *cursor;
	if (mode == Mode.INSERT || mode == Mode.REPLACE)
	{
		self.begin_group(history);
		KeyEvent entry = { .kind = KeyKind.CHAR, .codepoint = mode == Mode.INSERT ? 'i' : 'R' };
		self.capture_start(entry);
	}
	return true;
}

fn bool State.insert_undo_redo(&self, PieceTable* table, History* history, usz* cursor, usz* anchor, bool redo)
{
	Mode mode = self.mode;
	if (mode != Mode.INSERT && mode != Mode.REPLACE) return false;
	if (redo)
	{
		if (!history.can_redo()) return false;
	}
	else
	{
		if (!history.can_undo()) return false;
	}
	if (self.group_open) self.end_group(history);
	self.capture_cancel();
	self.clear_insert_session();
	self.clear_replace_edits();
	bool changed = redo ? self.redo(table, history, cursor, anchor, 1) : self.undo(table, history, cursor, anchor, 1);
	if (!changed) return false;
	self.begin_group(history);
	if (mode == Mode.INSERT)
	{
		self.enter_insert(cursor, anchor);
	}
	else
	{
		self.enter_replace(cursor, anchor);
	}
	KeyEvent entry = { .kind = KeyKind.CHAR, .codepoint = mode == Mode.INSERT ? 'i' : 'R' };
	self.capture_start(entry);
	return true;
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