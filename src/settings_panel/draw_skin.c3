module yun::settings_panel;

import raylib6::rl;
import std::core::dstring;
import std::math;
import yun::config;
import yun::settings;
import yun::skin;
import yun::theme;
import yun::ui;

fn void Panel.draw_skin_row(
	&self,
	RLFont font,
	Rect panel,
	Row row,
	bool selected,
	ui::ControlState row_state,
	float y,
	config::Config* config
)
{
	SkinItem item       = row.skin;
	String label        = skin_item_label(item);
	Theme* t            = theme::current();
	RLColor label_color = settings_row_color(row_state, selected ? t.selection_text : t.list_text, 4.5f);
	RLColor description_color = settings_row_color(
		row_state,
		selected ? t.selection_text : t.panel_dim,
		selected ? 4.5f : 3.2f
	);
	ui::text_draw_elided(
		font,
		label,
		panel.x + (float)ui::px(PADDING) + (float)ui::px(ui::SPACE_4),
		y + (float)ui::px(ui::SPACE_8),
		ui::type_label(),
		panel.width - (float)ui::px(320),
		label_color
	);
	ui::text_draw_elided(
		font,
		skin_item_description(item),
		panel.x + (float)ui::px(PADDING) + (float)ui::px(ui::SPACE_4),
		y + (float)ui::px(27),
		ui::type_small(),
		panel.width - (float)ui::px(320),
		description_color
	);

	bool action = item == SkinItem.RELOAD || item == SkinItem.RESET || item == SkinItem.BROWSE;
	if (!action)
	{
		settings::SettingLayer source = self.skin_source(item, config);
		String source_text            = skin::source_label(source);
		float source_size             = ui::type_caption();
		float source_width            = ui::measure_text(font, source_text, source_size);
		RLColor source_base           = selected
			? t.selection_text
			: (source == settings::SettingLayer.DEFAULT ? t.panel_dim : t.header_text);
		RLColor source_color          = settings_row_color(row_state, source_base, 4.5f);
		ui::text_draw(
			font,
			source_text,
			panel.x + panel.width - (float)ui::px(260) - source_width - (float)ui::px(ui::SPACE_8),
			y + (float)ui::px(ui::SPACE_10),
			source_size,
			source_color
		);
	}

	@pool()
	{
		DString value_text;
		value_text.init(tmem, 64);
		if (self.skin_editing && self.skin_edit_item == item)
		{
			value_text.append_string((String)self.skin_edit_buf[0:self.skin_edit_len]);
			value_text.append_string("_");
		}
		else
		{
			self.skin_value_text(&value_text, item, config);
		}
		float value_size = ui::type_label();
		RLColor value_color = settings_row_color(
			row_state,
			selected ? t.selection_text : t.panel_dim,
			selected ? 4.5f : 3.2f
		);
		if (self.skin_editing && self.skin_edit_item == item)
		{
			value_color = skin_edit_value_color(row_state);
		}
		if (ui::measure_text(font, value_text.str_view(), value_size) > (float)ui::px(240))
		{
			ui::text_draw_elided(
				font,
				value_text.str_view(),
				panel.x + panel.width - (float)ui::px(PADDING) - (float)ui::px(240),
				y + (float)ui::px(ui::SPACE_8),
				value_size,
				(float)ui::px(240),
				value_color
			);
		}
		else
		{
			float width = ui::measure_text(font, value_text.str_view(), value_size);
			ui::text_draw(
				font,
				value_text.str_view(),
				panel.x + panel.width - (float)ui::px(PADDING) - width,
				y + (float)ui::px(ui::SPACE_8),
				value_size,
				value_color
			);
		}
		value_text.free();
	};
}

fn void Panel.draw_skin_page(&self, RLFont font, config::Config* config)
{
	Rect panel   = self.panel_rect();
	Rect clip    = self.list_bounds();
	float top    = clip.y;
	float limit  = top + clip.height;
	bool has_any = false;
	for (sz i = 0; i < self.rows.len(); i++)
	{
		if (self.rows[i].kind == RowKind.SKIN)
		{
			has_any = true;
			break;
		}
	}
	if (!has_any)
	{
		ui::empty_state(
			font,
			{
				.x = panel.x + (float)ui::px(PADDING),
				.y = top,
				.width = panel.width - (float)ui::px(PADDING * 2),
				.height = limit - top,
			},
			"No matching skin settings",
			"Try another search or clear the query."
		);
		return;
	}
	bool mouse_down = ui::interaction_pointer_down(rl::RLMouseButton.LEFT);
	bool clipped    = clip.height > 0.0f;
	if (clipped) ui::clip_draw_push(clip);
	for (int index = 0; index < (int)self.rows.len(); index++)
	{
		Row row          = self.rows[index];
		float row_height = row_view_height(row.kind);
		float y          = top + row.grid_y - self.scroll_px;
		if (y + row_height >= top && y <= limit)
		{
			if (row.kind == RowKind.HEADER)
			{
				Rect header = { .x = panel.x, .y = y, .width = panel.width, .height = row_height };
				draw_section_header(font, header, row.section, page_icon(row.page), true);
			}
			else
			{
				bool selected              = index == self.selected;
				bool hovered               = ui::interaction_is_hovered(self.row_widget(index));
				ui::ControlState row_state = row_control_state(selected, hovered, mouse_down);
				Rect row_rect = {
					.x = panel.x + 2.0f,
					.y = y,
					.width = panel.width - 4.0f,
					.height = row_height,
				};
				draw_row_fill(row_rect, row_state);
				if (row.kind == RowKind.SKIN) self.draw_skin_row(font, panel, row, selected, row_state, y, config);
			}
		}
		if (row.section_end)
		{
			float line_y = top + row.divider_y - self.scroll_px;
			if (line_y >= top && line_y <= limit) draw_section_divider(panel, line_y);
		}
	}
	if (clipped) ui::clip_draw_pop();
}