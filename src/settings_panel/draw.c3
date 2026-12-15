module yun::settings_panel;

import raylib6::rl;
import std::core::dstring;
import std::math;
import yun::commands;
import yun::config;
import yun::keymap;
import yun::settings;
import yun::skin;
import yun::icons;
import yun::theme;
import yun::ui;

fn void draw_text(RLFont font, String text, float x, float y, float size, RLColor color)
{
	if (text.len == 0) return;
	@pool()
	{
		rl::draw_text_ex(font, text.zstr_tcopy(), { x, y }, size, 0.0f, color);
	};
}

fn void draw_text_clipped(RLFont font, String text, float x, float y, float size, float max_width, RLColor color)
{
	if (text.len == 0) return;
	@pool()
	{
		String shown = ui::elide_text(font, text, size, max_width);
		if (shown.len > 0) draw_text(font, shown, x, y, size, color);
	};
}

fn String Panel.binding_source(&self, commands::CommandId id, config::Config* config)
{
	if (config == null) return "default";
	String chord;
	settings::SettingLayer layer;
	if (!config.keymap_override(commands::command_name(id), &chord, &layer)) return "default";
	return layer == settings::SettingLayer.PROJECT ? "project" : "global";
}

fn String Panel.key_empty_title(&self)
{
	if (self.query_len > 0) return "No matching keybindings";
	switch (self.key_filter)
	{
		case KeyFilter.CONFLICTS:
			return "No shortcut conflicts";
		case KeyFilter.MODIFIED:
			return "No modified bindings";
		case KeyFilter.UNBOUND:
			return "No unbound commands";
		case KeyFilter.ALL:
		case KeyFilter.COUNT:
			return "No keybindings";
	}
}

fn String Panel.key_empty_hint(&self)
{
	if (self.query_len > 0) return "Try another search or filter.";
	switch (self.key_filter)
	{
		case KeyFilter.CONFLICTS:
			return "Every shortcut is unique in its context.";
		case KeyFilter.MODIFIED:
			return "Every shortcut is at its default.";
		case KeyFilter.UNBOUND:
			return "Every command has a shortcut.";
		case KeyFilter.ALL:
		case KeyFilter.COUNT:
			return "";
	}
}


fn icons::IconKind page_icon(settings::SettingPage page)
{
	switch (page)
	{
		case settings::SettingPage.GENERAL:
			return icons::IconKind.SETTINGS;
		case settings::SettingPage.APPEARANCE:
			return icons::IconKind.THEME;
		case settings::SettingPage.EDITOR:
			return icons::IconKind.SYMBOLS;
		case settings::SettingPage.CANVAS:
			return icons::IconKind.MAXIMIZE;
		case settings::SettingPage.INTEGRATIONS:
			return icons::IconKind.CONNECTIONS;
		case settings::SettingPage.KEYS:
			return icons::IconKind.KEYBOARD;
		case settings::SettingPage.CONSOLE:
			return icons::IconKind.CONSOLE;
		case settings::SettingPage.ADVANCED:
			return icons::IconKind.SETTINGS;
		case settings::SettingPage.SKIN:
			return icons::IconKind.THEME;
		case settings::SettingPage.COUNT:
			return icons::IconKind.SETTINGS;
	}
}

fn void Panel.draw_key_filters(&self, RLFont font)
{
	for (int i = 0; i < (int)KEY_FILTER_LABELS.len; i++)
	{
		Rect r                 = self.filter_rect(i);
		bool active            = (int)self.key_filter == i;
		ui::ControlState state = ui::control_state(r, true, active);
		ui::rounded_rect(r, ui::row_radius(), ui::control_fill(state, active ? theme::current()
			.panel_selected : theme::current()
				.panel_field, theme::current()
					.topbar_hover, theme::current().panel_selected, theme::current().panel_bg_alt));
		draw_text(
			font,
			key_filter_label((KeyFilter)i),
			r.x + (float)ui::px(10),
			r.y + (float)ui::px(6),
			(float)ui::tpx(14),
			active ? theme::current()
			.panel_text : theme::current().panel_dim);
	}
}

fn void Panel.draw_key_card(
	&self,
	RLFont font,
	Rect card,
	int index,
	bool selected,
	bool hovered,
	bool pressed,
	keymap::Keymap* keymap,
	config::Config* config
)
{
	Row row                = self.rows[index];
	commands::CommandId id = row.command;
	RLColor fill           = theme::current().panel_field;
	if (selected)
	{
		fill = theme::current().panel_bg_alt;
	}
	else if (hovered)
	{
		fill = pressed ? theme::current().panel_selected : theme::current().topbar_hover;
		if (pressed) fill[3] = 80;
	}
	ui::rounded_rect(card, ui::row_radius(), fill);
	ui::rounded_rect_lines(card, ui::row_radius(), selected ? 2.0f : 1.0f, selected ? theme::current()
		.card_focus : theme::current().panel_border);

	String source      = self.binding_source(id, config);
	float source_size  = (float)ui::tpx(13);
	float source_width = ui::measure_text(font, source, source_size);
	float pad          = (float)ui::px(10);
	draw_text(
		font,
		source,
		card.x + card.width - pad - source_width,
		card.y + (float)ui::px(8),
		source_size,
		source.compare_to("default") == 0 ? theme::current()
		.panel_dim : theme::current().panel_header);
	draw_text_clipped(font, commands::command_def(id)
		.label, card.x + pad, card.y + (float)ui::px(
			5
		), (float)ui::tpx(19), card.width - pad * 2.0f - source_width - (float)ui::px(8), theme::current()
			.panel_text);
	draw_text_clipped(
		font,
		commands::command_description(id),
		card.x + pad,
		card.y + (float)ui::px(26),
		(float)ui::tpx(14),
		card.width - pad * 2.0f,
		theme::current()
		.panel_dim);

	Rect chip         = self.key_chip_rect(index, keymap);
	bool capturing    = self.capturing && (int)id == (int)self.capture_id;
	bool unbound      = !capturing && keymap != null && keymap.shortcut(id).len == 0;
	RLColor chip_text = capturing ? theme::current()
		.panel_match : (unbound ? theme::current().panel_dim : theme::current().panel_text);
	ui::rounded_rect(chip, ui::row_radius(), theme::current().panel_bg_alt);
	draw_text(
		font,
		self.key_chip_text(id, keymap),
		chip.x + (float)ui::px(8),
		chip.y + (chip.height - (float)ui::tpx(15)) * 0.5f,
		(float)ui::tpx(15),
		chip_text
	);

	if (self.command_conflict(id))
	{
		String marker     = "conflict";
		float marker_size = (float)ui::tpx(12);
		float marker_w    = ui::measure_text(font, marker, marker_size);
		draw_text(
			font,
			marker,
			card.x + card.width - pad - marker_w,
			card.y + (float)ui::px(50),
			marker_size,
			theme::current()
			.panel_match);
	}
}

fn void Panel.draw_key_grid(&self, RLFont font, keymap::Keymap* keymap, config::Config* config)
{
	Rect panel   = self.panel_rect();
	float top    = self.keys_list_top();
	float limit  = panel.y + panel.height - (float)ui::px(FOOTER_HEIGHT);
	bool has_any = false;
	for (sz i = 0; i < self.rows.len(); i++)
	{
		if (self.rows[i].kind == RowKind.COMMAND)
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
			self.key_empty_title(),
			self.key_empty_hint()
		);
		return;
	}

	RLVector2 mouse = rl::get_mouse_position();
	bool pressed    = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
	int hover       = self.row_at(mouse);
	rl::begin_scissor_mode((int)panel.x, (int)top, (int)panel.width, (int)(limit - top));
	for (int i = 0; i < (int)self.rows.len(); i++)
	{
		Rect r = self.key_rect(i);
		if (r.y + r.height < top || r.y > limit) continue;
		Row row = self.rows[i];
		if (row.kind == RowKind.HEADER)
		{
			draw_text(
				font,
				row.section,
				r.x + (float)ui::px(4),
				r.y + (float)ui::px(5),
				(float)ui::tpx(18),
				theme::current()
				.panel_header);
			ui::separator_h(
				{
					.x = r.x,
					.y = r.y + r.height - (float)ui::px(2),
					.width = r.width,
					.height = 1.0f,
				}
			);
			continue;
		}
		bool selected = i == self.selected;
		bool hovered  = i == hover;
		if (row.kind == RowKind.ACTION)
		{
			RLColor fill = theme::current().panel_field;
			if (selected)
			{
				fill = theme::current().panel_bg_alt;
			}
			else if (hovered)
			{
				fill = pressed ? theme::current().panel_selected : theme::current().topbar_hover;
				if (pressed) fill[3] = 80;
			}
			ui::rounded_rect(r, ui::row_radius(), fill);
			draw_text(
				font,
				"Reset all keybindings in this scope",
				r.x + (float)ui::px(10),
				r.y + (float)ui::px(9),
				(float)ui::tpx(17),
				theme::current()
				.panel_text);
			continue;
		}
		self.draw_key_card(font, r, i, selected, hovered, pressed, keymap, config);
	}
	rl::end_scissor_mode();
}

fn void Panel.draw_skin_row(&self, RLFont font, Rect panel, Row row, bool selected, float y, config::Config* config)
{
	SkinItem item = row.skin;
	String label  = skin_item_label(item);
	draw_text_clipped(
		font,
		label,
		panel.x + (float)ui::px(PADDING) + (float)ui::px(4),
		y + (float)ui::px(5),
		(float)ui::tpx(19),
		panel.width - (float)ui::px(320),
		theme::current()
		.panel_text);
	draw_text_clipped(
		font,
		skin_item_description(item),
		panel.x + (float)ui::px(PADDING) + (float)ui::px(4),
		y + (float)ui::px(25),
		(float)ui::tpx(14),
		panel.width - (float)ui::px(320),
		theme::current()
		.panel_dim);

	bool action = item == SkinItem.RELOAD || item == SkinItem.RESET || item == SkinItem.BROWSE;
	if (!action)
	{
		settings::SettingLayer source = self.skin_source(item, config);
		String source_text            = skin::source_label(source);
		float source_size             = (float)ui::tpx(15);
		float source_width            = ui::measure_text(font, source_text, source_size);
		draw_text(
			font,
			source_text,
			panel.x + panel.width - (float)ui::px(260) - source_width - (float)ui::px(8),
			y + (float)ui::px(11),
			source_size,
			source == settings::SettingLayer.DEFAULT ? theme::current()
			.panel_dim : theme::current().panel_header);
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
		float value_size = (float)ui::tpx(20);
		if (ui::measure_text(font, value_text.str_view(), value_size) > (float)ui::px(240))
		{
			draw_text_clipped(
				font,
				value_text.str_view(),
				panel.x + panel.width - (float)ui::px(PADDING) - (float)ui::px(240),
				y + (float)ui::px(6),
				value_size,
				(float)ui::px(240),
				selected ? theme::current()
				.panel_text : theme::current().panel_dim);
		}
		else
		{
			float width = ui::measure_text(font, value_text.str_view(), value_size);
			draw_text(
				font,
				value_text.str_view(),
				panel.x + panel.width - (float)ui::px(PADDING) - width,
				y + (float)ui::px(6),
				value_size,
				self.skin_editing && self.skin_edit_item == item ? theme::current()
				.panel_match : (selected ? theme::current().panel_text : theme::current().panel_dim));
		}
		value_text.free();
	};
}

fn void Panel.draw_skin_page(&self, RLFont font, config::Config* config)
{
	Rect panel   = self.panel_rect();
	float y      = self.list_y();
	float limit  = panel.y + panel.height - (float)ui::px(FOOTER_HEIGHT);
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
				.y = y,
				.width = panel.width - (float)ui::px(PADDING * 2),
				.height = limit - y,
			},
			"No matching skin settings",
			"Try another search or clear the query."
		);
		return;
	}
	RLVector2 mouse = rl::get_mouse_position();
	int hover_row   = self.row_at(mouse);
	bool pressed    = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
	for (int index = self.scroll; index < (int)self.rows.len(); index++)
	{
		if (y >= limit) break;
		Row row = self.rows[index];
		if (row.kind == RowKind.HEADER)
		{
			float header_icon = icons::icon_size(16);
			icons::draw(
				page_icon(row.page),
				{
					.x = panel.x + (float)ui::px(PADDING),
					.y = y + (float)ui::px(7),
					.width = header_icon,
					.height = header_icon,
				},
				theme::current()
				.panel_header);
			draw_text(
				font,
				row.section,
				panel.x + (float)ui::px(PADDING) + header_icon + (float)ui::px(6),
				y + (float)ui::px(7),
				(float)ui::tpx(18),
				theme::current()
				.panel_header);
			y += (float)ui::px(HEADER_HEIGHT);
			continue;
		}
		bool selected = index == self.selected;
		if (selected)
		{
			ui::row(
				{
					.x = panel.x + 2.0f,
					.y = y,
					.width = panel.width - 4.0f,
					.height = (float)ui::px(ROW_HEIGHT),
				},
				theme::current()
				.panel_selected);
		}
		else if (index == hover_row)
		{
			ui::row(
				{
					.x = panel.x + 2.0f,
					.y = y,
					.width = panel.width - 4.0f,
					.height = (float)ui::px(ROW_HEIGHT),
				},
				pressed ? theme::current()
				.panel_selected : theme::current().panel_bg_alt);
		}
		if (row.kind == RowKind.SKIN) self.draw_skin_row(font, panel, row, selected, y, config);
		y += (float)ui::px(ROW_HEIGHT);
	}
}

fn void Panel.draw(&self, RLFont font, bool project_open, keymap::Keymap* keymap, config::Config* config)
{
	if (!self.open) return;

	Rect outer   = self.outer_rect();
	Rect panel   = self.panel_rect();
	Rect sidebar = self.sidebar_rect();
	ui::floating_panel(outer, theme::current().panel_bg, theme::current().panel_border);
	ui::rounded_rect(sidebar, ui::corner_radius(), theme::current().panel_bg_alt);
	rl::draw_line(
		(int)(sidebar.x + sidebar.width),
		(int)sidebar.y,
		(int)(sidebar.x + sidebar.width),
		(int)(sidebar.y + sidebar.height),
		theme::current()
		.panel_border);

	float title_icon = icons::icon_size(20);
	icons::draw(
		icons::IconKind.SETTINGS,
		{
			.x = sidebar.x + (float)ui::px(PADDING),
			.y = sidebar.y + (float)ui::px(12),
			.width = title_icon,
			.height = title_icon
		},
		theme::current()
		.panel_header);
	draw_text(
		font,
		"Settings",
		sidebar.x + (float)ui::px(PADDING) + title_icon + (float)ui::px(8),
		sidebar.y + (float)ui::px(12),
		(float)ui::tpx(22),
		theme::current()
		.panel_header);

	for (int i = 0; i < (int)settings::SettingPage.COUNT; i++)
	{
		Rect pr                = self.page_rect(i);
		bool active            = i == (int)self.page;
		ui::ControlState state = ui::control_state(pr, true, active);
		ui::row(pr, ui::control_fill(state, active ? theme::current()
			.panel_selected : theme::current()
				.panel_field, theme::current()
					.topbar_hover, theme::current().panel_selected, theme::current().panel_bg_alt));
		float icon_size = icons::icon_size(16);
		icons::draw(
			page_icon((settings::SettingPage)i),
			{
				.x = pr.x + (float)ui::px(6),
				.y = pr.y + (pr.height - icon_size) * 0.5f,
				.width = icon_size,
				.height = icon_size,
			},
			i == (int)self.page ? theme::current()
			.panel_text : theme::current().panel_dim);
		draw_text(
			font,
			settings::page_label((settings::SettingPage)i),
			pr.x + (float)ui::px(6) + icon_size + (float)ui::px(6),
			pr.y + (float)ui::px(5),
			(float)ui::tpx(18),
			i == (int)self.page ? theme::current()
			.panel_text : theme::current().panel_dim);
	}

	Rect global_scope             = self.scope_rect(false);
	Rect project_scope            = self.scope_rect(true);
	bool project_enabled          = project_open;
	ui::ControlState global_state = ui::control_state(global_scope, true, self.scope == settings::SettingLayer.GLOBAL);
	ui::ControlState project_state = ui::control_state(
		project_scope,
		project_enabled,
		self.scope == settings::SettingLayer.PROJECT
	);
	ui::rounded_rect(
		global_scope,
		ui::row_radius(),
		ui::control_fill(global_state, self.scope == settings::SettingLayer.GLOBAL ? theme::current()
		.panel_selected : theme::current()
			.panel_field, theme::current()
				.topbar_hover, theme::current().panel_selected, theme::current().panel_bg_alt));
	ui::rounded_rect(
		project_scope,
		ui::row_radius(),
		ui::control_fill(project_state, self.scope == settings::SettingLayer.PROJECT ? theme::current()
		.panel_selected : theme::current()
			.panel_field, theme::current()
				.topbar_hover, theme::current().panel_selected, theme::current().panel_bg_alt));
	draw_text(
		font,
		"Global",
		global_scope.x + (float)ui::px(12),
		global_scope.y + (float)ui::px(6),
		(float)ui::tpx(16),
		theme::current()
		.panel_text);
	draw_text(
		font,
		"Project",
		project_scope.x + (float)ui::px(12),
		project_scope.y + (float)ui::px(6),
		(float)ui::tpx(16),
		project_enabled ? theme::current()
		.panel_text : theme::current().panel_disabled);

	Rect field = self.field_rect();
	ui::rounded_rect(field, ui::row_radius(), theme::current().panel_field);
	String query = self.query_view();
	draw_text(font, query, field.x + (float)ui::px(8), field.y + (float)ui::px(8), (float)ui::tpx(20), theme::current()
		.panel_text);
	if (query.len == 0)
	{
		draw_text(
			font,
			"Search settings and commands",
			field.x + (float)ui::px(8),
			field.y + (float)ui::px(8),
			(float)ui::tpx(20),
			theme::current()
			.panel_dim);
	}
	float query_width = 0.0f;
	if (query.len > 0)
	{
		@pool()
		{
			query_width = rl::measure_text_ex(font, query.zstr_tcopy(), (float)ui::tpx(20), 0.0f)[0];
		};
	}
	rl::draw_rectangle(
		(int)(field.x + (float)ui::px(8) + query_width + 1.0f),
		(int)(field.y + (float)ui::px(8)),
		2,
		ui::px(20),
		theme::current()
		.panel_caret);

	if (self.page == settings::SettingPage.KEYS)
	{
		self.draw_key_filters(font);
		self.draw_key_grid(font, keymap, config);
	}
	else if (self.page == settings::SettingPage.SKIN)
	{
		self.draw_skin_page(font, config);
	}
	else
	{
		float y         = self.list_y();
		float limit     = panel.y + panel.height - (float)ui::px(FOOTER_HEIGHT);
		RLVector2 mouse = rl::get_mouse_position();
		int hover_row   = self.row_at(mouse);
		bool pressed    = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
		for (int index = self.scroll; index < (int)self.rows.len(); index++)
		{
			if (y >= limit) break;
			Row row = self.rows[index];
			if (row.kind == RowKind.HEADER)
			{
				float header_icon = icons::icon_size(16);
				icons::draw(
					page_icon(row.page),
					{
						.x = panel.x + (float)ui::px(PADDING),
						.y = y + (float)ui::px(7),
						.width = header_icon,
						.height = header_icon,
					},
					theme::current()
					.panel_header);
				draw_text(
					font,
					row.section,
					panel.x + (float)ui::px(PADDING) + header_icon + (float)ui::px(6),
					y + (float)ui::px(7),
					(float)ui::tpx(18),
					theme::current()
					.panel_header);
				y += (float)ui::px(HEADER_HEIGHT);
				continue;
			}
			bool selected = index == self.selected;
			if (selected)
			{
				ui::row(
					{
						.x = panel.x + 2.0f,
						.y = y,
						.width = panel.width - 4.0f,
						.height = (float)ui::px(ROW_HEIGHT),
					},
					theme::current()
					.panel_selected);
			}
			else if (index == hover_row)
			{
				ui::row(
					{
						.x = panel.x + 2.0f,
						.y = y,
						.width = panel.width - 4.0f,
						.height = (float)ui::px(ROW_HEIGHT),
					},
					pressed ? theme::current()
					.panel_selected : theme::current().panel_bg_alt);
			}
			if (row.kind == RowKind.SETTING)
			{
				self.draw_setting_row(font, panel, row, selected, y, config);
			}
			else if (row.kind == RowKind.COMMAND)
			{
				self.draw_command_row(font, panel, row, selected, y, keymap, config);
			}
			else if (row.kind == RowKind.ACTION)
			{
				draw_text(
					font,
					"Reset all keybindings (scope)",
					panel.x + (float)ui::px(PADDING) + (float)ui::px(4),
					y + (float)ui::px(9),
					(float)ui::tpx(20),
					theme::current()
					.panel_text);
			}
			else
			{
				@pool()
				{
					String label = string::format(tmem, "Reset %s to defaults", row.section);
					draw_text(
						font,
						label,
						panel.x + (float)ui::px(PADDING) + (float)ui::px(4),
						y + (float)ui::px(9),
						(float)ui::tpx(20),
						theme::current()
						.panel_text);
				};
			}
			y += (float)ui::px(ROW_HEIGHT);
		}
	}

	float footer_y = panel.y + panel.height - (float)ui::px(FOOTER_HEIGHT);
	rl::draw_line((int)panel.x, (int)footer_y, (int)(panel.x + panel.width), (int)footer_y, theme::current()
		.panel_border);
	int index = self.selected_row();
	if (index >= 0)
	{
		Row row = self.rows[index];
		if (row.kind == RowKind.SETTING)
		{
			draw_text(
				font,
				"Enter: edit/toggle   Del: reset   Tab: scope",
				panel.x + (float)ui::px(PADDING),
				footer_y + (float)ui::px(10),
				(float)ui::tpx(18),
				theme::current()
				.panel_dim);
		}
		else if (row.kind == RowKind.COMMAND)
		{
			draw_text(
				font,
				"Arrows: navigate   Enter: capture   Del: unbind   Backspace: reset",
				panel.x + (float)ui::px(PADDING),
				footer_y + (float)ui::px(10),
				(float)ui::tpx(18),
				theme::current()
				.panel_dim);
		}
		else if (row.kind == RowKind.ACTION)
		{
			draw_text(
				font,
				"Enter: reset all keybindings in this scope",
				panel.x + (float)ui::px(PADDING),
				footer_y + (float)ui::px(10),
				(float)ui::tpx(18),
				theme::current()
				.panel_dim);
		}
		else if (row.kind == RowKind.SKIN)
		{
			draw_text(
				font,
				"Enter: edit/cycle   Del: clear   Tab: scope   Arrows: navigate",
				panel.x + (float)ui::px(PADDING),
				footer_y + (float)ui::px(10),
				(float)ui::tpx(18),
				theme::current()
				.panel_dim);
		}
		else
		{
			draw_text(
				font,
				"Enter: reset this page to defaults",
				panel.x + (float)ui::px(PADDING),
				footer_y + (float)ui::px(10),
				(float)ui::tpx(18),
				theme::current()
				.panel_dim);
		}
	}
	draw_text(
		font,
		self.capturing ? "Press a chord   Esc: cancel" : "Enter: activate   Tab: scope   Esc: close",
		panel.x + (float)ui::px(PADDING),
		footer_y + (float)ui::px(34),
		(float)ui::tpx(15),
		theme::current()
		.panel_dim);
	self.image_picker.draw();
}

fn void Panel.draw_setting_row(&self, RLFont font, Rect panel, Row row, bool selected, float y, config::Config* config)
{
	settings::SettingSpec spec = settings::spec(row.setting);
	draw_text(
		font,
		spec.label,
		panel.x + (float)ui::px(PADDING) + (float)ui::px(4),
		y + (float)ui::px(5),
		(float)ui::tpx(19),
		theme::current()
		.panel_text);
	draw_text(
		font,
		spec.description,
		panel.x + (float)ui::px(PADDING) + (float)ui::px(4),
		y + (float)ui::px(25),
		(float)ui::tpx(14),
		theme::current()
		.panel_dim);

	@pool()
	{
		String source              = "default";
		settings::SettingLayer src = config.settings.source(row.setting);
		if (src == settings::SettingLayer.GLOBAL) source = "global";
		if (src == settings::SettingLayer.PROJECT) source = "project";
		RLVector2 src_size = rl::measure_text_ex(font, source.zstr_tcopy(), (float)ui::tpx(15), 0.0f);
		rl::draw_text_ex(
			font,
			source.zstr_tcopy(),
			{ panel.x + panel.width - (float)ui::px(210) - src_size[0] - (float)ui::px(8), y + (float)ui::px(11) },
			(float)ui::tpx(15),
			0.0f,
			theme::current()
			.panel_dim);

		DString value_text;
		value_text.init(tmem, 32);
		if (self.editing && (int)row.setting == (int)self.edit_id)
		{
			value_text.append_string(self.edit_view());
			value_text.append_string("_");
		}
		else
		{
			append_value(&value_text, config.settings.effective(row.setting), spec.kind);
		}
		RLVector2 value_size = rl::measure_text_ex(font, value_text.str_view().zstr_tcopy(), (float)ui::tpx(20), 0.0f);
		rl::draw_text_ex(font, value_text.str_view()
			.zstr_tcopy(), {
				panel.x + panel.width - (float)ui::px(PADDING) - value_size[0],
				y + (float)ui::px(6)
			}, (float)ui::tpx(20), 0.0f, selected ? theme::current()
				.panel_text : theme::current().panel_dim);
		value_text.free();
	};
}

fn void Panel.draw_command_row(
	&self,
	RLFont font,
	Rect panel,
	Row row,
	bool selected,
	float y,
	keymap::Keymap* keymap,
	config::Config* config
)
{
	commands::CommandId id = row.command;
	draw_text(font, commands::command_def(id)
		.label, panel.x + (float)ui::px(
			PADDING
		) + (float)ui::px(4), y + (float)ui::px(9), (float)ui::tpx(20), theme::current()
			.panel_text);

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
		RLVector2 src_size = rl::measure_text_ex(font, source.zstr_tcopy(), (float)ui::tpx(15), 0.0f);
		rl::draw_text_ex(
			font,
			source.zstr_tcopy(),
			{ panel.x + panel.width - (float)ui::px(210) - src_size[0] - (float)ui::px(8), y + (float)ui::px(11) },
			(float)ui::tpx(15),
			0.0f,
			theme::current()
			.panel_dim);

		String text = capturing ? "Press a chord..." : keymap.shortcut(id);
		if (text.len == 0) text = "(unbound)";
		RLVector2 value_size = rl::measure_text_ex(font, text.zstr_tcopy(), (float)ui::tpx(20), 0.0f);
		RLColor color        = selected ? theme::current().panel_text : theme::current().panel_dim;
		if (conflict || capturing) color = theme::current().panel_match;
		rl::draw_text_ex(
			font,
			text.zstr_tcopy(),
			{ panel.x + panel.width - (float)ui::px(PADDING) - value_size[0], y + (float)ui::px(9) },
			(float)ui::tpx(20),
			0.0f,
			color
		);
	};
}