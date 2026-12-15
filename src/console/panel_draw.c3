module yun::console;

import raylib6::rl;
import std::math::geometry;
import yun::commands;
import yun::editor;
import yun::skin;
import yun::theme;
import yun::ui;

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
	Rect area = self.terminal_rect();
	int cols  = terminal_cols(area, metrics);
	int rows  = terminal_rows(area, metrics);
	console.resize_terminal(cols, rows);
	console.terminal.resize(cols, rows);
	float char_w = metrics.char_width > 0.0f ? metrics.char_width : 8.0f;
	float line_h = metrics.line_height > 0.0f ? metrics.line_height : 16.0f;
	float text_y = (line_h - metrics.font_size) * 0.5f;
	rl::draw_rectangle_rec(area, console.terminal.default_bg);
	rl::begin_scissor_mode((int)area.x, (int)area.y, (int)area.width, (int)area.height);
	for (int y = 0; y < console.terminal.rows; y++)
	{
		for (int x = 0; x < console.terminal.cols; x++)
		{
			TermCell* cell = console.terminal.cell_at(x, y);
			if (!cell) continue;
			float px   = area.x + (float)x * char_w;
			float py   = area.y + (float)y * line_h;
			RLColor fg = cell.fg;
			RLColor bg = cell.bg;
			if ((cell.attrs & TERM_INVERSE) != 0)
			{
				RLColor tmp = fg;
				fg = bg;
				bg = tmp;
			}
			if (!same_color(bg, console.terminal.default_bg))
			{
				rl::draw_rectangle_rec({ .x = px, .y = py, .width = char_w, .height = line_h }, bg);
			}
			if (cell.len > 0)
			{
				rl::draw_text_ex(editor_font, (ZString)&cell.text[0], { px, py + text_y }, metrics.font_size, 0.0f, fg);
			}
		}
	}
	if (console.terminal.cursor_visible && self.focused)
	{
		RLColor caret = theme::current().editor_caret;
		caret.a = 110;
		rl::draw_rectangle_rec(
			{
				.x = area.x + (float)console.terminal.cursor_x * char_w,
				.y = area.y + (float)console.terminal.cursor_y * line_h,
				.width = char_w,
				.height = line_h,
			},
			caret
		);
	}
	rl::end_scissor_mode();
}

fn RLColor console_line_color(ConsoleStream stream)
{
	switch (stream)
	{
		case ConsoleStream.COMMAND:
			return theme::current().panel_header;
		case ConsoleStream.STDERR:
			return theme::current().diag_error;
		case ConsoleStream.STDOUT:
			return theme::current().panel_text;
	}
}

fn RLColor console_adjust_color(RLColor color, int delta)
{
	int r = ((int)color[0] & 0xFF) + delta;
	int g = ((int)color[1] & 0xFF) + delta;
	int b = ((int)color[2] & 0xFF) + delta;
	if (r < 0) r = 0;
	if (g < 0) g = 0;
	if (b < 0) b = 0;
	if (r > 255) r = 255;
	if (g > 255) g = 255;
	if (b > 255) b = 255;
	return (RLColor) { (char)r, (char)g, (char)b, color[3] };
}

fn float draw_console_segment(
	RLFont font,
	EditorMetrics metrics,
	String text,
	float x,
	float y,
	RLColor fg,
	RLColor bg,
	bool has_bg,
	uint attrs
)
{
	if (text.len == 0) return 0.0f;
	@pool()
	{
		ZString z     = text.zstr_tcopy();
		float width   = rl::measure_text_ex(font, z, metrics.font_size, 0.0f)[0];
		RLColor color = fg;
		if ((attrs & SPAN_BOLD) != 0) color = console_adjust_color(color, 40);
		if ((attrs & SPAN_DIM) != 0) color = console_adjust_color(color, -50);
		if (has_bg)
		{
			rl::draw_rectangle_rec({ .x = x, .y = y, .width = width, .height = metrics.line_height }, bg);
		}
		rl::draw_text_ex(font, z, { x, y }, metrics.font_size, 0.0f, color);
		if ((attrs & SPAN_UNDERLINE) != 0)
		{
			rl::draw_rectangle_rec(
				{ .x = x, .y = y + metrics.font_size + 1.0f, .width = width, .height = 1.0f },
				color
			);
		}
		return width;
	};
}

fn void draw_console_line(RLFont font, EditorMetrics metrics, ConsoleLine* line, float x, float y)
{
	RLColor default_color = console_line_color(line.stream);
	if (line.span_count == 0 || !line.spans)
	{
		rl::draw_text_ex(font, (ZString)line.text.ptr, { x, y }, metrics.font_size, 0.0f, default_color);
		return;
	}
	usz cursor = 0;
	float px   = x;
	for (int i = 0; i < line.span_count; i++)
	{
		ConsoleSpan span = line.spans[i];
		if (span.start > cursor)
		{
			px += draw_console_segment(
				font,
				metrics,
				line.text[cursor:span.start - cursor],
				px,
				y,
				default_color,
				{ },
				false,
				0
			);
		}
		RLColor fg = span.fg;
		if (!span.fg[3]) fg = default_color;
		px += draw_console_segment(
			font,
			metrics,
			line.text[span.start:span.len],
			px,
			y,
			fg,
			span.bg,
			span.bg[3] != 0,
			span.attrs
		);
		cursor = span.start + span.len;
	}
	if (cursor < line.text.len)
	{
		draw_console_segment(
			font,
			metrics,
			line.text[cursor:line.text.len - cursor],
			px,
			y,
			default_color,
			{ },
			false,
			0
		);
	}
}

fn void draw_button(RLFont font, Rect r, String label, bool enabled)
{
	ui::ControlState state = ui::control_state(r, enabled, false);
	ui::row(r, ui::control_fill(state, theme::current()
		.panel_field, theme::current().topbar_hover, theme::current().panel_selected, theme::current().panel_bg_alt));
	float size     = (float)ui::tpx(13);
	RLVector2 text = rl::measure_text_ex(font, (ZString)label.ptr, size, 0.0f);
	RLColor color  = ui::control_text(state, theme::current().panel_text, theme::current().panel_disabled);
	rl::draw_text_ex(
		font,
		(ZString)label.ptr,
		{ r.x + (r.width - text[0]) / 2.0f, r.y + (r.height - text[1]) / 2.0f },
		size,
		0.0f,
		color
	);
}

fn String button_label(ConsoleButton button)
{
	switch (button)
	{
		case ConsoleButton.RUN:
			return "Run";
		case ConsoleButton.KILL:
			return "Kill";
		case ConsoleButton.CLEAR:
			return "Clear";
		case ConsoleButton.COPY:
			return "Copy";
		case ConsoleButton.COUNT:
			return "";
	}
}

fn void ConsolePanel.draw(
	&self,
	ConsoleManager* manager,
	Console* console,
	RLFont font,
	RLFont editor_font,
	EditorMetrics metrics
)
{
	if (!self.visible) return;
	Rect panel      = self.rect();
	Rect header     = self.header_rect();
	RLVector2 mouse = rl::get_mouse_position();
	Rect output     = self.output_rect();
	Rect input      = self.input_rect();

	float radius       = ui::corner_radius();
	RLColor panel_base = theme::current().panel_bg;
	if (skin::has_image(skin::SurfaceId.CONSOLE)) panel_base.a = 255;
	ui::rounded_top(panel, radius, panel_base);
	skin::draw_screen(skin::SurfaceId.CONSOLE, panel, radius);
	RLColor border = self.focused ? theme::current().card_focus : theme::current().panel_border;
	rl::draw_rectangle_rec(
		{ .x = panel.x + radius, .y = panel.y, .width = panel.width - radius * 2.0f, .height = 1.0f },
		border
	);
	rl::draw_rectangle_rec(
		{ .x = panel.x, .y = panel.y + radius, .width = 1.0f, .height = panel.height - radius },
		border
	);
	rl::draw_rectangle_rec(
		{ .x = panel.x + panel.width - 1.0f, .y = panel.y + radius, .width = 1.0f, .height = panel.height - radius },
		border
	);
	rl::draw_rectangle_rec(
		{
			.x = panel.x + panel.width / 2.0f - ui::pxf(18.0f),
			.y = panel.y + ui::pxf(2.0f),
			.width = ui::pxf(36.0f),
			.height = 2.0f
		},
		theme::current()
		.panel_dim);
	ui::separator_h({ .x = header.x, .y = header.y + header.height - 1.0f, .width = header.width, .height = 1.0f });

	float title_size = (float)ui::tpx(14);
	if (manager.sessions.len() <= 1)
	{
		rl::draw_text_ex(
			font,
			"Console",
			{ header.x, header.y + (header.height - title_size) / 2.0f },
			title_size,
			0.0f,
			theme::current()
			.panel_header);
	}
	else
	{
		float tab_size = (float)ui::tpx(12);
		for (int i = 0; i < (int)manager.sessions.len(); i++)
		{
			Rect tab = console_tab_rect(header, i);
			if (tab.x + tab.width > header.x + header.width - ui::pxf(130.0f)) break;
			bool active            = i == manager.active;
			ui::ControlState state = ui::control_state(tab, true, active);
			ui::row(tab, ui::control_fill(state, active ? theme::current()
				.panel_selected : theme::current()
					.panel_field, theme::current()
						.topbar_hover, theme::current().panel_selected, theme::current().panel_bg_alt));
			String title = manager.sessions[i].title;
			rl::draw_text_ex(
				font,
				title.zstr_tcopy(),
				{ tab.x + ui::pxf(8.0f), tab.y + (tab.height - tab_size) / 2.0f },
				tab_size,
				0.0f,
				active ? theme::current()
				.panel_text : theme::current().panel_dim);
			rl::draw_text_ex(
				font,
				"x",
				{ tab.x + tab.width - ui::pxf(14.0f), tab.y + (tab.height - tab_size) / 2.0f },
				tab_size,
				0.0f,
				theme::current()
				.panel_dim);
			if (ui::pointer_in(tab, mouse))
			{
				if (console_tab_close_at(manager, header, mouse))
				{
					ui::tooltip_shortcut(
						"Close Console Session",
						commands::command_def(commands::CommandId.CONSOLE_CLOSE_SESSION)
						.shortcut);
				}
				else
				{
					ui::tooltip_shortcut("Console Session", "");
				}
			}
		}
		Rect new_tab = console_new_tab_rect(manager, header);
		if (new_tab.x + new_tab.width <= header.x + header.width - ui::pxf(130.0f))
		{
			ui::ControlState state = ui::control_state(new_tab, true, false);
			ui::row(new_tab, ui::control_fill(state, theme::current()
				.panel_field, theme::current()
					.topbar_hover, theme::current().panel_selected, theme::current().panel_bg_alt));
			rl::draw_text_ex(
				font,
				"+",
				{ new_tab.x + ui::pxf(8.0f), new_tab.y + (new_tab.height - tab_size) / 2.0f },
				tab_size,
				0.0f,
				theme::current()
				.panel_header);
			if (ui::pointer_in(new_tab, mouse))
			{
				ui::tooltip_shortcut(
					"New Console Session",
					commands::command_def(commands::CommandId.CONSOLE_NEW_SESSION)
					.shortcut);
			}
		}
	}

	float status_size    = (float)ui::tpx(13);
	RLColor status_color = theme::current().panel_dim;
	if (console.runner.status == ConsoleStatus.RUNNING || console.runner.status == ConsoleStatus.KILLING)
	{
		status_color = theme::current().diag_warning;
	}
	else if (console.runner.status == ConsoleStatus.FAILED
		|| (console.runner.status == ConsoleStatus.EXITED && console.runner.exit_code != 0))
	{
		status_color = theme::current().diag_error;
	}
	@pool()
	{
		String status = console_status_label(console.runner.status);
		if (console.runner.status == ConsoleStatus.EXITED)
		{
			status = string::format(tmem, "Exit %d", console.runner.exit_code);
		}
		if (console.buffer.truncated)
		{
			status = string::format(tmem, "%s  (truncated)", status);
		}
		RLVector2 status_measure = rl::measure_text_ex(font, (ZString)status.ptr, status_size, 0.0f);
		rl::draw_text_ex(
			font,
			(ZString)status.ptr,
			{ header.x + header.width - status_measure[0], header.y + (header.height - status_size) / 2.0f },
			status_size,
			0.0f,
			status_color
		);
	};

	if (self.find_open)
	{
		float find_w = ui::pxf(260.0f);
		float max_w  = header.width - ui::pxf(170.0f);
		if (find_w > max_w) find_w = max_w;
		if (find_w < ui::pxf(120.0f)) find_w = ui::pxf(120.0f);
		Rect field = {
			.x = header.x + ui::pxf(86.0f),
			.y = header.y + ui::pxf(3.0f),
			.width = find_w,
			.height = header.height - ui::pxf(6.0f),
		};
		ui::row(field, theme::current().panel_field);
		String query    = self.find_query_view();
		float text_size = (float)ui::tpx(13);
		float pad       = ui::pxf(6.0f);
		String result   = "0/0";
		@pool()
		{
			if (self.find_count > 0) result = string::format(
				tmem,
				"%d/%d",
				(long)(self.find_index + 1),
				(long)self.find_count
			);
			float result_w = rl::measure_text_ex(font, result.zstr_tcopy(), text_size, 0.0f)[0];
			float inner    = field.width - pad * 2.0f - result_w - ui::pxf(8.0f);
			String display = query.len > 0 ? query : "Find output";
			RLColor color  = query.len > 0 ? theme::current().panel_text : theme::current().panel_dim;
			float text_w   = rl::measure_text_ex(font, display.zstr_tcopy(), text_size, 0.0f)[0];
			float x        = field.x + pad;
			if (text_w > inner) x -= text_w - inner;
			rl::begin_scissor_mode((int)(field.x + pad), (int)field.y, (int)(inner + pad), (int)field.height);
			rl::draw_text_ex(
				font,
				display.zstr_tcopy(),
				{ x, field.y + (field.height - text_size) / 2.0f },
				text_size,
				0.0f,
				color
			);
			if (query.len > 0)
			{
				rl::draw_rectangle_rec(
					{
						.x = x + text_w,
						.y = field.y + ui::pxf(4.0f),
						.width = 1.0f,
						.height = field.height - ui::pxf(8.0f)
					},
					theme::current()
					.panel_caret);
			}
			rl::end_scissor_mode();
			rl::draw_text_ex(
				font,
				result.zstr_tcopy(),
				{ field.x + field.width - pad - result_w, field.y + (field.height - text_size) / 2.0f },
				text_size,
				0.0f,
				theme::current()
				.panel_dim);
		};
	}

	if (console.pty_enabled && console.terminal_active)
	{
		self.draw_terminal(console, font, editor_font, metrics);
		return;
	}
	if (self.find_open) self.find_refresh(console);
	int scroll        = self.scroll_for(console, metrics);
	int visible       = self.visible_rows(metrics);
	float output_view = output.width - ui::pxf(PADDING) * 2.0f;
	float content     = self.output_width(console, metrics);
	self.output_scroll_x = console_clamp_hscroll(self.output_scroll_x, content, output_view);
	rl::begin_scissor_mode((int)output.x, (int)output.y, (int)output.width, (int)output.height);
	float text_x = output.x + ui::pxf(PADDING) - self.output_scroll_x;
	if (console.buffer.line_count() == 0)
	{
		ui::empty_state(font, output, "Console is empty", "Type a command below and press Enter");
	}

	if (self.find_open && self.find_count > 0)
	{
		for (int i = 0; i < visible; i++)
		{
			sz index          = (sz)scroll + (sz)i;
			ConsoleLine* line = console.buffer.line_at(index);
			if (!line) break;
			for (int m = 0; m < self.find_count; m++)
			{
				ConsoleFindMatch match = self.find_matches[m];
				if (match.line != index) continue;
				float x1      = text_x + (float)console_columns_before(line.text, match.start) * metrics.char_width;
				float x2      = text_x + (float)console_columns_before(
					line.text,
					match.start + match.len
				) * metrics.char_width;
				float y       = output.y + (float)i * metrics.line_height;
				RLColor color = m == self.find_index ? theme::current()
					.editor_match_current : theme::current().editor_match;
				rl::draw_rectangle_rec({ .x = x1, .y = y, .width = x2 - x1, .height = metrics.line_height }, color);
			}
		}
	}

	sz sel_start_line;
	usz sel_start_offset;
	sz sel_end_line;
	usz sel_end_offset;
	bool has_sel = self.selection_range(console, &sel_start_line, &sel_start_offset, &sel_end_line, &sel_end_offset);
	if (has_sel)
	{
		for (int i = 0; i < visible; i++)
		{
			sz index = (sz)scroll + (sz)i;
			if (index < sel_start_line || index > sel_end_line) continue;
			ConsoleLine* line = console.buffer.line_at(index);
			if (!line) break;
			usz a = index == sel_start_line ? sel_start_offset : 0;
			usz b = index == sel_end_line ? sel_end_offset : line.text.len;
			if (b <= a) continue;
			float x1 = text_x + (float)console_columns_before(line.text, a) * metrics.char_width;
			float x2 = text_x + (float)console_columns_before(line.text, b) * metrics.char_width;
			float y  = output.y + (float)i * metrics.line_height;
			rl::draw_rectangle_rec(
				{ .x = x1, .y = y, .width = x2 - x1, .height = metrics.line_height },
				theme::current()
				.editor_selection);
		}
	}

	for (int i = 0; i < visible; i++)
	{
		sz index = (sz)scroll + (sz)i;
		if (index >= console.buffer.line_count()) break;
		ConsoleLine* line = console.buffer.line_at(index);
		float y           = output.y + (float)i * metrics.line_height;
		draw_console_line(editor_font, metrics, line, text_x, y);
	}
	rl::end_scissor_mode();

	if (content > output_view)
	{
		Rect track = {
			.x = output.x + ui::pxf(PADDING),
			.y = output.y + output.height - ui::pxf(4.0f),
			.width = output_view,
			.height = ui::pxf(2.0f),
		};
		ui::draw_scrollbar(track, content, output_view, self.output_scroll_x, true, theme::current()
			.editor_scrollbar, theme::current().panel_dim, theme::current().panel_text);
	}

	int max_scroll = console_max_scroll((int)console.buffer.line_count(), visible);
	if (max_scroll > 0)
	{
		Rect track = {
			.x = panel.x + panel.width - ui::pxf(5.0f),
			.y = output.y + ui::pxf(2.0f),
			.width = ui::pxf(3.0f),
			.height = output.height - ui::pxf(4.0f),
		};
		ui::draw_scrollbar(
			track,
			(float)console.buffer.line_count(),
			(float)visible,
			(float)scroll,
			false,
			theme::current()
			.editor_scrollbar, theme::current().panel_dim, theme::current().panel_text);
	}

	ui::row(input, theme::current().panel_field);
	float prompt_size = (float)ui::tpx(14);
	rl::draw_text_ex(
		font,
		">",
		{ input.x + ui::pxf(PADDING), input.y + (input.height - prompt_size) / 2.0f },
		prompt_size,
		0.0f,
		theme::current()
		.panel_header);

	float button_space = (float)BUTTON_COUNT * ui::pxf(BUTTON_WIDTH) + (float)(BUTTON_COUNT - 1) * ui::pxf(BUTTON_GAP);
	Rect text_rect = {
		.x = input.x + ui::pxf(PADDING) + ui::pxf(14.0f),
		.y = input.y,
		.width = input.width - ui::pxf(PADDING) * 2.0f - ui::pxf(14.0f) - button_space,
		.height = input.height,
	};
	if (text_rect.width < ui::pxf(40.0f)) text_rect.width = ui::pxf(40.0f);

	self.refresh_completion(console);
	String view      = console.input.text_view();
	float cursor_x   = 0.0f;
	float text_width = 0.0f;
	@pool()
	{
		String prefix    = view[0:(usz)console.input.cursor];
		ZString prefix_z = prefix.zstr_tcopy();
		ZString view_z   = view.zstr_tcopy();
		cursor_x = rl::measure_text_ex(editor_font, prefix_z, metrics.font_size, 0.0f)[0];
		text_width = rl::measure_text_ex(editor_font, view_z, metrics.font_size, 0.0f)[0];
	};
	if (cursor_x - self.input_scroll > text_rect.width - ui::pxf(2.0f))
	{
		self.input_scroll = cursor_x - text_rect.width + ui::pxf(2.0f);
	}
	if (cursor_x - self.input_scroll < 0.0f) self.input_scroll = cursor_x;
	if (text_width <= text_rect.width) self.input_scroll = 0.0f;

	rl::begin_scissor_mode((int)text_rect.x, (int)text_rect.y, (int)text_rect.width, (int)text_rect.height);
	float text_y = input.y + (input.height - metrics.font_size) / 2.0f;
	rl::draw_text_ex(
		editor_font,
		console.input.zstr_view(),
		{ text_rect.x - self.input_scroll, text_y },
		metrics.font_size,
		0.0f,
		theme::current()
		.panel_text);
	float caret_x = text_rect.x - self.input_scroll + cursor_x;
	if (self.completion_active)
	{
		String ghost = self.completion_suffix(console);
		if (ghost.len > 0)
		{
			@pool()
			{
				rl::draw_text_ex(
					editor_font,
					ghost.zstr_tcopy(),
					{ caret_x, text_y },
					metrics.font_size,
					0.0f,
					theme::current()
					.panel_disabled);
			};
		}
	}
	rl::draw_rectangle_rec(
		{ .x = caret_x, .y = input.y + ui::pxf(6.0f), .width = 1.0f, .height = input.height - ui::pxf(12.0f) },
		theme::current()
		.panel_caret);
	rl::end_scissor_mode();

	for (int i = 0; i < BUTTON_COUNT; i++)
	{
		ConsoleButton button = (ConsoleButton)i;
		Rect r               = self.button_rect(button);
		draw_button(font, r, button_label(button), self.button_enabled(button, console));
	}
}