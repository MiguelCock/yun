module yun::menu;

import raylib6::rl;
import std::math;
import yun::card;
import yun::skin;
import yun::theme;
import yun::ui;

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
	ui::MenuItemStyle item_style = {
		.normal_fill = { 0, 0, 0, 0 },
		.hover_fill = selected_fill,
		.pressed_fill = selected_fill,
		.selected_fill = selected_fill,
		.disabled_fill = { 0, 0, 0, 0 },
		.text = normal_text,
		.selected_text = selected_text,
		.disabled_text = disabled_text,
		.focus = theme::current().focus_ring,
		.radius = ui::row_radius(),
	};
	float row_height = (float)ui::px(MENU_ROW_HEIGHT);
	float pad_y      = (float)ui::px(MENU_PADDING_Y);
	for (int i = 0; i < self.rows(); i++)
	{
		Rect row               = ui::menu_list_row_rect(panel, i, pad_y, row_height, 2.0f);
		ui::ControlState state = i == self.selected
			? ui::ControlState.SELECTED
			: (self.enabled[(sz)i] ? ui::ControlState.NORMAL : ui::ControlState.DISABLED);
		Vec2 label_pos = {
			panel.x + (float)ui::px(MENU_PADDING_X),
			row.y + (float)ui::px(4),
		};
		float label_max_width = row.x + row.width - label_pos[0];
		ui::menu_item_draw(
			ui::font(),
			row,
			label_pos,
			label_max_width,
			self.items[(sz)i],
			(float)ui::tpx(16),
			state,
			item_style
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