module yun::render;

import raylib6::rl;
import std::core::mem;
import std::core::mem::alloc;
import std::math;
import std::math::geometry;

const int RENDER_GLASS_BACKDROP_REFRESH_FRAMES = 2;

bool g_test_fail_glass_shader;

struct RenderRlGlassState
{
	bool frame_captured;
	bool backdrop_cached;
	ulong frame_index;
	bool has_capture;
	ulong last_capture_frame;
	bool has_glass_frame;
	ulong last_glass_frame;
	bool shader_attempted;
	bool shader_loaded;
	RLShader shader;
	int u_rect;
	int u_radius;
	int u_top_only;
	int u_color;
	int u_blur;
	int u_refraction;
	int u_edge;
	int u_edge_color;
	RLTexture2D scratch;
	bool scratch_ready;
	RLRenderTexture2D capture_target;
	bool capture_target_ready;
	int capture_target_width;
	int capture_target_height;
	char[] backdrop;
	char[] blur_temp;
	int backdrop_width;
	int backdrop_height;
	char[] upload;
	int source_width;
	int source_height;
	int logical_width;
	int logical_height;
	ulong frame_captures;
	ulong backdrop_uploads;
	ulong backdrop_bytes_uploaded;
	ulong shader_loads;
	ulong shader_failures;
	String last_reason;
}

RenderRlGlassState g_rl_glass;

fn void render_rl_glass_free_buffers()
{
	if (g_rl_glass.backdrop.ptr != null)
	{
		alloc::free(mem, g_rl_glass.backdrop.ptr);
		g_rl_glass.backdrop = { };
	}
	if (g_rl_glass.blur_temp.ptr != null)
	{
		alloc::free(mem, g_rl_glass.blur_temp.ptr);
		g_rl_glass.blur_temp = { };
	}
	if (g_rl_glass.upload.ptr != null)
	{
		alloc::free(mem, g_rl_glass.upload.ptr);
		g_rl_glass.upload = { };
	}
	g_rl_glass.backdrop_width = 0;
	g_rl_glass.backdrop_height = 0;
}

fn void render_rl_glass_reset()
{
	if (rl::is_window_ready())
	{
		if (g_rl_glass.scratch_ready && g_rl_glass.scratch.is_valid())
		{
			rl::unload_texture(g_rl_glass.scratch);
		}
		if (g_rl_glass.shader_loaded && g_rl_glass.shader.is_valid())
		{
			rl::unload_shader(g_rl_glass.shader);
		}
		if (g_rl_glass.capture_target_ready && g_rl_glass.capture_target.id != 0)
		{
			rl::unload_render_texture(g_rl_glass.capture_target);
		}
	}
	render_rl_glass_free_buffers();
	g_rl_glass = { };
	g_test_fail_glass_shader = false;
}

fn void render_rl_glass_begin_frame()
{
	g_rl_glass.frame_captured = false;
	g_rl_glass.frame_index++;
	g_rl_glass.last_reason = "";
}

fn bool render_rl_glass_supported()
{
	if (!rl::is_window_ready())
	{
		g_rl_glass.last_reason = "no_window";
		return false;
	}
	if (g_rl_glass.shader_attempted && !g_rl_glass.shader_loaded)
	{
		if (g_rl_glass.last_reason.len == 0) g_rl_glass.last_reason = "shader_failed";
		return false;
	}
	if (rl::get_screen_width() <= 0 || rl::get_screen_height() <= 0)
	{
		g_rl_glass.last_reason = "no_screen";
		return false;
	}
	return true;
}

fn String render_rl_glass_last_reason()
{
	return g_rl_glass.last_reason;
}

fn void render_rl_glass_fill_diagnostics(RenderGlassDiagnostics* out)
{
	if (out == null) return;
	out.frame_captures = g_rl_glass.frame_captures;
	out.backdrop_width = g_rl_glass.backdrop_width;
	out.backdrop_height = g_rl_glass.backdrop_height;
	out.backdrop_uploads = g_rl_glass.backdrop_uploads;
	out.backdrop_bytes_uploaded = g_rl_glass.backdrop_bytes_uploaded;
	out.shader_loads = g_rl_glass.shader_loads;
	out.shader_failures = g_rl_glass.shader_failures;
	out.captured_this_frame = g_rl_glass.frame_captured;
}

fn bool render_rl_glass_ensure_ready(RenderError* error)
{
	if (g_rl_glass.shader_loaded && g_rl_glass.scratch_ready) return true;
	if (!rl::is_window_ready())
	{
		g_rl_glass.last_reason = "no_window";
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "glass backdrop requires a raylib window");
		return false;
	}
	if (!g_rl_glass.shader_attempted)
	{
		g_rl_glass.shader_attempted = true;
		if (!g_test_fail_glass_shader)
		{
			@pool()
			{
				ZString vs = RENDER_RL_MATERIAL_VERT.zstr_tcopy();
				ZString fs = RENDER_RL_MATERIAL_GLASS_FRAG.zstr_tcopy();
				g_rl_glass.shader = rl::load_shader_from_memory(vs, fs);
			};
		}
		if (!g_rl_glass.shader.is_valid())
		{
			g_rl_glass.shader = { };
			g_rl_glass.shader_failures++;
			g_rl_glass.last_reason = "shader_failed";
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "OpenGL glass shader compilation failed");
			return false;
		}
		g_rl_glass.u_rect = g_rl_glass.shader.get_location("u_rect");
		g_rl_glass.u_radius = g_rl_glass.shader.get_location("u_radius");
		g_rl_glass.u_top_only = g_rl_glass.shader.get_location("u_top_only");
		g_rl_glass.u_color = g_rl_glass.shader.get_location("u_color");
		g_rl_glass.u_blur = g_rl_glass.shader.get_location("u_blur");
		g_rl_glass.u_refraction = g_rl_glass.shader.get_location("u_refraction");
		g_rl_glass.u_edge = g_rl_glass.shader.get_location("u_edge");
		g_rl_glass.u_edge_color = g_rl_glass.shader.get_location("u_edge_color");
		g_rl_glass.shader_loads++;
		g_rl_glass.shader_loaded = true;
	}
	if (!g_rl_glass.scratch_ready)
	{
		int size  = RENDER_GLASS_SURFACE_TEXTURE_SIZE;
		usz bytes = (usz)size * (usz)size * 4;
		if (g_rl_glass.upload.ptr == null)
		{
			g_rl_glass.upload = alloc::alloc_array(mem, char, (sz)bytes);
		}
		mem::set(g_rl_glass.upload.ptr, 0, (sz)bytes);
		RLImage image = {
			.data = g_rl_glass.upload.ptr,
			.width = size,
			.height = size,
			.mipmaps = 1,
			.format = rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8,
		};
		g_rl_glass.scratch = rl::load_texture_from_image(image);
		if (!g_rl_glass.scratch.is_valid())
		{
			g_rl_glass.scratch = { };
			g_rl_glass.last_reason = "texture_failed";
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "OpenGL glass backdrop texture creation failed");
			return false;
		}
		g_rl_glass.scratch.set_filter(rl::RLTextureFilter.BILINEAR);
		g_rl_glass.scratch.set_wrap(rl::RLTextureWrap.CLAMP);
		g_rl_glass.scratch_ready = true;
	}
	return true;
}

fn bool render_rl_glass_draw(RenderGlassParams params, RenderError* error)
{
	int logical_w = rl::get_screen_width();
	int logical_h = rl::get_screen_height();
	if (logical_w <= 0 || logical_h <= 0)
	{
		g_rl_glass.last_reason = "no_screen";
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "glass backdrop requires a visible screen");
		return false;
	}
	float rx1 = params.rect.x + params.rect.width;
	float ry1 = params.rect.y + params.rect.height;
	if (rx1 <= 0.0f || ry1 <= 0.0f || params.rect.x >= (float)logical_w || params.rect.y >= (float)logical_h)
	{
		g_rl_glass.last_reason = "invalid_rect";
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "glass rect is outside the screen");
		return false;
	}
	if (!render_rl_glass_capture_backdrop(error)) return false;
	int size     = RENDER_GLASS_SURFACE_TEXTURE_SIZE;
	char* pixels = g_rl_glass.upload.ptr;
	for (int ty = 0; ty < size; ty++)
	{
		float v         = ((float)ty + 0.5f) / (float)size;
		float logical_y = params.rect.y + v * params.rect.height;
		for (int tx = 0; tx < size; tx++)
		{
			float u         = ((float)tx + 0.5f) / (float)size;
			float logical_x = params.rect.x + u * params.rect.width;
			render_rl_glass_sample_backdrop(logical_x, logical_y, pixels + ((usz)ty * (usz)size + (usz)tx) * 4);
		}
	}
	if (params.blur_radius > 0.0f)
	{
		int radius = 1 + (int)(params.blur_radius / 8.0f);
		render_rl_glass_blur_buffer(g_rl_glass.upload, size, size, radius);
	}
	g_rl_glass.scratch.update_rec({ .x = 0.0f, .y = 0.0f, .width = (float)size, .height = (float)size }, pixels);
	g_rl_glass.backdrop_uploads++;
	g_rl_glass.backdrop_bytes_uploaded += (ulong)(size * size * 4);
	float[4] rect = { params.rect.x, params.rect.y, params.rect.width, params.rect.height };
	float[4] color = {
		(float)((int)params.tint[0] & 0xFF) / 255.0f,
		(float)((int)params.tint[1] & 0xFF) / 255.0f,
		(float)((int)params.tint[2] & 0xFF) / 255.0f,
		(float)((int)params.tint[3] & 0xFF) / 255.0f,
	};
	float radius     = params.radius;
	float mode       = 0.0f;
	float blur       = 0.0f;
	float refraction = params.refraction;
	float edge       = params.edge_highlight;
	float[3] edge_color = {
		(float)((int)params.edge_color[0] & 0xFF) / 255.0f,
		(float)((int)params.edge_color[1] & 0xFF) / 255.0f,
		(float)((int)params.edge_color[2] & 0xFF) / 255.0f,
	};
	rl::begin_shader_mode(g_rl_glass.shader);
	g_rl_glass.shader.set_value(g_rl_glass.u_rect, &rect, rl::RLShaderUniformDataType.VEC4);
	g_rl_glass.shader.set_value(g_rl_glass.u_radius, &radius, rl::RLShaderUniformDataType.FLOAT);
	g_rl_glass.shader.set_value(g_rl_glass.u_top_only, &mode, rl::RLShaderUniformDataType.FLOAT);
	g_rl_glass.shader.set_value(g_rl_glass.u_color, &color, rl::RLShaderUniformDataType.VEC4);
	g_rl_glass.shader.set_value(g_rl_glass.u_blur, &blur, rl::RLShaderUniformDataType.FLOAT);
	g_rl_glass.shader.set_value(g_rl_glass.u_refraction, &refraction, rl::RLShaderUniformDataType.FLOAT);
	g_rl_glass.shader.set_value(g_rl_glass.u_edge, &edge, rl::RLShaderUniformDataType.FLOAT);
	g_rl_glass.shader.set_value(g_rl_glass.u_edge_color, &edge_color, rl::RLShaderUniformDataType.VEC3);
	Rect source       = { .x = 0.0f, .y = 0.0f, .width = (float)size, .height = (float)size };
	RenderColor white = { (char)255, (char)255, (char)255, (char)255 };
	rl::draw_texture_pro(g_rl_glass.scratch, source, params.rect, { 0.0f, 0.0f }, 0.0f, white);
	rl::end_shader_mode();
	g_rl_glass.has_glass_frame = true;
	g_rl_glass.last_glass_frame = g_rl_glass.frame_index;
	return true;
}