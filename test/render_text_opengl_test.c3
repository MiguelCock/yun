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
	RenderGlyph glyph_l;
	RenderGlyph glyph_q;
	assert(render_font_glyph_ex(font, 16, 'H', &glyph, &error));
	assert(glyph.valid && glyph.width > 0 && glyph.height > 0);
	assert(render_font_glyph_ex(font, 16, 'L', &glyph_l, &error));
	assert(glyph_l.valid && glyph_l.width > 0 && glyph_l.height > 0);
	assert(render_font_glyph_ex(font, 16, '?', &glyph_q, &error));
	assert(glyph_q.valid && !glyph_q.missing);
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
	int l_solid_x = -1;
	int l_solid_y = -1;
	for (int y = glyph_l.atlas_y; y < glyph_l.atlas_y + glyph_l.height && l_solid_x < 0; y++)
	{
		for (int x = glyph_l.atlas_x; x < glyph_l.atlas_x + glyph_l.width; x++)
		{
			usz offset = ((usz)y * 128 + (usz)x) * 4;
			int alpha  = (int)atlas_pixels[offset + 3] & 0xFF;
			if (alpha >= 200)
			{
				l_solid_x = x - glyph_l.atlas_x;
				l_solid_y = y - glyph_l.atlas_y;
				break;
			}
		}
	}
	assert(l_solid_x >= 0);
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

	RenderColor red_tint = { 255, 64, 32, 255 };
	char[] color_pixels;
	assert(render_text_helpers::render_text_capture_target(
		target,
		{ 0, 0, 0, 255 },
		font,
		16,
		"H",
		{ 8.0f, 4.0f },
		1.0f,
		0.0f,
		red_tint,
		mem,
		&color_pixels
	));
	int hbx        = (int)glyph.bearing_x;
	int hby        = (int)glyph.bearing_y;
	sz color_index = ((sz)(4 + hby + solid_y) * 96 + (sz)(8 + hbx + solid_x)) * 4;
	int color_r    = (int)color_pixels[color_index] & 0xFF;
	int color_g    = (int)color_pixels[color_index + 1] & 0xFF;
	int color_b    = (int)color_pixels[color_index + 2] & 0xFF;
	assert(color_r >= 180 && color_g >= 35 && color_g <= 100 && color_b <= 70 && color_r > color_g
		&& color_g > color_b);
	alloc::free(mem, color_pixels.ptr);

	char[] scale1_pixels;
	char[] scale2_pixels;
	assert(render_text_helpers::render_text_capture_target(
		target,
		{ 0, 0, 0, 255 },
		font,
		16,
		"H",
		{ 8.0f, 4.0f },
		1.0f,
		0.0f,
		white,
		mem,
		&scale1_pixels
	));
	assert(render_text_helpers::render_text_capture_target(
		target,
		{ 0, 0, 0, 255 },
		font,
		16,
		"H",
		{ 8.0f, 4.0f },
		2.0f,
		0.0f,
		white,
		mem,
		&scale2_pixels
	));
	render_text_helpers::RenderTextInkBounds bounds1 = render_text_helpers::render_text_ink_bounds(
		scale1_pixels,
		96,
		48,
		20
	);
	render_text_helpers::RenderTextInkBounds bounds2 = render_text_helpers::render_text_ink_bounds(
		scale2_pixels,
		96,
		48,
		20
	);
	assert(bounds1.has_ink && bounds2.has_ink);
	int b1w = bounds1.max_x - bounds1.min_x + 1;
	int b1h = bounds1.max_y - bounds1.min_y + 1;
	int b2w = bounds2.max_x - bounds2.min_x + 1;
	int b2h = bounds2.max_y - bounds2.min_y + 1;
	assert(b2w >= b1w * 2 - 2 && b2w <= b1w * 2 + 2);
	assert(b2h >= b1h * 2 - 2 && b2h <= b1h * 2 + 2);
	assert(bounds2.count > bounds1.count * 2);
	assert(render_text_helpers::render_text_pixel_colored(
		scale2_pixels,
		96,
		8 + hbx * 2 + solid_x * 2,
		4 + hby * 2 + solid_y * 2,
		20
	));
	alloc::free(mem, scale1_pixels.ptr);
	alloc::free(mem, scale2_pixels.ptr);

	char[] unrotated_pixels;
	char[] rotated_pixels;
	assert(render_text_helpers::render_text_capture_target(
		target,
		{ 0, 0, 0, 255 },
		font,
		16,
		"L",
		{ 8.0f, 8.0f },
		1.0f,
		0.0f,
		white,
		mem,
		&unrotated_pixels
	));
	assert(render_text_helpers::render_text_capture_target(
		target,
		{ 0, 0, 0, 255 },
		font,
		16,
		"L",
		{ 60.0f, 24.0f },
		1.0f,
		math::PI * 0.5f,
		white,
		mem,
		&rotated_pixels
	));
	render_text_helpers::RenderTextInkBounds ub = render_text_helpers::render_text_ink_bounds(
		unrotated_pixels,
		96,
		48,
		20
	);
	render_text_helpers::RenderTextInkBounds rb = render_text_helpers::render_text_ink_bounds(
		rotated_pixels,
		96,
		48,
		20
	);
	assert(ub.has_ink && rb.has_ink);
	int uw = ub.max_x - ub.min_x + 1;
	int uh = ub.max_y - ub.min_y + 1;
	int rw = rb.max_x - rb.min_x + 1;
	int rh = rb.max_y - rb.min_y + 1;
	assert(rw >= uh - 2 && rw <= uh + 2);
	assert(rh >= uw - 2 && rh <= uw + 2);
	int lbx    = (int)glyph_l.bearing_x;
	int lby    = (int)glyph_l.bearing_y;
	int plus_x = 60 - (lby + l_solid_y) - 1;
	int plus_y = 24 + (lbx + l_solid_x);
	assert(render_text_helpers::render_text_pixel_colored(rotated_pixels, 96, plus_x, plus_y, 20));
	int minus_x = 60 + (lby + l_solid_y);
	int minus_y = 24 - (lbx + l_solid_x) - 1;
	assert(!render_text_helpers::render_text_pixel_colored(rotated_pixels, 96, minus_x, minus_y, 20));
	alloc::free(mem, unrotated_pixels.ptr);
	alloc::free(mem, rotated_pixels.ptr);

	char[] missing_pixels;
	char[] fallback_pixels;
	assert(render_text_helpers::render_text_capture_target(
		target,
		{ 0, 0, 0, 255 },
		font,
		16,
		"中",
		{ 8.0f, 4.0f },
		1.0f,
		0.0f,
		white,
		mem,
		&missing_pixels
	));
	assert(render_text_helpers::render_text_capture_target(
		target,
		{ 0, 0, 0, 255 },
		font,
		16,
		"?",
		{ 8.0f, 4.0f },
		1.0f,
		0.0f,
		white,
		mem,
		&fallback_pixels
	));
	assert(missing_pixels.len == fallback_pixels.len && missing_pixels.len == 96 * 48 * 4);
	for (usz i = 0; i < missing_pixels.len; i++)
	{
		assert(missing_pixels[i] == fallback_pixels[i]);
	}
	render_text_helpers::RenderTextInkBounds missing_bounds = render_text_helpers::render_text_ink_bounds(
		missing_pixels,
		96,
		48,
		20
	);
	assert(missing_bounds.has_ink && missing_bounds.count > 5);
	alloc::free(mem, missing_pixels.ptr);
	alloc::free(mem, fallback_pixels.ptr);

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