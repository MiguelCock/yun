module yun::render_text_helpers;

import raylib6::rl;
import std::core::mem;
import std::math::geometry;
import std::math::vector;
import std::core::mem::alloc;
import std::io::file;
import std::os::env;
import yun::fonts;
import std::collections::list;
import std::math;
import yun::render;
import yun::ui;

struct RaylibMeasureFont
{
	RLGlyphInfo* glyphs;
	Rect* recs;
	int count;
	int px;
}

fn bool raylib_measure_font_init(RaylibMeasureFont* out, int px)
{
	if (out == null) return false;
	*out = { .px = px };
	char[]? data = file::load(mem, "assets/fonts/JetBrainsMono-Regular.ttf");
	if (catch err = data) return false;
	int[] points = fonts::font_glyph_codepoints(mem);
	defer alloc::free(mem, points.ptr);
	out.glyphs = rl::load_font_data(
		data.ptr,
		(int)data.len,
		px,
		points.ptr,
		(int)points.len,
		rl::RLFontType.DEFAULT,
		&out.count
	);
	alloc::free(mem, data.ptr);
	if (out.glyphs == null || out.count <= 0) return false;
	out.recs = alloc::alloc_array(mem, Rect, (sz)out.count);
	mem::set(out.recs, 0, (sz)out.count * Rect::size);
	for (int i = 0; i < out.count; i++)
	{
		out.recs[i].width = (float)out.glyphs[i].image.width;
		out.recs[i].height = (float)out.glyphs[i].image.height;
	}
	return true;
}

fn void raylib_measure_font_destroy(RaylibMeasureFont* self)
{
	if (self == null) return;
	if (self.glyphs != null) rl::unload_font_data(self.glyphs, self.count);
	if (self.recs != null) alloc::free(mem, self.recs);
	*self = { };
}

fn bool raylib_measure_font_measure(RaylibMeasureFont* self, String text, float* width, float* height)
{
	if (self == null || width == null || height == null) return false;
	RLFont font = {
		.base_size = self.px,
		.glyph_count = self.count,
		.glyph_padding = 0,
		.texture = { .id = 1 },
		.recs = self.recs,
		.glyphs = self.glyphs,
	};
	@pool()
	{
		ZString ztext          = text.zstr_tcopy();
		rl::RLVector2 measured = rl::measure_text_ex(font, ztext, (float)self.px, 0.0f);
		*width = measured[0];
		*height = measured[1];
	};
	return true;
}

fn bool render_measure_matches(
	render::RenderFont font,
	RaylibMeasureFont* reference,
	String text,
	float tolerance = 0.001f
)
{
	float width;
	float height;
	render::RenderError error;
	if (!render::render_font_measure(font, reference.px, text, &width, &height, &error)) return false;
	float expected_width;
	float expected_height;
	if (!raylib_measure_font_measure(reference, text, &expected_width, &expected_height)) return false;
	float dw = width - expected_width;
	float dh = height - expected_height;
	if (dw < 0.0f) dw = -dw;
	if (dh < 0.0f) dh = -dh;
	return dw <= tolerance && dh <= tolerance;
}

fn bool display_available()
{
	@pool()
	{
		bool available  = false;
		String? display = env::get_var(tmem, "DISPLAY");
		if (try text = display)
		{
			if (text.len > 0) available = true;
		}
		String? wayland = env::get_var(tmem, "WAYLAND_DISPLAY");
		if (try text = wayland)
		{
			if (text.len > 0) available = true;
		}
		return available;
	};
}

struct TextDeterminismSample
{
	render::RenderGlyph[3] glyphs;
	float measure_width;
	float measure_height;
	render::RenderDrawCommand command;
	render::RenderTextGlyph[3] recorded;
	int null_commands;
	int null_glyphs;
	ulong atlas_hash;
	render::RenderFontDiagnostics diagnostics;
}

fn void text_null_sample(TextDeterminismSample* sample)
{
	render::render_shutdown();
	render::RenderError error;
	assert(render::render_init("null-test", true, "", false, &error));
	render::RenderFont font = render::render_font_load(
		{ .atlas_page_size = 64, .max_pages = 2, .max_glyphs = 64 },
		&error
	);
	assert(font != 0);
	int[3] cps = { 'A', 0x4E2D, ' ' };
	for (int i = 0; i < 3; i++)
	{
		assert(render::render_font_glyph_ex(font, 16, cps[i], &sample.glyphs[i], &error));
	}
	assert(render::render_font_measure(font, 16, "A中\n!", &sample.measure_width, &sample.measure_height, &error));
	render::RenderDrawList list;
	render::render_draw_list_init(&list, mem);
	render::render_draw_list_begin(&list, 0, 0);
	assert(render::render_draw_text(&list, font, 16, "A中\n!", 12.0f, 9.0f, { 210, 130, 60, 255 }, &error));
	render::render_draw_list_end(&list);
	sample.command = list.commands.get(0);
	for (int i = 0; i < 3; i++) sample.recorded[i] = list.text_glyphs.get(i);
	assert(render::render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render::render_submit_draw_list(&list, &error));
	assert(render::render_end_frame(&error));
	sample.null_commands = (int)render::g_null.commands.len();
	sample.null_glyphs = (int)render::g_null.text_glyphs.len();
	char[] pixels;
	render::RenderTexture atlas = render::render_font_atlas(font, 0);
	assert(atlas != 0);
	assert(render::render_texture_readback(atlas, render::RenderPixelFormat.RGBA8, mem, &pixels, &error));
	ulong hash = 1469598103934665603;
	for (usz i = 0; i < pixels.len; i++)
	{
		hash ^= (ulong)((int)pixels[i] & 0xFF);
		hash *= 1099511628211;
	}
	sample.atlas_hash = hash;
	alloc::free(mem, pixels.ptr);
	assert(render::render_font_get_diagnostics(font, &sample.diagnostics));
	render::render_draw_list_destroy(&list);
	assert(render::render_font_destroy(font));
	render::render_shutdown();
}

struct RenderTextUiMeasureContext
{
	render::RenderFont font;
	float render_scale;
}

fn float render_text_ui_measure_cb(void* ctx, String text, float size, bool bold)
{
	(void)bold;
	if (ctx == null) return 0.0f;
	RenderTextUiMeasureContext* context = (RenderTextUiMeasureContext*)ctx;
	if (context.render_scale <= 0.0f) return 0.0f;
	int px = (int)math::round(size * context.render_scale);
	if (px < 1) px = 1;
	float width;
	float height;
	render::RenderError error;
	if (!render::render_font_measure_scaled(
		context.font,
		px,
		1.0f / context.render_scale,
		text,
		&width,
		&height,
		&error
	)) return 0.0f;
	return width;
}

fn bool raylib_ui_measure_logical(RaylibMeasureFont* self, String text, float font_size, float* width, float* height)
{
	if (self == null || width == null || height == null) return false;
	RLFont font = {
		.base_size = self.px,
		.glyph_count = self.count,
		.glyph_padding = 0,
		.texture = { .id = 1 },
		.recs = self.recs,
		.glyphs = self.glyphs,
	};
	@pool()
	{
		ZString ztext          = text.zstr_tcopy();
		rl::RLVector2 measured = ui::measure_text_ex(font, ztext, font_size, 0.0f);
		*width = measured[0];
		*height = measured[1];
	};
	return true;
}

fn bool render_logical_measure_matches(
	render::RenderFont font,
	RaylibMeasureFont* reference,
	String text,
	float logical_size,
	float render_scale,
	float tolerance = 0.01f
)
{
	if (reference == null || render_scale <= 0.0f) return false;
	int px = (int)math::round(logical_size * render_scale);
	if (px != reference.px) return false;
	float width;
	float height;
	render::RenderError error;
	if (!render::render_font_measure_scaled(font, px, 1.0f / render_scale, text, &width, &height, &error))
	{
		return false;
	}
	float expected_width;
	float expected_height;
	if (!raylib_ui_measure_logical(reference, text, (float)px / render_scale, &expected_width, &expected_height))
	{
		return false;
	}
	float dw = width - expected_width;
	float dh = height - expected_height;
	if (dw < 0.0f) dw = -dw;
	if (dh < 0.0f) dh = -dh;
	return dw <= tolerance && dh <= tolerance;
}

fn bool render_text_capture_target(
	render::RenderTarget target,
	render::RenderColor clear,
	render::RenderFont font,
	int pixel_size,
	String text,
	Vec2 position,
	float scale,
	float rotation,
	render::RenderColor color,
	Allocator allocator,
	char[]* out_pixels
)
{
	render::RenderDrawList list;
	render::render_draw_list_init(&list, mem);
	render::render_draw_list_begin(&list, 0, 0);
	render::RenderError error;
	bool ok = render::render_draw_list_text_ex(
		&list,
		{
			.font = font,
			.pixel_size = pixel_size,
			.text = text,
			.position = position,
			.scale = scale,
			.rotation_radians = rotation,
			.color = color,
		},
		&error
	);
	render::render_draw_list_end(&list);
	if (ok) ok = render::render_begin_frame_target(target, clear, &error);
	if (ok) ok = render::render_submit_draw_list(&list, &error);
	if (ok) ok = render::render_end_frame(&error);
	render::render_draw_list_destroy(&list);
	if (!ok) return false;
	return render::render_target_readback(target, render::RenderPixelFormat.RGBA8, allocator, out_pixels, &error);
}

fn bool render_text_capture_offscreen(
	render::RenderColor clear,
	render::RenderFont font,
	int pixel_size,
	String text,
	Vec2 position,
	float scale,
	float rotation,
	render::RenderColor color,
	Allocator allocator,
	char[]* out_pixels
)
{
	render::RenderDrawList list;
	render::render_draw_list_init(&list, mem);
	render::render_draw_list_begin(&list, 0, 0);
	render::RenderError error;
	bool ok = render::render_draw_list_text_ex(
		&list,
		{
			.font = font,
			.pixel_size = pixel_size,
			.text = text,
			.position = position,
			.scale = scale,
			.rotation_radians = rotation,
			.color = color,
		},
		&error
	);
	render::render_draw_list_end(&list);
	if (ok) ok = render::render_begin_frame(clear, &error);
	if (ok) ok = render::render_submit_draw_list(&list, &error);
	if (ok) ok = render::render_end_frame(&error);
	render::render_draw_list_destroy(&list);
	if (!ok) return false;
	return render::render_read_pixels(render::RenderPixelFormat.RGBA8, allocator, out_pixels, &error);
}

struct RenderTextInkBounds
{
	int min_x;
	int min_y;
	int max_x;
	int max_y;
	int count;
	bool has_ink;
}

fn RenderTextInkBounds render_text_ink_bounds(char[] pixels, int width, int height, int threshold)
{
	RenderTextInkBounds bounds = {
		.min_x = width,
		.min_y = height,
		.max_x = -1,
		.max_y = -1,
	};
	for (int y = 0; y < height; y++)
	{
		for (int x = 0; x < width; x++)
		{
			usz index = ((usz)y * (usz)width + (usz)x) * 4;
			int r     = (int)pixels[index] & 0xFF;
			int g     = (int)pixels[index + 1] & 0xFF;
			int b     = (int)pixels[index + 2] & 0xFF;
			if (r <= threshold && g <= threshold && b <= threshold) continue;
			if (x < bounds.min_x) bounds.min_x = x;
			if (y < bounds.min_y) bounds.min_y = y;
			if (x > bounds.max_x) bounds.max_x = x;
			if (y > bounds.max_y) bounds.max_y = y;
			bounds.count++;
			bounds.has_ink = true;
		}
	}
	return bounds;
}

fn bool render_text_pixel_colored(char[] pixels, int width, int x, int y, int threshold = 20)
{
	if (x < 0 || y < 0) return false;
	usz index = ((usz)y * (usz)width + (usz)x) * 4;
	if (index + 3 >= pixels.len) return false;
	int r = (int)pixels[index] & 0xFF;
	int g = (int)pixels[index + 1] & 0xFF;
	int b = (int)pixels[index + 2] & 0xFF;
	return r > threshold || g > threshold || b > threshold;
}