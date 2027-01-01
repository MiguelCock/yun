module yun::problems;

import raylib6::rl;
import std::math;
import yun::icons;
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
	Rect panel = self.panel_rect();
	panel.y -= self.motion.offset(ui::pxf(8.0f));
	ui::PanelStyle panel_style = ui::modal_style();
	ui::panel_draw(panel, panel_style);

	float icon_px    = icons::icon_size(ui::ICON_ACTION);
	float list_y     = panel.y + (float)PADDING * s + TITLE_HEIGHT * s;
	Rect header_rect = ui::panel_header_rect(panel, list_y - panel.y);
	ui::panel_header_surface(header_rect, panel_style);
	ui::HeaderIconLayout header_layout = ui::header_icon_layout(
		header_rect,
		(float)PADDING * s,
		(float)ui::px(ui::SPACE_8),
		icon_px,
		(float)ui::px(ui::SPACE_6)
	);
	icons::draw(icons::IconKind.PROBLEMS, header_layout.icon, theme::current().header_text);
	@pool()
	{
		String title = string::format(tmem, "Problems (%d)", (long)self.entries.len());
		ui::text_draw(
			font,
			title,
			header_layout.title.x,
			ui::text_center_y(header_layout.title, ui::type_title()),
			ui::type_title(),
			theme::current().header_text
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

	float row_h      = (float)ROW_HEIGHT * s;
	int max_rows     = self.max_visible_rows();
	Rect list_bounds = self.list_bounds();
	list_bounds.y = list_y;
	rl::begin_scissor_mode((int)list_bounds.x, (int)list_bounds.y, (int)list_bounds.width, (int)list_bounds.height);
	bool mouse_down        = ui::interaction_pointer_down(rl::RLMouseButton.LEFT);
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
				ui::type_small()
			);
			continue;
		}

		bool hovered           = ui::interaction_is_hovered(self.row_widget(index));
		ui::ControlState state = index == self.selected
			? ui::ControlState.SELECTED
			: ui::control_state_from(
				{
					.hovered = hovered,
					.pressed = hovered && mouse_down,
				}
			);
		ui::list_row_draw(font, row_rect, "", "", ui::type_body(), state, style);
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
				panel.x + (float)PADDING * s + ui::pxf((float)ui::SPACE_16),
				ui::text_center_y(row_rect, ui::type_body()),
				ui::type_body(),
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