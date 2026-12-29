module yun::console;

import std::collections::list;
import std::core::dstring;
import std::core::mem::alloc;
import std::math;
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
	return math::clamp(cols, 1, TERM_MAX_COLS);
}

fn int term_clamp_rows(int rows)
{
	return math::clamp(rows, 1, TERM_MAX_ROWS);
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