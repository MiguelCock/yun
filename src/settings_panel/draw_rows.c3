module yun::settings_panel;

import raylib6::rl;
import std::core::dstring;
import std::math;
import yun::commands;
import yun::config;
import yun::keymap;
import yun::settings;
import yun::icons;
import yun::theme;
import yun::ui;

fn void Panel.draw_setting_row(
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
	settings::SettingSpec spec = settings::spec(row.setting);
	Theme* t                   = theme::current();
	RLColor label_color        = settings_row_color(row_state, selected ? t.selection_text : t.list_text, 4.5f);
	RLColor description_color = settings_row_color(
		row_state,
		selected ? t.selection_text : t.panel_dim,
		selected ? 4.5f : 3.2f
	);
	ui::text_draw(
		font,
		spec.label,
		panel.x + (float)ui::px(PADDING) + (float)ui::px(ui::SPACE_4),
		y + (float)ui::px(ui::SPACE_8),
		ui::type_label(),
		label_color
	);
	ui::text_draw(
		font,
		spec.description,
		panel.x + (float)ui::px(PADDING) + (float)ui::px(ui::SPACE_4),
		y + (float)ui::px(27),
		ui::type_small(),
		description_color
	);

	@pool()
	{
		bool is_enum               = spec.kind == settings::SettingKind.ENUM;
		bool is_theme              = row.setting == settings::SettingId.APP_THEME;
		String source              = "default";
		settings::SettingLayer src = config.settings.source(row.setting);
		if (src == settings::SettingLayer.GLOBAL) source = "global";
		if (src == settings::SettingLayer.PROJECT) source = "project";
		float source_size = ui::type_caption();
		float source_w    = ui::measure_text(font, source, source_size);
		RLColor source_color = settings_row_color(
			row_state,
			selected ? t.selection_text : t.panel_dim,
			selected ? 4.5f : 3.2f
		);

		DString value_text;
		value_text.init(tmem, 48);
		if (self.editing && (int)row.setting == (int)self.edit_id)
		{
			value_text.append_string(self.edit_view());
			value_text.append_string("_");
		}
		else if (is_theme)
		{
			value_text.append_string(dropdown_option_label(row.setting, config.settings.get_string(row.setting)));
		}
		else
		{
			append_value(&value_text, config.settings.effective(row.setting), spec.kind);
		}
		float value_size   = ui::type_label();
		String value_show  = value_text.str_view();
		float chevron_slot = is_enum ? (float)ui::px(18) : 0.0f;
		float value_right  = panel.x + panel.width - (float)ui::px(PADDING) - chevron_slot;
		float value_max_w  = panel.x + panel.width - (float)ui::px(
			PADDING
		) - chevron_slot - (panel.x + panel.width - (float)ui::px(
			210
		) - source_w - (float)ui::px(8)) - (float)ui::px(10);
		if (value_max_w < (float)ui::px(120)) value_max_w = (float)ui::px(120);
		if (ui::measure_text(font, value_show, value_size) > value_max_w)
		{
			value_show = ui::elide_text(font, value_show, value_size, value_max_w);
		}
		float value_w  = ui::measure_text(font, value_show, value_size);
		float value_x  = value_right - value_w;
		float source_x = panel.x + panel.width - (float)ui::px(210) - source_w - (float)ui::px(8);
		if (source_x + source_w + (float)ui::px(8) > value_x - (float)ui::px(44))
		{
			source_x = value_x - (float)ui::px(44) - source_w - (float)ui::px(8);
		}
		if (source_x < panel.x + (float)ui::px(150)) source_x = panel.x + (float)ui::px(150);
		ui::text_draw(font, source, source_x, y + (float)ui::px(ui::SPACE_10), source_size, source_color);
		if (is_theme)
		{
			String raw = config.settings.get_string(row.setting);
			int ti     = theme::index_by_name(raw);
			if (ti < 0) ti = theme::index_of(raw);
			if (ti >= 0)
			{
				float sw_size = (float)ui::px(8);
				float sw_gap  = (float)ui::px(3);
				float sw_x    = value_x - sw_size * 3.0f - sw_gap * 2.0f - (float)ui::px(8);
				float sw_y    = y + (float)ui::px(17);
				ui::rounded_rect(
					{ .x = sw_x, .y = sw_y, .width = sw_size, .height = sw_size },
					(float)ui::px(2),
					theme::preview_bg(ti)
				);
				ui::rounded_rect(
					{ .x = sw_x + sw_size + sw_gap, .y = sw_y, .width = sw_size, .height = sw_size },
					(float)ui::px(2),
					theme::preview_surface(ti)
				);
				ui::rounded_rect(
					{ .x = sw_x + (sw_size + sw_gap) * 2.0f, .y = sw_y, .width = sw_size, .height = sw_size },
					(float)ui::px(2),
					theme::preview_accent(ti)
				);
			}
		}
		RLColor value_color = settings_row_color(
			row_state,
			selected ? t.selection_text : t.panel_dim,
			selected ? 4.5f : 3.2f
		);
		ui::text_draw(font, value_show, value_x, y + (float)ui::px(ui::SPACE_8), value_size, value_color);
		if (is_enum)
		{
			float icon_size = icons::icon_size(ui::ICON_INLINE);
			icons::draw(
				icons::IconKind.CHEVRON_DOWN,
				{
					.x = value_right + chevron_slot - icon_size,
					.y = y + (row_height_for_value(row) - icon_size) * 0.5f,
					.width = icon_size,
					.height = icon_size,
				},
				value_color
			);
		}
		value_text.free();
	};
}

fn void Panel.draw_command_row(
	&self,
	RLFont font,
	Rect panel,
	Row row,
	bool selected,
	ui::ControlState row_state,
	float y,
	keymap::Keymap* keymap,
	config::Config* config
)
{
	commands::CommandId id = row.command;
	Theme* t               = theme::current();
	RLColor label_color    = settings_row_color(row_state, selected ? t.selection_text : t.control_text, 4.5f);
	ui::text_draw(
		font,
		commands::command_def(id).label,
		panel.x + (float)ui::px(PADDING) + (float)ui::px(ui::SPACE_4),
		y + (float)ui::px(ui::SPACE_8),
		ui::type_label(),
		label_color
	);

	bool capturing = self.capturing && (int)id == (int)self.capture_id;
	bool conflict  = keymap.conflicts((int)id);
	@pool()
	{
		String source = "default";
		String chord;
		settings::SettingLayer layer;
		if (config.keymap_override(commands::command_name(id), &chord, &layer))
		{
			source = layer == settings::SettingLayer.PROJECT ? "project" : "global";
		}
		float source_size = ui::type_caption();
		float source_w    = ui::measure_text(font, source, source_size);
		RLColor source_color = settings_row_color(
			row_state,
			selected ? t.selection_text : t.panel_dim,
			selected ? 4.5f : 3.2f
		);
		ui::text_draw(
			font,
			source,
			panel.x + panel.width - (float)ui::px(210) - source_w - (float)ui::px(ui::SPACE_8),
			y + (float)ui::px(ui::SPACE_10),
			source_size,
			source_color
		);

		String text = capturing ? "Press a chord..." : keymap.shortcut(id);
		if (text.len == 0) text = "(unbound)";
		float value_size = ui::type_label();
		float value_w    = ui::measure_text(font, text, value_size);
		RLColor color = settings_row_color(
			row_state,
			selected ? t.selection_text : t.panel_dim,
			selected ? 4.5f : 3.2f
		);
		if (conflict || capturing) color = settings_row_color(row_state, t.panel_match, 4.5f);
		ui::text_draw(
			font,
			text,
			panel.x + panel.width - (float)ui::px(PADDING) - value_w,
			y + (float)ui::px(ui::SPACE_8),
			value_size,
			color
		);
	};
}
fn float row_height_for_value(Row row)
{
	return row_view_height(row.kind);
}