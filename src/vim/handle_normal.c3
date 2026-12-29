module yun::vim;

import yun::text;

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