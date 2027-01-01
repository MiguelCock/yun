module yun::ui;

import raylib6::rl;
import std::math::geometry;
import yun::skin;
import yun::style;
import yun::theme;

const int SURFACE_PANEL_ALPHA        = 220;
const int SURFACE_CONTROL_ALPHA      = 172;
const int SURFACE_ROW_ALPHA          = 188;
const int SURFACE_SELECTED_ALPHA     = 190;
const int SURFACE_TOOLTIP_CHIP_ALPHA = 204;

fn RLColor surface_with_alpha(RLColor fill, int alpha)
{
	if (alpha < 0) alpha = 0;
	if (alpha > 255) alpha = 255;
	fill[3] = (char)alpha;
	return fill;
}

fn RLColor surface_base_color(RLColor fill, bool has_image)
{
	(void)has_image;
	return fill;
}

fn RLColor surface_overlay_fill(RLColor fill, int alpha, skin::SurfaceId surface)
{
	if (!skin::surface_ready(surface)) return fill;
	return surface_with_alpha(fill, alpha);
}

fn skin::SurfaceBackdrop surface_app_backdrop()
{
	Theme* t                   = theme::current();
	skin::SurfaceBackdrop base = skin::surface_backdrop_solid(t.window_bg);
	return skin::surface_backdrop_apply(base, t.window_bg, skin::SurfaceId.APP);
}

fn RLColor surface_readable_color(RLColor fg, skin::SurfaceBackdrop backdrop, float min_ratio)
{
	RLColor[2] backgrounds = { backdrop.dark, backdrop.bright };
	return theme::ensure_contrast_many(fg, backgrounds[..], min_ratio);
}

fn RLColor surface_base(RLColor fill, skin::SurfaceId surface)
{
	(void)surface;
	return surface_base_color(fill, false);
}

fn void surface_draw(Rect r, RLColor fill, float radius, skin::SurfaceId surface)
{
	if (glass_try_surface(r, radius, surface, fill)) return;
	rounded_rect(r, radius, surface_base(fill, surface));
	skin::draw_screen(surface, r, radius);
}

fn void surface_draw_top(Rect r, RLColor fill, float radius, skin::SurfaceId surface)
{
	rounded_top(r, radius, surface_base(fill, surface));
	skin::draw_screen_top(surface, r, radius);
}

fn void panel_surface(Rect r, RLColor fill, RLColor border, skin::SurfaceId surface)
{
	float radius = style_panel_radius();
	surface_draw(r, fill, radius, surface);
	style::StyleGeometry geometry = style::geometry();
	if (geometry.panel_border)
	{
		rounded_rect_lines(r, radius, geometry.panel_border_width, border);
	}
}

fn void panel(Rect r, RLColor fill, RLColor border)
{
	panel_surface(r, fill, border, skin::SurfaceId.PANEL);
}

fn void row(Rect r, RLColor color)
{
	rounded_rect(r, row_radius(), color);
}

fn void panel_shadow(Rect r)
{
	panel_shadow_styled(r, style_panel_radius(), theme::current().shadow);
}

fn void floating_panel(Rect r, RLColor fill, RLColor border)
{
	PanelStyle style = modal_style();
	style.fill = fill;
	style.border = border;
	panel_draw(r, style);
}