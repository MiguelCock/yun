module yun::menu;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::card;
import yun::commands;
import yun::input;
import yun::keymap;
import yun::skin;
import yun::theme;
import yun::ui;

const int MENU_ROW_HEIGHT        = 26;
const int MENU_PADDING_X         = 12;
const int MENU_PADDING_Y         = 6;
const int MENU_MIN_WIDTH         = 140;
const int MENU_SWATCH_SIZE       = 18;
const int MENU_SWATCH_GAP        = 4;
const int MENU_SWATCH_ROW_HEIGHT = 28;
const int MENU_COLOR_CHOICE      = 1000;

struct Menu
{
	bool open;
	List{String} items;
	List{bool} enabled;
	Allocator allocator;
	int selected;
	RLVector2 position;
	bool consumed;
	bool color_row;
	bool color_focused;
	int color_current;
	int color_selected;
	ui::InteractionScope focus_capture;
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
	self.color_row = false;
	self.color_focused = false;
	self.color_current = 0;
	self.color_selected = 0;
	self.focus_capture = 0;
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
	if (self.open) self.close();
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
	self.color_row = false;
	self.color_focused = false;
	self.color_current = 0;
	self.color_selected = 0;
	self.open = true;
	if (self.focus_capture == 0) self.focus_capture = ui::interaction_focus_capture_overlay();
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
	self.color_row = false;
	self.color_focused = false;
	self.color_current = 0;
	self.color_selected = 0;
	self.open = true;
	if (self.focus_capture == 0) self.focus_capture = ui::interaction_focus_capture_overlay();
}

fn void Menu.set_color_row(&self, int current)
{
	int count = (int)card::ColorTag.COUNT;
	if (current < 0 || current >= count) current = 0;
	self.color_row = true;
	self.color_focused = false;
	self.color_current = current;
	self.color_selected = current;
}

fn void Menu.close(&self)
{
	self.open = false;
	ui::interaction_focus_release(self.focus_capture);
	self.focus_capture = 0;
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
	if (self.color_row)
	{
		int count     = (int)card::ColorTag.COUNT;
		int row_width = (count * ui::px(
			MENU_SWATCH_SIZE
		) + (count - 1) * ui::px(MENU_SWATCH_GAP)) + ui::px(MENU_PADDING_X) * 2;
		if (row_width > width) width = row_width;
	}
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
	int height = self.rows() * ui::px(
		MENU_ROW_HEIGHT
	) + ui::px(MENU_PADDING_Y) * 2 + (self.color_row ? ui::px(MENU_SWATCH_ROW_HEIGHT) : 0);
	float x    = self.position[0];
	float y    = self.position[1];
	if (x + (float)width > (float)rl::get_screen_width()) x = (float)(rl::get_screen_width() - width);
	if (y + (float)height > (float)rl::get_screen_height()) y = (float)(rl::get_screen_height() - height);
	if (x < 0.0f) x = 0.0f;
	if (y < 0.0f) y = 0.0f;
	return { .x = x, .y = y, .width = (float)width, .height = (float)height };
}

fn Rect Menu.swatch_rect(&self, int index)
{
	Rect panel   = self.panel_rect();
	float size   = ui::pxf((float)MENU_SWATCH_SIZE);
	float gap    = ui::pxf((float)MENU_SWATCH_GAP);
	float rows_h = (float)(self.rows() * ui::px(MENU_ROW_HEIGHT));
	float top    = panel.y + ui::pxf((float)MENU_PADDING_Y) + rows_h;
	float y      = top + (ui::pxf((float)MENU_SWATCH_ROW_HEIGHT) - size) * 0.5f;
	float x      = panel.x + ui::pxf((float)MENU_PADDING_X) + (float)index * (size + gap);
	return { .x = x, .y = y, .width = size, .height = size };
}

fn int Menu.swatch_at(&self, RLVector2 point)
{
	if (!self.color_row) return -1;
	for (int i = 0; i < (int)card::ColorTag.COUNT; i++)
	{
		Rect r = self.swatch_rect(i);
		if (ui::pointer_in(r, point))
		{
			return i;
		}
	}
	return -1;
}

fn int Menu.update(&self, keymap::Keymap* keymap)
{
	if (!self.open) return -1;
	self.consumed = false;
	ui::interaction_push_layer(self.focus_capture, (int)ui::InteractionLayer.POPUP);
	defer ui::interaction_pop_layer();

	if (self.color_row)
	{
		int count = (int)card::ColorTag.COUNT;
		if (input::key_pressed(rl::RLKeyboardKey.LEFT))
		{
			self.consumed = true;
			self.color_focused = true;
			self.color_selected = (self.color_selected + count - 1) % count;
		}
		if (input::key_pressed(rl::RLKeyboardKey.RIGHT))
		{
			self.consumed = true;
			self.color_focused = true;
			self.color_selected = (self.color_selected + 1) % count;
		}
	}
	if (keymap.pressed_repeat((int)commands::CommandId.LIST_DOWN, commands::CTX_MENU))
	{
		self.consumed = true;
		if (self.color_focused)
		{
		}
		else if (self.color_row && self.selected >= self.rows() - 1)
		{
			self.color_focused = true;
			self.color_selected = self.color_current;
		}
		else
		{
			self.move_selection(1);
		}
	}
	if (keymap.pressed_repeat((int)commands::CommandId.LIST_UP, commands::CTX_MENU))
	{
		self.consumed = true;
		if (self.color_focused)
		{
			self.color_focused = false;
		}
		else
		{
			self.move_selection(-1);
		}
	}
	if (keymap.pressed((int)commands::CommandId.OVERLAY_CLOSE, commands::CTX_MENU))
	{
		self.consumed = true;
		self.close();
		return -1;
	}
	if (keymap.pressed((int)commands::CommandId.LIST_ACCEPT, commands::CTX_MENU))
	{
		self.consumed = true;
		if (self.color_focused)
		{
			int chosen = self.color_selected;
			self.close();
			return MENU_COLOR_CHOICE + chosen;
		}
		if (self.is_enabled(self.selected))
		{
			int chosen = self.selected;
			self.close();
			return chosen;
		}
	}

	if (!ui::interaction_pointer_valid()) return -1;
	if (ui::interaction_pointer_consumed()) return -1;
	Rect panel      = self.panel_rect();
	RLVector2 mouse = ui::interaction_pointer();
	bool pressed    = ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT);
	if (!ui::interaction_pointer_over(panel))
	{
		if (pressed)
		{
			ui::interaction_consume_pointer();
			self.close();
		}
		return -1;
	}
	if (pressed) ui::interaction_consume_pointer();
	int swatch = self.swatch_at(mouse);
	if (swatch >= 0)
	{
		self.color_focused = true;
		self.color_selected = swatch;
		if (pressed)
		{
			self.close();
			return MENU_COLOR_CHOICE + swatch;
		}
		return -1;
	}
	self.color_focused = false;
	int row = (int)((mouse[1] - panel.y - (float)ui::px(MENU_PADDING_Y)) / (float)ui::px(MENU_ROW_HEIGHT));
	if (row >= 0 && row < self.rows() && self.enabled[row]) self.selected = row;
	if (pressed && row >= 0 && row < self.rows() && self.enabled[row])
	{
		int chosen = row;
		self.close();
		return chosen;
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
	if (self.color_row)
	{
		Theme* t     = theme::current();
		float rows_h = (float)(self.rows() * ui::px(MENU_ROW_HEIGHT));
		float sep_y  = panel.y + ui::pxf((float)MENU_PADDING_Y) + rows_h;
		rl::draw_rectangle_rec(
			{
				.x = panel.x + ui::pxf((float)MENU_PADDING_X),
				.y = sep_y,
				.width = math::max(0.0f, panel.width - ui::pxf((float)MENU_PADDING_X) * 2.0f),
				.height = ui::pxf(1.0f),
			},
			theme::with_alpha(t.panel_text, 55)
		);
		float radius = ui::pxf(4.0f);
		for (int i = 0; i < (int)card::ColorTag.COUNT; i++)
		{
			Rect sw = self.swatch_rect(i);
			if (i == 0)
			{
				RLColor neutral = theme::mix(t.panel_bg_alt, t.panel_text, 0.08f);
				ui::rounded_rect(sw, radius, neutral);
				ui::rounded_rect_lines(sw, radius, ui::pxf(1.0f), theme::ensure_contrast(t.panel_dim, neutral, 2.0f));
				RLColor slash = theme::ensure_contrast(t.panel_text, neutral, 3.0f);
				float inset   = ui::pxf(3.0f);
				rl::draw_line_ex(
					{ sw.x + inset, sw.y + sw.height - inset },
					{ sw.x + sw.width - inset, sw.y + inset },
					ui::pxf(1.25f),
					slash
				);
			}
			else
			{
				RLColor fill = card::color_tag_color((card::ColorTag)i);
				ui::rounded_rect(sw, radius, fill);
				ui::rounded_rect_lines(sw, radius, ui::pxf(1.0f), theme::ensure_contrast(fill, t.panel_bg_alt, 1.4f));
			}
			if (i == self.color_current)
			{
				float pad = ui::pxf(1.5f);
				ui::rounded_rect_lines(
					{
						.x = sw.x - pad,
						.y = sw.y - pad,
						.width = sw.width + pad * 2.0f,
						.height = sw.height + pad * 2.0f
					},
					radius + pad,
					ui::pxf(1.5f),
					t.focus_ring
				);
			}
			if (self.color_focused && i == self.color_selected)
			{
				ui::rounded_rect_lines(
					{ .x = sw.x + 1.0f, .y = sw.y + 1.0f, .width = sw.width - 2.0f, .height = sw.height - 2.0f },
					math::max(0.0f, radius - 1.0f),
					ui::pxf(1.5f),
					t.selection_text
				);
			}
		}
	}
}