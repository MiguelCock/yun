module yun::render @test;

import yun::test_support;

macro bool workspace_font_test_init(e)
{
	render_shutdown();
	if (!render_init("null-test", true, "", false, e)) return false;
	return true;
}

fn void test_workspace_font_cache_limit_lru_and_warm_indices()
{
	render_shutdown();
	defer render_shutdown();
	render_workspace_fonts_shutdown();
	defer render_workspace_fonts_shutdown();
	RenderError error;
	assert(workspace_font_test_init(&error));
	String path = "assets/fonts/JetBrainsMono-Regular.ttf";
	RenderFont[16] fonts;
	for (int i = 0; i < 16; i++)
	{
		fonts[i] = render_workspace_font_create(path, 16 + i, 0, 0);
		assert(fonts[i] != 0);
	}
	assert(render_workspace_font_active_count() == 16);
	assert(render_workspace_font_find(path, 16) == 0);
	int face1 = render_workspace_font_find(path, 21);
	assert(face1 == 5);
	(void)render_workspace_font_lookup(path, 21);
	render_workspace_text_queue_warm(fonts[5], 21, "λ");
	render_workspace_text_queue_warm(fonts[0], 16, "μ");
	assert(render_workspace_font_warm_pending() == 2);

	RenderFont replaced = render_workspace_font_create(path, 32, 0, 0);
	assert(replaced != 0);
	assert(render_workspace_font_active_count() == 16);
	assert(render_workspace_font_find(path, 16) == -1);
	assert(render_workspace_font_find(path, 32) == 0);
	assert(render_workspace_font_find(path, 21) == face1);
	assert(render_workspace_font_find_handle(fonts[0]) == -1);
	assert(g_workspace_fonts[face1].font == fonts[5] && g_workspace_fonts[face1].pixel_size == 21);
	assert(render_workspace_font_warm_pending() == 1);
	for (int i = 0; i < render_workspace_font_warm_pending(); i++)
	{
		assert(g_workspace_warm[i].face == face1);
		assert(g_workspace_warm[i].codepoint == 0x3BB);
	}
	assert(render_workspace_text_prewarm());
	assert(render_workspace_font_warm_pending() == 0);

	RenderFont next = render_workspace_font_create(path, 33, 0, 0);
	assert(next != 0);
	assert(render_workspace_font_find(path, 17) == -1);
	assert(render_workspace_font_find(path, 18) >= 0);
	assert(render_workspace_font_find(path, 21) == face1);
	assert(render_workspace_font_find(path, 32) == 0);
	assert(render_workspace_font_find(path, 33) == 1);
	assert(render_workspace_font_active_count() == 16);

	RenderFont missing = render_workspace_font_create("missing-custom-face.ttf", 19, 0, 0);
	assert(missing == 0);
	assert(render_workspace_font_find(path, 33) == 1);
	assert(render_workspace_font_active_count() == 16);
	assert(render_workspace_font_find(path, 19) >= 0);

	RenderFont too_big = render_workspace_font_create(path, 500, 0, 0);
	assert(too_big == 0);
	assert(render_workspace_font_find(path, 500) == -1);
	assert(render_workspace_font_active_count() == 16);
	assert(render_workspace_font_find(path, 18) >= 0);
}

macro bool workspace_font_force_page_eviction(font)
{
	RenderFont target = font;
	RenderFontDiagnostics before;
	assert(render_font_get_diagnostics(target, &before));
	bool evicted = false;
	for (int cp = 0x21; cp <= 0x500; cp++)
	{
		RenderGlyph glyph;
		RenderError err;
		(void)render_font_glyph_ex(target, 128, cp, &glyph, &err);
		RenderFontDiagnostics after;
		assert(render_font_get_diagnostics(target, &after));
		if (after.page_evictions > before.page_evictions)
		{
			evicted = true;
			break;
		}
	}
	return evicted;
}

fn void test_workspace_font_ascii_eviction_requeue_and_recovery()
{
	render_shutdown();
	defer render_shutdown();
	render_workspace_fonts_shutdown();
	defer render_workspace_fonts_shutdown();
	RenderError error;
	assert(workspace_font_test_init(&error));
	String path     = "assets/fonts/JetBrainsMono-Regular.ttf";
	RenderFont font = render_workspace_font_create(path, 16, 0, 0);
	assert(font != 0);
	assert(render_workspace_font_find(path, 16) >= 0);
	assert(workspace_font_force_page_eviction(font));
	RenderTextDraw draw = {
		.font = font,
		.pixel_size = 16,
		.text = "A",
		.position = { 0.0f, 0.0f },
		.scale = 1.0f,
		.rotation_radians = 0.0f,
		.color = { 255, 255, 255, 255 },
	};
	assert(render_workspace_begin({ 0, 0, 0, 255 }, &error));
	bool failed = !render_workspace_text(draw);
	render_workspace_end();
	assert(failed);
	assert(render_workspace_font_warm_pending() == 0);
	render_workspace_text_queue_warm(font, 16, "A");
	assert(render_workspace_font_warm_pending() == 1);
	assert(render_workspace_text_prewarm());
	assert(render_workspace_font_warm_pending() == 0);
	assert(render_workspace_begin({ 0, 0, 0, 255 }, &error));
	assert(render_workspace_text(draw));
	render_workspace_end();
	assert(g_null.text_glyphs.len() > 0);
}

fn void test_workspace_font_prewarm_failure_skips_cache_and_restores_evicted()
{
	render_shutdown();
	defer render_shutdown();
	render_workspace_fonts_shutdown();
	defer render_workspace_fonts_shutdown();
	RenderError error;
	assert(workspace_font_test_init(&error));
	String path    = "assets/fonts/JetBrainsMono-Regular.ttf";
	RenderFont bad = render_workspace_font_create(path, 128, 64, 64);
	assert(bad == 0);
	assert(render_workspace_font_active_count() == 0);
	assert(render_workspace_font_find(path, 128) == -1);
	assert(render_workspace_font_warm_pending() == 0);
	RenderFont[16] fonts;
	for (int i = 0; i < 16; i++)
	{
		fonts[i] = render_workspace_font_create(path, 16 + i, 0, 0);
		assert(fonts[i] != 0);
	}
	assert(render_workspace_font_active_count() == 16);
	render_workspace_text_queue_warm(fonts[0], 16, "A");
	assert(render_workspace_font_warm_pending() == 1);
	RenderFont failed = render_workspace_font_create(path, 128, 64, 64);
	assert(failed == 0);
	assert(render_workspace_font_active_count() == 16);
	assert(render_workspace_font_find(path, 128) == -1);
	assert(render_workspace_font_warm_pending() == 0);
	int restored_slot = render_workspace_font_find(path, 16);
	assert(restored_slot == 0);
	RenderFont restored = render_workspace_font_lookup(path, 16);
	assert(restored != 0 && restored != fonts[0]);
	assert(render_font_lookup_slot(fonts[0]) == null);
	assert(render_font_lookup_slot(restored) != null);
}

fn void test_workspace_font_warm_failure_retains_pending_entry()
{
	render_shutdown();
	defer render_shutdown();
	render_workspace_fonts_shutdown();
	defer render_workspace_fonts_shutdown();
	RenderError error;
	assert(workspace_font_test_init(&error));
	String path     = "assets/fonts/JetBrainsMono-Regular.ttf";
	RenderFont font = render_workspace_font_create(path, 16, 0, 0);
	assert(font != 0);
	int face = render_workspace_font_find(path, 16);
	assert(face >= 0);
	render_workspace_text_queue_warm(font, 16, "A");
	assert(render_workspace_font_warm_pending() == 1);
	RenderFont real = g_workspace_fonts[face].font;
	g_workspace_fonts[face].font = (RenderFont)0xFFFFFFFF;
	assert(!render_workspace_text_prewarm());
	assert(render_workspace_font_warm_pending() == 1);
	g_workspace_fonts[face].font = real;
	assert(render_workspace_text_prewarm());
	assert(render_workspace_font_warm_pending() == 0);
}