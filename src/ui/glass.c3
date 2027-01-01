module yun::ui;

import raylib6::rl;
import std::math::geometry;
import yun::render;
import yun::skin;
import yun::theme;

enum GlassMode : int
{
	OFF,
	FROSTED,
	LIQUID,
}

struct GlassResolution
{
	GlassMode effective;
	String reason;
}

struct GlassStatus
{
	GlassMode configured;
	GlassMode effective;
	bool supported;
	bool captured;
	String configured_name;
	String effective_name;
	String reason;
	int frame_surfaces;
	int max_surfaces;
	int backdrop_width;
	int backdrop_height;
	int surface_texture_size;
	ulong frame_captures;
	ulong frames_with_glass;
	ulong surfaces_drawn;
	ulong fallbacks;
	ulong budget_rejections;
	ulong backdrop_uploads;
	ulong backdrop_bytes_uploaded;
	ulong shader_loads;
	ulong shader_failures;
}

GlassMode g_glass_mode = GlassMode.OFF;

fn String glass_mode_name(GlassMode mode)
{
	switch (mode)
	{
		case GlassMode.OFF:
			return "off";
		case GlassMode.FROSTED:
			return "frosted";
		case GlassMode.LIQUID:
			return "liquid";
	}
}

fn GlassMode glass_mode_from_name(String name)
{
	if (name.compare_to("frosted") == 0) return GlassMode.FROSTED;
	if (name.compare_to("liquid") == 0) return GlassMode.LIQUID;
	return GlassMode.OFF;
}

fn void set_glass_mode(GlassMode mode)
{
	g_glass_mode = mode;
}

fn GlassMode glass_mode()
{
	return g_glass_mode;
}

fn void glass_reset()
{
	g_glass_mode = GlassMode.OFF;
}

fn GlassResolution glass_resolve(GlassMode configured, bool reduced_motion, bool backend_supported)
{
	if (configured == GlassMode.OFF) return { .effective = GlassMode.OFF, .reason = "disabled" };
	if (configured == GlassMode.LIQUID && reduced_motion)
	{
		return { .effective = GlassMode.OFF, .reason = "reduced_motion" };
	}
	if (!backend_supported) return { .effective = GlassMode.OFF, .reason = "unsupported" };
	return { .effective = configured, .reason = "" };
}

fn bool glass_surface_supported(skin::SurfaceId surface, float radius)
{
	if (radius <= 0.5f) return false;
	return surface == skin::SurfaceId.PANEL || surface == skin::SurfaceId.MENU;
}

fn render::RenderGlassParams glass_surface_params(Rect r, float radius, GlassMode mode, RLColor fill)
{
	Theme* t          = theme::current();
	RLColor tint      = theme::glass_surface_tint(t, fill);
	bool default_tint = tint[0] == t.glass_tint[0] && tint[1] == t.glass_tint[1] && tint[2] == t.glass_tint[2]
		&& tint[3] == t.glass_tint[3];
	RLColor edge      = default_tint ? t.glass_edge : theme::glass_edge_for_tint(t, tint);
	return {
		.rect = r,
		.radius = radius,
		.blur_radius = mode == GlassMode.LIQUID ? 16.0f : 12.0f,
		.refraction = mode == GlassMode.LIQUID ? 4.0f : 0.0f,
		.edge_highlight = mode == GlassMode.LIQUID ? 0.85f : 0.6f,
		.tint = tint,
		.edge_color = edge,
	};
}

fn bool glass_try_surface(Rect r, float radius, skin::SurfaceId surface, RLColor fill)
{
	if (!glass_surface_supported(surface, radius)) return false;
	if (g_glass_mode == GlassMode.OFF) return false;
	if (g_glass_mode == GlassMode.LIQUID && reduced_motion())
	{
		render::render_glass_note_fallback("reduced_motion");
		return false;
	}
	render::RenderError error;
	render::RenderGlassParams params = glass_surface_params(r, radius, g_glass_mode, fill);
	if (!render::render_glass_draw(params, &error)) return false;
	if (skin::surface_ready(surface)) skin::draw_screen(surface, r, radius);
	return true;
}

fn GlassStatus glass_status()
{
	GlassStatus status = { };
	status.configured = g_glass_mode;
	status.configured_name = glass_mode_name(g_glass_mode);
	render::RenderGlassDiagnostics diagnostics = render::render_glass_diagnostics();
	status.supported = diagnostics.supported;
	GlassResolution resolution = glass_resolve(g_glass_mode, reduced_motion(), status.supported);
	status.effective = resolution.effective;
	status.effective_name = glass_mode_name(resolution.effective);
	status.reason = resolution.reason;
	if (status.configured != GlassMode.OFF && (status.reason.len == 0 || status.reason.compare_to(
		"unsupported"
	) == 0) && diagnostics.last_reason.len > 0) status.reason = diagnostics.last_reason;
	status.captured = diagnostics.captured_this_frame;
	status.frame_surfaces = diagnostics.frame_surfaces;
	status.max_surfaces = diagnostics.max_surfaces;
	status.backdrop_width = diagnostics.backdrop_width;
	status.backdrop_height = diagnostics.backdrop_height;
	status.surface_texture_size = diagnostics.surface_texture_size;
	status.frame_captures = diagnostics.frame_captures;
	status.frames_with_glass = diagnostics.frames_with_glass;
	status.surfaces_drawn = diagnostics.surfaces_drawn;
	status.fallbacks = diagnostics.fallbacks;
	status.budget_rejections = diagnostics.budget_rejections;
	status.backdrop_uploads = diagnostics.backdrop_uploads;
	status.backdrop_bytes_uploaded = diagnostics.backdrop_bytes_uploaded;
	status.shader_loads = diagnostics.shader_loads;
	status.shader_failures = diagnostics.shader_failures;
	return status;
}