module yun::render @test;

import std::core::mem;
import std::core::mem::alloc;
import yun::render_text_helpers;

fn void test_render_text_null_deterministic_recording()
{
	render_text_helpers::TextDeterminismSample a;
	render_text_helpers::TextDeterminismSample b;
	render_text_helpers::text_null_sample(&a);
	render_text_helpers::text_null_sample(&b);
	for (int i = 0; i < 3; i++)
	{
		assert(a.glyphs[i].valid == b.glyphs[i].valid);
		assert(a.glyphs[i].codepoint == b.glyphs[i].codepoint);
		assert(a.glyphs[i].pixel_size == b.glyphs[i].pixel_size);
		assert(a.glyphs[i].missing == b.glyphs[i].missing);
		assert(a.glyphs[i].advance == b.glyphs[i].advance);
		assert(a.glyphs[i].bearing_x == b.glyphs[i].bearing_x);
		assert(a.glyphs[i].bearing_y == b.glyphs[i].bearing_y);
		assert(a.glyphs[i].atlas_page == b.glyphs[i].atlas_page);
		assert(a.glyphs[i].atlas_x == b.glyphs[i].atlas_x);
		assert(a.glyphs[i].atlas_y == b.glyphs[i].atlas_y);
		assert(a.glyphs[i].width == b.glyphs[i].width && a.glyphs[i].height == b.glyphs[i].height);
	}
	assert(a.measure_width == b.measure_width && a.measure_height == b.measure_height);
	assert(a.command.kind == b.command.kind && a.command.kind == RenderDrawCommandKind.TEXT);
	assert(a.command.rect.x == b.command.rect.x && a.command.rect.y == b.command.rect.y);
	assert(a.command.rect.width == b.command.rect.width && a.command.rect.height == b.command.rect.height);
	assert(a.command.text_count == b.command.text_count && a.command.text_count == 3);
	assert(a.command.text_scale == b.command.text_scale && a.command.text_rotation == b.command.text_rotation);
	assert(a.command.color[0] == b.command.color[0] && a.command.color[3] == b.command.color[3]);
	for (int i = 0; i < 3; i++)
	{
		assert(a.recorded[i].codepoint == b.recorded[i].codepoint);
		assert(a.recorded[i].missing == b.recorded[i].missing);
		assert(a.recorded[i].width == b.recorded[i].width && a.recorded[i].height == b.recorded[i].height);
		assert(a.recorded[i].src.x == b.recorded[i].src.x && a.recorded[i].src.y == b.recorded[i].src.y);
		assert(a.recorded[i].src.width == b.recorded[i].src.width);
		assert(a.recorded[i].font_page == b.recorded[i].font_page);
		for (int c = 0; c < 4; c++)
		{
			assert(a.recorded[i].corners[c][0] == b.recorded[i].corners[c][0]);
			assert(a.recorded[i].corners[c][1] == b.recorded[i].corners[c][1]);
		}
	}
	assert(a.null_commands == 1 && b.null_commands == 1);
	assert(a.null_glyphs == 3 && b.null_glyphs == 3);
	assert(a.atlas_hash == b.atlas_hash);
	assert(a.diagnostics.pages == b.diagnostics.pages);
	assert(a.diagnostics.glyph_queries == b.diagnostics.glyph_queries);
	assert(a.diagnostics.glyph_cache_hits == b.diagnostics.glyph_cache_hits);
	assert(a.diagnostics.glyph_rasterized == b.diagnostics.glyph_rasterized);
	assert(a.diagnostics.missing_glyphs == b.diagnostics.missing_glyphs);
	assert(a.diagnostics.page_allocations == b.diagnostics.page_allocations);
	assert(a.diagnostics.texture_uploads == b.diagnostics.texture_uploads);
	assert(a.diagnostics.measure_calls == b.diagnostics.measure_calls);
	assert(a.diagnostics.text_commands == b.diagnostics.text_commands);
	assert(a.diagnostics.text_glyphs == b.diagnostics.text_glyphs);
	assert(a.diagnostics.cached_glyphs == b.diagnostics.cached_glyphs);
}