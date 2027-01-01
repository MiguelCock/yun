module yun::problems;

import raylib6::rl;
import std::math;
import yun::icons;
import yun::input;
import yun::lsp;
import yun::theme;
import yun::ui;

fn RLColor severity_color(int severity)
{
	switch (severity)
	{
		case lsp::DIAGNOSTIC_ERROR:
			return theme::current().diag_error;
		case lsp::DIAGNOSTIC_WARNING:
			return theme::current().diag_warning;
		case lsp::DIAGNOSTIC_INFO:
			return theme::current().diag_info;
		default:
			return theme::current().diag_hint;
	}
}

fn String severity_letter(int severity)
{
	switch (severity)
	{
		case lsp::DIAGNOSTIC_ERROR:
			return "E";
		case lsp::DIAGNOSTIC_WARNING:
			return "W";
		case lsp::DIAGNOSTIC_INFO:
			return "I";
		default:
			return "H";
	}
}

fn void Problems.draw(&self, RLFont font)
{
	if (!self.open)
	{
		self.motion.update(false);
		return;
	}
	self.motion.update(true);

	float s    = ui::scale();
	float ts   = ui::text_scale();
	Rect panel = self.panel_rect();
	panel.y -= self.motion.offset(ui::pxf(8.0f));
	ui::PanelStyle panel_style = ui::modal_style();
	ui::panel_draw(panel, panel_style);

	float icon_px    = icons::icon_size(20);
	float list_y     = panel.y + (float)PADDING * s + TITLE_HEIGHT * s;
	Rect header_rect = ui::panel_header_rect(panel, list_y - panel.y);
	ui::panel_header_surface(header_rect, panel_style);
	ui::HeaderIconLayout header_layout = ui::header_icon_layout(
		header_rect,
		(float)PADDING * s,
		(float)PADDING * s,
		icon_px,
		(float)ui::px(6)
	);
	icons::draw(icons::IconKind.PROBLEMS, header_layout.icon, theme::current().header_text);
	@pool()
	{
		String title = string::format(tmem, "Problems (%d)", (long)self.entries.len());
		ui::text_draw(
			font,
			title,
			header_layout.title.x,
			header_layout.title.y,
			18.0f * ts,
			theme::current().panel_text
		);
	};
	ui::separator_h({ .x = panel.x + 2.0f, .y = list_y - 1.0f, .width = panel.width - 4.0f, .height = 1.0f });
	if (self.rows.len() == 0)
	{
		ui::empty_state(
			font,
			{
				.x = panel.x + 2.0f,
				.y = list_y,
				.width = panel.width - 4.0f,
				.height = panel.height - (list_y - panel.y)
			},
			"No problems",
			"Diagnostics from the language server appear here"
		);
		return;
	}

	float row_h  = (float)ROW_HEIGHT * s;
	int max_rows = (int)((panel.y + panel.height - list_y) / row_h) + 1;
	if (max_rows < 1) max_rows = 1;
	int shown = (int)self.rows.len() - self.scroll;
	if (shown > max_rows) shown = max_rows;
	rl::begin_scissor_mode((int)panel.x + 2, (int)list_y, (int)panel.width - 4, (int)((float)shown * row_h));
	RLVector2 mouse        = input::mouse_position();
	int hover_row          = self.row_at(mouse);
	bool pressed           = input::mouse_button_down(rl::RLMouseButton.LEFT);
	ui::ListRowStyle style = ui::list_row_style();
	ui::ScrollList list = {
		.bounds = {
			.x = panel.x + 2.0f,
			.y = list_y,
			.width = panel.width - 4.0f,
			.height = (float)max_rows * row_h,
		},
		.row_height = row_h,
		.row_count = (int)self.rows.len(),
		.scroll = self.scroll,
	};
	for (int slot = 0; slot < max_rows; slot++)
	{
		int index = self.scroll + slot;
		if (index >= (int)self.rows.len()) break;
		ProblemRow row = self.rows[index];
		Rect row_rect  = list.row_rect(index);

		if (row.header)
		{
			ui::section_draw(
				font,
				{
					.x = panel.x,
					.y = row_rect.y,
					.width = panel.width,
					.height = row_h,
				},
				row.label,
				-1,
				15.0f * ts
			);
			continue;
		}

		ui::ControlState state = index == self.selected
			? ui::ControlState.SELECTED
			: ui::control_state_from(
				{
					.hovered = index == hover_row,
					.pressed = index == hover_row && pressed,
				}
			);
		if (index == hover_row && ui::pointer_in(panel, mouse))
		{
			ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
		}
		ui::list_row_draw(font, row_rect, "", "", 16.0f * ts, state, style);
		ProblemEntry* entry = self.entry_at(row.entry);
		if (!entry) continue;
		@pool()
		{
			String label = string::format(
				tmem,
				"%s  %d:%d  %s",
				severity_letter(entry.severity),
				(long)(entry.line + 1),
				(long)(entry.character + 1),
				entry.message
			);
			ui::text_draw(
				font,
				label,
				panel.x + (float)PADDING * s + 16.0f * s,
				row_rect.y + 3.0f * s,
				16.0f * ts,
				ui::list_row_text_color(state, style)
			);
		};
	}
	rl::end_scissor_mode();
	Rect track = {
		.x = panel.x + panel.width - (float)ui::px(5),
		.y = list_y,
		.width = (float)ui::px(3),
		.height = (float)max_rows * row_h,
	};
	list.draw_scrollbar(track);
}