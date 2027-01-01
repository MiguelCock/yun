module yun::render @test;

import std::core::mem;
import yun::test_support;

macro bool text_atlas_init(e)
{
	render_shutdown();
	return render_init("null-test", true, "", false, e);
}

fn void test_render_text_atlas_page_bounds_and_oversized_glyph()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(text_atlas_init(&error));
	RenderFont font = render_font_load({ .atlas_page_size = 32, .max_pages = 2, .max_glyphs = 64 }, &error);
	assert(font != 0);
	RenderGlyph glyph;
	assert(render_font_glyph_ex(font, 16, 'A', &glyph, &error));
	assert(glyph.valid && glyph.atlas_page == 0);
	assert(glyph.atlas_x >= RENDER_TEXT_ATLAS_PADDING && glyph.atlas_y >= RENDER_TEXT_ATLAS_PADDING);
	assert(glyph.atlas_x + glyph.width <= 32 - RENDER_TEXT_ATLAS_PADDING);
	assert(glyph.atlas_y + glyph.height <= 32 - RENDER_TEXT_ATLAS_PADDING);
	RenderFontAtlasInfo info;
	assert(render_font_atlas_info(font, 0, &info, &error));
	assert(info.width == 32 && info.height == 32 && info.glyphs == 1);

	RenderGlyph oversized;
	assert(!render_font_glyph_ex(font, 128, 'M', &oversized, &error));
	assert(error.kind == RenderErrorKind.LIMIT && error.message.len > 0);
	assert(render_font_atlas_page_count(font) == 1);
	RenderGlyph still_ok;
	assert(render_font_glyph_ex(font, 16, 'B', &still_ok, &error));
	assert(still_ok.valid && still_ok.atlas_page == 0);
	RenderFontDiagnostics diag;
	assert(render_font_get_diagnostics(font, &diag));
	assert(diag.pages == 1 && diag.page_evictions == 0);

	RenderFont small = render_font_load({ .atlas_page_size = 32, .max_pages = 1, .max_glyphs = 16 }, &error);
	assert(small != 0);
	assert(!render_font_glyph_ex(small, 64, 'W', &oversized, &error));
	assert(error.kind == RenderErrorKind.LIMIT);
	assert(render_font_atlas_page_count(small) == 0);
	assert(render_font_destroy(font));
	assert(render_font_destroy(small));
}

fn void test_render_text_atlas_multiple_pages_and_eviction_reuse()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(text_atlas_init(&error));
	RenderFont font = render_font_load({ .atlas_page_size = 32, .max_pages = 1, .max_glyphs = 512 }, &error);
	assert(font != 0);
	RenderGlyph first;
	assert(render_font_glyph_ex(font, 16, 'A', &first, &error));
	assert(first.atlas_page == 0);
	RenderTexture first_page_texture = render_font_atlas(font, 0);
	assert(first_page_texture != 0);
	RenderFontAtlasInfo initial_info;
	assert(render_font_atlas_info(font, 0, &initial_info, &error));
	assert(initial_info.generation == 1);
	ulong rasterized_before = 0;
	RenderFontDiagnostics diag;
	assert(render_font_get_diagnostics(font, &diag));
	rasterized_before = diag.glyph_rasterized;

	int evicted_glyph = -1;
	for (int cp = 'B'; cp <= 'Z' && evicted_glyph < 0; cp++)
	{
		RenderGlyph g;
		assert(render_font_glyph_ex(font, 16, cp, &g, &error));
		(void)g;
		assert(render_font_get_diagnostics(font, &diag));
		if (diag.page_evictions > 0) evicted_glyph = cp;
	}
	assert(evicted_glyph > 0);
	assert(render_font_atlas_page_count(font) == 1);
	assert(render_font_atlas(font, 0) == first_page_texture);
	assert(render_font_atlas_info(font, 0, &initial_info, &error));
	assert(initial_info.generation > 1);
	assert(diag.page_evictions >= 1 && diag.page_reuses == diag.page_evictions);
	assert(diag.page_allocations == 1);
	assert(diag.pages == 1);
	assert(diag.cached_glyphs < 512);

	assert(render_font_glyph_ex(font, 16, 'A', &first, &error));
	assert(first.valid && first.atlas_page == 0);
	assert(render_font_get_diagnostics(font, &diag));
	assert(diag.glyph_rasterized > rasterized_before);
	assert(render_font_atlas(font, 0) == first_page_texture);
	assert(render_font_destroy(font));
}

fn void test_render_text_atlas_multi_page_fill_and_cache_ejection()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(text_atlas_init(&error));
	RenderFont font = render_font_load({ .atlas_page_size = 48, .max_pages = 3, .max_glyphs = 256 }, &error);
	assert(font != 0);
	int glyphs_seen = 0;
	for (int cp = 'A'; cp <= 'Z'; cp++)
	{
		RenderGlyph g;
		assert(render_font_glyph_ex(font, 20, cp, &g, &error));
		assert(g.valid && g.atlas_page >= 0 && g.atlas_page < 3);
		glyphs_seen++;
	}
	assert(glyphs_seen == 26);
	RenderFontDiagnostics diag;
	assert(render_font_get_diagnostics(font, &diag));
	assert(diag.pages >= 2 && diag.pages <= 3);
	assert(diag.page_allocations == (ulong)diag.pages);
	RenderTexture page0 = render_font_atlas(font, 0);
	RenderTexture page1 = render_font_atlas(font, 1);
	assert(page0 != 0 && page1 != 0 && page0 != page1);
	RenderFontAtlasInfo info0;
	RenderFontAtlasInfo info1;
	assert(render_font_atlas_info(font, 0, &info0, &error));
	assert(render_font_atlas_info(font, 1, &info1, &error));
	assert(info0.glyphs > 0 && info1.glyphs > 0);
	assert(render_font_destroy(font));

	RenderFont small_cache = render_font_load({ .atlas_page_size = 128, .max_pages = 2, .max_glyphs = 2 }, &error);
	assert(small_cache != 0);
	RenderGlyph ga;
	RenderGlyph gb;
	RenderGlyph gc;
	assert(render_font_glyph_ex(small_cache, 16, 'A', &ga, &error));
	assert(render_font_glyph_ex(small_cache, 16, 'B', &gb, &error));
	assert(render_font_get_diagnostics(small_cache, &diag));
	assert(diag.cached_glyphs == 2);
	assert(render_font_glyph_ex(small_cache, 16, 'C', &gc, &error));
	assert(render_font_get_diagnostics(small_cache, &diag));
	assert(diag.cached_glyphs == 2);
	assert(render_font_glyph_ex(small_cache, 16, 'C', &gc, &error));
	RenderFontDiagnostics diag2;
	assert(render_font_get_diagnostics(small_cache, &diag2));
	assert(diag2.glyph_cache_hits == diag.glyph_cache_hits + 1);
	assert(render_font_destroy(small_cache));
}

fn void test_render_text_atlas_space_and_repeated_query_stability()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(text_atlas_init(&error));
	RenderFont font = render_font_load({ .atlas_page_size = 64, .max_pages = 2, .max_glyphs = 64 }, &error);
	assert(font != 0);
	RenderGlyph space;
	assert(render_font_glyph_ex(font, 16, ' ', &space, &error));
	assert(space.valid && !space.missing && space.advance > 0.0f);
	assert(space.atlas_page == -1 && space.atlas_x == 0 && space.atlas_y == 0);
	assert(render_font_atlas_page_count(font) == 0);
	RenderGlyph tab;
	assert(render_font_glyph_ex(font, 16, '\t', &tab, &error));
	assert(tab.valid && tab.missing);
	assert(tab.atlas_page >= 0);
	RenderGlyph glyph1;
	RenderGlyph glyph2;
	assert(render_font_glyph_ex(font, 20, 'Q', &glyph1, &error));
	assert(render_font_glyph_ex(font, 20, 'Q', &glyph2, &error));
	assert(glyph1.valid && glyph2.valid);
	assert(glyph1.atlas_page == glyph2.atlas_page);
	assert(glyph1.atlas_x == glyph2.atlas_x && glyph1.atlas_y == glyph2.atlas_y);
	assert(glyph1.width == glyph2.width && glyph1.height == glyph2.height);
	assert(glyph1.advance == glyph2.advance);
	RenderFontDiagnostics diag;
	assert(render_font_get_diagnostics(font, &diag));
	assert(diag.glyph_cache_hits >= 1);
	assert(diag.missing_glyphs >= 1);
	RenderFontAtlasInfo info;
	assert(render_font_atlas_info(font, 0, &info, &error));
	assert(info.texture == render_font_atlas(font, 0));
	assert(render_font_destroy(font));
}