module yun::render;

import raylib6::rl;
import std::core::mem;
import std::core::mem::alloc;
import std::math;
import std::math::geometry;

const int RENDER_GLASS_BACKDROP_REFRESH_FRAMES = 2;

struct RenderRlGlassState
{
	bool frame_captured;
	bool backdrop_cached;
	ulong frame_index;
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
	}
	render_rl_glass_free_buffers();
	g_rl_glass.shader = { };
	g_rl_glass.scratch = { };
	g_rl_glass.scratch_ready = false;
	g_rl_glass.shader_loaded = false;
	g_rl_glass.shader_attempted = false;
	g_rl_glass.frame_captured = false;
	g_rl_glass.backdrop_cached = false;
	g_rl_glass.frame_index = 0;
	g_rl_glass.last_reason = "";
	g_rl_glass.frame_captures = 0;
	g_rl_glass.backdrop_uploads = 0;
	g_rl_glass.backdrop_bytes_uploaded = 0;
	g_rl_glass.shader_loads = 0;
	g_rl_glass.shader_failures = 0;
	g_rl_glass.source_width = 0;
	g_rl_glass.source_height = 0;
	g_rl_glass.logical_width = 0;
	g_rl_glass.logical_height = 0;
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
	if (g_rl_glass.last_reason.len > 0) out.last_reason = g_rl_glass.last_reason;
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
		@pool()
		{
			ZString vs = RENDER_RL_MATERIAL_VERT.zstr_tcopy();
			ZString fs = RENDER_RL_MATERIAL_GLASS_FRAG.zstr_tcopy();
			g_rl_glass.shader = rl::load_shader_from_memory(vs, fs);
		};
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

fn bool render_rl_glass_capture_backdrop(RenderError* error)
{
	if (g_rl_glass.frame_captured) return true;
	if (!render_rl_glass_ensure_ready(error)) return false;
	if (g_rl_glass.backdrop_cached && g_rl_glass.frame_index > 0
		&& g_rl_glass.frame_index % (ulong)RENDER_GLASS_BACKDROP_REFRESH_FRAMES != 1
		&& g_rl_glass.logical_width == rl::get_screen_width()
		&& g_rl_glass.logical_height == rl::get_screen_height())
	{
		g_rl_glass.frame_captured = true;
		return true;
	}
	rl::gl_draw_render_batch_active();
	RLImage screen = rl::load_image_from_screen();
	if (!screen.is_valid() || screen.width <= 0 || screen.height <= 0 || screen.data == null)
	{
		if (screen.data != null) rl::unload_image(screen);
		g_rl_glass.last_reason = "backdrop_unavailable";
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "OpenGL screen backdrop capture failed");
		return false;
	}
	if (screen.format != rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8)
	{
		rl::image_format(&screen, rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8);
	}
	int source_w   = screen.width;
	int source_h   = screen.height;
	int downsample = RENDER_GLASS_DOWNSAMPLE_MIN;
	while (true)
	{
		int dw = (source_w + downsample - 1) / downsample;
		int dh = (source_h + downsample - 1) / downsample;
		if (dw <= RENDER_GLASS_BACKDROP_MAX_DIMENSION && dh <= RENDER_GLASS_BACKDROP_MAX_DIMENSION
			&& dw * dh <= RENDER_GLASS_BACKDROP_MAX_PIXELS) break;
		if (downsample >= 64)
		{
			downsample = 64;
			break;
		}
		downsample++;
	}
	int dest_w = (source_w + downsample - 1) / downsample;
	int dest_h = (source_h + downsample - 1) / downsample;
	if (dest_w <= 0 || dest_h <= 0 || dest_w > RENDER_GLASS_BACKDROP_MAX_DIMENSION
		|| dest_h > RENDER_GLASS_BACKDROP_MAX_DIMENSION
		|| dest_w * dest_h > RENDER_GLASS_BACKDROP_MAX_PIXELS)
	{
		rl::unload_image(screen);
		g_rl_glass.last_reason = "backdrop_budget";
		render_error_set(error, RenderErrorKind.LIMIT, "glass backdrop dimensions exceed the budget");
		return false;
	}
	usz dest_bytes = (usz)dest_w * (usz)dest_h * 4;
	if (g_rl_glass.backdrop.ptr == null || g_rl_glass.backdrop_width != dest_w || g_rl_glass.backdrop_height != dest_h)
	{
		if (g_rl_glass.backdrop.ptr != null) alloc::free(mem, g_rl_glass.backdrop.ptr);
		g_rl_glass.backdrop = alloc::alloc_array(mem, char, (sz)dest_bytes);
		g_rl_glass.backdrop_width = dest_w;
		g_rl_glass.backdrop_height = dest_h;
	}
	char* src         = (char*)screen.data;
	char* dst         = g_rl_glass.backdrop.ptr;
	int source_stride = source_w * 4;
	for (int dy = 0; dy < dest_h; dy++)
	{
		int sy0 = dy * source_h / dest_h;
		int sy1 = (dy + 1) * source_h / dest_h;
		if (sy1 <= sy0) sy1 = sy0 + 1;
		if (sy1 > source_h) sy1 = source_h;
		for (int dx = 0; dx < dest_w; dx++)
		{
			int sx0 = dx * source_w / dest_w;
			int sx1 = (dx + 1) * source_w / dest_w;
			if (sx1 <= sx0) sx1 = sx0 + 1;
			if (sx1 > source_w) sx1 = source_w;
			int cx0     = (sx0 + sx1) / 2;
			int cy0     = (sy0 + sy1) / 2;
			int cx1     = cx0 + 1 < sx1 ? cx0 + 1 : sx1 - 1;
			int cy1     = cy0 + 1 < sy1 ? cy0 + 1 : sy1 - 1;
			int cx2     = sx0 < sx1 ? sx0 : sx1 - 1;
			int cy2     = sy0 < sy1 ? sy0 : sy1 - 1;
			long[4] sum = { 0, 0, 0, 0 };
			int[4] ys   = { cy0, cy0, cy2, cy1 };
			int[4] xs   = { cx0, cx1, cx2, cx1 };
			for (int k = 0; k < 4; k++)
			{
				char* pixel = src + ys[k] * source_stride + xs[k] * 4;
				sum[0] += (long)((int)pixel[0] & 0xFF);
				sum[1] += (long)((int)pixel[1] & 0xFF);
				sum[2] += (long)((int)pixel[2] & 0xFF);
				sum[3] += (long)((int)pixel[3] & 0xFF);
			}
			usz out = ((usz)dy * (usz)dest_w + (usz)dx) * 4;
			dst[out] = (char)(sum[0] / 4);
			dst[out + 1] = (char)(sum[1] / 4);
			dst[out + 2] = (char)(sum[2] / 4);
			dst[out + 3] = (char)(sum[3] / 4);
		}
	}
	rl::unload_image(screen);
	g_rl_glass.source_width = source_w;
	g_rl_glass.source_height = source_h;
	g_rl_glass.logical_width = rl::get_screen_width();
	g_rl_glass.logical_height = rl::get_screen_height();
	g_rl_glass.frame_captured = true;
	g_rl_glass.backdrop_cached = true;
	g_rl_glass.frame_captures++;
	g_glass.frame_captures++;
	return true;
}

fn int render_rl_glass_clamp_byte(int value)
{
	if (value < 0) return 0;
	if (value > 255) return 255;
	return value;
}

fn void render_rl_glass_sample_bilinear(int x0, int y0, int x1, int y1, float u, float v, char* out)
{
	int dw   = g_rl_glass.backdrop_width;
	int dh   = g_rl_glass.backdrop_height;
	float fx = (float)x0 + (u * (float)(x1 - x0));
	float fy = (float)y0 + (v * (float)(y1 - y0));
	float sx = (fx / (float)g_rl_glass.source_width) * (float)dw - 0.5f;
	float sy = (fy / (float)g_rl_glass.source_height) * (float)dh - 0.5f;
	int ix   = (int)math::floor(sx);
	int iy   = (int)math::floor(sy);
	float tx = sx - (float)ix;
	float ty = sy - (float)iy;
	if (ix < 0)
	{
		ix = 0;
		tx = 0.0f;
	}
	if (iy < 0)
	{
		iy = 0;
		ty = 0.0f;
	}
	int ix1 = ix + 1;
	int iy1 = iy + 1;
	if (ix >= dw - 1)
	{
		ix = dw - 1;
		ix1 = ix;
		tx = 0.0f;
	}
	if (iy >= dh - 1)
	{
		iy = dh - 1;
		iy1 = iy;
		ty = 0.0f;
	}
	char* data = g_rl_glass.backdrop.ptr;
	for (int channel = 0; channel < 4; channel++)
	{
		int c00      = (int)data[((usz)iy * (usz)dw + (usz)ix) * 4 + (usz)channel] & 0xFF;
		int c10      = (int)data[((usz)iy * (usz)dw + (usz)ix1) * 4 + (usz)channel] & 0xFF;
		int c01      = (int)data[((usz)iy1 * (usz)dw + (usz)ix) * 4 + (usz)channel] & 0xFF;
		int c11      = (int)data[((usz)iy1 * (usz)dw + (usz)ix1) * 4 + (usz)channel] & 0xFF;
		float top    = (float)c00 + ((float)c10 - (float)c00) * tx;
		float bottom = (float)c01 + ((float)c11 - (float)c01) * tx;
		int value    = (int)math::round(top + (bottom - top) * ty);
		out[channel] = (char)render_rl_glass_clamp_byte(value);
	}
}

fn bool render_rl_glass_draw(RenderGlassParams params, RenderError* error)
{
	if (!render_rl_glass_capture_backdrop(error)) return false;
	int source_w    = g_rl_glass.source_width;
	int source_h    = g_rl_glass.source_height;
	float logical_w = (float)g_rl_glass.logical_width;
	float logical_h = (float)g_rl_glass.logical_height;
	float scale_x   = logical_w > 0.0f ? (float)source_w / logical_w : 1.0f;
	float scale_y   = logical_h > 0.0f ? (float)source_h / logical_h : 1.0f;
	int x0          = (int)math::floor(params.rect.x * scale_x);
	int y0          = (int)math::floor(params.rect.y * scale_y);
	int x1          = (int)math::ceil((params.rect.x + params.rect.width) * scale_x);
	int y1          = (int)math::ceil((params.rect.y + params.rect.height) * scale_y);
	if (x0 < 0) x0 = 0;
	if (y0 < 0) y0 = 0;
	if (x1 > source_w) x1 = source_w;
	if (y1 > source_h) y1 = source_h;
	if (x1 <= x0 || y1 <= y0)
	{
		g_rl_glass.last_reason = "empty_rect";
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "glass rect is outside the screen");
		return false;
	}
	int size     = RENDER_GLASS_SURFACE_TEXTURE_SIZE;
	char* pixels = g_rl_glass.upload.ptr;
	for (int ty = 0; ty < size; ty++)
	{
		float v = ((float)ty + 0.5f) / (float)size;
		for (int tx = 0; tx < size; tx++)
		{
			float u = ((float)tx + 0.5f) / (float)size;
			render_rl_glass_sample_bilinear(x0, y0, x1, y1, u, v, pixels + ((usz)ty * (usz)size + (usz)tx) * 4);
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
	return true;
}