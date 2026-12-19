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

fn void ConsolePanel.draw_path_bar(&self, Console* console, RLFont font, RLVector2 mouse, bool mouse_down)
{
	(void)mouse_down;
	Rect bar = self.path_rect();
	Rect field = {
		.x = bar.x,
		.y = bar.y + ui::pxf(2.0f),
		.width = bar.width,
		.height = bar.height - ui::pxf(4.0f),
	};
	if (field.height < 1.0f) return;
	ui::TextFieldStyle style = ui::text_field_style();
	style.padding_x = ui::pxf(6.0f);
	style.padding_y = ui::pxf(2.0f);
	RLColor bg = style.bg;
	ui::rounded_rect(field, style.radius, bg);
	if (self.path_editing)
	{
		if (style.border_enabled)
		{
			ui::rounded_rect_lines(field, style.radius, 1.0f, style.focus_border);
		}
		else
		{
			ui::focus_ring(field);
		}
	}
	else if (style.border_enabled)
	{
		ui::rounded_rect_lines(field, style.radius, 1.0f, style.border);
	}
	if (ui::pointer_in(field, mouse))
	{
		ui::request_cursor(rl::RLMouseCursor.IBEAM, 4);
		if (!self.path_editing)
		{
			ui::tooltip_shortcut(
				"Change Working Directory",
				commands::command_def(commands::CommandId.CONSOLE_FOCUS_PATH).shortcut
			);
		}
	}
	float text_size = (float)ui::tpx(12);
	float pad       = style.padding_x;
	float inner_w   = field.width - pad * 2.0f;
	if (inner_w <= 0.0f) return;
	@pool()
	{
		RLColor error_color = theme::current().diag_error;
		float error_w       = console.cwd_error.len > 0 ? ui::measure_text(font, console.cwd_error, text_size) : 0.0f;
		if (error_w > inner_w * 0.55f)
		{
			String shown_error = ui::elide_text(font, console.cwd_error, text_size, inner_w * 0.55f);
			error_w = ui::measure_text(font, shown_error, text_size);
			if (shown_error.len > 0)
			{
				ui::text_draw_in_rect(
					font,
					shown_error,
					{ .x = field.x + pad, .y = field.y, .width = inner_w, .height = field.height },
					field.x + field.width - pad - error_w,
					field.y + (field.height - text_size) / 2.0f,
					text_size,
					error_color
				);
			}
		}
		else if (console.cwd_error.len > 0)
		{
			ui::text_draw_in_rect(
				font,
				console.cwd_error,
				{ .x = field.x + pad, .y = field.y, .width = inner_w, .height = field.height },
				field.x + field.width - pad - error_w,
				field.y + (field.height - text_size) / 2.0f,
				text_size,
				error_color
			);
		}
		float path_w = inner_w - (error_w > 0.0f ? error_w + ui::pxf(8.0f) : 0.0f);
		if (path_w < ui::pxf(20.0f)) path_w = ui::pxf(20.0f);
		if (self.path_editing)
		{
			String view   = self.path_view();
			float caret_x = ui::text_caret_x(font, view, text_size, (usz)self.path_cursor);
			float scroll  = self.path_select_all
				? 0.0f
				: ui::text_scroll_to_caret(caret_x, path_w - ui::pxf(4.0f), 0.0f);
			Rect clip = {
				.x = field.x + pad,
				.y = field.y,
				.width = path_w,
				.height = field.height,
			};
			if (self.path_select_all && view.len > 0)
			{
				float selected_w = ui::measure_text(font, view, text_size);
				if (selected_w > path_w) selected_w = path_w;
				rl::draw_rectangle_rec(
					{
						.x = clip.x,
						.y = field.y + ui::pxf(3.0f),
						.width = selected_w,
						.height = field.height - ui::pxf(6.0f),
					},
					theme::current().editor_selection
				);
			}
			ui::text_draw_in_rect(
				font,
				view,
				clip,
				clip.x - scroll,
				field.y + (field.height - text_size) / 2.0f,
				text_size,
				style.text
			);
			float caret_screen = clip.x - scroll + caret_x;
			if (caret_screen < clip.x) caret_screen = clip.x;
			if (caret_screen > clip.x + clip.width - 1.0f) caret_screen = clip.x + clip.width - 1.0f;
			rl::draw_rectangle_rec(
				{
					.x = caret_screen,
					.y = field.y + ui::pxf(3.0f),
					.width = 1.0f,
					.height = field.height - ui::pxf(6.0f),
				},
				style.caret
			);
		}
		else
		{
			String display = console_display_cwd(tmem, console.root, console.cwd);
			String shown   = ui::elide_text(font, display, text_size, path_w);
			ui::text_draw_in_rect(
				font,
				shown,
				{ .x = field.x + pad, .y = field.y, .width = path_w, .height = field.height },
				field.x + pad,
				field.y + (field.height - text_size) / 2.0f,
				text_size,
				theme::ensure_contrast(theme::current().panel_text, bg, 4.5f)
			);
		}
	};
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
		RLColor panel_bg = theme::current().panel_bg;
		RLColor surface  = has_bg ? theme::blend(bg, panel_bg) : panel_bg;
		color = ansi_readable_color(color, surface);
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
		RLColor fg = console_span_fg_color(&span);
		if (!fg[3]) fg = default_color;
		RLColor bg = console_span_bg_color(&span);
		px += draw_console_segment(
			font,
			metrics,
			line.text[span.start:span.len],
			px,
			y,
			fg,
			bg,
			bg[3] != 0,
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
	bool mouse_down = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
	Rect output     = self.output_rect();
	Rect input      = self.input_rect();

	ui::PanelStyle panel_style = ui::panel_style_for(skin::SurfaceId.CONSOLE);
	panel_style.docked_bottom = true;
	panel_style.border = self.focused ? theme::current().focus_ring : panel_style.border;
	ui::panel_draw(panel, panel_style);
	rl::draw_rectangle_rec(
		{
			.x = panel.x + panel.width / 2.0f - ui::pxf(18.0f),
			.y = panel.y + ui::pxf(2.0f),
			.width = ui::pxf(36.0f),
			.height = 2.0f
		},
		theme::current().panel_dim
	);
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
			panel_style.header_text
		);
	}
	else
	{
		float tab_size            = (float)ui::tpx(12);
		ui::ButtonStyle tab_style = ui::button_style();
		for (int i = 0; i < (int)manager.sessions.len(); i++)
		{
			Rect tab = console_tab_rect(header, i);
			if (tab.x + tab.width > header.x + header.width - ui::pxf(130.0f)) break;
			bool active            = i == manager.active;
			ui::ControlState state = ui::control_state_full(tab, mouse, mouse_down, true, false, active, false);
			ui::button_surface(tab, state, tab_style);
			RLColor tab_text = active
				? ui::button_text_color(state, tab_style)
				: theme::ensure_contrast(theme::current().panel_dim, ui::button_fill(state, tab_style), 4.5f);
			String title     = manager.sessions[i].title;
			@pool()
			{
				String shown = ui::elide_text(font, title, tab_size, tab.width - ui::pxf(8.0f) - ui::pxf(18.0f));
				if (shown.len > 0)
				{
					rl::draw_text_ex(
						font,
						shown.zstr_tcopy(),
						{ tab.x + ui::pxf(8.0f), tab.y + (tab.height - tab_size) / 2.0f },
						tab_size,
						0.0f,
						tab_text
					);
				}
			};
			rl::draw_text_ex(
				font,
				"x",
				{ tab.x + tab.width - ui::pxf(14.0f), tab.y + (tab.height - tab_size) / 2.0f },
				tab_size,
				0.0f,
				tab_text
			);
			if (ui::pointer_in(tab, mouse))
			{
				ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
				if (console_tab_close_at(manager, header, mouse))
				{
					ui::tooltip_shortcut(
						"Close Console Session",
						commands::command_def(commands::CommandId.CONSOLE_CLOSE_SESSION).shortcut
					);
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
			ui::ControlState state    = ui::control_state_full(new_tab, mouse, mouse_down, true, false, false, false);
			ui::ButtonStyle new_style = ui::button_style();
			new_style.text = theme::current().header_text;
			ui::button_draw(font, new_tab, "+", tab_size, state, new_style);
			if (ui::pointer_in(new_tab, mouse))
			{
				ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
				ui::tooltip_shortcut(
					"New Console Session",
					commands::command_def(commands::CommandId.CONSOLE_NEW_SESSION).shortcut
				);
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
		float status_width = ui::measure_text(font, status, status_size);
		rl::draw_text_ex(
			font,
			(ZString)status.ptr,
			{ header.x + header.width - status_width, header.y + (header.height - status_size) / 2.0f },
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
		ui::TextFieldStyle field_style = ui::text_field_style();
		field_style.padding_x = ui::pxf(6.0f);
		ui::rounded_rect(field, field_style.radius, field_style.bg);
		if (field_style.border_enabled)
		{
			ui::rounded_rect_lines(field, field_style.radius, 1.0f, field_style.focus_border);
		}
		else
		{
			ui::focus_ring(field);
		}
		if (ui::pointer_in(field, mouse))
		{
			ui::request_cursor(rl::RLMouseCursor.IBEAM, 4);
		}
		String query    = self.find_query_view();
		float text_size = (float)ui::tpx(13);
		float pad       = field_style.padding_x;
		String result   = "0/0";
		@pool()
		{
			if (self.find_count > 0) result = string::format(
				tmem,
				"%d/%d",
				(long)(self.find_index + 1),
				(long)self.find_count
			);
			float result_w = ui::measure_text(font, result, text_size);
			float inner    = field.width - pad * 2.0f - result_w - ui::pxf(8.0f);
			String display = query.len > 0 ? query : "Find output";
			RLColor color  = query.len > 0 ? field_style.text : field_style.placeholder;
			float text_w   = ui::measure_text(font, display, text_size);
			float x        = field.x + pad - ui::text_scroll_to_caret(text_w, inner, 0.0f);
			Rect clip = {
				.x = field.x + pad,
				.y = field.y,
				.width = inner + pad,
				.height = field.height,
			};
			ui::text_draw_in_rect(
				font,
				display,
				clip,
				x,
				field.y + (field.height - text_size) / 2.0f,
				text_size,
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
					field_style.caret
				);
			}
			rl::draw_text_ex(
				font,
				result.zstr_tcopy(),
				{ field.x + field.width - pad - result_w, field.y + (field.height - text_size) / 2.0f },
				text_size,
				0.0f,
				field_style.placeholder
			);
		};
	}

	self.draw_path_bar(console, font, mouse, mouse_down);
	if (console.terminal_active)
	{
		if (self.find_open) self.find_refresh(console);
		self.draw_terminal(console, font, editor_font, metrics);
		return;
	}
	console.buffer.sync_theme();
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
				RLColor color = m == self.find_index
					? theme::current().editor_match_current
					: theme::current().editor_match;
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
				theme::current().editor_selection
			);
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
		ui::draw_scrollbar(
			track,
			content,
			output_view,
			self.output_scroll_x,
			true,
			theme::current().editor_scrollbar,
			theme::current().panel_dim,
			theme::current().panel_text
		);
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
			theme::current().editor_scrollbar,
			theme::current().panel_dim,
			theme::current().panel_text
		);
	}

	ui::TextFieldStyle input_style = ui::text_field_style();
	ui::rounded_rect(input, input_style.radius, input_style.bg);
	if (input_style.border_enabled)
	{
		ui::rounded_rect_lines(
			input,
			input_style.radius,
			1.0f,
			self.focused ? input_style.focus_border : input_style.border
		);
	}
	else if (self.focused)
	{
		ui::focus_ring(input);
	}
	float prompt_size = (float)ui::tpx(14);
	rl::draw_text_ex(
		font,
		">",
		{ input.x + ui::pxf(PADDING), input.y + (input.height - prompt_size) / 2.0f },
		prompt_size,
		0.0f,
		panel_style.header_text
	);

	float button_space = (float)BUTTON_COUNT * ui::pxf(BUTTON_WIDTH) + (float)(BUTTON_COUNT - 1) * ui::pxf(BUTTON_GAP);
	Rect text_rect = {
		.x = input.x + ui::pxf(PADDING) + ui::pxf(14.0f),
		.y = input.y,
		.width = input.width - ui::pxf(PADDING) * 2.0f - ui::pxf(14.0f) - button_space,
		.height = input.height,
	};
	if (text_rect.width < ui::pxf(40.0f)) text_rect.width = ui::pxf(40.0f);
	if (ui::pointer_in(text_rect, mouse))
	{
		ui::request_cursor(rl::RLMouseCursor.IBEAM, 4);
	}

	self.refresh_completion(console);
	String view      = console.input.text_view();
	float cursor_x   = ui::text_caret_x(editor_font, view, metrics.font_size, (usz)console.input.cursor);
	float text_width = ui::measure_text(editor_font, view, metrics.font_size);
	self.input_scroll = ui::text_scroll_to_caret(cursor_x, text_rect.width - ui::pxf(2.0f), self.input_scroll);
	if (text_width <= text_rect.width) self.input_scroll = 0.0f;

	float text_y = input.y + (input.height - metrics.font_size) / 2.0f;
	ui::text_draw_in_rect(
		editor_font,
		console.input.text_view(),
		text_rect,
		text_rect.x - self.input_scroll,
		text_y,
		metrics.font_size,
		input_style.text
	);
	float caret_x = text_rect.x - self.input_scroll + cursor_x;
	if (caret_x > text_rect.x + text_rect.width - 1.0f) caret_x = text_rect.x + text_rect.width - 1.0f;
	if (self.completion_active)
	{
		String ghost = self.completion_suffix(console);
		if (ghost.len > 0)
		{
			ui::text_draw_in_rect(
				editor_font,
				ghost,
				text_rect,
				caret_x,
				text_y,
				metrics.font_size,
				theme::current().panel_disabled
			);
		}
	}
	rl::draw_rectangle_rec(
		{ .x = caret_x, .y = input.y + ui::pxf(6.0f), .width = 1.0f, .height = input.height - ui::pxf(12.0f) },
		input_style.caret
	);

	for (int i = 0; i < BUTTON_COUNT; i++)
	{
		ConsoleButton button = (ConsoleButton)i;
		Rect r               = self.button_rect(button);
		ui::button_draw_enabled(
			font,
			r,
			button_label(button),
			(float)ui::tpx(13),
			self.button_enabled(button, console)
		);
	}
}