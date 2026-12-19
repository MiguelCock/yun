module yun::console;

import std::collections::list;

fn void ConsoleTerminal.history_compact(&self)
{
	if (self.history_first <= 0) return;
	sz drop = (sz)self.history_first * self.cols;
	if (drop <= 0) return;
	if (drop >= self.history.len())
	{
		self.history.clear();
		self.history_first = 0;
		self.history_count = 0;
		return;
	}
	List{TermCell} compacted;
	compacted.init(self.allocator, (self.history.len() - drop));
	for (sz i = drop; i < self.history.len(); i++) compacted.push(self.history.get(i));
	self.history.free();
	self.history = compacted;
	self.history_first = 0;
}

fn void ConsoleTerminal.clear_scrollback(&self)
{
	self.history.clear();
	self.history_first = 0;
	self.history_count = 0;
}

fn void ConsoleTerminal.push_history_row(&self, int y)
{
	if (self.alt_screen || self.cols <= 0 || y < 0 || y >= self.rows) return;
	if (self.history_limit <= 0 || self.cols > TERM_HISTORY_CELLS) return;
	while (self.history_count > 0
		&& (self.history_count >= self.history_limit || (self.history_count + 1) * self.cols > TERM_HISTORY_CELLS))
	{
		self.history_first++;
		self.history_count--;
	}
	for (int x = 0; x < self.cols; x++)
	{
		TermCell cell = term_cell(self.default_fg, self.default_bg);
		TermCell* src = self.raw_cell(x, y);
		if (src) cell = *src;
		self.history.push(cell);
	}
	self.history_count++;
	if (self.history_first >= 128 && self.history_first * 2 >= self.history_count)
	{
		self.history_compact();
	}
}

fn void ConsoleTerminal.resize_history(&self, int old_cols, int new_cols)
{
	if (self.history_count <= 0 || old_cols == new_cols)
	{
		return;
	}
	while (self.history_count > 0 && self.history_count * new_cols > TERM_HISTORY_CELLS)
	{
		self.history_first++;
		self.history_count--;
	}
	List{TermCell} rebuilt;
	rebuilt.init(self.allocator, (sz)self.history_count * new_cols);
	for (int line = 0; line < self.history_count; line++)
	{
		for (int x = 0; x < new_cols; x++)
		{
			TermCell cell = term_cell(self.default_fg, self.default_bg);
			if (x < old_cols)
			{
				sz old_index = (sz)(self.history_first + line) * old_cols + x;
				if (old_index >= 0 && old_index < self.history.len()) cell = *self.history.get_ref(old_index);
				if (x == new_cols - 1 && cell.width == 1) cell.width = 0;
			}
			rebuilt.push(cell);
		}
	}
	self.history.free();
	self.history = rebuilt;
	self.history_first = 0;
}

fn void ConsoleTerminal.reset_cell(&self, TermCell* cell)
{
	cell.text[0] = 0;
	cell.len = 0;
	cell.width = 0;
	cell.fg = self.fg;
	cell.bg = self.bg;
	cell.fg_token = self.fg_token;
	cell.bg_token = self.bg_token;
	cell.attrs = self.attrs;
}

fn void ConsoleTerminal.erase_cell_at(&self, int x, int y)
{
	TermCell* cell = self.raw_cell(x, y);
	if (!cell) return;
	cell.text[0] = 0;
	cell.len = 0;
	cell.width = 0;
	cell.fg = self.default_fg;
	cell.bg = self.bg;
	cell.fg_token = { };
	cell.bg_token = self.bg_token;
	cell.attrs = 0;
}

fn void ConsoleTerminal.detach_wide(&self, int x, int y)
{
	TermCell* cell = self.raw_cell(x, y);
	if (!cell) return;
	if (cell.width == 1 && x + 1 < self.cols)
	{
		TermCell* next = self.raw_cell(x + 1, y);
		if (next && next.width == 2)
		{
			next.text[0] = 0;
			next.len = 0;
			next.width = 0;
		}
	}
	else if (cell.width == 2 && x > 0)
	{
		TermCell* prev = self.raw_cell(x - 1, y);
		if (prev && prev.width == 1)
		{
			prev.text[0] = 0;
			prev.len = 0;
			prev.width = 0;
		}
	}
}

fn void ConsoleTerminal.normalize_row(&self, int y)
{
	for (int x = 0; x < self.cols; x++)
	{
		TermCell* cell = self.raw_cell(x, y);
		if (!cell) continue;
		if (cell.width == 1)
		{
			TermCell* next = self.raw_cell(x + 1, y);
			if (x + 1 >= self.cols || !next || next.width != 2)
			{
				cell.width = 0;
			}
		}
		else if (cell.width == 2)
		{
			TermCell* prev = self.raw_cell(x - 1, y);
			if (x == 0 || !prev || prev.width != 1)
			{
				cell.text[0] = 0;
				cell.len = 0;
				cell.width = 0;
			}
		}
	}
}

fn void ConsoleTerminal.clear_all(&self)
{
	for (sz i = 0; i < self.row_wrapped.len(); i++) self.row_wrapped.set(i, false);
	for (sz i = 0; i < self.cells.len(); i++)
	{
		TermCell* cell = self.cells.get_ref(i);
		cell.text[0] = 0;
		cell.len = 0;
		cell.width = 0;
		cell.fg = self.default_fg;
		cell.bg = self.default_bg;
		cell.fg_token = { };
		cell.bg_token = { };
		cell.attrs = 0;
	}
}

fn void ConsoleTerminal.resize_buffer(&self, List{TermCell}* buffer, int old_cols, int old_rows, int cols, int rows)
{
	List{TermCell} old = *buffer;
	*buffer = { };
	buffer.init(self.allocator);
	for (int y = 0; y < rows; y++)
	{
		for (int x = 0; x < cols; x++)
		{
			TermCell cell = term_cell(self.default_fg, self.default_bg);
			if (x < old_cols && y < old_rows)
			{
				sz index = (sz)y * old_cols + x;
				if (index < old.len()) cell = *old.get_ref(index);
				if (x == cols - 1 && cell.width == 1) cell.width = 0;
			}
			buffer.push(cell);
		}
		sz row = (sz)y * cols;
		if (row < buffer.len()) term_normalize_buffer_row(buffer, cols, y);
	}
	old.free();
}

fn void term_normalize_buffer_row(List{TermCell}* buffer, int cols, int y)
{
	for (int x = 0; x < cols; x++)
	{
		sz index = (sz)y * cols + x;
		if (index >= buffer.len()) break;
		TermCell* cell = buffer.get_ref(index);
		if (cell.width == 1)
		{
			TermCell* next = (x + 1 < cols && index + 1 < buffer.len()) ? buffer.get_ref(index + 1) : null;
			if (!next || next.width != 2) cell.width = 0;
		}
		else if (cell.width == 2)
		{
			TermCell* prev = (x > 0 && index > 0) ? buffer.get_ref(index - 1) : null;
			if (!prev || prev.width != 1)
			{
				cell.text[0] = 0;
				cell.len = 0;
				cell.width = 0;
			}
		}
	}
}

fn void ConsoleTerminal.reflow_grid(&self, int old_cols, int old_rows, int cols, int rows)
{
	List{TermCell} new_cells;
	new_cells.init(self.allocator, (sz)rows * cols);
	for (sz i = 0; i < (sz)rows * cols; i++) new_cells.push(term_cell(self.default_fg, self.default_bg));
	List{bool} new_wrapped;
	new_wrapped.init(self.allocator, rows);
	for (int i = 0; i < rows; i++) new_wrapped.push(false);
	int old_cursor_x  = self.cursor_x;
	int old_cursor_y  = self.cursor_y;
	int new_cursor_x  = 0;
	int new_cursor_y  = 0;
	bool cursor_found = false;
	int old_row       = 0;
	int new_row       = 0;
	while (old_row < old_rows && new_row < rows)
	{
		int end_row = old_row;
		while (end_row < old_rows - 1 && (sz)end_row < self.row_wrapped.len() && self.row_wrapped.get((sz)end_row))
		{
			end_row++;
		}
		List{TermCell} seq;
		seq.init(self.allocator, (sz)(end_row - old_row + 1) * old_cols);
		for (int r = old_row; r <= end_row; r++)
		{
			for (int x = 0; x < old_cols; x++)
			{
				TermCell* cell = self.raw_cell(x, r);
				if (!cell || cell.width == 2) continue;
				seq.push(*cell);
			}
		}
		while (seq.len() > 0)
		{
			TermCell* last = seq.get_ref(seq.len() - 1);
			if (!last || (last.len != 0 || last.width != 0)) break;
			(void)seq.pop();
		}
		if (!cursor_found && old_cursor_y >= old_row && old_cursor_y <= end_row)
		{
			int line_col = (old_cursor_y - old_row) * old_cols + old_cursor_x;
			int chunk    = cols > 0 ? line_col / cols : 0;
			new_cursor_y = new_row + chunk;
			new_cursor_x = cols > 0 ? line_col % cols : 0;
			cursor_found = true;
		}
		usz idx          = 0;
		bool first_chunk = true;
		while (idx < (usz)seq.len() || first_chunk)
		{
			if (new_row >= rows) break;
			int chunk_row = new_row;
			int x         = 0;
			if (idx < (usz)seq.len())
			{
				while (x < cols && idx < (usz)seq.len())
				{
					TermCell cell = seq.get((sz)idx);
					int width     = cell.width == 1 ? 2 : 1;
					if (width == 2 && x + 1 >= cols && x > 0) break;
					sz dst = (sz)chunk_row * cols + x;
					new_cells.set(dst, cell);
					if (width == 2 && x + 1 < cols)
					{
						TermCell cont = term_cell(cell.fg, cell.bg);
						cont.width = 2;
						cont.fg_token = cell.fg_token;
						cont.bg_token = cell.bg_token;
						cont.attrs = cell.attrs;
						new_cells.set(dst + 1, cont);
					}
					x += width;
					idx++;
				}
				if (idx < (usz)seq.len() && chunk_row + 1 < rows)
				{
					new_wrapped.set((sz)chunk_row, true);
				}
			}
			new_row++;
			first_chunk = false;
			if (idx >= (usz)seq.len()) break;
		}
		seq.free();
		old_row = end_row + 1;
	}
	self.cells.free();
	self.cells = new_cells;
	self.row_wrapped.free();
	self.row_wrapped = new_wrapped;
	self.cols = cols;
	self.rows = rows;
	self.cursor_x = new_cursor_x;
	self.cursor_y = new_cursor_y;
	if (self.cursor_x < 0) self.cursor_x = 0;
	if (self.cursor_x >= cols) self.cursor_x = cols - 1;
	if (self.cursor_y < 0) self.cursor_y = 0;
	if (self.cursor_y >= rows) self.cursor_y = rows - 1;
	self.scroll_top = 0;
	self.scroll_bottom = rows - 1;
	self.wrap_pending = false;
}

fn void ConsoleTerminal.resize(&self, int cols, int rows)
{
	cols = term_clamp_cols(cols);
	rows = term_clamp_rows(rows);
	if (cols == self.cols && rows == self.rows && self.cells.len() > 0) return;

	int old_cols = self.cols;
	int old_rows = self.rows;
	if (cols != old_cols) self.resize_history(old_cols, cols);
	if (!self.alt_screen && cols != old_cols && old_cols > 0 && old_rows > 0
		&& self.cells.len() == (sz)old_cols * old_rows
		&& self.row_wrapped.len() >= old_rows)
	{
		self.reflow_grid(old_cols, old_rows, cols, rows);
		if (self.saved_x < 0) self.saved_x = 0;
		if (self.saved_x >= cols) self.saved_x = cols - 1;
		if (self.saved_y < 0) self.saved_y = 0;
		if (self.saved_y >= rows) self.saved_y = rows - 1;
		return;
	}
	self.cols = cols;
	self.rows = rows;
	self.resize_buffer(&self.cells, old_cols, old_rows, cols, rows);
	List{bool} old_wrapped = self.row_wrapped;
	self.row_wrapped = { };
	self.row_wrapped.init(self.allocator, rows);
	for (int y = 0; y < rows; y++)
	{
		bool wrapped = y < old_rows && (sz)y < old_wrapped.len() ? old_wrapped.get((sz)y) : false;
		self.row_wrapped.push(wrapped);
	}
	old_wrapped.free();
	if (self.alt_screen)
	{
		self.resize_buffer(&self.main_cells, old_cols, old_rows, cols, rows);
		List{bool} old_main_wrapped = self.main_wrapped;
		self.main_wrapped = { };
		self.main_wrapped.init(self.allocator, rows);
		for (int y = 0; y < rows; y++)
		{
			bool wrapped = y < old_rows && (sz)y < old_main_wrapped.len() ? old_main_wrapped.get((sz)y) : false;
			self.main_wrapped.push(wrapped);
		}
		old_main_wrapped.free();
		if (self.main_x < 0) self.main_x = 0;
		if (self.main_x >= cols) self.main_x = cols - 1;
		if (self.main_y < 0) self.main_y = 0;
		if (self.main_y >= rows) self.main_y = rows - 1;
		if (self.main_top < 0) self.main_top = 0;
		if (self.main_top >= rows) self.main_top = rows - 1;
		if (self.main_bottom >= rows) self.main_bottom = rows - 1;
		if (self.main_bottom < self.main_top) self.main_bottom = self.main_top;
	}
	if (self.cursor_x < 0) self.cursor_x = 0;
	if (self.cursor_x >= cols) self.cursor_x = cols - 1;
	if (self.cursor_y < 0) self.cursor_y = 0;
	if (self.cursor_y >= rows) self.cursor_y = rows - 1;
	if (self.saved_x < 0) self.saved_x = 0;
	if (self.saved_x >= cols) self.saved_x = cols - 1;
	if (self.saved_y < 0) self.saved_y = 0;
	if (self.saved_y >= rows) self.saved_y = rows - 1;
	if (self.scroll_top < 0) self.scroll_top = 0;
	if (self.scroll_top >= rows) self.scroll_top = rows - 1;
	if (self.scroll_bottom >= rows) self.scroll_bottom = rows - 1;
	if (self.scroll_bottom < self.scroll_top) self.scroll_bottom = self.scroll_top;
	self.wrap_pending = false;
}