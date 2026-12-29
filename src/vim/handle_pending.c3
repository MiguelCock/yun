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