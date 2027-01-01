module yun::render @test;

import std::collections::list;

macro bool text_memory_init(e)
{
	render_shutdown();
	if (!render_init("null-test", true, "", false, e)) return false;
	assert((render_device_info().capabilities.mask & RENDER_CAPABILITY_INSTANCED_TEXT) != 0);
	return true;
}

fn void test_render_text_aggregate_atlas_budget_and_cleanup()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(text_memory_init(&error));
	assert(render_text_atlas_budget_bytes() == RENDER_TEXT_ATLAS_BUDGET_BYTES);
	assert(render_text_atlas_used_bytes() == 0);
	assert(render_text_set_atlas_budget(16384, &error));
	assert(render_text_atlas_budget_bytes() == 16384);

	RenderFont font1 = render_font_load({ .atlas_page_size = 32, .max_pages = 2, .max_glyphs = 512 }, &error);
	assert(font1 != 0);
	String fill = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789";
	for (usz i = 0; i < fill.len && render_font_atlas_page_count(font1) < 2; i++)
	{
		RenderGlyph glyph;
		assert(render_font_glyph_ex(font1, 16, (int)fill[i], &glyph, &error));
	}
	assert(render_font_atlas_page_count(font1) == 2);
	assert(render_text_atlas_used_bytes() == 2 * 8192);
	RenderFontDiagnostics diag1;
	assert(render_font_get_diagnostics(font1, &diag1));
	assert(diag1.pages == 2 && diag1.atlas_bytes == 2 * 8192);

	RenderFont font2 = render_font_load({ .atlas_page_size = 32, .max_pages = 3, .max_glyphs = 512 }, &error);
	assert(font2 != 0);
	RenderGlyph glyph;
	assert(!render_font_glyph_ex(font2, 16, 'A', &glyph, &error));
	assert(error.kind == RenderErrorKind.LIMIT && error.message.len > 0);
	assert(render_font_atlas_page_count(font2) == 0);
	assert(render_text_atlas_used_bytes() == 2 * 8192);
	RenderFontDiagnostics diag2;
	assert(render_font_get_diagnostics(font2, &diag2));
	assert(diag2.pages == 0 && diag2.cached_glyphs == 0 && diag2.glyph_rasterized == 0 && diag2.atlas_bytes == 0);

	assert(render_font_destroy(font1));
	assert(render_text_atlas_used_bytes() == 0);
	assert(render_font_glyph_ex(font2, 16, 'A', &glyph, &error));
	assert(render_text_atlas_used_bytes() == 8192);
	bool hit_limit = false;
	for (usz i = 0; i < fill.len; i++)
	{
		RenderGlyph next;
		if (!render_font_glyph_ex(font2, 16, (int)fill[i], &next, &error))
		{
			assert(error.kind == RenderErrorKind.LIMIT);
			hit_limit = true;
			break;
		}
	}
	assert(hit_limit);
	assert(render_font_atlas_page_count(font2) == 2);
	assert(render_text_atlas_used_bytes() == 16384);
	assert(render_font_get_diagnostics(font2, &diag2));
	assert(diag2.pages == 2 && diag2.atlas_bytes == 16384);
	assert(render_font_destroy(font2));
	assert(render_text_atlas_used_bytes() == 0);
	assert(render_text_set_atlas_budget(0, &error));
	assert(render_text_atlas_budget_bytes() == RENDER_TEXT_ATLAS_BUDGET_BYTES);
}

fn void test_render_text_atlas_frame_active_preserves_eviction_state()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(text_memory_init(&error));
	RenderFont font = render_font_load({ .atlas_page_size = 32, .max_pages = 1, .max_glyphs = 512 }, &error);
	assert(font != 0);
	RenderGlyph first;
	assert(render_font_glyph_ex(font, 16, 'A', &first, &error));
	assert(first.valid && first.atlas_page == 0);
	RenderFontSlot* slot = render_font_lookup_slot(font);
	assert(slot != null && slot.pages.len() == 1);
	String candidates =  "BCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789#%&@";
	int candidate_cp  = -1;
	int usable        =  slot.atlas_page_size - RENDER_TEXT_ATLAS_PADDING * 2;
	for (usz i = 0; i < candidates.len; i++)
	{
		int cp = (int)candidates[i];
		RenderRasterGlyph raster;
		assert(render_raster_glyph(&slot.raster, 16, cp, &raster, &error));
		if (!raster.present)
		{
			render_raster_glyph_free(&raster);
			continue;
		}
		int width  = raster.width;
		int height = raster.height;
		render_raster_glyph_free(&raster);
		if (width > usable || height > usable) continue;
		RenderFontPage* page = slot.pages.get_ref(0);
		int shelf_index      = 0;
		int x                = 0;
		int y                = 0;
		int new_y            = 0;
		bool fits            = render_atlas_page_plan(page, width, height, 16, &shelf_index, &x, &y, &new_y);
		if (!fits)
		{
			candidate_cp = cp;
			break;
		}
		RenderGlyph placed;
		assert(render_font_glyph_ex(font, 16, cp, &placed, &error));
	}
	assert(candidate_cp > 0);
	slot = render_font_lookup_slot(font);
	assert(slot != null && slot.pages.len() == 1);
	RenderFontPage* page = slot.pages.get_ref(0);
	assert(page.glyph_count > 0);
	ulong generation_before = page.generation;
	int glyph_count_before  = page.glyph_count;
	sz cached_before        = slot.glyphs.len();
	RenderFontDiagnostics before;
	assert(render_font_get_diagnostics(font, &before));
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	RenderGlyph failed;
	assert(!render_font_glyph_ex(font, 16, candidate_cp, &failed, &error));
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE && error.message.len > 0);
	slot = render_font_lookup_slot(font);
	page = slot.pages.get_ref(0);
	assert(page.generation == generation_before);
	assert(page.glyph_count == glyph_count_before);
	assert(slot.glyphs.len() == cached_before);
	RenderFontDiagnostics after_fail;
	assert(render_font_get_diagnostics(font, &after_fail));
	assert(after_fail.pages == before.pages);
	assert(after_fail.page_evictions == before.page_evictions);
	assert(after_fail.page_reuses == before.page_reuses);
	assert(after_fail.page_allocations == before.page_allocations);
	assert(after_fail.texture_uploads == before.texture_uploads);
	assert(after_fail.glyph_rasterized == before.glyph_rasterized);
	assert(after_fail.cached_glyphs == before.cached_glyphs);
	assert(after_fail.text_commands == before.text_commands);
	assert(after_fail.text_glyphs == before.text_glyphs);
	RenderGlyph cached_a;
	assert(render_font_glyph_ex(font, 16, 'A', &cached_a, &error));
	assert(cached_a.valid && cached_a.atlas_x == first.atlas_x && cached_a.atlas_y == first.atlas_y);
	assert(render_end_frame(&error));
	RenderGlyph retried;
	assert(render_font_glyph_ex(font, 16, candidate_cp, &retried, &error));
	assert(retried.valid && retried.atlas_page == 0);
	slot = render_font_lookup_slot(font);
	page = slot.pages.get_ref(0);
	assert(page.generation == generation_before + 1);
	RenderFontDiagnostics after_retry;
	assert(render_font_get_diagnostics(font, &after_retry));
	assert(after_retry.page_evictions == before.page_evictions + 1);
	assert(after_retry.page_reuses == before.page_reuses + 1);
	assert(after_retry.texture_uploads == before.texture_uploads + 2);
	assert(after_retry.glyph_rasterized == before.glyph_rasterized + 1);
	RenderGlyph oversized;
	RenderFontDiagnostics before_oversized;
	assert(render_font_get_diagnostics(font, &before_oversized));
	assert(!render_font_glyph_ex(font, 128, 'M', &oversized, &error));
	assert(error.kind == RenderErrorKind.LIMIT);
	RenderFontDiagnostics after_oversized;
	assert(render_font_get_diagnostics(font, &after_oversized));
	assert(after_oversized.glyph_rasterized == before_oversized.glyph_rasterized);
	assert(after_oversized.cached_glyphs == before_oversized.cached_glyphs);
	assert(render_font_destroy(font));

	RenderFont fresh = render_font_load({ .atlas_page_size = 32, .max_pages = 2, .max_glyphs = 32 }, &error);
	assert(fresh != 0);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	RenderGlyph blocked;
	assert(!render_font_glyph_ex(fresh, 16, 'A', &blocked, &error));
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	RenderFontDiagnostics fresh_diag;
	assert(render_font_get_diagnostics(fresh, &fresh_diag));
	assert(fresh_diag.pages == 0 && fresh_diag.cached_glyphs == 0 && fresh_diag.glyph_rasterized == 0);
	assert(render_end_frame(&error));
	assert(render_font_glyph_ex(fresh, 16, 'A', &blocked, &error));
	assert(render_font_atlas_page_count(fresh) == 1);
	assert(render_font_get_diagnostics(fresh, &fresh_diag));
	assert(fresh_diag.glyph_rasterized == 1 && fresh_diag.cached_glyphs == 1);
	assert(render_font_destroy(fresh));
}