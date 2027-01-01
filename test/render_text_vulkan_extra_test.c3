module yun::render @test;

import std::core::mem;
import std::core::mem::alloc;
import std::collections::list;
import std::math;
import std::math::geometry;
import yun::render_text_helpers;
import yun::test_support;

macro bool text_vx_init(e)
{
	render_shutdown();
	if (!render_init_kind(RenderBackendKind.VULKAN, e))
	{
		if (e.kind == RenderErrorKind.UNSUPPORTED)
		{
			test_support::skip(e.message);
			return false;
		}
		assert(false);
	}
	return true;
}

fn void test_render_text_vulkan_rotation_scale_and_missing_pixels()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!text_vx_init(&error)) return;
	RenderFont font = render_font_load({ .atlas_page_size = 128, .max_pages = 2, .max_glyphs = 128 }, &error);
	assert(font != 0);
	assert(render_configure_target(96, 48, &error));
	RenderGlyph glyph_l;
	RenderGlyph glyph_h;
	RenderGlyph glyph_missing;
	assert(render_font_glyph_ex(font, 16, 'L', &glyph_l, &error));
	assert(render_font_glyph_ex(font, 16, 'H', &glyph_h, &error));
	assert(render_font_glyph_ex(font, 16, 0x4E2D, &glyph_missing, &error));
	assert(glyph_missing.valid && glyph_missing.missing);
	RenderTexture atlas = render_font_atlas(font, 0);
	assert(atlas != 0);
	char[] atlas_pixels;
	assert(render_texture_readback(atlas, RenderPixelFormat.RGBA8, mem, &atlas_pixels, &error));
	defer alloc::free(mem, atlas_pixels.ptr);
	int[16] l_sx;
	int[16] l_sy;
	int l_count      =  0;
	int l_best_x     = -1;
	int l_best_y     = -1;
	int h_best_x     = -1;
	int h_best_y     = -1;
	int h_best_alpha = -1;
	int l_best_alpha = -1;
	for (int y = glyph_l.atlas_y; y < glyph_l.atlas_y + glyph_l.height; y++)
	{
		for (int x = glyph_l.atlas_x; x < glyph_l.atlas_x + glyph_l.width; x++)
		{
			usz offset = ((usz)y * 128 + (usz)x) * 4;
			int alpha  = (int)atlas_pixels[offset + 3] & 0xFF;
			if (alpha > l_best_alpha)
			{
				l_best_alpha = alpha;
				l_best_x = x - glyph_l.atlas_x;
				l_best_y = y - glyph_l.atlas_y;
			}
			if (alpha >= 200 && l_count < 16)
			{
				l_sx[l_count] = x - glyph_l.atlas_x;
				l_sy[l_count] = y - glyph_l.atlas_y;
				l_count++;
			}
		}
	}
	for (int y = glyph_h.atlas_y; y < glyph_h.atlas_y + glyph_h.height; y++)
	{
		for (int x = glyph_h.atlas_x; x < glyph_h.atlas_x + glyph_h.width; x++)
		{
			usz offset = ((usz)y * 128 + (usz)x) * 4;
			int alpha  = (int)atlas_pixels[offset + 3] & 0xFF;
			if (alpha > h_best_alpha)
			{
				h_best_alpha = alpha;
				h_best_x = x - glyph_h.atlas_x;
				h_best_y = y - glyph_h.atlas_y;
			}
		}
	}
	assert(l_count > 0 && l_best_alpha >= 200 && h_best_alpha >= 200);

	RenderColor white = { 255, 255, 255, 255 };
	RenderColor clear = { 0, 0, 0, 255 };
	char[] missing_pixels;
	char[] fallback_pixels;
	assert(render_text_helpers::render_text_capture_offscreen(
		clear,
		font,
		16,
		"中",
		{ 8.0f, 8.0f },
		1.0f,
		0.0f,
		white,
		mem,
		&missing_pixels
	));
	assert(render_text_helpers::render_text_capture_offscreen(
		clear,
		font,
		16,
		"?",
		{ 8.0f, 8.0f },
		1.0f,
		0.0f,
		white,
		mem,
		&fallback_pixels
	));
	assert(missing_pixels.len == 96 * 48 * 4 && fallback_pixels.len == missing_pixels.len);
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

	char[] scale1_pixels;
	char[] scale2_pixels;
	assert(render_text_helpers::render_text_capture_offscreen(
		clear,
		font,
		16,
		"H",
		{ 8.0f, 8.0f },
		1.0f,
		0.0f,
		white,
		mem,
		&scale1_pixels
	));
	assert(render_text_helpers::render_text_capture_offscreen(
		clear,
		font,
		16,
		"H",
		{ 8.0f, 8.0f },
		2.0f,
		0.0f,
		white,
		mem,
		&scale2_pixels
	));
	render_text_helpers::RenderTextInkBounds scale1_bounds = render_text_helpers::render_text_ink_bounds(
		scale1_pixels,
		96,
		48,
		20
	);
	render_text_helpers::RenderTextInkBounds scale2_bounds = render_text_helpers::render_text_ink_bounds(
		scale2_pixels,
		96,
		48,
		20
	);
	assert(scale1_bounds.has_ink && scale2_bounds.has_ink);
	int b1w = scale1_bounds.max_x - scale1_bounds.min_x + 1;
	int b1h = scale1_bounds.max_y - scale1_bounds.min_y + 1;
	int b2w = scale2_bounds.max_x - scale2_bounds.min_x + 1;
	int b2h = scale2_bounds.max_y - scale2_bounds.min_y + 1;
	assert(b2w >= b1w * 2 - 2 && b2w <= b1w * 2 + 2);
	assert(b2h >= b1h * 2 - 2 && b2h <= b1h * 2 + 2);
	assert(scale2_bounds.count > scale1_bounds.count * 2);
	int hx = (int)glyph_h.bearing_x;
	int hy = (int)glyph_h.bearing_y;
	assert(render_text_helpers::render_text_pixel_colored(
		scale2_pixels,
		96,
		8 + hx * 2 + h_best_x * 2,
		8 + hy * 2 + h_best_y * 2,
		20
	));
	alloc::free(mem, scale1_pixels.ptr);
	alloc::free(mem, scale2_pixels.ptr);

	char[] unrotated_pixels;
	char[] rotated_pixels;
	assert(render_text_helpers::render_text_capture_offscreen(
		clear,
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
	assert(render_text_helpers::render_text_capture_offscreen(
		clear,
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
	render_text_helpers::RenderTextInkBounds unrotated_bounds = render_text_helpers::render_text_ink_bounds(
		unrotated_pixels,
		96,
		48,
		20
	);
	render_text_helpers::RenderTextInkBounds rotated_bounds = render_text_helpers::render_text_ink_bounds(
		rotated_pixels,
		96,
		48,
		20
	);
	assert(unrotated_bounds.has_ink && rotated_bounds.has_ink);
	int uw = unrotated_bounds.max_x - unrotated_bounds.min_x + 1;
	int uh = unrotated_bounds.max_y - unrotated_bounds.min_y + 1;
	int rw = rotated_bounds.max_x - rotated_bounds.min_x + 1;
	int rh = rotated_bounds.max_y - rotated_bounds.min_y + 1;
	assert(rw >= uh - 2 && rw <= uh + 2);
	assert(rh >= uw - 2 && rh <= uw + 2);
	assert(render_text_helpers::render_text_pixel_colored(
		unrotated_pixels,
		96,
		8 + (int)glyph_l.bearing_x + l_best_x,
		8 + (int)glyph_l.bearing_y + l_best_y,
		20
	));
	int plus_hits  = 0;
	int minus_hits = 0;
	int bx         = (int)glyph_l.bearing_x;
	int by         = (int)glyph_l.bearing_y;
	for (int i = 0; i < l_count; i++)
	{
		int plus_x  = 60 - (by + l_sy[i]) - 1;
		int plus_y  = 24 + (bx + l_sx[i]);
		int minus_x = 60 + (by + l_sy[i]);
		int minus_y = 24 - (bx + l_sx[i]) - 1;
		if (render_text_helpers::render_text_pixel_colored(rotated_pixels, 96, plus_x, plus_y, 20)) plus_hits++;
		if (render_text_helpers::render_text_pixel_colored(rotated_pixels, 96, minus_x, minus_y, 20)) minus_hits++;
	}
	assert(plus_hits == l_count);
	assert(minus_hits < plus_hits);
	alloc::free(mem, unrotated_pixels.ptr);
	alloc::free(mem, rotated_pixels.ptr);
	assert(render_font_destroy(font));
}

fn void test_render_text_vulkan_range_merge_and_descriptor_limit()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!text_vx_init(&error)) return;
	assert(render_configure_target(128, 32, &error));
	RenderFont font = render_font_load({ .atlas_page_size = 128, .max_pages = 2, .max_glyphs = 256 }, &error);
	assert(font != 0);
	RenderDrawList merged;
	render_draw_list_init(&merged, mem);
	defer render_draw_list_destroy(&merged);
	render_draw_list_begin(&merged, 0, 0);
	for (int i = 0; i < 70; i++)
	{
		assert(render_draw_text(
			&merged,
			font,
			16,
			"A",
			(float)(i % 16) * 6.0f,
			(float)(i / 16) * 4.0f,
			{ 255, 255, 255, 255 },
			&error
		));
	}
	render_draw_list_end(&merged);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&merged, &error));
	assert(render_end_frame(&error));
	char[] merged_pixels;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &merged_pixels, &error));
	defer alloc::free(mem, merged_pixels.ptr);
	render_text_helpers::RenderTextInkBounds merged_bounds = render_text_helpers::render_text_ink_bounds(
		merged_pixels,
		128,
		32,
		20
	);
	assert(merged_bounds.has_ink && merged_bounds.count > 20);

	char[16] texture_pixels = {
		(char)255,
		(char)0,
		(char)0,
		(char)255,
		(char)255,
		(char)0,
		(char)0,
		(char)255,
		(char)255,
		(char)0,
		(char)0,
		(char)255,
		(char)255,
		(char)0,
		(char)0,
		(char)255,
	};
	RenderTexture texture = render_texture_create(
		{
			.width = 2,
			.height = 2,
			.format = RenderPixelFormat.RGBA8,
			.filter_linear = false,
			.clamp_to_edge = true,
			.mip_levels = 1,
		},
		&error
	);
	assert(texture != 0);
	assert(render_texture_upload(
		texture,
		{ .width = 2, .height = 2, .pixels = &texture_pixels[0], .row_stride = 8 },
		&error
	));
	RenderDrawList textured;
	render_draw_list_init(&textured, mem);
	defer render_draw_list_destroy(&textured);
	render_draw_list_begin(&textured, 0, 0);
	for (int i = 0; i < 70; i++)
	{
		render_draw_list_texture(
			&textured,
			texture,
			{ .x = (float)(i % 20) * 4.0f, .y = (float)(i / 20) * 4.0f, .width = 2.0f, .height = 2.0f },
			{ 255, 255, 255, 255 }
		);
	}
	render_draw_list_end(&textured);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&textured, &error));
	assert(render_end_frame(&error));
	char[] textured_pixels;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &textured_pixels, &error));
	defer alloc::free(mem, textured_pixels.ptr);
	render_text_helpers::RenderTextInkBounds texture_bounds = render_text_helpers::render_text_ink_bounds(
		textured_pixels,
		128,
		32,
		20
	);
	assert(texture_bounds.has_ink && texture_bounds.count > 0);
	assert(render_texture_destroy(texture));

	RenderFont split_font = render_font_load({ .atlas_page_size = 32, .max_pages = 8, .max_glyphs = 1024 }, &error);
	assert(split_font != 0);
	String fill  =  "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789abcdefghijklmnopqrstuvwxyz";
	int page0_cp = -1;
	int page1_cp = -1;
	for (usz i = 0; i < fill.len && (page0_cp < 0 || page1_cp < 0); i++)
	{
		int cp = (int)fill[i];
		RenderGlyph glyph;
		assert(render_font_glyph_ex(split_font, 16, cp, &glyph, &error));
		if (glyph.atlas_page == 0 && page0_cp < 0) page0_cp = cp;
		if (glyph.atlas_page == 1 && page1_cp < 0) page1_cp = cp;
	}
	assert(page0_cp > 0 && page1_cp > 0);
	char[1] page0_char = { (char)page0_cp };
	char[1] page1_char = { (char)page1_cp };
	String page0_text  = (String)&page0_char;
	String page1_text  = (String)&page1_char;
	RenderDrawList split;
	render_draw_list_init(&split, mem);
	defer render_draw_list_destroy(&split);
	render_draw_list_begin(&split, 0, 0);
	for (int i = 0; i < 66; i++)
	{
		String text = i % 2 == 0 ? page0_text : page1_text;
		assert(render_draw_text(&split, split_font, 16, text, 0.0f, 0.0f, { 255, 255, 255, 255 }, &error));
	}
	render_draw_list_end(&split);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&split, &error));
	assert(!render_end_frame(&error));
	assert(error.kind == RenderErrorKind.LIMIT && error.message.len > 0);
	render_draw_list_begin(&split, 0, 0);
	assert(render_draw_text(&split, split_font, 16, "A", 4.0f, 4.0f, { 255, 255, 255, 255 }, &error));
	render_draw_list_end(&split);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&split, &error));
	assert(render_end_frame(&error));
	assert(render_font_destroy(split_font));
	assert(render_font_destroy(font));
}