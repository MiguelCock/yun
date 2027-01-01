module yun::ui;

import raylib6::rl;
import std::math;
import yun::skin;
import yun::style;
import yun::theme;

enum PanelElevation : int
{
	LOW,
	MEDIUM,
}

struct PanelElevationStyle
{
	float dx;
	float dy;
	float spread;
	int min_alpha;
}

struct PanelShadowLayer
{
	Rect rect;
	Rect right;
	Rect bottom;
	RLColor color;
	float radius;
	bool flat;
}

const int ELEVATION_MIN_ALPHA = 50;

struct PanelStyle
{
	RLColor fill;
	RLColor border;
	RLColor header_bg;
	RLColor header_text;
	RLColor separator;
	RLColor shadow;
	float radius;
	skin::SurfaceId surface;
	PanelElevation elevation;
	bool shadow_enabled;
	bool docked_bottom;
}

fn PanelElevationStyle panel_elevation_style(PanelElevation level)
{
	switch (level)
	{
		case PanelElevation.LOW:
			return {
				.dx = pxf(1.0f),
				.dy = pxf(1.5f),
				.spread = pxf(2.0f),
				.min_alpha = ELEVATION_MIN_ALPHA,
			};
		case PanelElevation.MEDIUM:
			return {
				.dx = pxf(1.5f),
				.dy = pxf(2.5f),
				.spread = pxf(3.0f),
				.min_alpha = ELEVATION_MIN_ALPHA,
			};
	}
}

fn PanelStyle panel_style()
{
	Theme* t                      = theme::current();
	style::StyleGeometry geometry = style::geometry();
	return {
		.fill = t.panel_bg,
		.border = t.panel_border,
		.header_bg = t.header_bg,
		.header_text = t.header_text,
		.separator = t.separator,
		.shadow = t.shadow,
		.radius = style_panel_radius(),
		.surface = skin::SurfaceId.PANEL,
		.elevation = PanelElevation.LOW,
		.shadow_enabled = false,
		.docked_bottom = false,
	};
}

fn float panel_border_inset()
{
	style::StyleGeometry geometry = style::geometry();
	return geometry.panel_border ? geometry.panel_border_width : 0.0f;
}

fn PanelStyle panel_style_for(skin::SurfaceId surface)
{
	PanelStyle style = panel_style();
	style.surface = surface;
	return style;
}

fn PanelStyle modal_style()
{
	PanelStyle style = panel_style();
	style.elevation = PanelElevation.MEDIUM;
	style.shadow_enabled = true;
	return style;
}

fn PanelStyle tooltip_style()
{
	Theme* t         = theme::current();
	PanelStyle style = panel_style();
	style.fill = t.tooltip_bg;
	style.border = t.tooltip_border;
	style.header_bg = t.tooltip_bg;
	style.header_text = t.tooltip_text;
	style.separator = t.tooltip_border;
	style.shadow_enabled = false;
	return style;
}

fn PanelShadowLayer panel_shadow_layer(
	Rect r,
	float radius,
	RLColor shadow,
	PanelElevation level = PanelElevation.LOW,
	int layer = 1
)
{
	PanelElevationStyle elevation = panel_elevation_style(level);
	int base_alpha                = (int)shadow[3] & 0xFF;
	if (base_alpha < elevation.min_alpha) base_alpha = elevation.min_alpha;
	if (base_alpha > 255) base_alpha = 255;
	float expand = elevation.spread * (float)(layer - 1) * 0.5f;
	float scale  = layer == 1 ? 0.62f : (layer == 2 ? 0.38f : 0.24f);
	int alpha    = (int)((float)base_alpha * scale);
	if (alpha > 255) alpha = 255;
	PanelShadowLayer out = {
		.rect = style::shadow_layer_rect(r, elevation.dx, elevation.dy, expand),
		.right = style::shadow_right_strip(r, elevation.dx, elevation.dy, expand),
		.bottom = style::shadow_bottom_strip(r, elevation.dx, elevation.dy, expand),
		.color = shadow,
		.radius = radius + expand,
		.flat = radius <= 0.0f || radius <= style::SHADOW_FLAT_RADIUS_PX,
	};
	out.color[3] = (char)alpha;
	return out;
}

fn void panel_shadow_styled(Rect r, float radius, RLColor shadow, PanelElevation level = PanelElevation.LOW)
{
	if (!rl::is_window_ready()) return;
	for (int layer = 3; layer >= 1; layer--)
	{
		PanelShadowLayer out = panel_shadow_layer(r, radius, shadow, level, layer);
		if (out.flat)
		{
			rl::draw_rectangle_rec(out.right, out.color);
			rl::draw_rectangle_rec(out.bottom, out.color);
		}
		else
		{
			rounded_rect(out.rect, out.radius, out.color);
		}
	}
}

fn void docked_arc_border(
	RLVector2 center,
	float radius,
	float start_deg,
	float end_deg,
	float thickness,
	RLColor color
)
{
	const int STEPS = 8;
	float prev_x    = center[0] + math::cos(math::deg_to_rad(start_deg)) * radius;
	float prev_y    = center[1] + math::sin(math::deg_to_rad(start_deg)) * radius;
	for (int i = 1; i <= STEPS; i++)
	{
		float t     = (float)i / (float)STEPS;
		float angle = math::deg_to_rad(start_deg + (end_deg - start_deg) * t);
		float x     = center[0] + math::cos(angle) * radius;
		float y     = center[1] + math::sin(angle) * radius;
		rl::draw_line_ex({ prev_x, prev_y }, { x, y }, thickness, color);
		prev_x = x;
		prev_y = y;
	}
}

fn void panel_docked_border(Rect r, float radius, float thickness, RLColor color)
{
	float rad = math::min(radius, math::min(r.width * 0.5f, r.height));
	if (rad <= 0.5f)
	{
		rl::draw_rectangle_rec({ .x = r.x, .y = r.y, .width = r.width, .height = thickness }, color);
		rl::draw_rectangle_rec({ .x = r.x, .y = r.y, .width = thickness, .height = r.height }, color);
		rl::draw_rectangle_rec(
			{ .x = r.x + r.width - thickness, .y = r.y, .width = thickness, .height = r.height },
			color
		);
		return;
	}
	rl::draw_rectangle_rec(
		{
			.x = r.x + rad,
			.y = r.y,
			.width = math::max(0.0f, r.width - rad * 2.0f),
			.height = thickness,
		},
		color
	);
	rl::draw_rectangle_rec(
		{
			.x = r.x,
			.y = r.y + rad,
			.width = thickness,
			.height = math::max(0.0f, r.height - rad),
		},
		color
	);
	rl::draw_rectangle_rec(
		{
			.x = r.x + r.width - thickness,
			.y = r.y + rad,
			.width = thickness,
			.height = math::max(0.0f, r.height - rad),
		},
		color
	);
	docked_arc_border({ r.x + rad, r.y + rad }, rad - thickness * 0.5f, 180.0f, 270.0f, thickness, color);
	docked_arc_border({ r.x + r.width - rad, r.y + rad }, rad - thickness * 0.5f, 270.0f, 360.0f, thickness, color);
}

enum PanelDrawLayer : int
{
	SURFACE,
	SIDEBAR,
	ORNAMENT,
	BORDER,
}

const PanelDrawLayer[] PANEL_WITH_SIDEBAR_LAYERS = {
	PanelDrawLayer.SURFACE,
	PanelDrawLayer.SIDEBAR,
	PanelDrawLayer.ORNAMENT,
	PanelDrawLayer.BORDER,
};

fn void panel_sidebar_surface(Rect sidebar, Rect panel, PanelStyle style)
{
	if (sidebar.width <= 0.0f || sidebar.height <= 0.0f) return;
	rl::begin_scissor_mode((int)sidebar.x, (int)sidebar.y, (int)sidebar.width, (int)sidebar.height);
	surface_draw(panel, style.header_bg, style.radius, skin::SurfaceId.PANEL_HEADER);
	rl::end_scissor_mode();
}

fn void panel_shadow_draw(Rect r, PanelStyle style)
{
	if (!style.shadow_enabled) return;
	panel_shadow_styled(r, style.radius, style.shadow, style.elevation);
}

fn void panel_border_draw(Rect r, PanelStyle style)
{
	style::StyleGeometry geometry = style::geometry();
	if (geometry.panel_border)
	{
		rounded_rect_lines(r, style.radius, geometry.panel_border_width, style.border);
	}
}

fn void panel_draw(Rect r, PanelStyle style)
{
	if (style.docked_bottom)
	{
		style::StyleGeometry geometry = style::geometry();
		surface_draw_top(r, style.fill, style.radius, style.surface);
		if (geometry.panel_border)
		{
			panel_docked_border(r, style.radius, geometry.panel_border_width, style.border);
		}
		style::panel_ornament(r, style.radius, false);
		return;
	}
	panel_shadow_draw(r, style);
	surface_draw(r, style.fill, style.radius, style.surface);
	style::panel_ornament(r, style.radius, style.shadow_enabled);
	panel_border_draw(r, style);
}

fn void panel_draw_with_sidebar(Rect r, Rect sidebar, PanelStyle style)
{
	if (style.docked_bottom)
	{
		panel_draw(r, style);
		return;
	}
	panel_shadow_draw(r, style);
	for (usz i = 0; i < PANEL_WITH_SIDEBAR_LAYERS.len; i++)
	{
		switch (PANEL_WITH_SIDEBAR_LAYERS[i])
		{
			case PanelDrawLayer.SURFACE:
				surface_draw(r, style.fill, style.radius, style.surface);
			case PanelDrawLayer.SIDEBAR:
				panel_sidebar_surface(sidebar, r, style);
			case PanelDrawLayer.ORNAMENT:
				style::panel_ornament(r, style.radius, style.shadow_enabled);
			case PanelDrawLayer.BORDER:
				panel_border_draw(r, style);
		}
	}
}