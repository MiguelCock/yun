module yun::render;

import raylib6::rl;
import std::core::mem;
import std::core::mem::alloc;
import std::math;

const uint RENDER_GL_FRAMEBUFFER      = 0x8D40;
const uint RENDER_GL_READ_FRAMEBUFFER = 0x8CA8;
const uint RENDER_GL_DRAW_FRAMEBUFFER = 0x8CA9;
const int RENDER_GL_COLOR_BUFFER_BIT  = 0x4000;

fn bool render_rl_glass_capture_target_ensure(int width, int height, RenderError* error)
{
	if (g_rl_glass.capture_target_ready && g_rl_glass.capture_target_width == width
		&& g_rl_glass.capture_target_height == height) return true;
	if (g_rl_glass.capture_target_ready && rl::is_window_ready() && g_rl_glass.capture_target.id != 0)
	{
		rl::unload_render_texture(g_rl_glass.capture_target);
	}
	g_rl_glass.capture_target = { };
	g_rl_glass.capture_target_ready = false;
	g_rl_glass.capture_target_width = 0;
	g_rl_glass.capture_target_height = 0;
	uint active              = rl::gl_get_active_framebuffer();
	RLRenderTexture2D target = rl::load_render_texture(width, height);
	rl::gl_bind_framebuffer(RENDER_GL_FRAMEBUFFER, active);
	if (target.id == 0 || !target.texture.is_valid())
	{
		if (target.id != 0) rl::unload_render_texture(target);
		g_rl_glass.last_reason = "backdrop_unavailable";
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "OpenGL glass capture target creation failed");
		return false;
	}
	g_rl_glass.capture_target = target;
	g_rl_glass.capture_target_width = width;
	g_rl_glass.capture_target_height = height;
	g_rl_glass.capture_target_ready = true;
	return true;
}

fn bool render_rl_glass_prepare_capture(
	int source_w,
	int source_h,
	int logical_w,
	int logical_h,
	int* out_dest_w,
	int* out_dest_h
)
{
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
		g_rl_glass.last_reason = "backdrop_budget";
		return false;
	}
	(void)logical_w;
	(void)logical_h;
	*out_dest_w = dest_w;
	*out_dest_h = dest_h;
	return true;
}

fn bool render_rl_glass_capture_backdrop(RenderError* error)
{
	if (g_rl_glass.frame_captured) return true;
	if (!render_rl_glass_ensure_ready(error)) return false;
	int logical_w = rl::get_screen_width();
	int logical_h = rl::get_screen_height();
	int source_w  = rl::get_render_width();
	int source_h  = rl::get_render_height();
	if (source_w <= 0 || source_h <= 0)
	{
		source_w = rl::gl_get_framebuffer_width();
		source_h = rl::gl_get_framebuffer_height();
	}
	if (source_w <= 0 || source_h <= 0)
	{
		source_w = logical_w;
		source_h = logical_h;
	}
	if (logical_w <= 0 || logical_h <= 0 || source_w <= 0 || source_h <= 0)
	{
		g_rl_glass.last_reason = "no_screen";
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "glass backdrop capture requires a visible screen");
		return false;
	}
	bool size_matches = g_rl_glass.backdrop_cached && g_rl_glass.logical_width == logical_w
		&& g_rl_glass.logical_height == logical_h
		&& g_rl_glass.source_width == source_w
		&& g_rl_glass.source_height == source_h;
	bool consecutive  = g_rl_glass.has_glass_frame && g_rl_glass.last_glass_frame + 1 == g_rl_glass.frame_index;
	bool throttled    = g_rl_glass.has_capture
		&& g_rl_glass.frame_index < g_rl_glass.last_capture_frame + (ulong)RENDER_GLASS_BACKDROP_REFRESH_FRAMES;
	if (size_matches && consecutive && throttled)
	{
		g_rl_glass.frame_captured = true;
		return true;
	}
	int dest_w;
	int dest_h;
	if (!render_rl_glass_prepare_capture(source_w, source_h, logical_w, logical_h, &dest_w, &dest_h))
	{
		render_error_set(error, RenderErrorKind.LIMIT, "glass backdrop dimensions exceed the budget");
		return false;
	}
	if (!render_rl_glass_capture_target_ensure(dest_w, dest_h, error)) return false;
	rl::gl_draw_render_batch_active();
	uint active = rl::gl_get_active_framebuffer();
	rl::gl_bind_framebuffer(RENDER_GL_READ_FRAMEBUFFER, active);
	rl::gl_bind_framebuffer(RENDER_GL_DRAW_FRAMEBUFFER, g_rl_glass.capture_target.id);
	rl::gl_blit_framebuffer(0, 0, source_w, source_h, 0, 0, dest_w, dest_h, RENDER_GL_COLOR_BUFFER_BIT);
	rl::gl_bind_framebuffer(RENDER_GL_FRAMEBUFFER, g_rl_glass.capture_target.id);
	char* pixels = rl::gl_read_screen_pixels(dest_w, dest_h);
	rl::gl_bind_framebuffer(RENDER_GL_FRAMEBUFFER, active);
	if (pixels == null)
	{
		g_rl_glass.last_reason = "backdrop_unavailable";
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "OpenGL bounded backdrop capture failed");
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
	mem::copy(g_rl_glass.backdrop.ptr, pixels, (sz)dest_bytes);
	rl::mem_free(pixels);
	g_rl_glass.source_width = source_w;
	g_rl_glass.source_height = source_h;
	g_rl_glass.logical_width = logical_w;
	g_rl_glass.logical_height = logical_h;
	g_rl_glass.frame_captured = true;
	g_rl_glass.backdrop_cached = true;
	g_rl_glass.has_capture = true;
	g_rl_glass.last_capture_frame = g_rl_glass.frame_index;
	g_rl_glass.frame_captures++;
	g_glass.frame_captures++;
	g_rl_glass.last_reason = "";
	return true;
}

fn int render_rl_glass_clamp_byte(int value)
{
	if (value < 0) return 0;
	if (value > 255) return 255;
	return value;
}

fn void render_rl_glass_sample_backdrop(float logical_x, float logical_y, char* out)
{
	int dw          = g_rl_glass.backdrop_width;
	int dh          = g_rl_glass.backdrop_height;
	float logical_w = (float)g_rl_glass.logical_width;
	float logical_h = (float)g_rl_glass.logical_height;
	if (dw <= 0 || dh <= 0 || logical_w <= 0.0f || logical_h <= 0.0f)
	{
		for (int channel = 0; channel < 4; channel++) out[channel] = 0;
		return;
	}
	float sx = (logical_x / logical_w) * (float)dw - 0.5f;
	float sy = (logical_y / logical_h) * (float)dh - 0.5f;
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