module yun::console;

fn bool term_is_combining(int cp)
{
	if (cp >= 0x0300 && cp <= 0x036F) return true;
	if (cp >= 0x0483 && cp <= 0x0489) return true;
	if (cp >= 0x0591 && cp <= 0x05BD) return true;
	if (cp == 0x05BF || cp == 0x05C1 || cp == 0x05C2 || cp == 0x05C4 || cp == 0x05C5 || cp == 0x05C7) return true;
	if (cp >= 0x0610 && cp <= 0x061A) return true;
	if (cp >= 0x064B && cp <= 0x065F) return true;
	if (cp == 0x0670) return true;
	if (cp >= 0x06D6 && cp <= 0x06ED) return true;
	if (cp == 0x0711) return true;
	if (cp >= 0x0730 && cp <= 0x074A) return true;
	if (cp >= 0x07A6 && cp <= 0x07B0) return true;
	if (cp >= 0x07EB && cp <= 0x07F3) return true;
	if (cp >= 0x0816 && cp <= 0x082D) return true;
	if (cp >= 0x0859 && cp <= 0x085B) return true;
	if (cp >= 0x08D3 && cp <= 0x0903) return true;
	if (cp >= 0x093A && cp <= 0x094F) return true;
	if (cp >= 0x0951 && cp <= 0x0957) return true;
	if (cp >= 0x0962 && cp <= 0x0963) return true;
	if (cp >= 0x0981 && cp <= 0x0983) return true;
	if (cp == 0x09BC || (cp >= 0x09BE && cp <= 0x09C4) || (cp >= 0x09C7 && cp <= 0x09C8)) return true;
	if (cp >= 0x0E31 && cp <= 0x0E3A) return true;
	if (cp >= 0x0E47 && cp <= 0x0E4E) return true;
	if (cp >= 0x1AB0 && cp <= 0x1AFF) return true;
	if (cp >= 0x1DC0 && cp <= 0x1DFF) return true;
	if (cp >= 0x20D0 && cp <= 0x20FF) return true;
	if (cp >= 0xFE00 && cp <= 0xFE0F) return true;
	if (cp >= 0xFE20 && cp <= 0xFE2F) return true;
	if (cp == 0x200C || cp == 0x200D || cp == 0x200B) return true;
	if (cp >= 0xE0100 && cp <= 0xE01EF) return true;
	return false;
}

fn int term_codepoint_width(int cp)
{
	if (cp == 0 || term_is_combining(cp)) return 0;
	if (cp >= 0x1100 && cp <= 0x115F) return 2;
	if (cp >= 0x2E80 && cp <= 0x303E) return 2;
	if (cp >= 0x3041 && cp <= 0x33FF) return 2;
	if (cp >= 0x3400 && cp <= 0x4DBF) return 2;
	if (cp >= 0x4E00 && cp <= 0x9FFF) return 2;
	if (cp >= 0xA000 && cp <= 0xA4CF) return 2;
	if (cp >= 0xA960 && cp <= 0xA97F) return 2;
	if (cp >= 0xAC00 && cp <= 0xD7A3) return 2;
	if (cp >= 0xF900 && cp <= 0xFAFF) return 2;
	if (cp >= 0xFE10 && cp <= 0xFE19) return 2;
	if (cp >= 0xFE30 && cp <= 0xFE6F) return 2;
	if (cp >= 0xFF00 && cp <= 0xFF60) return 2;
	if (cp >= 0xFFE0 && cp <= 0xFFE6) return 2;
	if (cp >= 0x1F300 && cp <= 0x1FAFF) return 2;
	if (cp >= 0x1F000 && cp <= 0x1F2FF) return 2;
	if (cp >= 0x20000 && cp <= 0x3FFFD) return 2;
	return 1;
}

fn void ConsoleTerminal.append_combining(&self, int codepoint)
{
	int target_x = self.cursor_x;
	int target_y = self.cursor_y;
	if (self.wrap_pending)
	{
		target_x = self.cols - 1;
	}
	else if (target_x > 0)
	{
		target_x--;
	}
	else if (target_y > 0)
	{
		target_y--;
		target_x = self.cols - 1;
	}
	else
	{
		return;
	}
	TermCell* cell = self.raw_cell(target_x, target_y);
	if (!cell) return;
	if (cell.width == 2 && target_x > 0)
	{
		target_x--;
		cell = self.raw_cell(target_x, target_y);
	}
	if (!cell || cell.len == 0) return;
	char[4] encoded;
	int count = encode_utf8(codepoint, &encoded[0]);
	int used  = (int)cell.len;
	if (used + count >= (int)cell.text.len) return;
	for (int i = 0; i < count; i++) cell.text[used + i] = encoded[i];
	used += count;
	cell.text[used] = 0;
	cell.len = (char)used;
}

fn void ConsoleTerminal.put(&self, int codepoint)
{
	int width = term_codepoint_width(codepoint);
	if (width == 0)
	{
		self.append_combining(codepoint);
		return;
	}
	if (self.wrap_pending && self.wrap_enabled)
	{
		if (!self.alt_screen && self.cursor_y >= 0 && self.cursor_y < self.row_wrapped.len())
		{
			self.row_wrapped.set((sz)self.cursor_y, true);
		}
		self.cursor_x = 0;
		self.linefeed();
	}
	if (width == 2 && self.cursor_x + 1 >= self.cols)
	{
		if (self.wrap_enabled && self.cols > 1)
		{
			if (!self.alt_screen && self.cursor_y >= 0 && self.cursor_y < self.row_wrapped.len())
			{
				self.row_wrapped.set((sz)self.cursor_y, true);
			}
			self.cursor_x = 0;
			self.linefeed();
		}
		else
		{
			width = 1;
		}
	}
	int x = self.cursor_x;
	int y = self.cursor_y;
	self.detach_wide(x, y);
	if (width == 2) self.detach_wide(x + 1, y);
	TermCell* cell = self.raw_cell(x, y);
	if (cell)
	{
		char[4] encoded;
		int count = encode_utf8(codepoint, &encoded[0]);
		for (int i = 0; i < count; i++) cell.text[i] = encoded[i];
		cell.text[count] = 0;
		cell.len = (char)count;
		cell.width = width == 2 ? 1 : 0;
		cell.fg = self.fg;
		cell.bg = self.bg;
		cell.fg_token = self.fg_token;
		cell.bg_token = self.bg_token;
		cell.attrs = self.attrs;
	}
	if (width == 2 && x + 1 < self.cols)
	{
		TermCell* cont = self.raw_cell(x + 1, y);
		if (cont)
		{
			cont.text[0] = 0;
			cont.len = 0;
			cont.width = 2;
			cont.fg = self.fg;
			cont.bg = self.bg;
			cont.fg_token = self.fg_token;
			cont.bg_token = self.bg_token;
			cont.attrs = self.attrs;
		}
	}
	self.last_codepoint = codepoint;
	self.wrap_pending = false;
	int next = self.cursor_x + width;
	if (next >= self.cols)
	{
		self.cursor_x = self.cols - 1;
		self.wrap_pending = self.wrap_enabled;
	}
	else
	{
		self.cursor_x = next;
	}
}

fn void ConsoleTerminal.save_cursor(&self)
{
	self.saved_x = self.cursor_x;
	self.saved_y = self.cursor_y;
	self.saved_wrap = self.wrap_pending;
	self.saved_attrs = self.attrs;
	self.saved_fg = self.fg;
	self.saved_bg = self.bg;
	self.saved_fg_token = self.fg_token;
	self.saved_bg_token = self.bg_token;
}

fn void ConsoleTerminal.restore_cursor(&self)
{
	self.cursor_x = self.saved_x;
	self.cursor_y = self.saved_y;
	self.wrap_pending = self.saved_wrap;
	self.attrs = self.saved_attrs;
	self.fg = self.saved_fg;
	self.bg = self.saved_bg;
	self.fg_token = self.saved_fg_token;
	self.bg_token = self.saved_bg_token;
	if (self.cursor_x < 0) self.cursor_x = 0;
	if (self.cursor_x >= self.cols) self.cursor_x = self.cols - 1;
	if (self.cursor_y < 0) self.cursor_y = 0;
	if (self.cursor_y >= self.rows) self.cursor_y = self.rows - 1;
}

fn void ConsoleTerminal.reset(&self)
{
	if (self.alt_screen) self.exit_alt();
	self.clear_all();
	self.cursor_x = 0;
	self.cursor_y = 0;
	self.saved_x = 0;
	self.saved_y = 0;
	self.saved_wrap = false;
	self.scroll_top = 0;
	self.scroll_bottom = self.rows - 1;
	self.wrap_pending = false;
	self.wrap_enabled = true;
	self.cursor_visible = true;
	self.bracketed_paste = false;
	self.application_cursor = false;
	self.origin_mode = false;
	self.insert_mode = false;
	self.fg_token = { };
	self.bg_token = { };
	self.fg = self.default_fg;
	self.bg = self.default_bg;
	self.attrs = 0;
	self.utf8_need = 0;
	self.parser = 0;
	self.osc_len = 0;
	self.osc_truncated = false;
}

fn void ConsoleTerminal.hard_reset(&self)
{
	self.alt_screen = false;
	self.main_cells.clear();
	self.main_wrapped.clear();
	self.clear_scrollback();
	self.reset();
	self.response.clear();
	if (self.title.len > 0) self.title.free(self.allocator);
	self.title = "";
	if (self.cwd.len > 0) self.cwd.free(self.allocator);
	self.cwd = "";
	self.title_changed = false;
	self.cwd_changed = false;
	self.last_codepoint = 0;
}

fn void ConsoleTerminal.clear_screen(&self)
{
	self.clear_all();
	self.clear_scrollback();
	self.cursor_x = 0;
	self.cursor_y = 0;
	self.wrap_pending = false;
}