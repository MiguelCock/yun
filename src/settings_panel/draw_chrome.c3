module yun::settings_panel;

import raylib6::rl;
import std::math;
import yun::settings;
import yun::icons;
import yun::theme;
import yun::ui;

fn ui::ControlState panel_button_state(ui::WidgetId id, bool enabled, bool selected)
{
	bool hovered = ui::interaction_is_hovered(id);
	return ui::control_state_from(
		{
			.hovered = hovered,
			.pressed = hovered && ui::interaction_pointer_down(rl::RLMouseButton.LEFT),
			.selected = selected,
			.disabled = !enabled,
		}
	);
}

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
	float text_size = ui::type_label();
	float icon_size = icons::icon_size(ui::ICON_BODY);
	float pad_x     = (float)ui::px(show_icon ? ui::SPACE_12 : ui::SPACE_4);
	float text_x    = header.x + pad_x;
	if (show_icon)
	{
		float icon_y = header.y + (header.height - icon_size) * 0.5f;
		icons::draw(icon, { .x = header.x + pad_x, .y = icon_y, .width = icon_size, .height = icon_size }, color);
		text_x += icon_size + (float)ui::px(ui::SPACE_8);
	}
	float text_y = ui::text_center_y(header, text_size) - ui::pxf(0.5f);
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