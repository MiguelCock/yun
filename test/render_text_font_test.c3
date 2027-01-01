module yun::render @test;

import std::core::mem;
import std::core::mem::alloc;
import std::collections::list;
import std::io::path;
import std::math;
import yun::test_support;

macro bool text_null_init(e)
{
	render_shutdown();
	if (!render_init("null-test", true, "", false, e)) return false;
	assert((render_device_info().capabilities.mask & RENDER_CAPABILITY_INSTANCED_TEXT) != 0);
	return true;
}

fn void test_render_text_font_load_destroy_and_handles()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(text_null_init(&error));

	assert(render_font_load({ }, &error) != 0);
	assert(render_font_destroy(0) == false);
	assert(render_font_destroy(123456) == false);
	assert(!render_font_valid(0));
	assert(!render_font_valid(123456));

	RenderFont regular = render_font_load({ }, &error);
	assert(regular != 0 && error.kind == RenderErrorKind.NONE);
	assert(render_font_valid(regular));
	RenderFont bold = render_font_load({ .bold = true }, &error);
	assert(bold != 0 && bold != regular);
	RenderFont explicit_path = render_font_load({ .path = "assets/fonts/JetBrainsMono-Regular.ttf" }, &error);
	assert(explicit_path != 0 && explicit_path != regular && explicit_path != bold);
	RenderFont custom_page = render_font_load(
		{ .default_pixel_size = 12, .atlas_page_size = 64, .max_pages = 2, .max_glyphs = 64 },
		&error
	);
	assert(custom_page != 0);

	assert(render_font_destroy(regular));
	assert(!render_font_destroy(regular));
	assert(!render_font_valid(regular));
	assert(render_font_destroy(regular) == false);
	RenderFont reused = render_font_load({ }, &error);
	assert(reused != 0 && reused != regular);
	assert(!render_font_destroy(regular));
	assert(render_font_destroy(reused));

	assert(render_font_destroy(bold));
	assert(render_font_destroy(explicit_path));
	assert(render_font_destroy(custom_page));

	render_font_destroy(0);
	render_font_destroy(99999);
	assert(!render_font_destroy(0));
	assert(!render_font_destroy(99999));
}

fn void test_render_text_font_load_validation_and_errors()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(text_null_init(&error));

	RenderFont invalid = render_font_load({ .path = "/definitely/not/a/font.ttf" }, &error);
	assert(invalid == 0 && error.kind == RenderErrorKind.INVALID_ARGUMENT && error.message.len > 0);
	invalid = render_font_load({ .atlas_page_size = RENDER_TEXT_MIN_ATLAS_PAGE_SIZE - 1 }, &error);
	assert(invalid == 0 && error.kind == RenderErrorKind.INVALID_ARGUMENT);
	invalid = render_font_load({ .atlas_page_size = RENDER_TEXT_MAX_ATLAS_PAGE_SIZE + 1 }, &error);
	assert(invalid == 0 && error.kind == RenderErrorKind.LIMIT);
	invalid = render_font_load({ .max_pages = RENDER_TEXT_MAX_PAGES + 1 }, &error);
	assert(invalid == 0 && error.kind == RenderErrorKind.LIMIT);
	invalid = render_font_load({ .max_pages = -1 }, &error);
	assert(invalid == 0 && error.kind == RenderErrorKind.INVALID_ARGUMENT);
	invalid = render_font_load({ .max_glyphs = RENDER_TEXT_MAX_GLYPHS + 1 }, &error);
	assert(invalid == 0 && error.kind == RenderErrorKind.LIMIT);
	invalid = render_font_load({ .max_glyphs = -1 }, &error);
	assert(invalid == 0 && error.kind == RenderErrorKind.INVALID_ARGUMENT);
	invalid = render_font_load({ .default_pixel_size = RENDER_TEXT_MAX_PIXEL_SIZE + 1 }, &error);
	assert(invalid == 0 && error.kind == RenderErrorKind.INVALID_ARGUMENT);
	invalid = render_font_load({ .default_pixel_size = -1 }, &error);
	assert(invalid == 0 && error.kind == RenderErrorKind.INVALID_ARGUMENT);

	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "render-text-invalid-font");
		defer test_support::temp_dir_cleanup(&tmp);
		Path bad = tmp.write_text(tmem, "bad.ttf", "not a font file");
		invalid = render_font_load({ .path = (String)bad }, &error);
		assert(invalid == 0 && error.kind == RenderErrorKind.INVALID_ARGUMENT);
		assert(error.message.len > 0);
	};
	assert(render_font_load({ }, &error) != 0);
}

fn void test_render_text_font_table_limits_and_frame_guard()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(text_null_init(&error));
	RenderFont[RENDER_MAX_FONTS] fonts;
	for (int i = 0; i < RENDER_MAX_FONTS; i++)
	{
		fonts[i] = render_font_load({ .atlas_page_size = 64, .max_pages = 1, .max_glyphs = 8 }, &error);
		assert(fonts[i] != 0 && error.kind == RenderErrorKind.NONE);
	}
	RenderFont overflow = render_font_load({ .atlas_page_size = 64, .max_pages = 1, .max_glyphs = 8 }, &error);
	assert(overflow == 0 && error.kind == RenderErrorKind.LIMIT);
	assert(render_font_destroy(fonts[3]));
	fonts[3] = render_font_load({ .atlas_page_size = 64, .max_pages = 1, .max_glyphs = 8 }, &error);
	assert(fonts[3] != 0);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_font_destroy(fonts[0]));
	RenderFont during_frame = render_font_load({ }, &error);
	assert(during_frame == 0 && error.kind == RenderErrorKind.FRAME_ACTIVE);
	assert(render_end_frame(&error));
	for (int i = 0; i < RENDER_MAX_FONTS; i++) assert(render_font_destroy(fonts[i]));
}

fn void test_render_text_font_stale_after_shutdown_and_backend_switch()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(text_null_init(&error));
	RenderFont font = render_font_load({ }, &error);
	assert(font != 0);
	RenderGlyph glyph;
	assert(render_font_glyph_ex(font, 16, 'A', &glyph, &error));
	assert(glyph.valid);

	render_shutdown();
	assert(!render_font_valid(font));
	assert(render_font_has_glyph(font, 'A') == 0);
	assert(!render_font_glyph_ex(font, 16, 'A', &glyph, &error));
	assert(error.kind == RenderErrorKind.NOT_INITIALIZED);
	RenderFontMetrics metrics;
	assert(!render_font_metrics(font, 16, &metrics, &error));
	assert(error.kind == RenderErrorKind.NOT_INITIALIZED);
	assert(render_font_atlas(font, 0) == 0);
	assert(render_font_atlas_page_count(font) == 0);

	assert(text_null_init(&error));
	assert(!render_font_destroy(font));
	RenderFont fresh = render_font_load({ }, &error);
	assert(fresh != 0 && fresh != font);
	assert(render_font_glyph_ex(fresh, 16, 'A', &glyph, &error));

	assert(render_init("opengl", true, "", false, &error));
	assert(render_font_has_glyph(fresh, 'A') == 0);
	assert(!render_font_glyph_ex(fresh, 16, 'A', &glyph, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(!render_font_metrics(fresh, 16, &metrics, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
}

fn void test_render_text_glyph_coverage_missing_and_metrics()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(text_null_init(&error));
	RenderFont font = render_font_load({ .atlas_page_size = 128, .max_pages = 2, .max_glyphs = 128 }, &error);
	assert(font != 0);

	assert(render_font_has_glyph(font, 'A') == 1);
	assert(render_font_has_glyph(font, ' ') == 1);
	assert(render_font_has_glyph(font, '?') == 1);
	assert(render_font_has_glyph(font, -1) == 0);
	assert(render_font_has_glyph(font, 0x110000) == 0);
	assert(render_font_has_glyph(font, 1234567) == 0);
	assert(render_font_has_glyph(font, RENDER_TEXT_FALLBACK_CODEPOINT) == 1);
	assert(render_font_has_glyph(font, 0x4E2D) == 0);
	assert(render_font_has_glyph(font, 'A') == 1);

	RenderFontMetrics metrics;
	assert(render_font_metrics(font, 16, &metrics, &error));
	assert(math::abs(metrics.ascent - 12.363636f) < 0.01f);
	assert(math::abs(metrics.descent - 3.636364f) < 0.01f);
	assert(math::abs(metrics.ascent + metrics.descent - 16.0f) < 0.001f);
	assert(math::abs(metrics.line_height - 18.0f) < 0.001f);
	assert(metrics.glyph_height == 16.0f);
	RenderFontMetrics metrics20;
	assert(render_font_metrics(font, 20, &metrics20, &error));
	assert(math::abs(metrics20.ascent - 15.454545f) < 0.01f);
	assert(math::abs(metrics20.descent - 4.545455f) < 0.01f);
	assert(math::abs(metrics20.line_height - 22.0f) < 0.001f);
	RenderFontMetrics metrics24;
	assert(render_font_metrics(font, 24, &metrics24, &error));
	assert(math::abs(metrics24.ascent - 18.545455f) < 0.01f);
	assert(math::abs(metrics24.descent - 5.454545f) < 0.01f);
	assert(math::abs(metrics24.line_height - 26.0f) < 0.001f);
	assert(metrics24.glyph_height == 24.0f);
	RenderFontMetrics metrics_default;
	assert(render_font_metrics(font, 0, &metrics_default, &error));
	assert(metrics_default.ascent == metrics.ascent && metrics_default.descent == metrics.descent);
	assert(metrics_default.line_height == metrics.line_height && metrics_default.glyph_height == metrics.glyph_height);
	float one_line_width;
	float one_line_height;
	float two_line_width;
	float two_line_height;
	assert(render_font_measure(font, 16, "A", &one_line_width, &one_line_height, &error));
	assert(render_font_measure(font, 16, "A\nB", &two_line_width, &two_line_height, &error));
	assert(one_line_height == 16.0f);
	assert(two_line_height == 34.0f);
	assert(two_line_height - one_line_height == metrics.line_height);
	RenderFontMetrics metrics_large;
	assert(render_font_metrics(font, 32, &metrics_large, &error));
	assert(metrics_large.ascent > metrics.ascent);
	assert(metrics_large.glyph_height == 32.0f);
	assert(!render_font_metrics(font, -1, &metrics, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_font_metrics(font, RENDER_TEXT_MAX_PIXEL_SIZE + 1, &metrics, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_font_metrics(12345, 16, &metrics, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(!render_font_metrics(font, 16, null, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);

	RenderGlyph glyph_a;
	assert(render_font_glyph_ex(font, 16, 'A', &glyph_a, &error));
	assert(glyph_a.valid && !glyph_a.missing);
	assert(glyph_a.codepoint == 'A' && glyph_a.pixel_size == 16);
	assert(glyph_a.advance > 0.0f && glyph_a.width > 0 && glyph_a.height > 0);
	assert(glyph_a.atlas_page == 0 && glyph_a.atlas_x >= 0 && glyph_a.atlas_y >= 0);
	assert(glyph_a.atlas_x + glyph_a.width <= 128 && glyph_a.atlas_y + glyph_a.height <= 128);
	assert(render_font_atlas_page_count(font) == 1);
	RenderFontAtlasInfo info;
	assert(render_font_atlas_info(font, 0, &info, &error));
	assert(info.page == 0 && info.width == 128 && info.height == 128);
	assert(info.texture == render_font_atlas(font, 0) && info.texture != 0);
	assert(info.glyphs >= 1 && info.generation == 1);
	assert(render_font_atlas(font, 1) == 0);
	assert(!render_font_atlas_info(font, 1, &info, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_font_atlas_info(font, -1, &info, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);

	RenderGlyph glyph_a_cached;
	assert(render_font_glyph_ex(font, 16, 'A', &glyph_a_cached, &error));
	assert(glyph_a_cached.atlas_x == glyph_a.atlas_x && glyph_a_cached.atlas_y == glyph_a.atlas_y);
	assert(glyph_a_cached.width == glyph_a.width && glyph_a_cached.height == glyph_a.height);
	assert(glyph_a_cached.advance == glyph_a.advance);
	RenderFontDiagnostics diag;
	assert(render_font_get_diagnostics(font, &diag));
	assert(diag.glyph_cache_hits >= 1 && diag.glyph_rasterized >= 1);
	assert(diag.pages == 1 && diag.page_size == 128 && diag.max_pages == 2);
	assert(diag.cached_glyphs >= 1 && diag.texture_uploads >= 2);

	RenderGlyph missing;
	assert(render_font_glyph_ex(font, 16, 0x4E2D, &missing, &error));
	assert(missing.valid && missing.missing && missing.codepoint == 0x4E2D);
	RenderGlyph fallback;
	assert(render_font_glyph_ex(font, 16, '?', &fallback, &error));
	assert(!fallback.missing && fallback.advance == missing.advance);
	assert(fallback.width == missing.width && fallback.height == missing.height);
	assert(fallback.atlas_page == missing.atlas_page);
	assert(fallback.atlas_x == missing.atlas_x && fallback.atlas_y == missing.atlas_y);
	assert(render_font_has_glyph(font, 0x4E2D) == 0);

	RenderGlyph space;
	assert(render_font_glyph_ex(font, 16, ' ', &space, &error));
	assert(space.valid && !space.missing && space.advance > 0.0f);
	assert(space.atlas_page == -1);

	RenderGlyph missing_handle;
	assert(!render_font_glyph_ex(12345, 16, 'A', &missing_handle, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	RenderGlyph default_glyph;
	assert(render_font_glyph_ex(font, 0, 'A', &default_glyph, &error));
	assert(default_glyph.valid && default_glyph.pixel_size == 16);
	assert(default_glyph.atlas_x == glyph_a.atlas_x && default_glyph.atlas_y == glyph_a.atlas_y);
	assert(!render_font_glyph_ex(font, -1, 'A', &missing_handle, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_font_glyph_ex(font, RENDER_TEXT_MAX_PIXEL_SIZE + 1, 'A', &missing_handle, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_font_glyph_ex(font, 16, 'A', null, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	RenderGlyph convenience = render_font_glyph(font, 16, 'A');
	assert(convenience.valid && convenience.codepoint == 'A');
	assert(render_font_glyph(12345, 16, 'A').valid == false);
	assert(render_font_destroy(font));
}

fn void test_render_text_font_glyph_nonzero_tile_and_pixels()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(text_null_init(&error));
	RenderFont font = render_font_load({ .atlas_page_size = 64, .max_pages = 2, .max_glyphs = 32 }, &error);
	assert(font != 0);
	RenderGlyph glyph;
	assert(render_font_glyph_ex(font, 24, 'M', &glyph, &error));
	assert(glyph.width > 0 && glyph.height > 0 && glyph.atlas_page == 0);
	char[] pixels;
	RenderTexture atlas = render_font_atlas(font, 0);
	assert(atlas != 0);
	assert(render_texture_readback(atlas, RenderPixelFormat.RGBA8, mem, &pixels, &error));
	defer alloc::free(mem, pixels.ptr);
	assert(pixels.len == 64 * 64 * 4);
	bool saw_ink = false;
	for (int y = glyph.atlas_y; y < glyph.atlas_y + glyph.height && !saw_ink; y++)
	{
		for (int x = glyph.atlas_x; x < glyph.atlas_x + glyph.width; x++)
		{
			usz offset = ((usz)y * 64 + (usz)x) * 4;
			int alpha  = (int)pixels[offset + 3] & 0xFF;
			if (alpha > 0)
			{
				assert(((int)pixels[offset] & 0xFF) == 255);
				saw_ink = true;
				break;
			}
		}
	}
	assert(saw_ink);
	assert(render_font_destroy(font));
}

fn void test_render_text_default_pixel_size_zero_forms()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(text_null_init(&error));
	RenderFont font = render_font_load(
		{ .default_pixel_size = 24, .atlas_page_size = 128, .max_pages = 2, .max_glyphs = 64 },
		&error
	);
	assert(font != 0);
	RenderGlyph glyph0;
	RenderGlyph glyph24;
	assert(render_font_glyph_ex(font, 0, 'A', &glyph0, &error));
	assert(render_font_glyph_ex(font, 24, 'A', &glyph24, &error));
	assert(glyph0.valid && glyph0.pixel_size == 24 && glyph24.pixel_size == 24);
	assert(glyph0.advance == glyph24.advance && glyph0.width == glyph24.width && glyph0.height == glyph24.height);
	assert(glyph0.atlas_x == glyph24.atlas_x && glyph0.atlas_y == glyph24.atlas_y);
	RenderFontMetrics metrics0;
	RenderFontMetrics metrics24;
	assert(render_font_metrics(font, 0, &metrics0, &error));
	assert(render_font_metrics(font, 24, &metrics24, &error));
	assert(metrics0.ascent == metrics24.ascent && metrics0.descent == metrics24.descent);
	assert(metrics0.line_height == 26.0f && metrics0.glyph_height == 24.0f);
	float width0;
	float height0;
	float width24;
	float height24;
	assert(render_font_measure(font, 0, "Ab", &width0, &height0, &error));
	assert(render_font_measure(font, 24, "Ab", &width24, &height24, &error));
	assert(width0 == width24 && height0 == height24 && height0 == 24.0f);
	float scaled0;
	float scaled_height0;
	float scaled24;
	float scaled_height24;
	assert(render_font_measure_scaled(font, 0, 2.0f, "Ab", &scaled0, &scaled_height0, &error));
	assert(render_font_measure_scaled(font, 24, 2.0f, "Ab", &scaled24, &scaled_height24, &error));
	assert(scaled0 == scaled24 && scaled_height0 == scaled_height24 && scaled_height0 == 48.0f);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	RenderTextDraw draw = {
		.font = font,
		.pixel_size = 0,
		.text = "A",
		.position = { 0.0f, 0.0f },
		.scale = 1.0f,
		.color = { 255, 255, 255, 255 },
	};
	assert(render_draw_list_text_ex(&list, draw, &error));
	render_draw_list_end(&list);
	assert(list.commands.len() == 1 && list.commands.get(0).pixel_size == 24);
	assert(list.text_glyphs.len() == 1 && list.text_glyphs.get(0).pixel_size == 24);
	assert(!render_font_glyph_ex(font, -1, 'A', &glyph0, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(render_font_destroy(font));
}