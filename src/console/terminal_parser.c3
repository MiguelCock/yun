module yun::console;

fn int term_param(int[] params, int count, int index, int fallback)
{
	if (index >= count) return fallback;
	return params[index] > 0 ? params[index] : fallback;
}

fn int term_parse_params(String seq, int[] params, int max, bool* private)
{
	*private = false;
	int count    = 0;
	int value    = 0;
	bool has_val = false;
	for (usz i = 0; i < seq.len; i++)
	{
		char c = seq[i];
		if (c == '?' || c == '>' || c == '<' || c == '=' || c == '!')
		{
			*private = true;
			continue;
		}
		if (c >= '0' && c <= '9')
		{
			value = value * 10 + (int)(c - '0');
			if (value > 99999) value = 99999;
			has_val = true;
		}
		else if (c == ';' || c == ':')
		{
			if (count < max)
			{
				params[count] = has_val ? value : 0;
				count++;
			}
			value = 0;
			has_val = false;
		}
	}
	if (has_val && count < max)
	{
		params[count] = value;
		count++;
	}
	return count;
}

fn void ConsoleTerminal.handle_csi(&self, char final, String seq)
{
	int[16] params;
	bool private;
	int count = term_parse_params(seq, params[0:16], 16, &private);
	int n     = term_param(params[0:16], count, 0, 1);

	if (private)
	{
		if (final == 'h' || final == 'l')
		{
			bool enable = final == 'h';
			for (int i = 0; i < count; i++)
			{
				int mode = params[i];
				if (mode == 25)
				{
					self.cursor_visible = enable;
				}
				else if (mode == 7)
				{
					self.wrap_enabled = enable;
					if (!enable) self.wrap_pending = false;
				}
				else if (mode == 1)
				{
					self.application_cursor = enable;
				}
				else if (mode == 6)
				{
					self.origin_mode = enable;
				}
				else if (mode == 2004)
				{
					self.bracketed_paste = enable;
				}
				else if (mode == 47 || mode == 1047 || mode == 1049)
				{
					if (mode == 1049 && enable) self.save_cursor();
					if (enable)
					{
						self.enter_alt();
					}
					else
					{
						self.exit_alt();
						if (mode == 1049 && !enable) self.restore_cursor();
					}
				}
				else if (mode == 1048)
				{
					if (enable)
					{
						self.save_cursor();
					}
					else
					{
						self.restore_cursor();
					}
				}
			}
		}
		else if (final == 'c')
		{
			if (seq.len > 0 && seq[0] == '>')
			{
				self.queue_response("\x1b[>0;1;0c");
			}
			else
			{
				self.queue_response("\x1b[?1;2c");
			}
		}
		else if (final == 'n')
		{
			self.queue_response("\x1b[0n");
		}
		return;
	}

	bool preserve_wrap = final == 'm' || final == 's' || final == 'u' || final == 'c' || final == 'n' || final == 't'
		|| final == 'q'
		|| final == 'g'
		|| final == 'b';

	switch (final)
	{
		case 'A':
			self.cursor_y -= n;
			if (self.cursor_y < 0) self.cursor_y = 0;
		case 'B':
			self.cursor_y += n;
			if (self.cursor_y >= self.rows) self.cursor_y = self.rows - 1;
		case 'C':
			self.cursor_x += n;
			if (self.cursor_x >= self.cols) self.cursor_x = self.cols - 1;
		case 'D':
			self.cursor_x -= n;
			if (self.cursor_x < 0) self.cursor_x = 0;
		case 'E':
			self.cursor_y += n;
			if (self.cursor_y >= self.rows) self.cursor_y = self.rows - 1;
			self.cursor_x = 0;
		case 'F':
			self.cursor_y -= n;
			if (self.cursor_y < 0) self.cursor_y = 0;
			self.cursor_x = 0;
		case 'G':
		case '`':
			self.cursor_x = term_param(params[0:16], count, 0, 1) - 1;
			if (self.cursor_x < 0) self.cursor_x = 0;
			if (self.cursor_x >= self.cols) self.cursor_x = self.cols - 1;
		case 'd':
			self.cursor_y = term_param(params[0:16], count, 0, 1) - 1;
			if (self.cursor_y < 0) self.cursor_y = 0;
			if (self.cursor_y >= self.rows) self.cursor_y = self.rows - 1;
		case 'a':
			self.cursor_x += n;
			if (self.cursor_x >= self.cols) self.cursor_x = self.cols - 1;
		case 'e':
			self.cursor_y += n;
			if (self.cursor_y >= self.rows) self.cursor_y = self.rows - 1;
		case 'H':
		case 'f':
			{
				int row = term_param(params[0:16], count, 0, 1) - 1;
				int col = term_param(params[0:16], count, 1, 1) - 1;
				if (self.origin_mode)
				{
					row += self.scroll_top;
					col = col;
				}
				self.cursor_y = row;
				self.cursor_x = col;
				if (self.cursor_y < 0) self.cursor_y = 0;
				if (self.cursor_y >= self.rows) self.cursor_y = self.rows - 1;
				if (self.cursor_x < 0) self.cursor_x = 0;
				if (self.cursor_x >= self.cols) self.cursor_x = self.cols - 1;
			}
		case 'I':
			{
				int next = (self.cursor_x / 8 + n) * 8;
				if (next >= self.cols) next = self.cols - 1;
				self.cursor_x = next;
			}
		case 'Z':
			{
				int prev = (self.cursor_x / 8 - n) * 8;
				if (prev < 0) prev = 0;
				self.cursor_x = prev;
			}
		case 'J':
			{
				int mode = term_param(params[0:16], count, 0, 0);
				self.erase_display(mode);
			}
		case 'K':
			self.erase_in_line(term_param(params[0:16], count, 0, 0));
		case 'L':
			self.insert_lines(n);
		case 'M':
			self.delete_lines(n);
		case 'P':
			self.delete_chars(n);
		case '@':
			self.insert_chars(n);
		case 'X':
			self.erase_chars(n);
		case 'S':
			self.scroll_up_region(self.scroll_top, self.scroll_bottom, n, true);
		case 'T':
			self.scroll_down_region(self.scroll_top, self.scroll_bottom, n);
		case 'r':
			{
				if (count == 0)
				{
					self.scroll_top = 0;
					self.scroll_bottom = self.rows - 1;
				}
				else
				{
					self.scroll_top = term_param(params[0:16], count, 0, 1) - 1;
					self.scroll_bottom = term_param(params[0:16], count, 1, self.rows) - 1;
				}
				if (self.scroll_top < 0) self.scroll_top = 0;
				if (self.scroll_top >= self.rows) self.scroll_top = self.rows - 1;
				if (self.scroll_bottom >= self.rows) self.scroll_bottom = self.rows - 1;
				if (self.scroll_bottom < self.scroll_top) self.scroll_bottom = self.scroll_top;
				self.cursor_x = 0;
				self.cursor_y = self.origin_mode ? self.scroll_top : 0;
			}
		case 'm':
			self.sgr(seq);
		case 's':
			self.save_cursor();
		case 'u':
			self.restore_cursor();
		case 'b':
			{
				if (self.last_codepoint != 0)
				{
					int repeat = n;
					if (repeat > 4096) repeat = 4096;
					for (int i = 0; i < repeat; i++) self.put(self.last_codepoint);
				}
			}
		case 'c':
			self.queue_response("\x1b[?1;2c");
		case 'n':
			{
				if (count > 0 && params[0] == 6)
				{
					self.queue_response(
						string::format(tmem, "\x1b[%d;%dR", (long)(self.cursor_y + 1), (long)(self.cursor_x + 1))
					);
				}
				else if (count > 0 && params[0] == 5)
				{
					self.queue_response("\x1b[0n");
				}
			}
		case 't':
		case 'q':
		case 'g':
			break;
	}
	if (!preserve_wrap) self.wrap_pending = false;
}

fn bool term_is_csi_final(char c)
{
	return c >= 0x40 && c <= 0x7E;
}

fn void ConsoleTerminal.feed_byte(&self, int b)
{
	if (b == 0x1B)
	{
		self.parser = 1;
		self.utf8_need = 0;
		return;
	}
	if (b == '\r')
	{
		self.cursor_x = 0;
		self.wrap_pending = false;
		self.utf8_need = 0;
		return;
	}
	if (b == '\n' || b == 0x0B || b == 0x0C)
	{
		self.linefeed();
		self.utf8_need = 0;
		return;
	}
	if (b == '\b')
	{
		if (self.cursor_x > 0) self.cursor_x--;
		self.wrap_pending = false;
		self.utf8_need = 0;
		return;
	}
	if (b == '\t')
	{
		int next = (self.cursor_x / 8 + 1) * 8;
		if (next >= self.cols) next = self.cols - 1;
		self.cursor_x = next;
		self.wrap_pending = false;
		self.utf8_need = 0;
		return;
	}
	if (b < 0x20 || b == 0x7F)
	{
		self.utf8_need = 0;
		return;
	}
	if (self.utf8_need > 0)
	{
		if ((b & 0xC0) == 0x80)
		{
			self.utf8_codepoint = (self.utf8_codepoint << 6) | (b & 0x3F);
			self.utf8_need--;
			if (self.utf8_need == 0)
			{
				int cp = self.utf8_codepoint;
				if (cp >= self.utf8_min && !(cp >= 0xD800 && cp <= 0xDFFF) && cp >= 0 && cp <= 0x10FFFF)
				{
					self.put(cp);
				}
			}
			return;
		}
		self.utf8_need = 0;
	}
	if (b < 0x80)
	{
		self.put(b);
		return;
	}
	if (b >= 0xC2 && b <= 0xDF)
	{
		self.utf8_codepoint = b & 0x1F;
		self.utf8_need = 1;
		self.utf8_min = 0x80;
	}
	else if (b >= 0xE0 && b <= 0xEF)
	{
		self.utf8_codepoint = b & 0x0F;
		self.utf8_need = 2;
		self.utf8_min = 0x800;
	}
	else if (b >= 0xF0 && b <= 0xF4)
	{
		self.utf8_codepoint = b & 0x07;
		self.utf8_need = 3;
		self.utf8_min = 0x10000;
	}
	else
	{
		self.utf8_need = 0;
	}
}

fn void ConsoleTerminal.feed(&self, String data)
{
	if (data.len > 0) self.revision++;
	for (usz i = 0; i < data.len; i++)
	{
		int b = (int)data[i] & 0xFF;
		if (self.parser == 0)
		{
			self.feed_byte(b);
			continue;
		}
		if (self.parser == 1)
		{
			self.parser = 0;
			if (b == '[')
			{
				self.parser = 2;
				self.seq_len = 0;
			}
			else if (b == ']')
			{
				self.parser = 3;
				self.osc_len = 0;
				self.osc_truncated = false;
			}
			else if (b == 'P' || b == '_' || b == '^' || b == 'X')
			{
				self.parser = 6;
			}
			else if (b == '(' || b == ')' || b == '*' || b == '+' || b == '#' || b == '%')
			{
				self.parser = 5;
			}
			else if (b == '7')
			{
				self.save_cursor();
			}
			else if (b == '8')
			{
				self.restore_cursor();
			}
			else if (b == 'D')
			{
				self.linefeed();
			}
			else if (b == 'M')
			{
				if (self.cursor_y == self.scroll_top)
				{
					self.scroll_down_region(self.scroll_top, self.scroll_bottom, 1);
				}
				else if (self.cursor_y > 0)
				{
					self.cursor_y--;
				}
			}
			else if (b == 'E')
			{
				self.cursor_x = 0;
				self.linefeed();
			}
			else if (b == 'c')
			{
				self.hard_reset();
			}
			else if (b == 0x1B)
			{
				self.parser = 1;
			}
			continue;
		}
		if (self.parser == 5)
		{
			self.parser = 0;
			continue;
		}
		if (self.parser == 6)
		{
			if (b == 0x1B)
			{
				self.parser = 7;
			}
			continue;
		}
		if (self.parser == 7)
		{
			if (b == '\\')
			{
				self.parser = 0;
			}
			else if (b != 0x1B)
			{
				self.parser = 6;
			}
			continue;
		}
		if (self.parser == 2)
		{
			if (b == 0x1B)
			{
				self.parser = 1;
				self.seq_len = 0;
			}
			else if (term_is_csi_final((char)b))
			{
				self.handle_csi((char)b, (String)self.seq[0:self.seq_len]);
				self.parser = 0;
				self.seq_len = 0;
			}
			else if (self.seq_len < TERM_SEQ_MAX - 1)
			{
				self.seq[self.seq_len] = (char)b;
				self.seq_len++;
			}
			continue;
		}
		if (self.parser == 3)
		{
			if (b == 7)
			{
				if (!self.osc_truncated) self.handle_osc((String)self.osc[0:self.osc_len]);
				self.parser = 0;
				self.osc_len = 0;
				self.osc_truncated = false;
			}
			else if (b == 0x1B)
			{
				self.parser = 4;
			}
			else if (b >= 0x20 || b == '\t')
			{
				if (self.osc_len < TERM_OSC_MAX - 1)
				{
					self.osc[self.osc_len] = (char)b;
					self.osc_len++;
				}
				else
				{
					self.osc_truncated = true;
				}
			}
			continue;
		}
		if (self.parser == 4)
		{
			if (b == '\\')
			{
				if (!self.osc_truncated) self.handle_osc((String)self.osc[0:self.osc_len]);
				self.parser = 0;
				self.osc_len = 0;
				self.osc_truncated = false;
			}
			else if (b == 0x1B)
			{
				self.parser = 4;
			}
			else
			{
				if (self.osc_len < TERM_OSC_MAX - 1)
				{
					self.osc[self.osc_len] = (char)b;
					self.osc_len++;
				}
				else
				{
					self.osc_truncated = true;
				}
				self.parser = 3;
			}
			continue;
		}
	}
}