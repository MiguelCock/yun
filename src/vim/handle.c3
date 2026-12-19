module yun::vim;

import yun::text;

fn bool State.handle(&self, PieceTable* table, History* history, usz* cursor, usz* anchor, int key, double now)
{
	if (key == 27)
	{
		if (self.mode == Mode.INSERT && *cursor > 0)
		{
			usz line = table.line_of(*cursor);
			if (*cursor > table.line_start(line)) *cursor = table.prev_boundary(*cursor - 1);
		}
		self.enter_normal(cursor, anchor);
		return false;
	}
	if (self.mode == Mode.INSERT) return false;

	if (self.pending != Pending.NONE)
	{
		bool linewise = key == 'd' && self.pending == Pending.DELETE;
		bool change   = key == 'c' && self.pending == Pending.CHANGE;
		bool yank     = key == 'y' && self.pending == Pending.YANK;
		if (linewise || change || yank)
		{
			int count = self.take_count();
			self.pending = Pending.NONE;
			if (yank)
			{
				yank_lines(self, table, *cursor, count);
				return false;
			}
			bool changed = delete_lines(self, table, history, cursor, anchor, count, now);
			if (change)
			{
				self.enter_insert(cursor, anchor);
			}
			else
			{
				self.enter_normal(cursor, anchor);
			}
			return changed;
		}
		self.pending = Pending.NONE;
		self.count = 0;
		return false;
	}

	if (self.pending_g)
	{
		self.pending_g = false;
		if (key == 'g')
		{
			int count = self.count > 0 ? self.count : 1;
			self.count = 0;
			*cursor = motion_goto_line(table, count - 1);
			if (self.mode != Mode.VISUAL) *anchor = *cursor;
			return false;
		}
		self.count = 0;
		return false;
	}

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

	if (key == 'G')
	{
		int count = self.count;
		self.count = 0;
		*cursor = motion_goto_line(table, count > 0 ? count - 1 : (int)table.line_count() - 1);
		if (self.mode != Mode.VISUAL) *anchor = *cursor;
		return false;
	}

	if (self.mode == Mode.VISUAL)
	{
		switch (key)
		{
			case 'v':
				self.enter_normal(cursor, anchor);
				return false;
			case 'd':
			case 'x':
				return visual_delete(self, table, history, cursor, anchor, false, now);
			case 'c':
				return visual_delete(self, table, history, cursor, anchor, true, now);
			case 'y':
				{
					usz start;
					usz end;
					visual_range(table, *anchor, *cursor, &start, &end);
					if (end > start)
					{
						@pool()
						{
							String text = table.slice(start, end - start, tmem);
							self.set_register(text, false);
						};
					}
					*cursor = start;
					self.enter_normal(cursor, anchor);
					return false;
				}
			default:
				break;
		}
	}

	switch (key)
	{
		case ':':
			self.request = Request.COMMAND;
			return false;
		case '/':
			self.request = Request.SEARCH_FORWARD;
			return false;
		case '?':
			self.request = Request.SEARCH_BACKWARD;
			return false;
		case 'n':
			self.request = Request.SEARCH_NEXT;
			return false;
		case 'N':
			self.request = Request.SEARCH_PREV;
			return false;
		case 'i':
			self.enter_insert(cursor, anchor);
			return false;
		case 'a':
			{
				usz line = table.line_of(*cursor);
				usz end  = line_break(table, line);
				if (*cursor < end) *cursor = table.next_boundary(*cursor);
				self.enter_insert(cursor, anchor);
				return false;
			}
		case 'I':
			*cursor = table.line_start(table.line_of(*cursor));
			self.enter_insert(cursor, anchor);
			return false;
		case 'A':
			*cursor = line_break(table, table.line_of(*cursor));
			self.enter_insert(cursor, anchor);
			return false;
		case 'o':
			{
				usz line = table.line_of(*cursor);
				usz end  = line_break(table, line);
				(void)history.replace(table, end, 0, "\n", now);
				*cursor = end + 1;
				self.enter_insert(cursor, anchor);
				return true;
			}
		case 'O':
			{
				usz line  = table.line_of(*cursor);
				usz start = table.line_start(line);
				(void)history.replace(table, start, 0, "\n", now);
				*cursor = start;
				self.enter_insert(cursor, anchor);
				return true;
			}
		case 'v':
			self.mode = Mode.VISUAL;
			*anchor = *cursor;
			self.pending = Pending.NONE;
			self.count = 0;
			return false;
		case 'g':
			self.pending_g = true;
			return false;
		case 'd':
			self.pending = Pending.DELETE;
			return false;
		case 'c':
			self.pending = Pending.CHANGE;
			return false;
		case 'y':
			self.pending = Pending.YANK;
			return false;
		case 'x':
			return delete_chars(self, table, history, cursor, anchor, self.take_count(), now);
		case 'p':
			return paste_register(self, table, history, cursor, anchor, self.take_count(), false, now);
		case 'P':
			return paste_register(self, table, history, cursor, anchor, self.take_count(), true, now);
		case 'u':
			{
				int count    = self.take_count();
				bool changed = false;
				for (int i = 0; i < count; i++)
				{
					if (!history.undo(table, cursor)) break;
					changed = true;
				}
				*anchor = *cursor;
				return changed;
			}
		case 18:
			{
				int count    = self.take_count();
				bool changed = false;
				for (int i = 0; i < count; i++)
				{
					if (!history.redo(table, cursor)) break;
					changed = true;
				}
				*anchor = *cursor;
				return changed;
			}
		default:
			break;
	}

	if (handle_motion(self, table, key, cursor, anchor)) return false;
	self.count = 0;
	return false;
}