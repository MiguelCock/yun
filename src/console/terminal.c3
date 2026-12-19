module yun::console;

import std::collections::list;
import std::core::dstring;
import std::core::mem::alloc;
import raylib6::rl;
import yun::theme;

const int TERM_MAX_COLS      = 400;
const int TERM_MAX_ROWS      = 200;
const int TERM_SEQ_MAX       = 64;
const int TERM_OSC_MAX       = 1024;
const int TERM_TITLE_MAX     = 256;
const int TERM_CWD_MAX       = 1024;
const int TERM_RESPONSE_MAX  = 4096;
const int TERM_HISTORY_LINES = 1000;
const int TERM_HISTORY_CELLS = 262144;

const uint TERM_BOLD      = 1;
const uint TERM_DIM       = 2;
const uint TERM_UNDERLINE = 4;
const uint TERM_INVERSE   = 8;

fn int term_clamp_cols(int cols)
{
	if (cols < 1) return 1;
	if (cols > TERM_MAX_COLS) return TERM_MAX_COLS;
	return cols;
}

fn int term_clamp_rows(int rows)
{
	if (rows < 1) return 1;
	if (rows > TERM_MAX_ROWS) return TERM_MAX_ROWS;
	return rows;
}

alias TerminalTitleCallback = fn void(void* context, String title);
alias TerminalCwdCallback = fn void(void* context, String cwd);

struct TermCell
{
	char[16] text;
	char len;
	char width;
	RLColor fg;
	RLColor bg;
	AnsiColor fg_token;
	AnsiColor bg_token;
	uint attrs;
}

struct TermSgrOp
{
	int[8] sub;
	int count;
}

struct ConsoleTerminal
{
	Allocator allocator;
	int cols;
	int rows;
	List{TermCell} cells;
	int cursor_x;
	int cursor_y;
	int saved_x;
	int saved_y;
	bool saved_wrap;
	uint saved_attrs;
	RLColor saved_fg;
	RLColor saved_bg;
	AnsiColor saved_fg_token;
	AnsiColor saved_bg_token;
	int scroll_top;
	int scroll_bottom;
	bool wrap_pending;
	bool wrap_enabled;
	bool cursor_visible;
	bool alt_screen;
	bool bracketed_paste;
	bool application_cursor;
	bool origin_mode;
	bool insert_mode;
	RLColor default_fg;
	RLColor default_bg;
	RLColor fg;
	RLColor bg;
	AnsiColor fg_token;
	AnsiColor bg_token;
	AnsiPalette ansi_palette;
	uint attrs;
	int parser;
	char[TERM_SEQ_MAX] seq;
	int seq_len;
	char[TERM_OSC_MAX] osc;
	int osc_len;
	bool osc_truncated;
	List{TermCell} main_cells;
	int main_x;
	int main_y;
	int main_top;
	int main_bottom;
	List{TermCell} history;
	int history_first;
	int history_count;
	int history_limit;
	List{bool} row_wrapped;
	List{bool} main_wrapped;
	int utf8_codepoint;
	int utf8_need;
	int utf8_min;
	int last_codepoint;
	DString response;
	String title;
	String cwd;
	bool title_changed;
	bool cwd_changed;
	int revision;
	void* callback_context;
	TerminalTitleCallback title_callback;
	TerminalCwdCallback cwd_callback;
}

fn TermCell term_cell(RLColor fg, RLColor bg)
{
	return { .len = 0, .width = 0, .fg = fg, .bg = bg, .attrs = 0 };
}

fn int term_encode_utf8(int codepoint, char* out)
{
	if (codepoint < 0) codepoint = 0xFFFD;
	if (codepoint < 0x80)
	{
		out[0] = (char)codepoint;
		return 1;
	}
	if (codepoint < 0x800)
	{
		out[0] = (char)(0xC0 | (codepoint >> 6));
		out[1] = (char)(0x80 | (codepoint & 0x3F));
		return 2;
	}
	if (codepoint < 0x10000)
	{
		out[0] = (char)(0xE0 | (codepoint >> 12));
		out[1] = (char)(0x80 | ((codepoint >> 6) & 0x3F));
		out[2] = (char)(0x80 | (codepoint & 0x3F));
		return 3;
	}
	out[0] = (char)(0xF0 | (codepoint >> 18));
	out[1] = (char)(0x80 | ((codepoint >> 12) & 0x3F));
	out[2] = (char)(0x80 | ((codepoint >> 6) & 0x3F));
	out[3] = (char)(0x80 | (codepoint & 0x3F));
	return 4;
}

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

fn void ConsoleTerminal.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.cols = 80;
	self.rows = 24;
	self.cells.init(allocator);
	self.main_cells.init(allocator);
	self.history.init(allocator);
	self.row_wrapped.init(allocator);
	self.main_wrapped.init(allocator);
	self.cursor_x = 0;
	self.cursor_y = 0;
	self.saved_x = 0;
	self.saved_y = 0;
	self.saved_wrap = false;
	self.saved_attrs = 0;
	self.saved_fg = { };
	self.saved_bg = { };
	self.saved_fg_token = { };
	self.saved_bg_token = { };
	self.scroll_top = 0;
	self.scroll_bottom = self.rows - 1;
	self.wrap_pending = false;
	self.wrap_enabled = true;
	self.cursor_visible = true;
	self.alt_screen = false;
	self.bracketed_paste = false;
	self.application_cursor = false;
	self.origin_mode = false;
	self.insert_mode = false;
	self.default_fg = theme::current().panel_text;
	self.default_bg = theme::current().panel_bg;
	self.fg = self.default_fg;
	self.bg = self.default_bg;
	self.fg_token = { };
	self.bg_token = { };
	self.ansi_palette = ansi_palette_current();
	self.attrs = 0;
	self.parser = 0;
	self.seq_len = 0;
	self.osc_len = 0;
	self.osc_truncated = false;
	self.main_x = 0;
	self.main_y = 0;
	self.main_top = 0;
	self.main_bottom = 0;
	self.history_first = 0;
	self.history_count = 0;
	self.history_limit = TERM_HISTORY_LINES;
	self.utf8_codepoint = 0;
	self.utf8_need = 0;
	self.utf8_min = 0;
	self.last_codepoint = 0;
	self.response.init(allocator);
	self.title = "";
	self.cwd = "";
	self.title_changed = false;
	self.cwd_changed = false;
	self.revision = 0;
	self.callback_context = null;
	self.title_callback = null;
	self.cwd_callback = null;
	self.resize(self.cols, self.rows);
}

fn void ConsoleTerminal.set_callbacks(&self, void* context, TerminalTitleCallback title_cb, TerminalCwdCallback cwd_cb)
{
	self.callback_context = context;
	self.title_callback = title_cb;
	self.cwd_callback = cwd_cb;
}

fn void ConsoleTerminal.destroy(&self)
{
	self.cells.free();
	self.main_cells.free();
	self.history.free();
	self.row_wrapped.free();
	self.main_wrapped.free();
	self.response.free();
	if (self.title.len > 0) self.title.free(self.allocator);
	self.title = "";
	if (self.cwd.len > 0) self.cwd.free(self.allocator);
	self.cwd = "";
}

fn void ConsoleTerminal.refresh_cells(&self, List{TermCell}* cells)
{
	for (sz i = 0; i < cells.len(); i++)
	{
		TermCell* cell = cells.get_ref(i);
		if (!cell) continue;
		cell.fg = cell.fg_token.kind != AnsiColorKind.NONE ? ansi_color_rgb(cell.fg_token) : self.default_fg;
		cell.bg = cell.bg_token.kind != AnsiColorKind.NONE ? ansi_color_rgb(cell.bg_token) : self.default_bg;
	}
}

fn void ConsoleTerminal.sync_theme(&self)
{
	AnsiPalette pal = ansi_palette_current();
	if (ansi_palette_same(self.ansi_palette, pal)) return;
	self.ansi_palette = pal;
	self.default_fg = pal.panel_text;
	self.default_bg = pal.panel_bg;
	self.fg = self.fg_token.kind != AnsiColorKind.NONE ? ansi_color_rgb(self.fg_token) : self.default_fg;
	self.bg = self.bg_token.kind != AnsiColorKind.NONE ? ansi_color_rgb(self.bg_token) : self.default_bg;
	self.refresh_cells(&self.cells);
	self.refresh_cells(&self.main_cells);
	self.refresh_cells(&self.history);
}

fn TermCell* ConsoleTerminal.raw_cell(&self, int x, int y)
{
	if (x < 0 || y < 0 || x >= self.cols || y >= self.rows) return null;
	sz index = (sz)y * self.cols + x;
	if (index >= self.cells.len()) return null;
	return self.cells.get_ref(index);
}

fn TermCell* ConsoleTerminal.cell_at(&self, int x, int y)
{
	self.sync_theme();
	return self.raw_cell(x, y);
}

fn int ConsoleTerminal.logical_line_count(&self)
{
	return self.history_count + self.rows;
}

fn int ConsoleTerminal.history_line_count(&self)
{
	return self.history_count;
}

fn TermCell* ConsoleTerminal.history_cell(&self, int logical_line, int x)
{
	if (logical_line < 0 || logical_line >= self.history_count) return null;
	if (x < 0 || x >= self.cols) return null;
	sz line  = (sz)(self.history_first + logical_line);
	sz index = line * self.cols + x;
	if (index < 0 || index >= self.history.len()) return null;
	return self.history.get_ref(index);
}

fn TermCell* ConsoleTerminal.logical_cell(&self, int logical_line, int x)
{
	if (logical_line < 0 || logical_line >= self.logical_line_count()) return null;
	if (x < 0 || x >= self.cols) return null;
	if (logical_line < self.history_count) return self.history_cell(logical_line, x);
	int y    = logical_line - self.history_count;
	sz index = (sz)y * self.cols + x;
	if (index < 0 || index >= self.cells.len()) return null;
	return self.cells.get_ref(index);
}

fn TermCell* ConsoleTerminal.cell_at_logical(&self, int logical_line, int x)
{
	self.sync_theme();
	return self.logical_cell(logical_line, x);
}

fn String ConsoleTerminal.line_text_copy(&self, Allocator allocator, int logical_line)
{
	if (logical_line < 0 || logical_line >= self.logical_line_count()) return "".copy(allocator);
	DString out;
	out.init(allocator, (sz)self.cols + 8);
	for (int x = 0; x < self.cols; x++)
	{
		TermCell* cell = self.logical_cell(logical_line, x);
		if (!cell) continue;
		if (cell.width == 2) continue;
		if (cell.len == 0) continue;
		int len = (int)cell.len;
		if (len > (int)cell.text.len) len = (int)cell.text.len;
		for (int i = 0; i < len; i++) out.append_char(cell.text[i]);
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn usz ConsoleTerminal.line_byte_len(&self, int logical_line)
{
	if (logical_line < 0 || logical_line >= self.logical_line_count()) return 0;
	usz total = 0;
	for (int x = 0; x < self.cols; x++)
	{
		TermCell* cell = self.logical_cell(logical_line, x);
		if (!cell || cell.width == 2 || cell.len == 0) continue;
		total += (usz)cell.len;
	}
	return total;
}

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
	int count = term_encode_utf8(codepoint, &encoded[0]);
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
		int count = term_encode_utf8(codepoint, &encoded[0]);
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

fn void ConsoleTerminal.apply_sgr_code(&self, int code)
{
	if (code == 0)
	{
		self.fg_token = { };
		self.bg_token = { };
		self.fg = self.default_fg;
		self.bg = self.default_bg;
		self.attrs = 0;
	}
	else if (code == 1)
	{
		self.attrs |= TERM_BOLD;
	}
	else if (code == 2)
	{
		self.attrs |= TERM_DIM;
	}
	else if (code == 4)
	{
		self.attrs |= TERM_UNDERLINE;
	}
	else if (code == 7)
	{
		self.attrs |= TERM_INVERSE;
	}
	else if (code == 22)
	{
		self.attrs &= ~(TERM_BOLD | TERM_DIM);
	}
	else if (code == 24)
	{
		self.attrs &= ~TERM_UNDERLINE;
	}
	else if (code == 27)
	{
		self.attrs &= ~TERM_INVERSE;
	}
	else if (code >= 30 && code <= 37)
	{
		self.fg_token = ansi_basic_token(code - 30, false);
		self.fg = ansi_color_rgb(self.fg_token);
	}
	else if (code == 39)
	{
		self.fg_token = { };
		self.fg = self.default_fg;
	}
	else if (code >= 40 && code <= 47)
	{
		self.bg_token = ansi_basic_token(code - 40, false);
		self.bg = ansi_color_rgb(self.bg_token);
	}
	else if (code == 49)
	{
		self.bg_token = { };
		self.bg = self.default_bg;
	}
	else if (code >= 90 && code <= 97)
	{
		self.fg_token = ansi_basic_token(code - 90, true);
		self.fg = ansi_color_rgb(self.fg_token);
	}
	else if (code >= 100 && code <= 107)
	{
		self.bg_token = ansi_basic_token(code - 100, true);
		self.bg = ansi_color_rgb(self.bg_token);
	}
}

fn void ConsoleTerminal.set_sgr_color(&self, bool foreground, AnsiColor token)
{
	RLColor color = ansi_color_rgb(token);
	if (foreground)
	{
		self.fg_token = token;
		self.fg = color;
	}
	else
	{
		self.bg_token = token;
		self.bg = color;
	}
}

fn void ConsoleTerminal.sgr(&self, String seq)
{
	if (seq.len == 0)
	{
		self.apply_sgr_code(0);
		return;
	}
	TermSgrOp[16] ops;
	int op_count = 0;
	usz start    = 0;
	while (start <= seq.len && op_count < 16)
	{
		usz end = start;
		while (end < seq.len && seq[end] != ';') end++;
		TermSgrOp op = { };
		String chunk = seq[start:end - start];
		if (chunk.len == 0)
		{
			op.sub[0] = 0;
			op.count = 1;
		}
		else
		{
			usz part_start = 0;
			while (part_start <= chunk.len && op.count < 8)
			{
				usz part_end = part_start;
				while (part_end < chunk.len && chunk[part_end] != ':') part_end++;
				int value = 0;
				for (usz k = part_start; k < part_end; k++)
				{
					char c = chunk[k];
					if (c < '0' || c > '9') continue;
					value = value * 10 + (int)(c - '0');
					if (value > 99999) value = 99999;
				}
				op.sub[op.count] = value;
				op.count++;
				if (part_end >= chunk.len) break;
				part_start = part_end + 1;
				if (part_start == chunk.len && op.count < 8)
				{
					op.sub[op.count] = 0;
					op.count++;
					break;
				}
			}
		}
		ops[op_count] = op;
		op_count++;
		if (end >= seq.len) break;
		start = end + 1;
	}
	int index = 0;
	while (index < op_count)
	{
		TermSgrOp op = ops[index];
		if (op.count == 0)
		{
			self.apply_sgr_code(0);
			index++;
			continue;
		}
		int code = op.sub[0];
		if ((code == 38 || code == 48) && op.count >= 2)
		{
			bool foreground = code == 38;
			int mode        = op.sub[1];
			if (mode == 5 && op.count >= 3)
			{
				self.set_sgr_color(foreground, ansi_indexed_token(op.sub[2]));
			}
			else if (mode == 2)
			{
				int r         = 0;
				int g         = 0;
				int b         = 0;
				bool complete = false;
				if (op.count >= 6)
				{
					r = op.sub[3];
					g = op.sub[4];
					b = op.sub[5];
					complete = true;
				}
				else if (op.count >= 5)
				{
					r = op.sub[2];
					g = op.sub[3];
					b = op.sub[4];
					complete = true;
				}
				if (complete) self.set_sgr_color(foreground, ansi_rgb_token(r, g, b));
			}
			index++;
			continue;
		}
		if ((code == 38 || code == 48) && op.count == 1)
		{
			bool foreground = code == 38;
			bool handled    = false;
			if (index + 1 < op_count && ops[index + 1].count == 1)
			{
				int mode = ops[index + 1].sub[0];
				if (mode == 5 && index + 2 < op_count && ops[index + 2].count == 1)
				{
					self.set_sgr_color(foreground, ansi_indexed_token(ops[index + 2].sub[0]));
					index += 3;
					handled = true;
				}
				else if (mode == 2 && index + 4 < op_count && ops[index + 2].count == 1 && ops[index + 3].count == 1
					&& ops[index + 4].count == 1)
				{
					self.set_sgr_color(
						foreground,
						ansi_rgb_token(ops[index + 2].sub[0], ops[index + 3].sub[0], ops[index + 4].sub[0])
					);
					index += 5;
					handled = true;
				}
			}
			if (handled) continue;
			index++;
			continue;
		}
		self.apply_sgr_code(code);
		index++;
	}
}

fn bool ConsoleTerminal.has_response(&self)
{
	return self.response.len() > 0;
}

fn String ConsoleTerminal.take_response(&self, Allocator allocator)
{
	String result = self.response.str_view().copy(allocator);
	self.response.clear();
	return result;
}

fn void ConsoleTerminal.queue_response(&self, String text)
{
	if (text.len == 0) return;
	if (self.response.len() + (sz)text.len > TERM_RESPONSE_MAX) return;
	self.response.append_string(text);
}

fn void ConsoleTerminal.set_title(&self, String value)
{
	char[TERM_TITLE_MAX + 1] buffer;
	int length = 0;
	for (usz i = 0; i < value.len && length < TERM_TITLE_MAX; i++)
	{
		int b = (int)value[i] & 0xFF;
		if (b < 0x20 || b == 0x7F) b = ' ';
		buffer[length] = (char)b;
		length++;
	}
	buffer[length] = 0;
	String candidate = (String)buffer[0:(usz)length];
	usz start        = 0;
	usz end          = candidate.len;
	while (start < end && candidate[start] == ' ') start++;
	while (end > start && candidate[end - 1] == ' ') end--;
	String trimmed = candidate[start:end - start];
	if (self.title.len > 0 && self.title.compare_to(trimmed) == 0) return;
	if (self.title.len > 0) self.title.free(self.allocator);
	self.title = trimmed.len > 0 ? trimmed.copy(self.allocator) : "";
	self.title_changed = true;
	if (self.title_callback) self.title_callback(self.callback_context, self.title);
}

fn void ConsoleTerminal.set_cwd(&self, String value)
{
	String trimmed = console_trim(value);
	if (trimmed.len > TERM_CWD_MAX) trimmed = trimmed[0:TERM_CWD_MAX];
	if (self.cwd.len > 0 && self.cwd.compare_to(trimmed) == 0) return;
	if (self.cwd.len > 0) self.cwd.free(self.allocator);
	self.cwd = trimmed.len > 0 ? trimmed.copy(self.allocator) : "";
	self.cwd_changed = true;
	if (self.cwd_callback) self.cwd_callback(self.callback_context, self.cwd);
}

fn void ConsoleTerminal.handle_osc(&self, String seq)
{
	if (seq.len == 0) return;
	usz semi = 0;
	while (semi < seq.len && seq[semi] != ';') semi++;
	if (semi >= seq.len) return;
	String code    = seq[0:semi];
	String payload = seq[semi + 1..];
	if (code.compare_to("0") == 0 || code.compare_to("1") == 0 || code.compare_to("2") == 0)
	{
		self.set_title(payload);
	}
	else if (code.compare_to("7") == 0)
	{
		@pool()
		{
			String path_text = console_parse_osc7_cwd(tmem, payload);
			if (path_text.len > 0) self.set_cwd(path_text);
		};
	}
	else if (code.compare_to("633") == 0)
	{
		@pool()
		{
			String cwd_value = console_parse_osc633_payload(tmem, payload, "Cwd");
			if (cwd_value.len > 0) self.set_cwd(cwd_value);
			String title_value = console_parse_osc633_payload(tmem, payload, "Title");
			if (title_value.len > 0) self.set_title(title_value);
		};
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

fn String ConsoleTerminal.copy_text(&self, Allocator allocator)
{
	DString out;
	out.init(allocator, 1024);
	for (int y = 0; y < self.rows; y++)
	{
		usz end = 0;
		for (int x = 0; x < self.cols; x++)
		{
			TermCell* cell = self.raw_cell(x, y);
			if (cell && cell.len > 0) end = (usz)x + 1;
		}
		for (int x = 0; x < (int)end; x++)
		{
			TermCell* cell = self.raw_cell(x, y);
			if (!cell || cell.width == 2)
			{
				if (cell && cell.width != 2) out.append_char(' ');
				continue;
			}
			if (cell.len == 0)
			{
				out.append_char(' ');
				continue;
			}
			for (int i = 0; i < (int)cell.len; i++) out.append_char(cell.text[i]);
		}
		if (y + 1 < self.rows) out.append_char('\n');
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn String ConsoleTerminal.copy_all_text(&self, Allocator allocator)
{
	DString out;
	out.init(allocator, 2048);
	int total = self.logical_line_count();
	for (int line = 0; line < total; line++)
	{
		@pool()
		{
			String text = self.line_text_copy(tmem, line);
			out.append_string(text);
		};
		if (line + 1 < total) out.append_char('\n');
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}