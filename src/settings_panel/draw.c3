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

fn ui::ControlState row_control_state(bool selected, bool hovered, bool mouse_down)
{
	if (selected) return ui::ControlState.SELECTED;
	return ui::control_state_from(
		{
			.hovered = hovered,
			.pressed = hovered && mouse_down,
		}
	);
}

fn RLColor key_card_fill(ui::ControlState state)
{
	Theme* t = theme::current();
	return ui::control_fill_full(
		state,
		t.control_bg,
		t.control_hover,
		theme::with_alpha(t.control_pressed, 80),
		t.header_bg,
		t.control_selected,
		t.control_disabled
	);
}

fn bool key_card_state_selected(ui::ControlState state)
{
	return state == ui::ControlState.SELECTED || state == ui::ControlState.TOGGLED;
}

fn RLColor key_card_backdrop(RLColor fill, Theme* t)
{
	if (((int)fill[3] & 0xFF) == 255) return fill;
	return theme::blend(fill, t.panel_bg);
}

fn RLColor key_card_text_color(ui::ControlState state, RLColor fill, Theme* t)
{
	RLColor base = key_card_state_selected(state) ? t.selection_text : t.control_text;
	return theme::ensure_contrast(base, key_card_backdrop(fill, t), 4.5f);
}

fn RLColor key_card_secondary_color(ui::ControlState state, RLColor fill, Theme* t)
{
	RLColor base = key_card_state_selected(state) ? t.selection_text : t.panel_dim;
	return theme::ensure_contrast(base, key_card_backdrop(fill, t), 4.5f);
}

fn RLColor key_card_source_color(ui::ControlState state, RLColor fill, String source, Theme* t)
{
	RLColor base = key_card_state_selected(state)
		? t.selection_text
		: (source.compare_to("default") == 0 ? t.panel_dim : t.header_text);
	return theme::ensure_contrast(base, key_card_backdrop(fill, t), 4.5f);
}

fn RLColor key_card_accent_color(RLColor fill, Theme* t)
{
	return theme::ensure_contrast(t.panel_match, key_card_backdrop(fill, t), 4.5f);
}

fn RLColor skin_row_fill(ui::ControlState state)
{
	return ui::list_row_fill(state, ui::list_row_style());
}

fn RLColor settings_row_backdrop(ui::ControlState state)
{
	Theme* t     = theme::current();
	RLColor fill = skin_row_fill(state);
	if (((int)fill[3] & 0xFF) == 0) return t.panel_bg;
	return theme::blend(fill, t.panel_bg);
}

fn RLColor settings_row_color(ui::ControlState state, RLColor base, float min_ratio)
{
	return theme::ensure_contrast(base, settings_row_backdrop(state), min_ratio);
}

fn RLColor skin_edit_value_color(ui::ControlState state)
{
	Theme* t = theme::current();
	return settings_row_color(state, t.panel_match, 4.5f);
}

fn ui::ButtonStyle nav_button_style(bool active)
{
	ui::ButtonStyle button = ui::button_style();
	if (!active)
	{
		Theme* t     = theme::current();
		RLColor text = theme::ensure_contrast(t.panel_dim, button.normal, 4.5f);
		text = theme::ensure_contrast(text, button.hover, 4.5f);
		text = theme::ensure_contrast(text, button.pressed, 4.5f);
		button.text = text;
	}
	return button;
}

fn ui::ChipStyle key_filter_chip_style(bool active)
{
	ui::ChipStyle style = ui::chip_style();
	style.padding_x = (float)ui::px(20) * 0.5f;
	if (!active)
	{
		Theme* t     = theme::current();
		RLColor text = theme::ensure_contrast(t.panel_dim, style.bg, 4.5f);
		text = theme::ensure_contrast(text, style.hover, 4.5f);
		text = theme::ensure_contrast(text, style.pressed, 4.5f);
		style.text = text;
	}
	return style;
}

fn RLColor section_header_color(Theme* t)
{
	return theme::ensure_contrast(t.card_focus, t.panel_bg, 4.5f);
}

fn void draw_section_header(RLFont font, Rect header, String label, icons::IconKind icon, bool show_icon)
{
	Theme* t        = theme::current();
	RLColor color   = section_header_color(t);
	float text_size = (float)ui::tpx(22);
	float icon_size = icons::icon_size(20);
	float pad_x     = (float)ui::px(show_icon ? 12 : 4);
	float text_x    = header.x + pad_x;
	if (show_icon)
	{
		float icon_y = header.y + (header.height - icon_size) * 0.5f;
		icons::draw(icon, { .x = header.x + pad_x, .y = icon_y, .width = icon_size, .height = icon_size }, color);
		text_x += icon_size + (float)ui::px(8);
	}
	float text_y = header.y + (header.height - text_size) * 0.5f - ui::pxf(1.0f);
	ui::text_draw(font, label, text_x, text_y, text_size, color);
}

fn void draw_section_divider(Rect panel, float y)
{
	Rect line = {
		.x = panel.x + (float)ui::px(PADDING),
		.y = y,
		.width = math::max(0.0f, panel.width - (float)ui::px(PADDING * 2)),
		.height = 1.0f,
	};
	ui::separator_h(line);
}

fn void Panel.draw_list_scrollbar(&self, Rect panel)
{
	float top   = self.list_top();
	float limit = self.list_limit();
	float view  = limit - top;
	if (view <= 0.0f || self.content_height <= view) return;
	Rect track = self.scroll_track();
	Theme* t   = theme::current();
	ui::draw_scrollbar(
		track,
		self.content_height,
		view,
		self.scroll_px,
		false,
		t.editor_scrollbar,
		t.panel_dim,
		t.panel_text
	);
}

fn void draw_row_fill(Rect r, ui::ControlState state)
{
	RLColor fill = skin_row_fill(state);
	if (fill[3] != 0) ui::row(r, fill);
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
	RLVector2 mouse = rl::get_mouse_position();
	bool mouse_down = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
	for (int i = 0; i < (int)KEY_FILTER_LABELS.len; i++)
	{
		Rect r                 = self.filter_rect(i);
		bool active            = (int)self.key_filter == i;
		ui::ControlState state = ui::control_state_full(r, mouse, mouse_down, true, false, active, false);
		ui::ChipStyle style    = key_filter_chip_style(active);
		ui::chip_draw(font, r, key_filter_label((KeyFilter)i), (float)ui::tpx(14), state, style);
	}
}

fn void Panel.draw_key_card(
	&self,
	RLFont font,
	Rect card,
	int index,
	bool selected,
	bool hovered,
	bool mouse_down,
	keymap::Keymap* keymap,
	config::Config* config
)
{
	Row row                = self.rows[index];
	commands::CommandId id = row.command;
	Theme* t               = theme::current();
	ui::ControlState state = row_control_state(selected, hovered, mouse_down);
	RLColor card_fill      = key_card_fill(state);
	ui::ButtonStyle button = ui::button_style();
	ui::rounded_rect(card, ui::row_radius(), card_fill);
	if (selected)
	{
		ui::focus_ring(card);
	}
	else if (button.border_enabled)
	{
		ui::rounded_rect_lines(card, ui::row_radius(), 1.0f, button.border);
	}
	RLColor primary   = key_card_text_color(state, card_fill, t);
	RLColor secondary = key_card_secondary_color(state, card_fill, t);

	String source        = self.binding_source(id, config);
	float source_size    = (float)ui::tpx(13);
	float source_width   = ui::measure_text(font, source, source_size);
	float pad            = (float)ui::px(10);
	RLColor source_color = key_card_source_color(state, card_fill, source, t);
	ui::text_draw(
		font,
		source,
		card.x + card.width - pad - source_width,
		card.y + (float)ui::px(8),
		source_size,
		source_color
	);
	ui::text_draw_elided(
		font,
		commands::command_def(id).label,
		card.x + pad,
		card.y + (float)ui::px(5),
		(float)ui::tpx(19),
		card.width - pad * 2.0f - source_width - (float)ui::px(8),
		primary
	);
	ui::text_draw_elided(
		font,
		commands::command_description(id),
		card.x + pad,
		card.y + (float)ui::px(26),
		(float)ui::tpx(14),
		card.width - pad * 2.0f,
		secondary
	);

	Rect chip                = self.key_chip_rect(index, keymap);
	bool capturing           = self.capturing && (int)id == (int)self.capture_id;
	bool unbound             = !capturing && keymap != null && keymap.shortcut(id).len == 0;
	ui::ChipStyle chip_style = ui::chip_style();
	ui::rounded_rect(chip, chip_style.radius, chip_style.bg);
	if (chip_style.border_enabled)
	{
		ui::rounded_rect_lines(chip, chip_style.radius, 1.0f, chip_style.border);
	}
	RLColor chip_text = capturing
		? theme::ensure_contrast(t.panel_match, chip_style.bg, 4.5f)
		: (unbound ? theme::ensure_contrast(t.panel_dim, chip_style.bg, 4.5f) : chip_style.text);
	ui::text_draw(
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
		ui::text_draw(
			font,
			marker,
			card.x + card.width - pad - marker_w,
			card.y + (float)ui::px(50),
			marker_size,
			key_card_accent_color(card_fill, t)
		);
	}
}

fn void Panel.draw_key_grid(&self, RLFont font, keymap::Keymap* keymap, config::Config* config)
{
	Rect panel   = self.panel_rect();
	float top    = self.list_top();
	float limit  = self.list_limit();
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
	bool mouse_down = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
	int hover       = self.row_at(mouse);
	Theme* t        = theme::current();
	rl::begin_scissor_mode((int)panel.x, (int)top, (int)panel.width, (int)(limit - top));
	for (int i = 0; i < (int)self.rows.len(); i++)
	{
		Rect r  = self.key_rect(i);
		Row row = self.rows[i];
		if (r.y + r.height >= top && r.y <= limit)
		{
			if (row.kind == RowKind.HEADER)
			{
				draw_section_header(font, r, row.section, icons::IconKind.KEYBOARD, false);
			}
			else
			{
				bool selected = i == self.selected;
				bool hovered  = i == hover;
				if (row.kind == RowKind.ACTION)
				{
					ui::ControlState state = row_control_state(selected, hovered, mouse_down);
					RLColor fill           = key_card_fill(state);
					ui::ButtonStyle button = ui::button_style();
					ui::rounded_rect(r, ui::row_radius(), fill);
					if (selected)
					{
						ui::focus_ring(r);
					}
					else if (button.border_enabled)
					{
						ui::rounded_rect_lines(r, ui::row_radius(), 1.0f, button.border);
					}
					ui::text_draw(
						font,
						"Reset all keybindings in this scope",
						r.x + (float)ui::px(10),
						r.y + (float)ui::px(9),
						(float)ui::tpx(17),
						key_card_text_color(state, fill, t)
					);
				}
				else
				{
					self.draw_key_card(font, r, i, selected, hovered, mouse_down, keymap, config);
				}
			}
		}
		if (row.section_end)
		{
			float line_y = top + row.divider_y - self.scroll_px;
			if (line_y >= top && line_y <= limit) draw_section_divider(panel, line_y);
		}
	}
	rl::end_scissor_mode();
}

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
		panel.x + (float)ui::px(PADDING) + (float)ui::px(4),
		y + (float)ui::px(5),
		(float)ui::tpx(19),
		panel.width - (float)ui::px(320),
		label_color
	);
	ui::text_draw_elided(
		font,
		skin_item_description(item),
		panel.x + (float)ui::px(PADDING) + (float)ui::px(4),
		y + (float)ui::px(25),
		(float)ui::tpx(14),
		panel.width - (float)ui::px(320),
		description_color
	);

	bool action = item == SkinItem.RELOAD || item == SkinItem.RESET || item == SkinItem.BROWSE;
	if (!action)
	{
		settings::SettingLayer source = self.skin_source(item, config);
		String source_text            = skin::source_label(source);
		float source_size             = (float)ui::tpx(15);
		float source_width            = ui::measure_text(font, source_text, source_size);
		RLColor source_base           = selected
			? t.selection_text
			: (source == settings::SettingLayer.DEFAULT ? t.panel_dim : t.header_text);
		RLColor source_color          = settings_row_color(row_state, source_base, 4.5f);
		ui::text_draw(
			font,
			source_text,
			panel.x + panel.width - (float)ui::px(260) - source_width - (float)ui::px(8),
			y + (float)ui::px(11),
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
		float value_size = (float)ui::tpx(20);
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
				y + (float)ui::px(6),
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
				y + (float)ui::px(6),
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
	float top    = self.list_top();
	float limit  = self.list_limit();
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
	RLVector2 mouse = rl::get_mouse_position();
	int hover_row   = self.row_at(mouse);
	bool mouse_down = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
	bool clipped    = limit > top;
	if (clipped) rl::begin_scissor_mode((int)panel.x, (int)top, (int)panel.width, (int)(limit - top));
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
				ui::ControlState row_state = row_control_state(selected, index == hover_row, mouse_down);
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
	if (clipped) rl::end_scissor_mode();
}

fn void Panel.draw(&self, RLFont font, bool project_open, keymap::Keymap* keymap, config::Config* config)
{
	if (!self.open) return;

	Rect outer                 = self.outer_rect();
	Rect panel                 = self.panel_rect();
	Rect sidebar               = self.sidebar_rect();
	Theme* t                   = theme::current();
	RLVector2 mouse            = rl::get_mouse_position();
	bool mouse_down            = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
	ui::PanelStyle modal_style = ui::modal_style();
	ui::panel_draw_with_sidebar(outer, sidebar, modal_style);
	float border_inset = ui::panel_border_inset();
	ui::separator_v(
		{
			.x = sidebar.x + sidebar.width,
			.y = sidebar.y + border_inset,
			.width = 1.0f,
			.height = math::max(0.0f, sidebar.height - border_inset * 2.0f),
		}
	);

	ui::HeaderIconLayout title_layout = ui::header_icon_layout(
		sidebar,
		(float)ui::px(PADDING),
		(float)ui::px(12),
		icons::icon_size(20),
		(float)ui::px(8)
	);
	icons::draw(icons::IconKind.SETTINGS, title_layout.icon, t.header_text);
	ui::text_draw(font, "Settings", title_layout.title.x, title_layout.title.y, (float)ui::tpx(22), t.header_text);

	for (int i = 0; i < (int)settings::SettingPage.COUNT; i++)
	{
		Rect pr                = self.page_rect(i);
		bool active            = i == (int)self.page;
		ui::ControlState state = ui::control_state_full(pr, mouse, mouse_down, true, false, active, false);
		ui::ButtonStyle button = nav_button_style(active);
		RLColor text_color     = ui::button_text_color(state, button);
		ui::button_surface(pr, state, button);
		float icon_size = icons::icon_size(18);
		icons::draw(
			page_icon((settings::SettingPage)i),
			{
				.x = pr.x + (float)ui::px(6),
				.y = pr.y + (pr.height - icon_size) * 0.5f,
				.width = icon_size,
				.height = icon_size,
			},
			text_color
		);
		ui::text_draw(
			font,
			settings::page_label((settings::SettingPage)i),
			pr.x + (float)ui::px(6) + icon_size + (float)ui::px(6),
			pr.y + (float)ui::px(5),
			(float)ui::tpx(18),
			text_color
		);
	}

	Rect global_scope           = self.scope_rect(false);
	Rect project_scope          = self.scope_rect(true);
	bool project_enabled        = project_open;
	bool global_active          = self.scope == settings::SettingLayer.GLOBAL;
	bool project_active         = self.scope == settings::SettingLayer.PROJECT;
	ui::ButtonStyle scope_style = ui::button_style();
	ui::ControlState global_state = ui::control_state_full(
		global_scope,
		mouse,
		mouse_down,
		true,
		false,
		global_active,
		false
	);
	ui::ControlState project_state = ui::control_state_full(
		project_scope,
		mouse,
		mouse_down,
		project_enabled,
		false,
		project_active,
		false
	);
	ui::button_surface(global_scope, global_state, scope_style);
	ui::button_surface(project_scope, project_state, scope_style);
	ui::text_draw(
		font,
		"Global",
		global_scope.x + (float)ui::px(12),
		global_scope.y + (float)ui::px(6),
		(float)ui::tpx(16),
		ui::button_text_color(global_state, scope_style)
	);
	ui::text_draw(
		font,
		"Project",
		project_scope.x + (float)ui::px(12),
		project_scope.y + (float)ui::px(6),
		(float)ui::tpx(16),
		ui::button_text_color(project_state, scope_style)
	);

	Rect field               = self.field_rect();
	ui::TextFieldStyle style = ui::text_field_style();
	style.padding_x = (float)ui::px(8);
	style.padding_y = (float)ui::px(8);
	ui::TextFieldView view = {
		.text = self.query_view(),
		.placeholder = "Search settings and commands",
		.caret = (usz)self.query_len,
		.scroll = 0.0f,
		.active = true,
	};
	ui::text_field_draw(font, field, view, (float)ui::tpx(20), ui::ControlState.FOCUSED, style);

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
		float top     = self.list_top();
		float limit   = self.list_limit();
		int hover_row = self.row_at(mouse);
		bool clipped  = limit > top;
		if (clipped) rl::begin_scissor_mode((int)panel.x, (int)top, (int)panel.width, (int)(limit - top));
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
					bool selected = index == self.selected;
					Rect row_rect = {
						.x = panel.x + 2.0f,
						.y = y,
						.width = panel.width - 4.0f,
						.height = row_height,
					};
					ui::ControlState row_state = row_control_state(selected, index == hover_row, mouse_down);
					draw_row_fill(row_rect, row_state);
					if (row.kind == RowKind.SETTING)
					{
						self.draw_setting_row(font, panel, row, selected, row_state, y, config);
					}
					else if (row.kind == RowKind.COMMAND)
					{
						self.draw_command_row(font, panel, row, selected, row_state, y, keymap, config);
					}
					else if (row.kind == RowKind.ACTION)
					{
						RLColor action_color = settings_row_color(
							row_state,
							selected ? t.selection_text : t.control_text,
							4.5f
						);
						ui::text_draw(
							font,
							"Reset all keybindings (scope)",
							panel.x + (float)ui::px(PADDING) + (float)ui::px(4),
							y + (float)ui::px(9),
							(float)ui::tpx(20),
							action_color
						);
					}
					else
					{
						@pool()
						{
							String label = string::format(tmem, "Reset %s to defaults", row.section);
							RLColor action_color = settings_row_color(
								row_state,
								selected ? t.selection_text : t.control_text,
								4.5f
							);
							ui::text_draw(
								font,
								label,
								panel.x + (float)ui::px(PADDING) + (float)ui::px(4),
								y + (float)ui::px(9),
								(float)ui::tpx(20),
								action_color
							);
						};
					}
				}
			}
			if (row.section_end)
			{
				float line_y = top + row.divider_y - self.scroll_px;
				if (line_y >= top && line_y <= limit) draw_section_divider(panel, line_y);
			}
		}
		if (clipped) rl::end_scissor_mode();
	}
	self.draw_list_scrollbar(panel);

	Rect footer = ui::footer_rect(panel, (float)ui::px(FOOTER_HEIGHT));
	ui::separator_h(
		{
			.x = footer.x,
			.y = footer.y,
			.width = footer.width,
			.height = 1.0f,
		}
	);
	int index = self.selected_row();
	if (index >= 0)
	{
		Row row = self.rows[index];
		if (row.kind == RowKind.SETTING)
		{
			ui::text_draw(
				font,
				"Enter: edit/toggle   Del: reset   Tab: scope",
				panel.x + (float)ui::px(PADDING),
				footer.y + (float)ui::px(10),
				(float)ui::tpx(18),
				t.panel_dim
			);
		}
		else if (row.kind == RowKind.COMMAND)
		{
			ui::text_draw(
				font,
				"Arrows: navigate   Enter: capture   Del: unbind   Backspace: reset",
				panel.x + (float)ui::px(PADDING),
				footer.y + (float)ui::px(10),
				(float)ui::tpx(18),
				t.panel_dim
			);
		}
		else if (row.kind == RowKind.ACTION)
		{
			ui::text_draw(
				font,
				"Enter: reset all keybindings in this scope",
				panel.x + (float)ui::px(PADDING),
				footer.y + (float)ui::px(10),
				(float)ui::tpx(18),
				t.panel_dim
			);
		}
		else if (row.kind == RowKind.SKIN)
		{
			ui::text_draw(
				font,
				"Enter: edit/cycle   Del: clear   Tab: scope   Arrows: navigate",
				panel.x + (float)ui::px(PADDING),
				footer.y + (float)ui::px(10),
				(float)ui::tpx(18),
				t.panel_dim
			);
		}
		else
		{
			ui::text_draw(
				font,
				"Enter: reset this page to defaults",
				panel.x + (float)ui::px(PADDING),
				footer.y + (float)ui::px(10),
				(float)ui::tpx(18),
				t.panel_dim
			);
		}
	}
	ui::text_draw(
		font,
		self.capturing ? "Press a chord   Esc: cancel" : "Enter: activate   Tab: scope   Esc: close",
		panel.x + (float)ui::px(PADDING),
		footer.y + (float)ui::px(34),
		(float)ui::tpx(15),
		t.panel_dim
	);
	self.image_picker.draw();
	self.draw_dropdown(font, config);
}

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
		panel.x + (float)ui::px(PADDING) + (float)ui::px(4),
		y + (float)ui::px(5),
		(float)ui::tpx(19),
		label_color
	);
	ui::text_draw(
		font,
		spec.description,
		panel.x + (float)ui::px(PADDING) + (float)ui::px(4),
		y + (float)ui::px(25),
		(float)ui::tpx(14),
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
		float source_size = (float)ui::tpx(15);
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
		float value_size   = (float)ui::tpx(20);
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
		ui::text_draw(font, source, source_x, y + (float)ui::px(11), source_size, source_color);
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
				float sw_y    = y + (float)ui::px(16);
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
		ui::text_draw(font, value_show, value_x, y + (float)ui::px(6), value_size, value_color);
		if (is_enum)
		{
			float icon_size = math::min(icons::icon_size(16), (float)ui::px(16));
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
		panel.x + (float)ui::px(PADDING) + (float)ui::px(4),
		y + (float)ui::px(9),
		(float)ui::tpx(20),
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
		float source_size = (float)ui::tpx(15);
		float source_w    = ui::measure_text(font, source, source_size);
		RLColor source_color = settings_row_color(
			row_state,
			selected ? t.selection_text : t.panel_dim,
			selected ? 4.5f : 3.2f
		);
		ui::text_draw(
			font,
			source,
			panel.x + panel.width - (float)ui::px(210) - source_w - (float)ui::px(8),
			y + (float)ui::px(11),
			source_size,
			source_color
		);

		String text = capturing ? "Press a chord..." : keymap.shortcut(id);
		if (text.len == 0) text = "(unbound)";
		float value_size = (float)ui::tpx(20);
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
			y + (float)ui::px(9),
			value_size,
			color
		);
	};
}
fn float row_height_for_value(Row row)
{
	return row_view_height(row.kind);
}

fn void Panel.draw_dropdown(&self, RLFont font, config::Config* config)
{
	if (!self.dropdown_open) return;
	String[] options = settings::setting_options(self.dropdown_id);
	int count        = (int)options.len;
	if (count == 0) return;
	self.dropdown_clamp(count);
	Rect popup           = self.dropdown_popup_rect(count);
	Theme* t             = theme::current();
	ui::PanelStyle style = ui::modal_style();
	ui::panel_draw(popup, style);
	float pad                  = (float)ui::px(DROPDOWN_PADDING);
	float row_h                = self.dropdown_row_height();
	int visible                = self.dropdown_visible(count);
	RLVector2 mouse            = rl::get_mouse_position();
	int hover                  = self.dropdown_row_at(mouse, popup, count);
	ui::ListRowStyle row_style = ui::list_row_style();
	rl::begin_scissor_mode(
		(int)(popup.x + 2.0f),
		(int)(popup.y + pad),
		(int)(popup.width - 4.0f),
		(int)((float)visible * row_h)
	);
	for (int slot = 0; slot < visible; slot++)
	{
		int index = self.dropdown_scroll + slot;
		if (index < 0 || index >= count) break;
		Rect row = {
			.x = popup.x + 3.0f,
			.y = popup.y + pad + (float)slot * row_h,
			.width = popup.width - 6.0f,
			.height = row_h,
		};
		bool selected          = index == self.dropdown_selected;
		bool hovered           = index == hover && !selected;
		ui::ControlState state = ui::control_state_from({ .hovered = hovered, .pressed = false, .selected = selected });
		RLColor fill           = ui::list_row_fill(state, row_style);
		if (fill[3] != 0) ui::row(row, fill);
		RLColor text_color = theme::ensure_contrast(
			selected ? t.selection_text : t.list_text,
			selected ? t.panel_selected : t.panel_bg_alt,
			4.5f
		);
		float x         = row.x + (float)ui::px(10);
		float text_size = (float)ui::tpx(17);
		if (self.dropdown_id == settings::SettingId.APP_THEME)
		{
			int ti = theme::index_of(options[(sz)index]);
			if (ti >= 0)
			{
				float sw  = (float)ui::px(9);
				float gap = (float)ui::px(3);
				float sy  = row.y + (row_h - sw) * 0.5f;
				ui::rounded_rect(
					{ .x = x, .y = sy, .width = sw, .height = sw },
					(float)ui::px(2),
					theme::preview_bg(ti)
				);
				ui::rounded_rect(
					{ .x = x + sw + gap, .y = sy, .width = sw, .height = sw },
					(float)ui::px(2),
					theme::preview_surface(ti)
				);
				ui::rounded_rect(
					{ .x = x + (sw + gap) * 2.0f, .y = sy, .width = sw, .height = sw },
					(float)ui::px(2),
					theme::preview_accent(ti)
				);
				x += sw * 3.0f + gap * 2.0f + (float)ui::px(10);
			}
		}
		String label = dropdown_option_label(self.dropdown_id, options[(sz)index]);
		ui::text_draw_elided(
			font,
			label,
			x,
			row.y + (row_h - text_size) * 0.5f,
			text_size,
			row.x + row.width - x - (float)ui::px(10),
			text_color
		);
	}
	rl::end_scissor_mode();
	if (count > visible)
	{
		Rect track = {
			.x = popup.x + popup.width - (float)ui::px(5),
			.y = popup.y + pad,
			.width = (float)ui::px(3),
			.height = (float)visible * row_h,
		};
		ui::draw_scrollbar(
			track,
			(float)count * row_h,
			(float)visible * row_h,
			(float)self.dropdown_scroll * row_h,
			false,
			t.editor_scrollbar,
			t.panel_dim,
			t.panel_text
		);
	}
}