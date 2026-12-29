module yun::vim;

import yun::text;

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