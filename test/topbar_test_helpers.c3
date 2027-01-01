module yun::topbar_test_helpers;

import raylib6::rl;
import yun::topbar;

fn RLFont topbar_test_font(RLGlyphInfo* glyphs)
{
	for (int i = 0; i < 128; i++)
	{
		glyphs[i].value = i;
		glyphs[i].advance_x = 10;
	}
	return {
		.base_size = 10,
		.glyph_count = 128,
		.texture = { .id = 1, .width = 128, .height = 128 },
		.glyphs = glyphs,
	};
}

fn topbar::TopBarFrame topbar_test_frame(RLFont font, float zoom, bool has_counts)
{
	return {
		.has_project = true,
		.has_buffer = true,
		.project_name = "fixture",
		.mode = "-- MOVE --",
		.folder = "src",
		.selection = "demo.c3",
		.zoom = zoom,
		.lsp_status = "LSP: 1/1",
		.errors = has_counts ? 2 : 0,
		.warnings = has_counts ? 3 : 0,
		.font = font,
	};
}