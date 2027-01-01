module yun::symbols;

import raylib6::rl;
import std::math::geometry;
import yun::commands;
import yun::input;
import yun::theme;
import yun::ui;

fn void Symbols.draw(&self, RLFont font)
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
	ui::popover_draw(panel);

	String query                   = self.query_view();
	ui::TextFieldStyle field_style = ui::text_field_style();
	field_style.padding_x = 6.0f * s;
	field_style.padding_y = 7.0f * s;
	ui::TextFieldView view = {
		.text = query,
		.placeholder = "Go to symbol...",
		.caret = query.len,
		.scroll = 0.0f,
	};
	view.active = query.len > 0;
	float pad     = 10.0f * s;
	float field_h = 30.0f * s;
	Rect field    = { .x = panel.x + pad, .y = panel.y + pad, .width = panel.width - pad * 2.0f, .height = field_h };
	ui::text_field_draw(font, field, view, 15.0f * ts, ui::ControlState.FOCUSED, field_style);

	@pool()
	{
		String status = string::format(tmem, "%d symbols", (long)self.matches.len());
		ui::text_draw(
			font,
			status,
			panel.x + pad,
			field.y + field_h + 6.0f * s,
			13.0f * ts,
			theme::current().panel_dim
		);
	};

	ui::ScrollList list = scroll_list_for(panel, (int)self.matches.len(), self.scroll);
	float list_y        = list.bounds.y;
	float list_h        = list.bounds.height;
	float row_h         = list.row_height;
	ui::separator_h({ .x = panel.x + 2.0f, .y = list_y - 1.0f, .width = panel.width - 4.0f, .height = 1.0f });
	RLVector2 mouse = input::mouse_position();
	int hover_row   = self.row_at_mouse(mouse);
	bool pressed    = input::mouse_button_down(rl::RLMouseButton.LEFT);
	if (hover_row >= 0)
	{
		ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	}
	else if (ui::pointer_in(field, mouse))
	{
		ui::request_cursor(rl::RLMouseCursor.IBEAM, 4);
	}
	ui::ListRowStyle row_style = ui::list_row_style();
	rl::begin_scissor_mode((int)panel.x + 2, (int)list_y, (int)panel.width - 4, (int)list_h);
	int shown = self.scroll + MAX_VISIBLE_ROWS;
	if (shown > (int)self.matches.len()) shown = (int)self.matches.len();
	for (int i = self.scroll; i < shown; i++)
	{
		SymbolRef ref     = self.matches[(sz)i];
		CardSymbols* file = &self.files[(sz)ref.file];
		Symbol* symbol    = &file.symbols[(sz)ref.index];
		Rect row_rect     = list.row_rect(i);
		float y           = row_rect.y;
		ui::ControlState row_state = ui::control_state_from(
			{
				.hovered = i == hover_row && i != self.selected,
				.pressed = i == hover_row && i != self.selected && pressed,
				.selected = i == self.selected,
			}
		);
		RLColor row_fill = ui::list_row_fill(row_state, row_style);
		if (row_fill[3] != 0) ui::row(row_rect, row_fill);

		float x = panel.x + pad;
		ui::text_draw(font, symbol.name, x, y + 3.0f * s, 15.0f * ts, theme::current().panel_text);

		if (query.len > 0)
		{
			usz[QUERY_MAX] positions;
			int score = commands::fuzzy_match(symbol.name, query, positions[0:QUERY_MAX]);
			if (score >= 0)
			{
				for (usz p = 0; p < query.len; p++)
				{
					usz pos = positions[p];
					if (pos >= symbol.name.len) break;
					float mx = x + ui::measure_text(font, symbol.name[0:pos], 15.0f * ts);
					ui::text_draw(font, symbol.name[pos:1], mx, y + 3.0f * s, 15.0f * ts, theme::current().panel_match);
				}
			}
		}

		@pool()
		{
			String right  = string::format(tmem, "%s  %s", kind_label(symbol.kind), self.relative(file.path));
			float right_w = ui::measure_text(font, right, 13.0f * ts);
			ui::text_draw(
				font,
				right,
				panel.x + panel.width - pad - right_w,
				y + 4.0f * s,
				13.0f * ts,
				theme::current().panel_dim
			);
		};
	}
	rl::end_scissor_mode();
	if (query.len > 0 && self.matches.len() == 0)
	{
		ui::empty_state(
			font,
			{ .x = panel.x + 2.0f, .y = list_y, .width = panel.width - 4.0f, .height = list_h },
			"No symbols",
			"Try a different name"
		);
	}
	int visible_rows = self.visible_rows();
	if ((int)self.matches.len() > visible_rows)
	{
		Rect track = {
			.x = panel.x + panel.width - (float)ui::px(5),
			.y = list_y,
			.width = (float)ui::px(3),
			.height = list_h,
		};
		list.draw_scrollbar(track);
	}
}