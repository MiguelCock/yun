module yun::console;

import raylib6::rl;
import std::math::geometry;
import yun::commands;
import yun::editor;
import yun::input;
import yun::skin;
import yun::theme;
import yun::ui;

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
	RLVector2 mouse = input::mouse_position();
	bool mouse_down = input::mouse_button_down(rl::RLMouseButton.LEFT);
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
		ui::text_draw_ex(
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
					ui::text_draw_ex(
						font,
						shown.zstr_tcopy(),
						{ tab.x + ui::pxf(8.0f), tab.y + (tab.height - tab_size) / 2.0f },
						tab_size,
						0.0f,
						tab_text
					);
				}
			};
			ui::text_draw_ex(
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
		ui::text_draw_ex(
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
			ui::text_draw_ex(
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
	ui::text_draw_ex(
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