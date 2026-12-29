module yun::console;

import raylib6::rl;
import std::math::geometry;
import yun::editor;
import yun::theme;

fn String console_status_label(ConsoleStatus status)
{
	switch (status)
	{
		case ConsoleStatus.IDLE:
			return "Ready";
		case ConsoleStatus.RUNNING:
			return "Running";
		case ConsoleStatus.KILLING:
			return "Stopping";
		case ConsoleStatus.EXITED:
			return "Exit";
		case ConsoleStatus.KILLED:
			return "Killed";
		case ConsoleStatus.FAILED:
			return "Failed";
	}
}

fn bool same_color(RLColor a, RLColor b)
{
	return a.r == b.r && a.g == b.g && a.b == b.b && a.a == b.a;
}

fn void ConsolePanel.draw_terminal(&self, Console* console, RLFont font, RLFont editor_font, EditorMetrics metrics)
{
	(void)font;
	console.terminal.sync_theme();
	Rect area = self.terminal_rect();
	int cols  = terminal_cols(area, metrics);
	int rows  = terminal_rows(area, metrics);
	console.resize_terminal(cols, rows);
	float char_w   = metrics.char_width > 0.0f ? metrics.char_width : 8.0f;
	float line_h   = metrics.line_height > 0.0f ? metrics.line_height : 16.0f;
	float text_y   = (line_h - metrics.font_size) * 0.5f;
	int scroll     = self.scroll_for(console, metrics);
	int max_scroll = console_max_scroll(console.terminal.logical_line_count(), rows);
	if (scroll > max_scroll) scroll = max_scroll;
	if (scroll < 0) scroll = 0;
	rl::draw_rectangle_rec(area, console.terminal.default_bg);
	rl::begin_scissor_mode((int)area.x, (int)area.y, (int)area.width, (int)area.height);
	sz sel_start_line;
	usz sel_start_offset;
	sz sel_end_line;
	usz sel_end_offset;
	bool has_sel = self.selection_range(console, &sel_start_line, &sel_start_offset, &sel_end_line, &sel_end_offset);
	for (int row = 0; row < rows; row++)
	{
		int logical   = scroll + row;
		usz cell_byte = 0;
		for (int x = 0; x < console.terminal.cols && x < cols; x++)
		{
			TermCell* cell = console.terminal.logical_cell(logical, x);
			if (!cell) continue;
			if (cell.width == 2) continue;
			int width      = cell.width == 1 ? 2 : 1;
			int len        = cell.len > 0 ? (int)cell.len : 0;
			usz byte_start = cell_byte;
			usz byte_end   = cell_byte + (usz)len;
			if (cell.width != 2) cell_byte = byte_end;
			float px   = area.x + (float)x * char_w;
			float py   = area.y + (float)row * line_h;
			RLColor fg = cell.fg;
			RLColor bg = cell.bg;
			if ((cell.attrs & TERM_INVERSE) != 0)
			{
				RLColor tmp = fg;
				fg = bg;
				bg = tmp;
			}
			RLColor panel_bg   = console.terminal.default_bg;
			bool has_custom_bg = !same_color(bg, panel_bg);
			if (has_custom_bg) bg = ansi_readable_background(bg, panel_bg);
			RLColor surface = has_custom_bg ? bg : panel_bg;
			fg = ansi_readable_color(fg, surface);
			if (has_custom_bg)
			{
				rl::draw_rectangle_rec({ .x = px, .y = py, .width = char_w * (float)width, .height = line_h }, bg);
			}
			if (has_sel && logical >= (int)sel_start_line && logical <= (int)sel_end_line)
			{
				usz a = logical == (int)sel_start_line ? sel_start_offset : 0;
				usz b = logical == (int)sel_end_line ? sel_end_offset : byte_end;
				if (len > 0 && byte_end > a && byte_start < b)
				{
					rl::draw_rectangle_rec(
						{ .x = px, .y = py, .width = char_w * (float)width, .height = line_h },
						theme::current().editor_selection
					);
				}
			}
			if (self.find_open)
			{
				for (int m = 0; m < self.find_count; m++)
				{
					ConsoleFindMatch match = self.find_matches[m];
					if (match.line != (sz)logical) continue;
					if (len <= 0 || byte_end <= match.start || byte_start >= match.start + match.len) continue;
					RLColor color = m == self.find_index
						? theme::current().editor_match_current
						: theme::current().editor_match;
					rl::draw_rectangle_rec(
						{ .x = px, .y = py, .width = char_w * (float)width, .height = line_h },
						color
					);
				}
			}
			if (len > 0)
			{
				rl::draw_text_ex(editor_font, (ZString)&cell.text[0], { px, py + text_y }, metrics.font_size, 0.0f, fg);
			}
		}
	}
	if (console.terminal.cursor_visible && self.focused && !self.path_editing)
	{
		int logical = console.terminal.history_count + console.terminal.cursor_y;
		if (logical >= scroll && logical < scroll + rows)
		{
			RLColor caret = theme::current().editor_caret;
			caret.a = 110;
			rl::draw_rectangle_rec(
				{
					.x = area.x + (float)console.terminal.cursor_x * char_w,
					.y = area.y + (float)(logical - scroll) * line_h,
					.width = char_w,
					.height = line_h,
				},
				caret
			);
		}
	}
	rl::end_scissor_mode();
}