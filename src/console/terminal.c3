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