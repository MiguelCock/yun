module yun::search;

import raylib6::rl;
import std::math::geometry;
import yun::input;
import yun::theme;
import yun::ui;

fn void Search.draw(&self, RLFont font)
{
	if (!self.open) return;

	float s    = ui::scale();
	float ts   = ui::text_scale();
	Rect panel = self.panel_rect();
	ui::popover_draw(panel);

	float pad                      = 10.0f * s;
	Rect field                     = self.query_rect();
	ui::TextFieldStyle field_style = ui::text_field_style();
	field_style.padding_x = 6.0f * s;
	field_style.padding_y = 7.0f * s;
	String query       = self.query_view();
	bool query_focused = self.field == 0;
	ui::TextFieldView query_view = {
		.text = query,
		.placeholder = "Search in project...",
		.caret = query.len,
		.scroll = 0.0f,
		.active = query_focused && query.len > 0,
	};
	ui::text_field_draw(
		font,
		field,
		query_view,
		15.0f * ts,
		query_focused ? ui::ControlState.FOCUSED : ui::ControlState.NORMAL,
		field_style
	);

	Rect replace_rect = self.replace_rect();
	if (self.replace_open)
	{
		ui::TextFieldStyle replace_style = field_style;
		replace_style.text = self.field == 1 ? theme::current().panel_text : theme::current().panel_dim;
		String replacement   = self.replacement_view();
		bool replace_focused = self.field == 1;
		ui::TextFieldView replace_view = {
			.text = replacement,
			.placeholder = "Replace with...",
			.caret = replacement.len,
			.scroll = 0.0f,
			.active = replace_focused,
		};
		ui::text_field_draw(
			font,
			replace_rect,
			replace_view,
			15.0f * ts,
			replace_focused ? ui::ControlState.FOCUSED : ui::ControlState.NORMAL,
			replace_style
		);
	}

	RLVector2 mouse = input::mouse_position();
	bool pressed    = input::mouse_button_down(rl::RLMouseButton.LEFT);
	Rect case_rect;
	Rect word_rect;
	self.chip_rects(&case_rect, &word_rect);
	ui::ChipStyle chip_style = ui::chip_style();
	chip_style.border_enabled = true;
	bool case_over = ui::pointer_in(case_rect, mouse);
	ui::ControlState case_state = ui::control_state_from(
		{
			.hovered = case_over,
			.pressed = case_over && pressed,
			.toggled = self.case_sensitive,
		}
	);
	ui::chip_draw(font, case_rect, "Case", 14.0f * ts, case_state, chip_style);
	bool word_over = ui::pointer_in(word_rect, mouse);
	ui::ControlState word_state = ui::control_state_from(
		{
			.hovered = word_over,
			.pressed = word_over && pressed,
			.toggled = self.whole_word,
		}
	);
	ui::chip_draw(font, word_rect, "Word", 14.0f * ts, word_state, chip_style);

	float status_y = case_rect.y + case_rect.height + 6.0f * s;
	@pool()
	{
		String status;
		if (query.len == 0)
		{
			status = "Type to search";
		}
		else if (self.scanning)
		{
			status = string::format(
				tmem,
				"Searching... %d files, %d matches",
				(long)self.groups.len(),
				(long)self.total_matches
			);
		}
		else
		{
			status = string::format(tmem, "%d matches in %d files", (long)self.total_matches, (long)self.groups.len());
		}
		ui::text_draw(font, status, panel.x + pad, status_y, 14.0f * ts, theme::current().panel_dim);
	};

	float list_y = self.list_y();
	ui::separator_h({ .x = panel.x + 2.0f, .y = list_y - 1.0f, .width = panel.width - 4.0f, .height = 1.0f });
	float list_h = panel.y + panel.height - list_y - pad;
	if (list_h < 0.0f) list_h = 0.0f;
	float row_h    = 20.0f * s;
	float header_h = 22.0f * s;
	int hover_row  = self.row_at_mouse(mouse);
	if (ui::pointer_in(field, mouse) || (self.replace_open && ui::pointer_in(replace_rect, mouse)))
	{
		ui::request_cursor(rl::RLMouseCursor.IBEAM, 4);
	}
	else if (case_over || word_over || hover_row >= 0)
	{
		ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	}
	ui::ListRowStyle row_style = ui::list_row_style();

	int ordinal = 0;
	int flat    = 0;
	float y     = list_y;
	bool done   = false;
	rl::begin_scissor_mode((int)panel.x + 2, (int)list_y, (int)panel.width - 4, (int)list_h);
	for (sz g = 0; g < self.groups.len() && !done; g++)
	{
		if (ordinal >= self.scroll)
		{
			Rect header_rect = ui::section_rect(
				{ .x = panel.x, .y = y, .width = panel.width, .height = header_h },
				header_h
			);
			ui::section_draw(font, header_rect, self.relative(self.groups[g].path), -1, 14.0f * ts);
			y += header_h;
			if (y > panel.y + panel.height) break;
		}
		ordinal++;
		for (sz m = 0; m < self.groups[g].matches.len(); m++)
		{
			SearchMatch* match = &self.groups[g].matches[m];
			if (ordinal >= self.scroll)
			{
				ui::ControlState row_state = ui::control_state_from(
					{
						.hovered = flat == hover_row && flat != self.selected,
						.pressed = flat == hover_row && flat != self.selected && pressed,
						.selected = flat == self.selected,
					}
				);
				Rect row_rect = {
					.x = panel.x + 2.0f,
					.y = y,
					.width = panel.width - 4.0f,
					.height = row_h,
				};
				RLColor row_fill = ui::list_row_fill(row_state, row_style);
				if (row_fill[3] != 0) ui::row(row_rect, row_fill);
				@pool()
				{
					String label = string::format(
						tmem,
						"%d:%d  %s",
						(long)(match.line + 1),
						(long)(match.column + 1),
						match.preview
					);
					ui::text_draw(
						font,
						label,
						panel.x + pad + 12.0f * s,
						y + 2.0f * s,
						14.0f * ts,
						theme::current().list_text
					);
				};
				y += row_h;
				if (y > panel.y + panel.height)
				{
					done = true;
					break;
				}
			}
			ordinal++;
			flat++;
		}
	}
	rl::end_scissor_mode();
	if (query.len > 0 && self.total_matches == 0 && !self.scanning)
	{
		ui::empty_state(
			font,
			{ .x = panel.x + 2.0f, .y = list_y, .width = panel.width - 4.0f, .height = list_h },
			"No matches",
			"Try a different query or toggle Case/Word"
		);
	}
	int visible_rows = self.visible_rows();
	if ((int)self.total_matches > visible_rows)
	{
		Rect track = {
			.x = panel.x + panel.width - (float)ui::px(5),
			.y = list_y,
			.width = (float)ui::px(3),
			.height = list_h,
		};
		ui::draw_scrollbar(
			track,
			(float)self.total_matches,
			(float)visible_rows,
			(float)self.scroll,
			false,
			theme::current().editor_scrollbar,
			theme::current().panel_dim,
			theme::current().panel_text
		);
	}
}