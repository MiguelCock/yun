module yun::render @test;

import std::core::mem;
import std::core::mem::alloc;
import std::math::geometry;
import yun::test_support;

macro bool workspace_null_init(e)
{
	render_shutdown();
	if (!render_init("null-test", true, "", false, e)) return false;
	assert((render_device_info().capabilities.mask & RENDER_CAPABILITY_PRIMITIVES) != 0);
	return true;
}

fn void test_workspace_null_frame_flush_clip_transform_and_legacy()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(workspace_null_init(&error));
	assert(render_workspace_begin({ 10, 20, 30, 255 }, &error));
	assert(render_workspace_recording());
	assert(render_workspace_frame_active());
	assert(g_null.frame_cleared);
	assert(render_workspace_push_clip({ .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f }));
	assert(render_workspace_push_transform(
		{
			.translation = { 5.0f, 7.0f },
			.scale = { 1.0f, 1.0f },
			.rotation_radians = 0.0f,
		}
	));
	assert(!render_workspace_scaled_transform());
	render_workspace_rect({ .x = 0.0f, .y = 0.0f, .width = 12.0f, .height = 8.0f }, { 255, 0, 0, 255 });
	render_workspace_rounded_rect({ .x = 2.0f, .y = 2.0f, .width = 10.0f, .height = 10.0f }, 3.0f, { 0, 255, 0, 255 });
	render_workspace_line({ 0.0f, 0.0f }, { 10.0f, 10.0f }, 2.0f, { 0, 0, 255, 255 });
	render_workspace_circle({ 4.0f, 4.0f }, 3.0f, { 255, 255, 0, 255 });
	render_workspace_triangle({ 0.0f, 0.0f }, { 0.0f, 4.0f }, { 4.0f, 0.0f }, { 255, 0, 255, 255 });
	assert(render_workspace_flush());
	RenderWorkspaceDiagnostics after_flush = render_workspace_diagnostics();
	assert(after_flush.frames == 0 && after_flush.flushes == 1 && after_flush.legacy_blocks == 0);
	assert(render_workspace_recording());
	render_workspace_rect({ .x = 8.0f, .y = 8.0f, .width = 4.0f, .height = 4.0f }, { 255, 255, 255, 255 });
	assert(render_workspace_push_transform(
		{
			.translation = { 0.0f, 0.0f },
			.scale = { 2.0f, 2.0f },
			.rotation_radians = 0.0f,
		}
	));
	assert(render_workspace_scaled_transform());
	assert(render_workspace_pop_transform());
	assert(!render_workspace_scaled_transform());
	assert(render_workspace_pop_clip());

	render_workspace_legacy_begin();
	assert(!render_workspace_recording());
	render_workspace_rect({ .x = 0.0f, .y = 0.0f, .width = 99.0f, .height = 99.0f }, { 255, 255, 255, 255 });
	render_workspace_legacy_end();
	assert(render_workspace_recording());
	render_workspace_rect({ .x = 1.0f, .y = 1.0f, .width = 2.0f, .height = 2.0f }, { 1, 2, 3, 255 });
	render_workspace_end();
	assert(!render_workspace_frame_active());
	RenderWorkspaceDiagnostics diag = render_workspace_diagnostics();
	assert(diag.frames == 1);
	assert(diag.flushes >= 3);
	assert(diag.legacy_blocks == 1);
	assert(diag.submit_failures == 0);
	assert(diag.last_error.kind == RenderErrorKind.NONE);
	assert(g_null.commands.len() > 6);
	int rect_count = 0;
	for (sz i = 0; i < g_null.commands.len(); i++)
	{
		if (g_null.commands.get(i).kind == RenderDrawCommandKind.RECT) rect_count++;
	}
	assert(rect_count == 3);
}

fn void test_workspace_closes_open_stacks_on_end_and_no_clear()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(workspace_null_init(&error));
	assert(render_workspace_begin_no_clear(&error));
	assert(!g_null.frame_cleared);
	assert(render_workspace_push_clip({ .x = 1.0f, .y = 2.0f, .width = 30.0f, .height = 40.0f }));
	assert(render_workspace_push_camera(
		{
			.offset = { 10.0f, 20.0f },
			.target = { 2.0f, 3.0f },
			.rotation_radians = 0.0f,
			.zoom = 1.0f,
		}
	));
	render_workspace_line({ 0.0f, 0.0f }, { 10.0f, 0.0f }, 1.0f, { 200, 100, 50, 255 });
	render_workspace_end();
	RenderWorkspaceDiagnostics diag = render_workspace_diagnostics();
	assert(diag.frames == 1 && diag.submit_failures == 0);
	assert(g_null.commands.len() > 0);
	int transform_depth = 0;
	int clip_depth      = 0;
	for (sz i = 0; i < g_null.commands.len(); i++)
	{
		RenderDrawCommandKind kind = g_null.commands.get(i).kind;
		if (kind == RenderDrawCommandKind.TRANSFORM_PUSH) transform_depth++;
		if (kind == RenderDrawCommandKind.TRANSFORM_POP) transform_depth--;
		if (kind == RenderDrawCommandKind.CLIP_PUSH) clip_depth++;
		if (kind == RenderDrawCommandKind.CLIP_POP) clip_depth--;
	}
	assert(transform_depth == 0 && clip_depth == 0);
	assert(render_workspace_begin({ 1, 2, 3, 255 }, &error));
	assert(g_null.frame_cleared);
	assert(render_workspace_push_transform(
		{
			.translation = { 0.0f, 0.0f },
			.scale = { 1.0f, 1.0f },
			.rotation_radians = 0.5f,
		}
	));
	assert(render_workspace_scaled_transform());
	render_workspace_end();
	assert(render_workspace_begin({ 1, 2, 3, 255 }, &error));
	assert(render_workspace_push_transform(
		{
			.translation = { 0.0f, 0.0f },
			.scale = { -1.0f, 1.0f },
			.rotation_radians = 0.0f,
		}
	));
	assert(render_workspace_scaled_transform());
	render_workspace_end();
}

fn void test_workspace_text_padding_and_submit_error_diagnostics()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(workspace_null_init(&error));
	RenderFont font = render_font_load(
		{
			.atlas_page_size = 128,
			.max_pages = 1,
			.max_glyphs = 128,
			.atlas_padding = RENDER_TEXT_TTF_PADDING,
		},
		&error
	);
	assert(font != 0);
	RenderGlyph glyph_a;
	assert(render_font_glyph_ex(font, 16, 'A', &glyph_a, &error));
	assert(glyph_a.valid && glyph_a.width > 0 && glyph_a.height > 0);
	assert(render_workspace_begin({ 0, 0, 0, 255 }, &error));
	RenderTextDraw draw = {
		.font = font,
		.pixel_size = 16,
		.text = "A",
		.position = { 10.0f, 20.0f },
		.scale = 1.0f,
		.rotation_radians = 0.0f,
		.color = { 255, 255, 255, 255 },
	};
	assert(render_workspace_text(draw));
	render_workspace_end();
	assert(g_null.text_glyphs.len() == 1);
	RenderTextGlyph recorded = g_null.text_glyphs.get(0);
	assert(recorded.codepoint == 'A');
	assert(recorded.draw_src.x == recorded.src.x - (float)RENDER_TEXT_TTF_PADDING);
	assert(recorded.draw_src.y == recorded.src.y - (float)RENDER_TEXT_TTF_PADDING);
	assert(recorded.draw_src.width == recorded.src.width + (float)RENDER_TEXT_TTF_PADDING * 2.0f);
	assert(recorded.draw_src.height == recorded.src.height + (float)RENDER_TEXT_TTF_PADDING * 2.0f);
	assert(recorded.draw_width == recorded.width + (float)RENDER_TEXT_TTF_PADDING * 2.0f);
	assert(recorded.draw_height == recorded.height + (float)RENDER_TEXT_TTF_PADDING * 2.0f);
	assert(recorded.draw_corners[0][0] == recorded.corners[0][0] - (float)RENDER_TEXT_TTF_PADDING);
	assert(recorded.draw_corners[0][1] == recorded.corners[0][1] - (float)RENDER_TEXT_TTF_PADDING);
	assert(recorded.draw_corners[2][0] == recorded.corners[2][0] + (float)RENDER_TEXT_TTF_PADDING);
	assert(recorded.draw_corners[2][1] == recorded.corners[2][1] + (float)RENDER_TEXT_TTF_PADDING);

	assert(render_font_destroy(font));
	assert(render_workspace_begin({ 0, 0, 0, 255 }, &error));
	render_workspace_texture_pro(
		12345,
		{ .x = 0.0f, .y = 0.0f, .width = 4.0f, .height = 4.0f },
		{ .x = 0.0f, .y = 0.0f, .width = 4.0f, .height = 4.0f },
		{ 0.0f, 0.0f },
		0.0f,
		{ 255, 255, 255, 255 }
	);
	render_workspace_end();
	RenderWorkspaceDiagnostics diag = render_workspace_diagnostics();
	assert(diag.submit_failures >= 1);
	assert(diag.last_error.kind == RenderErrorKind.INVALID_HANDLE);
}

fn void test_workspace_text_padding_validation()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(workspace_null_init(&error));
	RenderFont bad = render_font_load(
		{
			.atlas_page_size = 128,
			.atlas_page_height = 128,
			.atlas_padding = 64,
		},
		&error
	);
	assert(bad == 0);
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
}
fn void test_workspace_unmatched_legacy_nested_and_flush_counters()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(workspace_null_init(&error));
	assert(render_workspace_begin({ 0, 0, 0, 255 }, &error));
	render_workspace_legacy_end();
	assert(render_workspace_recording());
	assert(render_workspace_push_clip({ .x = 10.0f, .y = 20.0f, .width = 60.0f, .height = 40.0f }));
	assert(render_workspace_push_transform(
		{
			.translation = { 4.0f, 6.0f },
			.scale = { 2.0f, 2.0f },
			.rotation_radians = 0.0f,
		}
	));
	assert(render_workspace_scaled_transform());
	render_workspace_legacy_begin();
	assert(!render_workspace_recording());
	render_workspace_legacy_end();
	assert(render_workspace_recording());
	render_workspace_legacy_begin();
	render_workspace_legacy_begin();
	assert(!render_workspace_recording());
	render_workspace_legacy_end();
	assert(!render_workspace_recording());
	render_workspace_legacy_end();
	assert(render_workspace_recording());
	render_workspace_rect({ .x = 1.0f, .y = 2.0f, .width = 4.0f, .height = 5.0f }, { 255, 0, 0, 255 });
	RenderWorkspaceDiagnostics before_flush = render_workspace_diagnostics();
	assert(render_workspace_flush());
	assert(render_workspace_recording());
	assert(render_workspace_scaled_transform());
	RenderWorkspaceDiagnostics after_flush = render_workspace_diagnostics();
	assert(after_flush.flushes == before_flush.flushes + 1);
	assert(after_flush.legacy_blocks == 2);
	render_workspace_legacy_end();
	assert(render_workspace_recording());
	render_workspace_end();
	RenderWorkspaceDiagnostics diag = render_workspace_diagnostics();
	assert(diag.frames == 1);
	assert(diag.flushes >= after_flush.flushes + 1);
	assert(diag.legacy_blocks == 2);
	assert(diag.submit_failures == 0);
}

fn void test_workspace_atlas_padding_uses_actual_page_dimensions()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(workspace_null_init(&error));
	RenderFont too_padded = render_font_load(
		{
			.atlas_page_size = 128,
			.atlas_page_height = 64,
			.atlas_padding = 32,
		},
		&error
	);
	assert(too_padded == 0);
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	RenderFont rectangular = render_font_load(
		{
			.atlas_page_size = 128,
			.atlas_page_height = 64,
			.max_pages = 1,
			.max_glyphs = 32,
			.atlas_padding = 4,
		},
		&error
	);
	assert(rectangular != 0);
	RenderGlyph glyph;
	assert(render_font_glyph_ex(rectangular, 16, 'A', &glyph, &error));
	assert(glyph.valid && glyph.atlas_x >= 4 && glyph.atlas_y >= 4);
	RenderFontAtlasInfo info;
	assert(render_font_atlas_info(rectangular, 0, &info, &error));
	assert(info.width == 128 && info.height == 64);
	assert(render_font_destroy(rectangular));
}