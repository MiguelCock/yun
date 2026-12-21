module yun::menu;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::commands;
import yun::keymap;
import yun::skin;
import yun::theme;
import yun::ui;

const int MENU_ROW_HEIGHT = 26;
const int MENU_PADDING_X  = 12;
const int MENU_PADDING_Y  = 6;
const int MENU_MIN_WIDTH  = 140;

struct Menu
{
	bool open;
	List{String} items;
	List{bool} enabled;
	Allocator allocator;
	int selected;
	RLVector2 position;
	bool consumed;
}

fn void Menu.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.items.init(allocator);
	self.enabled.init(allocator);
	self.open = false;
	self.selected = 0;
	self.position = { 0.0f, 0.0f };
	self.consumed = false;
}

fn void Menu.free_items(&self)
{
	for (sz i = 0; i < self.items.len(); i++)
	{
		if (self.items[i].len) self.items[i].free(self.allocator);
	}
	self.items.clear();
	self.enabled.clear();
}

fn void Menu.destroy(&self)
{
	self.free_items();
	self.items.free();
	self.enabled.free();
}

fn void Menu.open_at(&self, RLVector2 position, String[] items)
{
	self.free_items();
	for (usz i = 0; i < items.len; i++)
	{
		self.items.push(items[i].copy(self.allocator));
		self.enabled.push(true);
	}
	self.selected = self.first_enabled(0);
	self.position = position;
	self.open = true;
}

fn void Menu.open_with(&self, RLVector2 position, String[] items, bool[] enabled)
{
	self.free_items();
	for (usz i = 0; i < items.len; i++)
	{
		self.items.push(items[i].copy(self.allocator));
		self.enabled.push(i < enabled.len ? enabled[i] : true);
	}
	self.selected = self.first_enabled(0);
	self.position = position;
	self.open = true;
}

fn void Menu.close(&self)
{
	self.open = false;
}

fn int Menu.rows(&self)
{
	return (int)self.items.len();
}

fn bool Menu.is_enabled(&self, int index)
{
	if (index < 0 || index >= self.rows()) return false;
	return self.enabled[index];
}

fn int Menu.first_enabled(&self, int from)
{
	for (int i = from; i < self.rows(); i++)
	{
		if (self.enabled[i]) return i;
	}
	return 0;
}

fn void Menu.move_selection(&self, int delta)
{
	int rows = self.rows();
	if (rows == 0) return;

	int step      = delta > 0 ? 1 : -1;
	int remaining = delta > 0 ? delta : -delta;
	int current   = self.selected;
	for (int i = 0; i < remaining; i++)
	{
		int next = current;
		for (int j = 0; j < rows; j++)
		{
			next += step;
			if (next < 0) next = rows - 1;
			if (next >= rows) next = 0;
			if (self.enabled[next]) break;
		}
		current = next;
	}
	self.selected = current;
}

fn int Menu.width(&self)
{
	int width = ui::px(MENU_MIN_WIDTH);
	@pool()
	{
		for (sz i = 0; i < self.items.len(); i++)
		{
			int item_width = (int)ui::measure_text_ex(
				ui::font(),
				self.items[i].zstr_tcopy(),
				(float)ui::tpx(16),
				0.0f
			)[0] + ui::px(MENU_PADDING_X) * 2;
			if (item_width > width) width = item_width;
		}
	};
	return width;
}

fn Rect Menu.panel_rect(&self)
{
	int width  = self.width();
	int height = self.rows() * ui::px(MENU_ROW_HEIGHT) + ui::px(MENU_PADDING_Y) * 2;
	float x    = self.position[0];
	float y    = self.position[1];
	if (x + (float)width > (float)rl::get_screen_width()) x = (float)(rl::get_screen_width() - width);
	if (y + (float)height > (float)rl::get_screen_height()) y = (float)(rl::get_screen_height() - height);
	if (x < 0.0f) x = 0.0f;
	if (y < 0.0f) y = 0.0f;
	return { .x = x, .y = y, .width = (float)width, .height = (float)height };
}

fn int Menu.update(&self, keymap::Keymap* keymap)
{
	if (!self.open) return -1;
	self.consumed = false;

	if (keymap.pressed_repeat((int)commands::CommandId.LIST_DOWN, commands::CTX_MENU))
	{
		self.consumed = true;
		self.move_selection(1);
	}
	if (keymap.pressed_repeat((int)commands::CommandId.LIST_UP, commands::CTX_MENU))
	{
		self.consumed = true;
		self.move_selection(-1);
	}
	if (keymap.pressed((int)commands::CommandId.OVERLAY_CLOSE, commands::CTX_MENU))
	{
		self.consumed = true;
		self.open = false;
		return -1;
	}
	if (keymap.pressed((int)commands::CommandId.LIST_ACCEPT, commands::CTX_MENU))
	{
		self.consumed = true;
		if (self.is_enabled(self.selected))
		{
			int chosen = self.selected;
			self.open = false;
			return chosen;
		}
	}

	Rect panel      = self.panel_rect();
	RLVector2 mouse = rl::get_mouse_position();
	if (mouse[0] < panel.x || mouse[0] > panel.x + panel.width || mouse[1] < panel.y
		|| mouse[1] > panel.y + panel.height)
	{
		if (rl::is_mouse_button_pressed(rl::RLMouseButton.LEFT)) self.open = false;
		return -1;
	}
	int row = (int)((mouse[1] - panel.y - (float)ui::px(MENU_PADDING_Y)) / (float)ui::px(MENU_ROW_HEIGHT));
	if (row >= 0 && row < self.rows() && self.enabled[row]) self.selected = row;
	if (rl::is_mouse_button_pressed(rl::RLMouseButton.LEFT))
	{
		if (row >= 0 && row < self.rows() && self.enabled[row])
		{
			int chosen = row;
			self.open = false;
			return chosen;
		}
	}
	return -1;
}

fn ui::PanelStyle menu_panel_style()
{
	Theme* t             = theme::current();
	ui::PanelStyle style = ui::panel_style_for(skin::SurfaceId.MENU);
	style.fill = t.panel_bg_alt;
	style.shadow_enabled = true;
	return style;
}

fn RLColor menu_selected_fill()
{
	Theme* t = theme::current();
	return ui::surface_overlay_fill(t.panel_selected, ui::SURFACE_SELECTED_ALPHA, skin::SurfaceId.MENU);
}

fn skin::SurfaceBackdrop menu_panel_backdrop()
{
	ui::PanelStyle style = menu_panel_style();
	return skin::surface_backdrop_apply(ui::surface_app_backdrop(), style.fill, style.surface);
}

fn RLColor menu_text_color()
{
	Theme* t = theme::current();
	if (!skin::surface_ready(skin::SurfaceId.MENU)) return t.panel_text;
	return ui::surface_readable_color(t.panel_text, menu_panel_backdrop(), 4.5f);
}

fn RLColor menu_disabled_text_color()
{
	Theme* t = theme::current();
	if (!skin::surface_ready(skin::SurfaceId.MENU)) return t.panel_disabled;
	return ui::surface_readable_color(t.panel_disabled, menu_panel_backdrop(), 2.2f);
}

fn RLColor menu_selected_text_color()
{
	Theme* t     = theme::current();
	RLColor fill = menu_selected_fill();
	if (!skin::surface_ready(skin::SurfaceId.MENU))
	{
		if (((int)fill[3] & 0xFF) == 255) return t.selection_text;
		RLColor backdrop = theme::blend(fill, t.panel_bg_alt);
		return theme::ensure_contrast(t.selection_text, backdrop, 4.5f);
	}
	skin::SurfaceBackdrop panel    = menu_panel_backdrop();
	skin::SurfaceBackdrop selected = skin::surface_backdrop_fill(panel, fill);
	return ui::surface_readable_color(t.selection_text, selected, 4.5f);
}

fn void Menu.draw(&self)
{
	if (!self.open) return;

	Rect panel            = self.panel_rect();
	ui::PanelStyle style  = menu_panel_style();
	RLColor selected_fill = menu_selected_fill();
	RLColor selected_text = menu_selected_text_color();
	RLColor normal_text   = menu_text_color();
	RLColor disabled_text = menu_disabled_text_color();
	ui::panel_draw(panel, style);
	for (int i = 0; i < self.rows(); i++)
	{
		float row_y = panel.y + (float)ui::px(MENU_PADDING_Y) + (float)(i * ui::px(MENU_ROW_HEIGHT));
		if (i == self.selected)
		{
			ui::row(
				{
					.x = panel.x + 2.0f,
					.y = row_y,
					.width = panel.width - 4.0f,
					.height = (float)ui::px(MENU_ROW_HEIGHT),
				},
				selected_fill
			);
		}
		RLColor text_color = self.enabled[(sz)i] ? (i == self.selected ? selected_text : normal_text) : disabled_text;
		ui::text_draw_ex(
			ui::font(),
			(ZString)self.items[(sz)i].ptr,
			{ panel.x + (float)ui::px(MENU_PADDING_X), row_y + (float)ui::px(4) },
			(float)ui::tpx(16),
			0.0f,
			text_color
		);
	}
}