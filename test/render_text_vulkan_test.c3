module yun::render @test;

import std::collections::list;
import std::core::mem;
import std::core::mem::alloc;
import std::math;
import std::math::geometry;
import yun::test_support;

macro bool text_vulkan_init(e)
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
	assert((render_device_info().capabilities.mask & RENDER_CAPABILITY_INSTANCED_TEXT) != 0);
	return true;
}

macro int text_pixel_sum(char[] pixels, int width, int x, int y)
{
	sz index = ((sz)y * (sz)width + (sz)x) * 4;
	return ((int)pixels[index] & 0xFF) + ((int)pixels[index + 1] & 0xFF) + ((int)pixels[index + 2] & 0xFF);
}

fn void test_render_text_vulkan_atlas_upload_and_pixel_readback()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!text_vulkan_init(&error)) return;
	RenderFont font = render_font_load({ .atlas_page_size = 128, .max_pages = 2, .max_glyphs = 128 }, &error);
	assert(font != 0);
	RenderGlyph glyph;
	assert(render_font_glyph_ex(font, 16, 'H', &glyph, &error));
	assert(glyph.valid && glyph.width > 0 && glyph.height > 0 && glyph.atlas_page == 0);
	RenderTexture atlas = render_font_atlas(font, 0);
	assert(atlas != 0);
	char[] atlas_pixels;
	assert(render_texture_readback(atlas, RenderPixelFormat.RGBA8, mem, &atlas_pixels, &error));
	defer alloc::free(mem, atlas_pixels.ptr);
	int solid_x    = -1;
	int solid_y    = -1;
	int soft_x     = -1;
	int soft_y     = -1;
	int soft_alpha =  0;
	for (int y = glyph.atlas_y; y < glyph.atlas_y + glyph.height; y++)
	{
		for (int x = glyph.atlas_x; x < glyph.atlas_x + glyph.width; x++)
		{
			usz offset = ((usz)y * 128 + (usz)x) * 4;
			int alpha  = (int)atlas_pixels[offset + 3] & 0xFF;
			if (alpha >= 240 && solid_x < 0)
			{
				solid_x = x - glyph.atlas_x;
				solid_y = y - glyph.atlas_y;
			}
			if (alpha >= 64 && alpha <= 200 && soft_x < 0)
			{
				soft_x = x - glyph.atlas_x;
				soft_y = y - glyph.atlas_y;
				soft_alpha = alpha;
			}
		}
	}
	assert(solid_x >= 0 && soft_x >= 0);

	assert(render_configure_target(96, 48, &error));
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
	int soft_dest_x          = (int)math::round(recorded.corners[0][0]) + soft_x;
	int soft_dest_y          = (int)math::round(recorded.corners[0][1]) + soft_y;
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, &error));
	defer alloc::free(mem, pixels.ptr);
	assert(pixels.len == 96 * 48 * 4);
	int solid_index = (dest_y * 96 + dest_x) * 4;
	assert(((int)pixels[solid_index] & 0xFF) >= 230);
	assert(((int)pixels[solid_index + 1] & 0xFF) >= 230);
	assert(((int)pixels[solid_index + 2] & 0xFF) >= 230);
	int soft_index    = (soft_dest_y * 96 + soft_dest_x) * 4;
	int expected_soft = (int)((float)soft_alpha * 255.0f / 255.0f);
	int actual_soft   = (int)pixels[soft_index] & 0xFF;
	int diff          = actual_soft - expected_soft;
	if (diff < 0) diff = -diff;
	assert(diff <= 8);
	assert(text_pixel_sum(pixels, 96, 90, 40) == 0);

	RenderDrawList clipped;
	render_draw_list_init(&clipped, mem);
	defer render_draw_list_destroy(&clipped);
	render_draw_list_begin(&clipped, 0, 0);
	assert(render_draw_list_push_clip(&clipped, { .x = 0.0f, .y = 0.0f, .width = 8.0f, .height = 48.0f }));
	assert(render_draw_text(&clipped, font, 16, "HHH", 0.0f, 4.0f, white, &error));
	assert(render_draw_list_pop_clip(&clipped));
	render_draw_list_end(&clipped);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&clipped, &error));
	assert(render_end_frame(&error));
	char[] clipped_pixels;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &clipped_pixels, &error));
	defer alloc::free(mem, clipped_pixels.ptr);
	bool left_ink = false;
	for (int y = 0; y < 32; y++)
	{
		for (int x = 0; x < 8; x++)
		{
			if (text_pixel_sum(clipped_pixels, 96, x, y) > 0) left_ink = true;
		}
		for (int x = 8; x < 96; x++)
		{
			assert(text_pixel_sum(clipped_pixels, 96, x, y) == 0);
		}
	}
	assert(left_ink);
	assert(render_font_destroy(font));
}

fn void test_render_text_vulkan_missing_glyph_rotation_and_multi_page()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!text_vulkan_init(&error)) return;
	RenderFont font = render_font_load({ .atlas_page_size = 32, .max_pages = 2, .max_glyphs = 256 }, &error);
	assert(font != 0);
	for (int cp = 'A'; cp <= 'Z'; cp++)
	{
		RenderGlyph g;
		assert(render_font_glyph_ex(font, 16, cp, &g, &error));
	}
	RenderFontDiagnostics diag;
	assert(render_font_get_diagnostics(font, &diag));
	assert(diag.pages == 2);

	assert(render_configure_target(80, 48, &error));
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor yellow = { 255, 200, 0, 255 };
	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_text_ex(
		&list,
		{
			.font = font,
			.pixel_size = 16,
			.text = "中文",
			.position = { 4.0f, 4.0f },
			.scale = 1.0f,
			.rotation_radians = 0.0f,
			.color = yellow,
		},
		&error
	));
	assert(render_draw_text_ex(
		&list,
		{
			.font = font,
			.pixel_size = 16,
			.text = "A",
			.position = { 60.0f, 4.0f },
			.scale = 1.5f,
			.rotation_radians = math::PI * 0.5f,
			.color = yellow,
		},
		&error
	));
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, &error));
	defer alloc::free(mem, pixels.ptr);
	int colored = 0;
	for (int y = 0; y < 48; y++)
	{
		for (int x = 0; x < 80; x++)
		{
			int sum = text_pixel_sum(pixels, 80, x, y);
			if (sum > 0)
			{
				colored++;
				usz index = ((usz)y * 80 + (usz)x) * 4;
				assert(((int)pixels[index] & 0xFF) > 0);
			}
		}
	}
	assert(colored > 20);
	assert(render_font_destroy(font));
}


fn void test_render_text_vulkan_render_target_readback_and_resize()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!text_vulkan_init(&error)) return;
	RenderFont font = render_font_load({ .atlas_page_size = 128, .max_pages = 2, .max_glyphs = 128 }, &error);
	assert(font != 0);
	RenderTarget target = render_target_create(
		{
			.width = 80,
			.height = 32,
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
	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_text(&list, font, 16, "Vulkan", 4.0f, 4.0f, { 120, 220, 255, 255 }, &error));
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &pixels, &error));
	int colored = 0;
	for (int i = 0; i + 3 < (int)pixels.len; i += 4)
	{
		if (((int)pixels[i] & 0xFF) + ((int)pixels[i + 1] & 0xFF) + ((int)pixels[i + 2] & 0xFF) > 0) colored++;
	}
	alloc::free(mem, pixels.ptr);
	assert(colored > 20);
	assert(render_target_resize(target, 48, 24, &error));
	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_text(&list, font, 16, "A", 2.0f, 2.0f, { 255, 255, 255, 255 }, &error));
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] resized;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &resized, &error));
	int resized_colored = 0;
	for (int i = 0; i + 3 < (int)resized.len; i += 4)
	{
		if (((int)resized[i] & 0xFF) + ((int)resized[i + 1] & 0xFF)
			+ ((int)resized[i + 2] & 0xFF) > 0) resized_colored++;
	}
	alloc::free(mem, resized.ptr);
	assert(resized_colored > 5);
	assert(render_target_destroy(target));
	assert(render_font_destroy(font));
}

fn void test_render_text_vulkan_destroy_recreate_and_stale_handles()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!text_vulkan_init(&error)) return;
	RenderFont stale = render_font_load({ .atlas_page_size = 64, .max_pages = 1, .max_glyphs = 64 }, &error);
	assert(stale != 0);
	RenderGlyph glyph;
	assert(render_font_glyph_ex(stale, 16, 'A', &glyph, &error));
	assert(render_font_atlas(stale, 0) != 0);
	assert(render_configure_target(48, 32, &error));
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_text(&list, stale, 16, "A", 4.0f, 4.0f, { 255, 255, 255, 255 }, &error));
	render_draw_list_end(&list);
	render_shutdown();
	assert(!render_font_glyph_ex(stale, 16, 'A', &glyph, &error));
	assert(error.kind == RenderErrorKind.NOT_INITIALIZED);
	if (!text_vulkan_init(&error)) return;
	assert(!render_font_glyph_ex(stale, 16, 'A', &glyph, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(render_font_atlas(stale, 0) == 0);
	assert(!render_font_destroy(stale));
	assert(!render_draw_text_ex(&list, { .font = stale, .pixel_size = 16, .text = "A" }, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	render_draw_list_begin(&list, 0, 0);
	assert(!render_draw_text(&list, stale, 16, "A", 0.0f, 0.0f, { 255, 255, 255, 255 }, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	render_draw_list_end(&list);
	RenderFont fresh = render_font_load({ .atlas_page_size = 64, .max_pages = 1, .max_glyphs = 64 }, &error);
	assert(fresh != 0 && fresh != stale);
	assert(render_font_glyph_ex(fresh, 16, 'B', &glyph, &error));
	assert(render_configure_target(48, 32, &error));
	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_text(&list, fresh, 16, "B", 4.0f, 4.0f, { 255, 255, 255, 255 }, &error));
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_font_destroy(fresh));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	assert(render_font_destroy(fresh));
}