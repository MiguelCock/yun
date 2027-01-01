module yun::settings_panel;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::config;
import yun::theme;
import yun::input;
import yun::keymap;
import yun::settings;
import yun::ui;

fn String dropdown_option_label(settings::SettingId id, String option)
{
	if (id == settings::SettingId.APP_THEME) return theme::label_for_name(option);
	return option;
}

fn int dropdown_option_index(settings::SettingId id, String[] options, String current)
{
	if (id == settings::SettingId.APP_THEME)
	{
		int ti = theme::index_by_name(current);
		if (ti >= 0)
		{
			String canonical = theme::name(ti);
			for (usz i = 0; i < options.len; i++)
			{
				if (options[i].compare_to(canonical) == 0) return (int)i;
			}
		}
	}
	for (usz i = 0; i < options.len; i++)
	{
		if (options[i].compare_to(current) == 0) return (int)i;
	}
	return -1;
}

fn float Panel.dropdown_row_height(&self)
{
	return (float)ui::px(DROPDOWN_ROW_HEIGHT);
}

fn int Panel.dropdown_visible(&self, int option_count)
{
	int visible = option_count < DROPDOWN_MAX_VISIBLE ? option_count : DROPDOWN_MAX_VISIBLE;
	return visible < 1 ? 1 : visible;
}

fn void Panel.dropdown_clamp(&self, int option_count)
{
	if (option_count <= 0)
	{
		self.dropdown_selected = 0;
		self.dropdown_scroll = 0;
		return;
	}
	if (self.dropdown_selected < 0) self.dropdown_selected = 0;
	if (self.dropdown_selected >= option_count) self.dropdown_selected = option_count - 1;
	int visible    = self.dropdown_visible(option_count);
	int max_scroll = option_count - visible;
	if (max_scroll < 0) max_scroll = 0;
	if (self.dropdown_selected < self.dropdown_scroll) self.dropdown_scroll = self.dropdown_selected;
	if (self.dropdown_selected >= self.dropdown_scroll + visible)
	{
		self.dropdown_scroll = self.dropdown_selected - visible + 1;
	}
	if (self.dropdown_scroll < 0) self.dropdown_scroll = 0;
	if (self.dropdown_scroll > max_scroll) self.dropdown_scroll = max_scroll;
}

fn ui::WidgetId Panel.dropdown_widget(&self)
{
	(void)self;
	return ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 1);
}

fn ui::WidgetId Panel.dropdown_row_widget(&self, int index)
{
	(void)self;
	return ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 1000 + (uint)index);
}

fn Rect Panel.dropdown_list_bounds(&self, Rect popup, int option_count)
{
	float pad   = (float)ui::px(DROPDOWN_PADDING);
	float row_h = self.dropdown_row_height();
	int visible = self.dropdown_visible(option_count);
	return {
		.x = popup.x,
		.y = popup.y + pad,
		.width = popup.width,
		.height = (float)visible * row_h,
	};
}

fn Rect Panel.dropdown_row_rect(&self, Rect popup, int slot)
{
	float pad   = (float)ui::px(DROPDOWN_PADDING);
	float row_h = self.dropdown_row_height();
	return {
		.x = popup.x,
		.y = popup.y + pad + (float)slot * row_h,
		.width = popup.width,
		.height = row_h,
	};
}

fn void Panel.close_dropdown(&self)
{
	self.dropdown_open = false;
	if (self.dropdown_focus_capture == 0) return;
	ui::InteractionScope top = ui::interaction_focus_scope();
	if (top == 0)
	{
		self.dropdown_focus_capture = 0;
	}
	else if (top == self.dropdown_focus_capture)
	{
		ui::interaction_focus_release(self.dropdown_focus_capture);
		self.dropdown_focus_capture = 0;
	}
}

fn Rect Panel.setting_row_screen_rect(&self, int index)
{
	if (index < 0 || index >= (int)self.rows.len()) return { };
	Rect panel = self.panel_rect();
	Row row    = self.rows[index];
	return {
		.x = panel.x + (float)ui::px(PADDING),
		.y = self.list_top() + row.grid_y - self.scroll_px,
		.width = panel.width - (float)ui::px(PADDING * 2),
		.height = row_view_height(row.kind),
	};
}

fn Rect Panel.dropdown_popup_rect(&self, int option_count)
{
	Rect panel   = self.panel_rect();
	Rect anchor  = self.setting_row_screen_rect(self.selected);
	int visible  = self.dropdown_visible(option_count);
	float row_h  = self.dropdown_row_height();
	float height = (float)visible * row_h + (float)ui::px(DROPDOWN_PADDING * 2);
	float width  = (float)ui::px(DROPDOWN_WIDTH);
	float x      = panel.x + panel.width - (float)ui::px(PADDING) - width;
	float y      = anchor.y + anchor.height + (float)ui::px(3);
	if (y + height > panel.y + panel.height - (float)ui::px(FOOTER_HEIGHT))
	{
		y = anchor.y - height - (float)ui::px(3);
	}
	float sw = (float)rl::get_screen_width();
	float sh = (float)rl::get_screen_height();
	if (sw <= 0.0f || sh <= 0.0f)
	{
		Rect frame = self.outer_rect();
		if (sw <= 0.0f) sw = frame.x * 2.0f + frame.width;
		if (sh <= 0.0f) sh = frame.y + frame.height + (float)ui::px(24);
	}
	if (x < (float)ui::px(8)) x = (float)ui::px(8);
	if (x + width > sw - (float)ui::px(8)) x = sw - width - (float)ui::px(8);
	if (y < (float)ui::px(8)) y = (float)ui::px(8);
	if (y + height > sh - (float)ui::px(8)) y = sh - height - (float)ui::px(8);
	return { .x = x, .y = y, .width = width, .height = height };
}

fn int Panel.dropdown_row_at(&self, RLVector2 mouse, Rect popup, int option_count)
{
	if (!ui::interaction_point_in_clip(mouse)) return -1;
	if (!ui::interaction_point_in_rect(popup, mouse)) return -1;
	float pad   = (float)ui::px(DROPDOWN_PADDING);
	float row_h = self.dropdown_row_height();
	float rel   = mouse[1] - popup.y - pad;
	if (rel < 0.0f) return -1;
	int visible_slot = (int)(rel / row_h);
	int visible      = self.dropdown_visible(option_count);
	if (visible_slot < 0 || visible_slot >= visible) return -1;
	int index = self.dropdown_scroll + visible_slot;
	if (index < 0 || index >= option_count) return -1;
	return index;
}

fn void Panel.open_dropdown(&self, config::Config* config, int row_index)
{
	if (row_index < 0 || row_index >= (int)self.rows.len()) return;
	Row row = self.rows[row_index];
	if (row.kind != RowKind.SETTING) return;
	if (settings::spec(row.setting).kind != settings::SettingKind.ENUM) return;
	String[] options = settings::setting_options(row.setting);
	if (options.len == 0) return;
	self.dropdown_open = true;
	self.dropdown_id = row.setting;
	String current = config.settings.get_string(row.setting);
	int found      = dropdown_option_index(row.setting, options, current);
	self.dropdown_selected = found >= 0 ? found : 0;
	self.dropdown_scroll = 0;
	self.dropdown_clamp((int)options.len);
	if (self.dropdown_focus_capture == 0)
	{
		self.dropdown_focus_capture = ui::interaction_focus_capture_overlay();
	}
}

fn void Panel.open_theme_dropdown(&self, config::Config* config)
{
	for (int i = 0; i < (int)self.rows.len(); i++)
	{
		if (self.rows[i].kind != RowKind.SETTING) continue;
		if (self.rows[i].setting != settings::SettingId.APP_THEME) continue;
		self.selected = i;
		self.clamp_scroll();
		self.open_dropdown(config, i);
		return;
	}
}

fn void Panel.accept_dropdown(&self, config::Config* config, bool project_open, String project_root)
{
	if (!self.dropdown_open) return;
	String[] options = settings::setting_options(self.dropdown_id);
	if (self.dropdown_selected < 0 || self.dropdown_selected >= (int)options.len) return;
	settings::SettingId id       = self.dropdown_id;
	settings::SettingLayer layer = self.setting_layer(id);
	String value                 = options[(sz)self.dropdown_selected];
	config.settings.set_string(id, value, layer);
	self.persist_layer(config, layer, project_open, project_root);
	self.close_dropdown();
}

fn void Panel.update_dropdown(
	&self,
	keymap::Keymap* keymap,
	config::Config* config,
	bool project_open,
	String project_root
)
{
	ui::interaction_push_layer(self.dropdown_widget(), (int)ui::InteractionLayer.POPUP);
	defer ui::interaction_pop_layer();
	String[] options = settings::setting_options(self.dropdown_id);
	int count        = (int)options.len;
	if (count == 0)
	{
		self.close_dropdown();
		return;
	}
	self.dropdown_clamp(count);
	Rect popup = self.dropdown_popup_rect(count);
	if (input::key_pressed(
		rl::RLKeyboardKey.ESCAPE
	) || keymap.pressed((int)commands::CommandId.OVERLAY_CLOSE, commands::CTX_SETTINGS))
	{
		self.close_dropdown();
		return;
	}
	if (keymap.pressed_repeat((int)commands::CommandId.LIST_UP, commands::CTX_SETTINGS))
	{
		self.dropdown_selected = (self.dropdown_selected + count - 1) % count;
		self.dropdown_clamp(count);
	}
	if (keymap.pressed_repeat((int)commands::CommandId.LIST_DOWN, commands::CTX_SETTINGS))
	{
		self.dropdown_selected = (self.dropdown_selected + 1) % count;
		self.dropdown_clamp(count);
	}
	if (input::key_pressed(rl::RLKeyboardKey.PAGE_UP))
	{
		self.dropdown_selected -= self.dropdown_visible(count);
		self.dropdown_clamp(count);
	}
	if (input::key_pressed(rl::RLKeyboardKey.PAGE_DOWN))
	{
		self.dropdown_selected += self.dropdown_visible(count);
		self.dropdown_clamp(count);
	}
	if (input::key_pressed(rl::RLKeyboardKey.HOME))
	{
		self.dropdown_selected = 0;
		self.dropdown_clamp(count);
	}
	if (input::key_pressed(rl::RLKeyboardKey.END))
	{
		self.dropdown_selected = count - 1;
		self.dropdown_clamp(count);
	}
	if (keymap.pressed(
		(int)commands::CommandId.LIST_ACCEPT,
		commands::CTX_SETTINGS
	) || input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
	{
		self.accept_dropdown(config, project_open, project_root);
		return;
	}
	bool pointer_available = ui::interaction_pointer_valid() && !ui::interaction_pointer_consumed();
	if (!pointer_available) return;
	RLVector2 mouse = ui::interaction_pointer();
	float wheel     = ui::interaction_wheel_move();
	if (wheel != 0.0f && ui::interaction_pointer_over(popup))
	{
		int notches    = (int)wheel;
		int visible    = self.dropdown_visible(count);
		int max_scroll = count - visible;
		if (max_scroll < 0) max_scroll = 0;
		self.dropdown_scroll -= notches * 3;
		if (self.dropdown_scroll < 0) self.dropdown_scroll = 0;
		if (self.dropdown_scroll > max_scroll) self.dropdown_scroll = max_scroll;
		if (self.dropdown_selected < self.dropdown_scroll) self.dropdown_selected = self.dropdown_scroll;
		if (self.dropdown_selected >= self.dropdown_scroll + visible)
		{
			self.dropdown_selected = self.dropdown_scroll + visible - 1;
		}
	}
	Rect list =  self.dropdown_list_bounds(popup, count);
	int hover = -1;
	ui::interaction_push_clip(list);
	hover = self.dropdown_row_at(mouse, popup, count);
	if (hover >= 0)
	{
		(void)ui::interaction_hover(
			self.dropdown_row_widget(hover),
			self.dropdown_row_rect(popup, hover - self.dropdown_scroll)
		);
		self.dropdown_selected = hover;
	}
	if (ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT))
	{
		bool row_pressed = false;
		if (hover >= 0)
		{
			row_pressed = ui::interaction_press(
				self.dropdown_row_widget(hover),
				self.dropdown_row_rect(popup, hover - self.dropdown_scroll)
			);
		}
		ui::interaction_consume_pointer();
		ui::interaction_pop_clip();
		if (row_pressed)
		{
			self.dropdown_selected = hover;
			self.accept_dropdown(config, project_open, project_root);
		}
		else
		{
			self.close_dropdown();
		}
		return;
	}
	ui::interaction_pop_clip();
}