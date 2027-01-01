module yun::render;

import std::math;

const int RENDER_GLASS_MAX_SURFACES_PER_FRAME = 6;
const int RENDER_GLASS_BACKDROP_MAX_DIMENSION = 320;
const int RENDER_GLASS_BACKDROP_MAX_PIXELS    = 65536;
const int RENDER_GLASS_SURFACE_TEXTURE_SIZE   = 128;
const int RENDER_GLASS_DOWNSAMPLE_MIN         = 4;

struct RenderGlassParams
{
	Rect rect;
	float radius;
	float blur_radius;
	float refraction;
	float edge_highlight;
	RenderColor tint;
	RenderColor edge_color;
}

struct RenderGlassDiagnostics
{
	bool supported;
	bool captured_this_frame;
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
	String last_reason;
}

struct RenderGlassRuntime
{
	int frame_surfaces;
	ulong frame_captures;
	ulong frames_with_glass;
	ulong surfaces_drawn;
	ulong fallbacks;
	ulong budget_rejections;
	String last_reason;
}

RenderGlassRuntime g_glass;

fn void render_glass_reset()
{
	g_glass = { };
	render_rl_glass_reset();
}

fn void render_glass_begin_frame()
{
	if (g_glass.frame_surfaces > 0) g_glass.frames_with_glass++;
	g_glass.frame_surfaces = 0;
	g_glass.last_reason = "";
	render_rl_glass_begin_frame();
}

fn bool render_glass_validate_params(RenderGlassParams params, RenderError* error)
{
	if (error != null) render_error_clear(error);
	if (!math::is_finite(
		params.rect.x
	) || !math::is_finite(
		params.rect.y
	) || !math::is_finite(
		params.rect.width
	) || !math::is_finite(params.rect.height) || params.rect.width <= 0.0f || params.rect.height <= 0.0f)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "glass rect is invalid");
		return false;
	}
	if (!math::is_finite(params.radius) || params.radius < 0.0f)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "glass radius is invalid");
		return false;
	}
	if (!math::is_finite(params.blur_radius) || params.blur_radius < 0.0f)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "glass blur radius is invalid");
		return false;
	}
	if (params.blur_radius > RENDER_GLASS_MAX_BLUR_RADIUS)
	{
		render_error_set(error, RenderErrorKind.LIMIT, "glass blur radius exceeds the limit");
		return false;
	}
	if (!math::is_finite(params.refraction) || params.refraction < 0.0f)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "glass refraction is invalid");
		return false;
	}
	if (params.refraction > RENDER_GLASS_MAX_REFRACTION)
	{
		render_error_set(error, RenderErrorKind.LIMIT, "glass refraction exceeds the limit");
		return false;
	}
	if (!math::is_finite(params.edge_highlight) || params.edge_highlight < 0.0f || params.edge_highlight > 1.0f)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "glass edge highlight must be in 0..1");
		return false;
	}
	return true;
}

fn bool render_glass_supported()
{
	if (!g_render.initialized)
	{
		g_glass.last_reason = "not_initialized";
		return false;
	}
	if (g_render.kind != RenderBackendKind.OPENGL)
	{
		g_glass.last_reason = "backend_unsupported";
		return false;
	}
	if (!render_rl_glass_supported())
	{
		String reason = render_rl_glass_last_reason();
		if (reason.len > 0)
		{
			g_glass.last_reason = reason;
		}
		else if (g_glass.last_reason.len == 0)
		{
			g_glass.last_reason = "unsupported";
		}
		return false;
	}
	uint mask     = render_device_info().capabilities.mask;
	uint required = RENDER_CAPABILITY_GLASS | RENDER_CAPABILITY_TEXTURES | RENDER_CAPABILITY_MATERIALS;
	if ((mask & required) != required)
	{
		g_glass.last_reason = "capability_missing";
		return false;
	}
	return true;
}

fn bool render_glass_note_fallback(String reason)
{
	g_glass.fallbacks++;
	g_glass.last_reason = reason.len > 0 ? reason : "unsupported";
	return false;
}

fn bool render_glass_draw(RenderGlassParams params, RenderError* error = null)
{
	if (error != null) render_error_clear(error);
	if (!render_glass_supported())
	{
		g_glass.fallbacks++;
		if (g_glass.last_reason.len == 0) g_glass.last_reason = "unsupported";
		render_error_set(error, RenderErrorKind.UNSUPPORTED, g_glass.last_reason);
		return false;
	}
	if (!render_glass_validate_params(params, error))
	{
		g_glass.fallbacks++;
		g_glass.last_reason = "invalid_params";
		return false;
	}
	if (g_glass.frame_surfaces >= RENDER_GLASS_MAX_SURFACES_PER_FRAME)
	{
		g_glass.budget_rejections++;
		g_glass.fallbacks++;
		g_glass.last_reason = "surface_budget";
		render_error_set(error, RenderErrorKind.LIMIT, "glass surface budget exceeded for this frame");
		return false;
	}
	if (!render_rl_glass_draw(params, error))
	{
		g_glass.fallbacks++;
		String reason = render_rl_glass_last_reason();
		g_glass.last_reason = reason.len > 0 ? reason : "backdrop_unavailable";
		return false;
	}
	g_glass.frame_surfaces++;
	g_glass.surfaces_drawn++;
	g_glass.last_reason = "";
	return true;
}

fn RenderGlassDiagnostics render_glass_diagnostics()
{
	String prior_reason = g_glass.last_reason;
	bool supported      = render_glass_supported();
	if (prior_reason.len > 0) g_glass.last_reason = prior_reason;
	RenderGlassDiagnostics diagnostics = {
		.supported = supported,
		.frame_surfaces = g_glass.frame_surfaces,
		.max_surfaces = RENDER_GLASS_MAX_SURFACES_PER_FRAME,
		.surface_texture_size = RENDER_GLASS_SURFACE_TEXTURE_SIZE,
		.frame_captures = g_glass.frame_captures,
		.frames_with_glass = g_glass.frames_with_glass,
		.surfaces_drawn = g_glass.surfaces_drawn,
		.fallbacks = g_glass.fallbacks,
		.budget_rejections = g_glass.budget_rejections,
		.last_reason = g_glass.last_reason,
	};
	render_rl_glass_fill_diagnostics(&diagnostics);
	if (diagnostics.supported && g_glass.last_reason.len == 0) diagnostics.last_reason = render_rl_glass_last_reason();
	return diagnostics;
}