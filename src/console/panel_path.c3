module yun::console;

fn void ConsolePanel.clear_path_edit(&self)
{
	self.path_editing = false;
	self.path_select_all = false;
	self.path_len = 0;
	self.path_cursor = 0;
	self.path_buf[0] = 0;
	self.sync_focus_widget();
}

fn void ConsolePanel.path_drop_selection(&self)
{
	if (!self.path_select_all) return;
	self.path_select_all = false;
	self.path_len = 0;
	self.path_cursor = 0;
	self.path_buf[0] = 0;
}

fn void ConsolePanel.start_path_edit(&self, Console* console)
{
	self.path_len = 0;
	self.path_cursor = 0;
	self.path_select_all = false;
	@pool()
	{
		String display = console_display_cwd(tmem, console.root, console.cwd);
		usz count      = display.len;
		if (count > (usz)PATH_EDIT_MAX)
		{
			count = (usz)PATH_EDIT_MAX;
			while (count > 0 && (((int)display[count] & 0xC0) == 0x80)) count--;
		}
		for (usz i = 0; i < count; i++) self.path_buf[i] = display[i];
		self.path_len = (int)count;
		self.path_buf[self.path_len] = 0;
		self.path_cursor = self.path_len;
	};
	self.path_editing = true;
	self.path_select_all = true;
	console.clear_cwd_error();
	self.sync_focus_widget();
}

fn String ConsolePanel.path_view(&self)
{
	return (String)self.path_buf[0:self.path_len];
}

fn void ConsolePanel.path_insert_codepoint(&self, int codepoint)
{
	if (codepoint < 32 || codepoint > 0x10FFFF) return;
	self.path_drop_selection();
	if (self.path_cursor < 0) self.path_cursor = 0;
	if (self.path_cursor > self.path_len) self.path_cursor = self.path_len;
	char[4] encoded;
	int count = encode_utf8(codepoint, &encoded[0]);
	if (self.path_len + count > PATH_EDIT_MAX) return;
	for (int i = self.path_len; i > self.path_cursor; i--)
	{
		self.path_buf[i - 1 + count] = self.path_buf[i - 1];
	}
	for (int i = 0; i < count; i++) self.path_buf[self.path_cursor + i] = encoded[i];
	self.path_len += count;
	self.path_cursor += count;
	self.path_buf[self.path_len] = 0;
}

fn void ConsolePanel.path_insert_string(&self, String text)
{
	for (usz i = 0; i < text.len;)
	{
		int b   = (int)text[i] & 0xFF;
		int len = 1;
		int cp  = b;
		if (b >= 0xC2 && b <= 0xDF)
		{
			len = 2;
			cp = b & 0x1F;
		}
		else if (b >= 0xE0 && b <= 0xEF)
		{
			len = 3;
			cp = b & 0x0F;
		}
		else if (b >= 0xF0 && b <= 0xF4)
		{
			len = 4;
			cp = b & 0x07;
		}
		if (i + (usz)len > text.len) len = 1;
		for (int k = 1; k < len; k++) cp = (cp << 6) | ((int)text[i + (usz)k] & 0x3F);
		self.path_insert_codepoint(cp);
		i += (usz)len;
	}
}

fn void ConsolePanel.path_backspace(&self)
{
	if (self.path_select_all)
	{
		self.path_drop_selection();
		return;
	}
	if (self.path_cursor <= 0) return;
	sz start = (sz)self.path_cursor - 1;
	while (start > 0 && (((int)self.path_buf[start] & 0xC0) == 0x80)) start--;
	int count = self.path_cursor - (int)start;
	for (int i = self.path_cursor; i <= self.path_len; i++) self.path_buf[i - count] = self.path_buf[i];
	self.path_len -= count;
	self.path_cursor -= count;
}

fn void ConsolePanel.path_delete(&self)
{
	if (self.path_select_all)
	{
		self.path_drop_selection();
		return;
	}
	if (self.path_cursor >= self.path_len) return;
	int end = self.path_cursor + 1;
	while (end < self.path_len && (((int)self.path_buf[end] & 0xC0) == 0x80)) end++;
	int count = end - self.path_cursor;
	for (int i = end; i <= self.path_len; i++) self.path_buf[i - count] = self.path_buf[i];
	self.path_len -= count;
}

fn void ConsolePanel.path_move_left(&self)
{
	if (self.path_select_all)
	{
		self.path_select_all = false;
		self.path_cursor = 0;
		return;
	}
	if (self.path_cursor <= 0) return;
	self.path_cursor--;
	while (self.path_cursor > 0 && (((int)self.path_buf[self.path_cursor] & 0xC0) == 0x80)) self.path_cursor--;
}

fn void ConsolePanel.path_move_right(&self)
{
	if (self.path_select_all)
	{
		self.path_select_all = false;
		self.path_cursor = self.path_len;
		return;
	}
	if (self.path_cursor >= self.path_len) return;
	self.path_cursor++;
	while (self.path_cursor < self.path_len && (((int)self.path_buf[self.path_cursor] & 0xC0) == 0x80))
	{
		self.path_cursor++;
	}
}

fn void ConsolePanel.path_home(&self)
{
	self.path_select_all = false;
	self.path_cursor = 0;
}

fn void ConsolePanel.path_end(&self)
{
	self.path_select_all = false;
	self.path_cursor = self.path_len;
}

fn bool ConsolePanel.commit_path(&self, Console* console)
{
	if (console.change_cwd(self.path_view()))
	{
		self.clear_path_edit();
		return true;
	}
	return false;
}