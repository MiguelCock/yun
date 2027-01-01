module yun::render @test;

import raylib6::rl;
import std::collections::list;
import std::core::mem;
import std::core::mem::alloc;
import std::math;
import std::math::geometry;
import yun::render_text_helpers;
import yun::test_support;

fn void test_render_text_opengl_draw_clip_readback_and_stale_handles()
{
	render_shutdown();
	defer render_shutdown();
	if (!render_text_helpers::display_available())
	{
		test_support::skip("OpenGL compatibility text test requires a display");
		return;
	}
	rl::set_trace_log_level(rl::RLTraceLogLevel.ERROR);
	defer rl::set_trace_log_level(rl::RLTraceLogLevel.INFO);
	rl::set_config_flags(rl::RLConfigFlag.WINDOW_HIDDEN);
	rl::init_window(1200, 600, "Yun Text OpenGL Test");
	if (!rl::is_window_ready())
	{
		test_support::skip("OpenGL window/context is unavailable");
		return;
	}
	defer rl::close_window();

	RenderError error;
	assert(render_init("opengl", true, "", false, &error));
	RenderDeviceInfo info = render_device_info();
	assert((info.capabilities.mask & RENDER_CAPABILITY_INSTANCED_TEXT) != 0);
	assert((info.capabilities.mask & RENDER_CAPABILITY_TEXTURES) != 0);

	RenderFont font = render_font_load({ .atlas_page_size = 128, .max_pages = 2, .max_glyphs = 128 }, &error);
	assert(font != 0);
	RenderGlyph glyph;
	assert(render_font_glyph_ex(font, 16, 'H', &glyph, &error));
	assert(glyph.valid && glyph.width > 0 && glyph.height > 0);
	RenderTexture atlas = render_font_atlas(font, 0);
	assert(atlas != 0);
	char[] atlas_pixels;
	assert(render_texture_readback(atlas, RenderPixelFormat.RGBA8, mem, &atlas_pixels, &error));
	defer alloc::free(mem, atlas_pixels.ptr);
	int solid_x = -1;
	int solid_y = -1;
	for (int y = glyph.atlas_y; y < glyph.atlas_y + glyph.height && solid_x < 0; y++)
	{
		for (int x = glyph.atlas_x; x < glyph.atlas_x + glyph.width; x++)
		{
			usz offset = ((usz)y * 128 + (usz)x) * 4;
			int alpha  = (int)atlas_pixels[offset + 3] & 0xFF;
			if (alpha >= 240)
			{
				solid_x = x - glyph.atlas_x;
				solid_y = y - glyph.atlas_y;
				break;
			}
		}
	}
	assert(solid_x >= 0);
	float measured_width;
	float measured_height;
	assert(render_font_measure(font, 16, "H", &measured_width, &measured_height, &error));
	assert(measured_width > 0.0f && measured_height == 16.0f);

	RenderTarget target = render_target_create(
		{
			.width = 96,
			.height = 48,
			.color_format = RenderPixelFormat.RGBA8,
			.depth_format = RenderPixelFormat.NONE,
			.samples = 1,
		},
		&error
	);
	assert(target != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor white = { 255, 255, 255, 255 };
	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_text(&list, font, 16, "H", 8.0f, 4.0f, white, &error));
	render_draw_list_end(&list);
	RenderTextGlyph recorded = list.text_glyphs.get(0);
	int dest_x               = (int)math::round(recorded.corners[0][0]) + solid_x;
	int dest_y               = (int)math::round(recorded.corners[0][1]) + solid_y;
	assert(render_begin_frame_target(target, { 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &pixels, &error));
	defer alloc::free(mem, pixels.ptr);
	assert(pixels.len == 96 * 48 * 4);
	sz solid_index = ((sz)dest_y * 96 + (sz)dest_x) * 4;
	assert(((int)pixels[solid_index] & 0xFF) >= 230);
	assert(((int)pixels[solid_index + 1] & 0xFF) >= 230);
	assert(((int)pixels[solid_index + 2] & 0xFF) >= 230);
	int colored = 0;
	for (int y = 0; y < 48; y++)
	{
		for (int x = 0; x < 96; x++)
		{
			usz idx = ((usz)y * 96 + (usz)x) * 4;
			if ((((int)pixels[idx] & 0xFF) + ((int)pixels[idx + 1] & 0xFF) + ((int)pixels[idx + 2] & 0xFF)) > 0)
			{
				colored++;
			}
		}
	}
	assert(colored > 5);
	usz corner = ((usz)46 * 96 + 94) * 4;
	assert(((int)pixels[corner] & 0xFF) == 0 && ((int)pixels[corner + 1] & 0xFF) == 0);

	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_list_push_clip(&list, { .x = 0.0f, .y = 0.0f, .width = 8.0f, .height = 48.0f }));
	assert(render_draw_text(&list, font, 16, "HHH", 0.0f, 4.0f, white, &error));
	assert(render_draw_list_pop_clip(&list));
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] clipped;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &clipped, &error));
	defer alloc::free(mem, clipped.ptr);
	bool left_ink = false;
	for (int y = 0; y < 32; y++)
	{
		for (int x = 0; x < 8; x++)
		{
			usz idx = ((usz)y * 96 + (usz)x) * 4;
			if ((((int)clipped[idx] & 0xFF) + ((int)clipped[idx + 1] & 0xFF)
				+ ((int)clipped[idx + 2] & 0xFF)) > 0) left_ink = true;
		}
		for (int x = 8; x < 96; x++)
		{
			usz idx = ((usz)y * 96 + (usz)x) * 4;
			assert(((int)clipped[idx] & 0xFF) == 0 && ((int)clipped[idx + 1] & 0xFF) == 0
				&& ((int)clipped[idx + 2] & 0xFF) == 0);
		}
	}
	assert(left_ink);

	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_text(&list, font, 16, "H", 0.0f, 0.0f, white, &error));
	render_draw_list_end(&list);
	assert(render_font_destroy(font));
	assert(render_begin_frame_target(target, { 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(render_end_frame(&error));
	assert(render_target_destroy(target));
}

fn void test_render_text_opengl_without_window_reports_unsupported()
{
	render_shutdown();
	defer render_shutdown();
	if (rl::is_window_ready())
	{
		test_support::skip("OpenGL no-window text check requires no active raylib window");
		return;
	}
	RenderError error;
	assert(render_init("opengl", true, "", false, &error));
	RenderDeviceInfo info = render_device_info();
	assert((info.capabilities.mask & RENDER_CAPABILITY_INSTANCED_TEXT) == 0);
	RenderFont font = render_font_load({ .atlas_page_size = 64, .max_pages = 1, .max_glyphs = 32 }, &error);
	assert(font != 0);
	RenderGlyph glyph;
	assert(!render_font_glyph_ex(font, 16, 'A', &glyph, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	assert(!render_draw_text(&list, font, 16, "A", 0.0f, 0.0f, { 255, 255, 255, 255 }, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(list.commands.len() == 0 && list.text_glyphs.len() == 0);
	render_draw_list_end(&list);
	assert(render_font_destroy(font));
}