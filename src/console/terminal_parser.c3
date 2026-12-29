module yun::console;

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