module yun::console;

import std::collections::list;

fn void ConsoleTerminal.scroll_up_region(&self, int top, int bottom, int count, bool record_history)
{
	if (top < 0) top = 0;
	if (bottom >= self.rows) bottom = self.rows - 1;
	if (top > bottom || count < 1) return;
	int height = bottom - top + 1;
	if (count > height) count = height;
	for (int step = 0; step < count; step++)
	{
		bool full_screen = top == 0 && bottom == self.rows - 1;
		if (record_history && full_screen && !self.alt_screen) self.push_history_row(top);
		for (int y = top; y < bottom; y++)
		{
			for (int x = 0; x < self.cols; x++)
			{
				TermCell* dst = self.raw_cell(x, y);
				TermCell* src = self.raw_cell(x, y + 1);
				if (dst && src) *dst = *src;
			}
			if ((sz)y < self.row_wrapped.len() && (sz)(y + 1) < self.row_wrapped.len())
			{
				self.row_wrapped.set((sz)y, self.row_wrapped.get((sz)y + 1));
			}
		}
		for (int x = 0; x < self.cols; x++)
		{
			TermCell* cell = self.raw_cell(x, bottom);
			if (cell) self.reset_cell(cell);
		}
		if (bottom < self.row_wrapped.len()) self.row_wrapped.set((sz)bottom, false);
	}
}

fn void ConsoleTerminal.scroll_down_region(&self, int top, int bottom, int count)
{
	if (top < 0) top = 0;
	if (bottom >= self.rows) bottom = self.rows - 1;
	if (top > bottom || count < 1) return;
	int height = bottom - top + 1;
	if (count > height) count = height;
	for (int step = 0; step < count; step++)
	{
		for (int y = bottom; y > top; y--)
		{
			for (int x = 0; x < self.cols; x++)
			{
				TermCell* dst = self.raw_cell(x, y);
				TermCell* src = self.raw_cell(x, y - 1);
				if (dst && src) *dst = *src;
			}
			if ((sz)y < self.row_wrapped.len() && (sz)(y - 1) < self.row_wrapped.len())
			{
				self.row_wrapped.set((sz)y, self.row_wrapped.get((sz)y - 1));
			}
		}
		for (int x = 0; x < self.cols; x++)
		{
			TermCell* cell = self.raw_cell(x, top);
			if (cell) self.reset_cell(cell);
		}
		if (top < self.row_wrapped.len()) self.row_wrapped.set((sz)top, false);
	}
}

fn void ConsoleTerminal.scroll_up(&self, int count)
{
	self.scroll_up_region(self.scroll_top, self.scroll_bottom, count, true);
}

fn void ConsoleTerminal.scroll_down(&self, int count)
{
	self.scroll_down_region(self.scroll_top, self.scroll_bottom, count);
}

fn void ConsoleTerminal.linefeed(&self)
{
	if (self.cursor_y == self.scroll_bottom)
	{
		self.scroll_up_region(self.scroll_top, self.scroll_bottom, 1, true);
	}
	else if (self.cursor_y < self.rows - 1)
	{
		self.cursor_y++;
	}
	self.wrap_pending = false;
}

fn void ConsoleTerminal.enter_alt(&self)
{
	if (self.alt_screen) return;
	self.main_cells.clear();
	for (sz i = 0; i < self.cells.len(); i++) self.main_cells.push(self.cells.get(i));
	self.main_x = self.cursor_x;
	self.main_y = self.cursor_y;
	self.main_top = self.scroll_top;
	self.main_bottom = self.scroll_bottom;
	self.main_wrapped.clear();
	for (sz i = 0; i < self.row_wrapped.len(); i++) self.main_wrapped.push(self.row_wrapped.get(i));
	self.alt_screen = true;
	self.clear_all();
	self.cursor_x = 0;
	self.cursor_y = 0;
	self.scroll_top = 0;
	self.scroll_bottom = self.rows - 1;
	self.wrap_pending = false;
}

fn void ConsoleTerminal.exit_alt(&self)
{
	if (!self.alt_screen) return;
	sz expected = (sz)self.cols * self.rows;
	if (self.main_cells.len() != expected)
	{
		self.main_cells.clear();
		for (sz i = 0; i < expected; i++)
		{
			self.main_cells.push(term_cell(self.default_fg, self.default_bg));
		}
	}
	List{TermCell} tmp = self.cells;
	self.cells = self.main_cells;
	self.main_cells = tmp;
	self.main_cells.clear();
	List{bool} tmp_wrapped = self.row_wrapped;
	self.row_wrapped = self.main_wrapped;
	self.main_wrapped = tmp_wrapped;
	self.main_wrapped.clear();
	if (self.row_wrapped.len() != (sz)self.rows)
	{
		self.row_wrapped.clear();
		for (int y = 0; y < self.rows; y++) self.row_wrapped.push(false);
	}
	self.alt_screen = false;
	self.cursor_x = self.main_x;
	self.cursor_y = self.main_y;
	self.scroll_top = self.main_top;
	self.scroll_bottom = self.main_bottom;
	if (self.cursor_x < 0) self.cursor_x = 0;
	if (self.cursor_x >= self.cols) self.cursor_x = self.cols - 1;
	if (self.cursor_y < 0) self.cursor_y = 0;
	if (self.cursor_y >= self.rows) self.cursor_y = self.rows - 1;
	if (self.scroll_top < 0) self.scroll_top = 0;
	if (self.scroll_top >= self.rows) self.scroll_top = self.rows - 1;
	if (self.scroll_bottom >= self.rows) self.scroll_bottom = self.rows - 1;
	if (self.scroll_bottom < self.scroll_top) self.scroll_bottom = self.scroll_top;
	self.wrap_pending = false;
}

fn void ConsoleTerminal.erase_in_line(&self, int mode)
{
	int start = 0;
	int end   = self.cols;
	if (mode == 0)
	{
		start = self.cursor_x;
	}
	else if (mode == 1)
	{
		end = self.cursor_x + 1;
	}
	for (int x = start; x < end && x < self.cols; x++)
	{
		if (x < 0) continue;
		self.detach_wide(x, self.cursor_y);
		self.erase_cell_at(x, self.cursor_y);
	}
}

fn void ConsoleTerminal.erase_display(&self, int mode)
{
	if (mode == 2 || mode == 3)
	{
		self.clear_all();
		if (mode == 3) self.clear_scrollback();
		return;
	}
	if (mode == 0)
	{
		for (int y = self.cursor_y; y < self.rows; y++)
		{
			for (int x = 0; x < self.cols; x++)
			{
				if (y == self.cursor_y && x < self.cursor_x) continue;
				self.detach_wide(x, y);
				self.erase_cell_at(x, y);
			}
		}
	}
	else if (mode == 1)
	{
		for (int y = 0; y <= self.cursor_y && y < self.rows; y++)
		{
			for (int x = 0; x < self.cols; x++)
			{
				if (y == self.cursor_y && x > self.cursor_x) continue;
				self.detach_wide(x, y);
				self.erase_cell_at(x, y);
			}
		}
	}
}

fn void ConsoleTerminal.insert_lines(&self, int count)
{
	if (self.cursor_y < self.scroll_top || self.cursor_y > self.scroll_bottom) return;
	self.scroll_down_region(self.cursor_y, self.scroll_bottom, count);
}

fn void ConsoleTerminal.delete_lines(&self, int count)
{
	if (self.cursor_y < self.scroll_top || self.cursor_y > self.scroll_bottom) return;
	self.scroll_up_region(self.cursor_y, self.scroll_bottom, count, false);
}

fn void ConsoleTerminal.insert_chars(&self, int count)
{
	if (count < 1) count = 1;
	if (count > self.cols) count = self.cols;
	for (int step = 0; step < count; step++)
	{
		for (int x = self.cols - 1; x > self.cursor_x; x--)
		{
			TermCell* dst = self.raw_cell(x, self.cursor_y);
			TermCell* src = self.raw_cell(x - 1, self.cursor_y);
			if (dst && src) *dst = *src;
		}
		TermCell* cell = self.raw_cell(self.cursor_x, self.cursor_y);
		if (cell) self.reset_cell(cell);
	}
	self.normalize_row(self.cursor_y);
}

fn void ConsoleTerminal.delete_chars(&self, int count)
{
	if (count < 1) count = 1;
	if (count > self.cols) count = self.cols;
	for (int step = 0; step < count; step++)
	{
		for (int x = self.cursor_x; x < self.cols - 1; x++)
		{
			TermCell* dst = self.raw_cell(x, self.cursor_y);
			TermCell* src = self.raw_cell(x + 1, self.cursor_y);
			if (dst && src) *dst = *src;
		}
		TermCell* cell = self.raw_cell(self.cols - 1, self.cursor_y);
		if (cell) self.reset_cell(cell);
	}
	self.normalize_row(self.cursor_y);
}

fn void ConsoleTerminal.erase_chars(&self, int count)
{
	if (count < 1) count = 1;
	int end = self.cursor_x + count;
	if (end > self.cols) end = self.cols;
	for (int x = self.cursor_x; x < end; x++)
	{
		self.detach_wide(x, self.cursor_y);
		self.erase_cell_at(x, self.cursor_y);
	}
}