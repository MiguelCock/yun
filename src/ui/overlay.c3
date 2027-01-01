module yun::ui;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::skin;
import yun::theme;

String g_tooltip           =  "";
String g_tooltip_shortcut  =  "";
RLVector2 g_tooltip_anchor =  { 0.0f, 0.0f };
bool g_tooltip_active      =  false;
int g_tooltip_last_frame   = -10;
int g_frame_count          =  0;
double g_tooltip_since     =  0.0;
RLMouseCursor g_cursor     =  RLMouseCursor.DEFAULT;
int g_cursor_priority      = -1;

const double TOOLTIP_DELAY_SECONDS = 0.35;

const int FOCUS_RING_CIRCLE_SEGMENTS = 32;

struct FocusRingCircleGeometry
{
	bool valid;
	RLVector2 center;
	float radius;
	float color_inner;
	float color_outer;
	float halo_inner;
	float halo_outer;
}

fn FocusRingCircleGeometry focus_ring_circle_geometry(Rect r)
{
	FocusRingCircleGeometry geometry = { };
	if (r.width <= 0.0f || r.height <= 0.0f) return geometry;
	float radius = math::min(r.width, r.height) * 0.5f;
	if (radius <= 0.0f) return geometry;
	geometry.valid = true;
	geometry.center = { r.x + r.width * 0.5f, r.y + r.height * 0.5f };
	geometry.radius = radius;
	geometry.color_inner = radius;
	geometry.color_outer = radius + FOCUS_RING_WIDTH;
	geometry.halo_inner = radius + FOCUS_RING_WIDTH;
	geometry.halo_outer = geometry.halo_inner + FOCUS_RING_HALO_WIDTH;
	return geometry;
}

fn void focus_ring(Rect r)
{
	focus_ring_radius(r, row_radius());
}

struct FocusRingRadiusGeometry
{
	bool valid;
	Rect rect;
	float radius;
	float inner;
	float outer;
	RLColor color;
	RLColor halo;
}

fn FocusRingRadiusGeometry focus_ring_radius_geometry(Rect r, float radius)
{
	FocusRingRadiusGeometry geometry = { };
	if (r.width <= 0.0f || r.height <= 0.0f) return geometry;
	Theme* t = theme::current();
	geometry.valid = true;
	geometry.rect = r;
	geometry.radius = radius;
	geometry.inner = FOCUS_RING_WIDTH;
	geometry.outer = FOCUS_RING_HALO_WIDTH;
	geometry.color = t.focus_ring;
	geometry.halo = theme::with_alpha(theme::best_ink(t.focus_ring), 220);
	return geometry;
}

fn void focus_ring_radius(Rect r, float radius)
{
	if (!rl::is_window_ready()) return;
	FocusRingRadiusGeometry geometry = focus_ring_radius_geometry(r, radius);
	if (!geometry.valid) return;
	rect_contrast_ring(geometry.rect, geometry.radius, geometry.inner, geometry.outer, geometry.color);
}

fn void focus_ring_circle(Rect r)
{
	if (!rl::is_window_ready()) return;
	FocusRingCircleGeometry geometry = focus_ring_circle_geometry(r);
	if (!geometry.valid) return;
	Theme* t     = theme::current();
	RLColor halo = theme::with_alpha(theme::best_ink(t.focus_ring), 220);
	rl::draw_ring_lines(
		geometry.center,
		geometry.halo_inner,
		geometry.halo_outer,
		0.0f,
		360.0f,
		FOCUS_RING_CIRCLE_SEGMENTS,
		halo
	);
	rl::draw_ring_lines(
		geometry.center,
		geometry.color_inner,
		geometry.color_outer,
		0.0f,
		360.0f,
		FOCUS_RING_CIRCLE_SEGMENTS,
		t.focus_ring
	);
}

fn void rect_contrast_ring(Rect r, float radius, float inner, float outer, RLColor color)
{
	RLColor halo = theme::with_alpha(theme::best_ink(color), 220);
	if (outer > inner)
	{
		rounded_rect_lines(r, radius, outer, halo);
	}
	rounded_rect_lines(r, radius, inner, color);
}

fn void selection_ring(Rect r, float radius, float zoom)
{
	float scale = zoom > 0.0f ? zoom : 1.0f;
	float inv   = 1.0f / scale;
	Theme* t    = theme::current();
	rect_contrast_ring(r, radius, 2.5f * inv, 5.0f * inv, t.focus_ring);
}

fn void reset_cursor()
{
	g_cursor = RLMouseCursor.DEFAULT;
	g_cursor_priority = -1;
	g_tooltip_active = false;
	g_frame_count++;
}

fn void request_cursor(RLMouseCursor cursor, int priority)
{
	if (priority >= g_cursor_priority)
	{
		g_cursor = cursor;
		g_cursor_priority = priority;
	}
}

fn void apply_cursor()
{
	rl::set_mouse_cursor(g_cursor);
}

fn RLMouseCursor cursor_requested()
{
	return g_cursor;
}

fn void tooltip_shortcut(String text, String shortcut)
{
	if (text.len == 0) return;
	bool changed = !g_tooltip_active || g_tooltip.compare_to(text) != 0 || g_tooltip_shortcut.compare_to(shortcut) != 0;
	if (changed) g_tooltip_since = rl::get_time();
	g_tooltip = text;
	g_tooltip_shortcut = shortcut;
	g_tooltip_anchor = interaction_pointer();
	g_tooltip_active = true;
}

fn void tooltip(String text)
{
	tooltip_shortcut(text, "");
}

fn bool tooltip_ready(double since, double now)
{
	if (reduced_motion()) return true;
	return now - since >= TOOLTIP_DELAY_SECONDS;
}

fn Rect clamp_tooltip(Rect tip, RLVector2 anchor, float screen_w, float screen_h)
{
	float margin = pxf(4.0f);
	if (tip.x + tip.width > screen_w - margin) tip.x = screen_w - tip.width - margin;
	if (tip.y + tip.height > screen_h - margin) tip.y = anchor[1] - tip.height - pxf(8.0f);
	if (tip.x < margin) tip.x = margin;
	if (tip.y < margin) tip.y = margin;
	return tip;
}

fn Rect tooltip_rect_for_anchor(RLVector2 anchor, float width, float height, float screen_w, float screen_h)
{
	Rect tip = {
		.x = anchor[0] + pxf(14.0f),
		.y = anchor[1] + pxf(20.0f),
		.width = width,
		.height = height,
	};
	return clamp_tooltip(tip, anchor, screen_w, screen_h);
}

fn void draw_tooltip(RLFont font)
{
	if (!g_tooltip_active) return;
	if (!tooltip_ready(g_tooltip_since, rl::get_time())) return;
	float size       = type_body();
	float pad        = pxf((float)SPACE_8);
	float gap        = pxf((float)SPACE_8);
	float chip_size  = type_caption();
	float chip_pad   = pxf(5.0f);
	float text_width = measure_text_ex(font, (ZString)g_tooltip.ptr, size, 0.0f)[0];
	float chip_width = g_tooltip_shortcut.len > 0
		? measure_text_ex(font, (ZString)g_tooltip_shortcut.ptr, chip_size, 0.0f)[0] + chip_pad * 2.0f
		: 0.0f;
	float width      = pad * 2.0f + text_width + (chip_width > 0.0f ? gap + chip_width : 0.0f);
	float height     = size + pxf((float)SPACE_8);
	Rect tip = tooltip_rect_for_anchor(
		g_tooltip_anchor,
		width,
		height,
		(float)rl::get_screen_width(),
		(float)rl::get_screen_height()
	);
	Theme* t         = theme::current();
	PanelStyle style = tooltip_style();
	panel_draw(tip, style);
	text_draw_ex(font, (ZString)g_tooltip.ptr, { tip.x + pad, tip.y + pxf(4.0f) }, size, 0.0f, t.tooltip_text);
	if (chip_width > 0.0f)
	{
		Rect chip = {
			.x = tip.x + pad + text_width + gap,
			.y = tip.y + pxf(4.0f),
			.width = chip_width,
			.height = height - pxf(8.0f),
		};
		RLColor chip_fill = surface_overlay_fill(
			t.tooltip_shortcut_bg,
			SURFACE_TOOLTIP_CHIP_ALPHA,
			skin::SurfaceId.PANEL
		);
		rounded_rect(chip, row_radius(), chip_fill);
		RLColor chip_text = t.tooltip_shortcut_text;
		if (((int)chip_fill[3] & 0xFF) != 255)
		{
			RLColor preview = theme::blend(chip_fill, t.tooltip_bg);
			chip_text = theme::ensure_contrast(chip_text, preview, 4.5f);
		}
		text_draw_ex(
			font,
			(ZString)g_tooltip_shortcut.ptr,
			{ chip.x + chip_pad, chip.y + (chip.height - chip_size) / 2.0f },
			chip_size,
			0.0f,
			chip_text
		);
	}
}