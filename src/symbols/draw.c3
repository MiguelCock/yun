module yun::symbols;

import raylib6::rl;
import std::math::geometry;
import yun::commands;
import yun::theme;
import yun::ui;

fn ui::ControlState symbols_row_state(bool selected, bool hovered, bool pressed)
{
	return ui::control_state_from(
		{
			.hovered = hovered && !selected,
			.pressed = pressed && hovered && !selected,
			.selected = selected,
		}
	);
}

fn RLColor symbols_row_text_color(ui::ControlState state, ui::ListRowStyle style)
{
	return ui::list_row_text_color(state, style);
}

fn RLColor symbols_row_meta_color(ui::ControlState state, ui::ListRowStyle style)
{
	if (state == ui::ControlState.DISABLED) return style.text_disabled;
	if (state == ui::ControlState.SELECTED || state == ui::ControlState.TOGGLED) return style.text_selected;
	return style.meta;
}

fn void Symbols.draw(&self, RLFont font)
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
	ui::popover_draw(panel);

	String query                   = self.query_view();
	ui::TextFieldStyle field_style = ui::text_field_style();
	field_style.padding_x = ui::pxf((float)ui::SPACE_6);
	field_style.padding_y = ui::pxf((float)ui::SPACE_8);
	ui::TextFieldView view = {
		.text = query,
		.placeholder = "Go to symbol...",
		.caret = query.len,
		.scroll = 0.0f,
	};
	view.active = query.len > 0;
	float pad     = 10.0f * s;
	float field_h = 30.0f * s;
	Rect field    = self.field_rect_for(panel);
	ui::text_field_draw(font, field, view, ui::type_label(), ui::ControlState.FOCUSED, field_style);

	@pool()
	{
		String status = string::format(tmem, "%d symbols", (long)self.matches.len());
		ui::text_draw(
			font,
			status,
			panel.x + pad,
			field.y + field_h + 6.0f * s,
			ui::type_small(),
			theme::current().panel_dim
		);
	};

	ui::ScrollList list = scroll_list_for(panel, (int)self.matches.len(), self.scroll);
	float list_y        = list.bounds.y;
	float list_h        = list.bounds.height;
	ui::separator_h({ .x = panel.x + 2.0f, .y = list_y - 1.0f, .width = panel.width - 4.0f, .height = 1.0f });
	bool mouse_down            = ui::interaction_pointer_down(rl::RLMouseButton.LEFT);
	ui::ListRowStyle row_style = ui::list_row_style();
	rl::begin_scissor_mode((int)list.bounds.x, (int)list.bounds.y, (int)list.bounds.width, (int)list.bounds.height);
	int shown = self.scroll + MAX_VISIBLE_ROWS;
	if (shown > (int)self.matches.len()) shown = (int)self.matches.len();
	for (int i = self.scroll; i < shown; i++)
	{
		SymbolRef ref              = self.matches[(sz)i];
		CardSymbols* file          = &self.files[(sz)ref.file];
		Symbol* symbol             = &file.symbols[(sz)ref.index];
		Rect row_rect              = list.row_rect(i);
		float y                    = row_rect.y;
		bool row_hovered           = ui::interaction_is_hovered(self.row_widget(i));
		ui::ControlState row_state = symbols_row_state(i == self.selected, row_hovered, mouse_down);
		RLColor row_fill           = ui::list_row_fill(row_state, row_style);
		if (row_fill[3] != 0) ui::row(row_rect, row_fill);
		RLColor row_text = symbols_row_text_color(row_state, row_style);

		float x         = panel.x + pad;
		float name_size = ui::type_body();
		float meta_size = ui::type_caption();
		float name_y    = ui::text_center_y(row_rect, name_size);
		ui::text_draw(font, symbol.name, x, name_y, name_size, row_text);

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
					float mx = x + ui::measure_text(font, symbol.name[0:pos], name_size);
					ui::text_draw(font, symbol.name[pos:1], mx, name_y, name_size, theme::current().panel_match);
				}
			}
		}

		@pool()
		{
			String right  = string::format(tmem, "%s  %s", kind_label(symbol.kind), self.relative(file.path));
			float right_w = ui::measure_text(font, right, meta_size);
			ui::text_draw(
				font,
				right,
				panel.x + panel.width - pad - right_w,
				ui::text_center_y(row_rect, meta_size),
				meta_size,
				symbols_row_meta_color(row_state, row_style)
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