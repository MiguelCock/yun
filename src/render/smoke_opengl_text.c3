module yun::render;

import std::collections::list;
import std::core::mem;
import std::core::mem::alloc;
import std::io;

fn bool render_smoke_opengl_text_checks(RenderError* error)
{
	RenderFont font = render_font_load({ .atlas_page_size = 128, .max_pages = 2, .max_glyphs = 64 }, error);
	if (font == 0)
	{
		io::printfn("render smoke: error: %s", error.message);
		return false;
	}
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	if (!render_draw_text(&list, font, 16, "Hi", 4.0f, 4.0f, { 255, 255, 255, 255 }, error))
	{
		io::printfn("render smoke: error: %s", error.message);
		(void)render_font_destroy(font);
		return false;
	}
	render_draw_list_end(&list);
	RenderTarget target = render_target_create(
		{
			.width = 64,
			.height = 32,
			.color_format = RenderPixelFormat.RGBA8,
			.depth_format = RenderPixelFormat.NONE,
			.samples = 1,
		},
		error
	);
	if (target == 0)
	{
		io::printfn("render smoke: error: %s", error.message);
		(void)render_font_destroy(font);
		return false;
	}
	if (!render_begin_frame_target(
		target,
		{ 0, 0, 0, 255 },
		error
	) || !render_submit_draw_list(&list, error) || !render_end_frame(error))
	{
		io::printfn("render smoke: error: %s", error.message);
		(void)render_target_destroy(target);
		(void)render_font_destroy(font);
		return false;
	}
	char[] pixels;
	if (!render_target_readback(target, RenderPixelFormat.RGBA8, mem, &pixels, error))
	{
		io::printfn("render smoke: error: %s", error.message);
		(void)render_target_destroy(target);
		(void)render_font_destroy(font);
		return false;
	}
	int colored = 0;
	bool ok     = pixels.len == 64 * 32 * 4;
	for (usz i = 0; i + 3 < pixels.len; i += 4)
	{
		int sum = ((int)pixels[i] & 0xFF) + ((int)pixels[i + 1] & 0xFF) + ((int)pixels[i + 2] & 0xFF);
		if (sum > 0) colored++;
	}
	alloc::free(mem, pixels.ptr);
	if (colored <= 5) ok = false;
	if (!render_target_destroy(target) || !render_font_destroy(font)) ok = false;
	if (!ok) io::printn("render smoke: error: OpenGL text readback pixel check failed");
	return ok;
}