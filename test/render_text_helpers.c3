module yun::render_text_helpers;

import raylib6::rl;
import std::core::mem;
import std::math::geometry;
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
	int px                              = (int)math::round(size * context.render_scale);
	if (px < 1) px = 1;
	float width;
	float height;
	render::RenderError error;
	if (!render::render_font_measure(context.font, px, text, &width, &height, &error)) return 0.0f;
	return width;
}