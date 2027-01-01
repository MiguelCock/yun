module yun::render @test;

import std::collections::list;
import std::core::mem;
import std::math;
import std::math::geometry;
import std::math::vector;
import yun::test_support;

macro bool text_draw_init(e)
{
	render_shutdown();
	if (!render_init("null-test", true, "", false, e)) return false;
	return true;
}

fn void test_render_text_draw_null_records_command_and_glyphs()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(text_draw_init(&error));
	RenderFont font = render_font_load({ .atlas_page_size = 128, .max_pages = 2, .max_glyphs = 128 }, &error);
	assert(font != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor color = { 200, 150, 100, 255 };

	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_text(&list, font, 16, "Hi", 10.0f, 20.0f, color, &error));
	assert(render_draw_text(&list, font, 16, "!", 40.0f, 20.0f, color, &error));
	assert(render_draw_text(&list, font, 16, "", 0.0f, 0.0f, color, &error));
	render_draw_list_end(&list);

	assert(list.commands.len() == 2);
	assert(list.text_glyphs.len() == 3);
	RenderDrawCommand first = list.commands.get(0);
	assert(first.kind == RenderDrawCommandKind.TEXT);
	assert(first.font == font && first.pixel_size == 16);
	assert(first.text_scale == 1.0f && first.text_rotation == 0.0f);
	assert(first.a[0] == 10.0f && first.a[1] == 20.0f);
	assert(first.rect.x == 10.0f && first.rect.y == 20.0f && first.rect.width > 0.0f && first.rect.height == 16.0f);
	assert(first.color[0] == (char)200 && first.color[1] == (char)150);
	assert(first.text_start == 0 && first.text_count == 2);
	RenderDrawCommand second = list.commands.get(1);
	assert(second.kind == RenderDrawCommandKind.TEXT);
	assert(second.text_start == 2 && second.text_count == 1);
	assert(second.rect.x == 40.0f);

	RenderTextGlyph glyph_h = list.text_glyphs.get(0);
	RenderTextGlyph glyph_i = list.text_glyphs.get(1);
	assert(glyph_h.font == font && glyph_h.codepoint == 'H' && !glyph_h.missing);
	assert(glyph_h.texture == render_font_atlas(font, glyph_h.font_page));
	assert(glyph_h.src.width > 0.0f && glyph_h.src.height > 0.0f);
	assert(glyph_h.width > 0.0f && glyph_h.height > 0.0f);
	assert(glyph_h.rotation == 0.0f);
	assert(glyph_h.corners[0][0] < glyph_h.corners[1][0]);
	assert(glyph_h.corners[0][1] < glyph_h.corners[3][1]);
	assert(glyph_i.corners[0][0] > glyph_h.corners[0][0]);
	assert(math::abs(glyph_i.corners[0][1] - glyph_h.corners[0][1]) < 16.0f);
	assert(list.text_glyphs.get(2).codepoint == '!');

	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	assert(g_null.commands.len() == 2);
	assert(g_null.text_glyphs.len() == 3);
	assert(g_null.text_commands == 2 && g_null.text_glyphs_submitted == 3);
	assert(g_null.commands.get(0).kind == RenderDrawCommandKind.TEXT);
	assert(g_null.commands.get(0).text_start == 0 && g_null.commands.get(0).text_count == 2);
	assert(g_null.commands.get(1).text_start == 2 && g_null.commands.get(1).text_count == 1);
	RenderTextGlyph recorded = g_null.text_glyphs.get(0);
	assert(recorded.codepoint == 'H' && recorded.texture == glyph_h.texture);
	RenderFontDiagnostics diag;
	assert(render_font_get_diagnostics(font, &diag));
	assert(diag.text_commands == 2 && diag.text_glyphs == 3);

	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_text(&list, 12345, 16, "A", 0.0f, 0.0f, color, &error) == false);
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(render_draw_text(&list, font, -1, "A", 0.0f, 0.0f, color, &error) == false);
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(render_draw_text(&list, font, 16, "A", 0.0f, 0.0f, color, &error));
	assert(render_draw_text_ex(
		&list,
		{ .font = font, .pixel_size = 16, .text = "A", .scale = -1.0f, .color = color },
		&error
	) == false);
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	render_draw_list_end(&list);
	assert(render_draw_text(&list, font, 16, "A", 0.0f, 0.0f, color, &error) == false);
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_end(&list);
	assert(render_draw_text_ex(null, { .font = font, .pixel_size = 16, .text = "A", .color = color }, &error) == false);
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(render_font_destroy(font));
}

fn void test_render_text_draw_clip_transform_and_scaling()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(text_draw_init(&error));
	RenderFont font = render_font_load({ .atlas_page_size = 128, .max_pages = 2, .max_glyphs = 128 }, &error);
	assert(font != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor white = { 255, 255, 255, 255 };

	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_list_push_clip(&list, { .x = 0.0f, .y = 0.0f, .width = 20.0f, .height = 100.0f }));
	assert(render_draw_text(&list, font, 16, "A", 0.0f, 0.0f, white, &error));
	assert(render_draw_text(&list, font, 16, "B", 80.0f, 0.0f, white, &error));
	assert(render_draw_list_push_clip(&list, { .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 100.0f }));
	assert(render_draw_text(&list, font, 16, "C", 0.0f, 0.0f, white, &error));
	assert(render_draw_list_pop_clip(&list));
	assert(render_draw_list_pop_clip(&list));
	assert(render_draw_text(&list, font, 16, "D", 80.0f, 0.0f, white, &error));

	assert(render_draw_text_ex(
		&list,
		{
			.font = font,
			.pixel_size = 16,
			.text = "A",
			.position = { 10.0f, 20.0f },
			.scale = 2.0f,
			.rotation_radians = math::PI * 0.5f,
			.color = white,
		},
		&error
	));
	assert(render_draw_text_ex(
		&list,
		{ .font = font, .pixel_size = 16, .text = "A", .scale = 0.0f, .color = white },
		&error
	));
	render_draw_list_end(&list);

	assert(list.commands.len() == 10);
	assert(list.commands.get(0).kind == RenderDrawCommandKind.CLIP_PUSH);
	assert(list.commands.get(3).kind == RenderDrawCommandKind.CLIP_PUSH);
	assert(list.commands.get(5).kind == RenderDrawCommandKind.CLIP_POP);
	assert(list.commands.get(6).kind == RenderDrawCommandKind.CLIP_POP);
	RenderDrawCommand clipped_in = list.commands.get(1);
	assert(clipped_in.kind == RenderDrawCommandKind.TEXT && clipped_in.text_count == 1);
	RenderDrawCommand clipped_out = list.commands.get(2);
	assert(clipped_out.kind == RenderDrawCommandKind.TEXT && clipped_out.text_count == 0);
	RenderDrawCommand zero_clip = list.commands.get(4);
	assert(zero_clip.kind == RenderDrawCommandKind.TEXT && zero_clip.text_count == 0);
	RenderDrawCommand after_clip = list.commands.get(7);
	assert(after_clip.kind == RenderDrawCommandKind.TEXT && after_clip.text_count == 1);

	RenderDrawCommand noop_scale = clipped_in;
	assert(noop_scale.text_scale == 1.0f);
	RenderDrawCommand transformed = list.commands.get(8);
	assert(transformed.text_scale == 2.0f);
	assert(math::abs(transformed.text_rotation - math::PI * 0.5f) < 0.0001f);
	assert(transformed.rect.width > 0.0f && transformed.rect.height == 32.0f);
	RenderTextGlyph rotated   = list.text_glyphs.get((sz)transformed.text_start);
	RenderTextGlyph unrotated = list.text_glyphs.get((sz)noop_scale.text_start);
	assert(math::abs(rotated.width - unrotated.width * 2.0f) < 0.001f);
	assert(math::abs(rotated.height - unrotated.height * 2.0f) < 0.001f);
	assert(math::abs(rotated.corners[0][0] - rotated.corners[1][0]) < 0.001f);
	assert(rotated.corners[1][1] > rotated.corners[0][1]);
	assert(rotated.corners[3][0] < rotated.corners[0][0]);
	assert(math::abs(rotated.corners[3][1] - rotated.corners[0][1]) < 0.001f);
	assert(math::abs((rotated.corners[1][1] - rotated.corners[0][1]) - rotated.width) < 0.001f);

	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_text(&list, font, 20, "A", 0.0f, 0.0f, white, &error));
	assert(render_draw_text(&list, font, 24, "A", 0.0f, 0.0f, white, &error));
	render_draw_list_end(&list);
	assert(list.commands.len() == 2);
	RenderTextGlyph g20 = list.text_glyphs.get((sz)list.commands.get(0).text_start);
	RenderTextGlyph g24 = list.text_glyphs.get((sz)list.commands.get(1).text_start);
	assert(g20.pixel_size == 20 && g24.pixel_size == 24);
	assert(list.commands.get(1).rect.width > list.commands.get(0).rect.width);
	assert(g20.height > unrotated.height);
	assert(g24.height > g20.height);
	float measured20;
	float measured24;
	float line_height;
	assert(render_font_measure(font, 20, "A", &measured20, &line_height, &error));
	assert(render_font_measure(font, 24, "A", &measured24, &line_height, &error));
	assert(math::abs(list.commands.get(0).rect.width - measured20) < 0.001f);
	assert(math::abs(list.commands.get(1).rect.width - measured24) < 0.001f);
	assert(render_font_destroy(font));
}

fn void test_render_text_draw_stale_handles_and_atlas_eviction()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(text_draw_init(&error));
	RenderFont font = render_font_load({ .atlas_page_size = 32, .max_pages = 1, .max_glyphs = 512 }, &error);
	assert(font != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor white = { 255, 255, 255, 255 };

	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_text(&list, font, 16, "A", 0.0f, 0.0f, white, &error));
	render_draw_list_end(&list);
	RenderGlyph glyph;
	for (int cp = 'B'; cp <= 'Z'; cp++)
	{
		assert(render_font_glyph_ex(font, 16, cp, &glyph, &error));
	}
	RenderFontDiagnostics diag;
	assert(render_font_get_diagnostics(font, &diag));
	assert(diag.page_evictions > 0);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE && error.message.len > 0);
	assert(render_end_frame(&error));

	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_text(&list, font, 16, "B", 0.0f, 0.0f, white, &error));
	render_draw_list_end(&list);
	assert(render_font_destroy(font));
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(render_end_frame(&error));

	RenderFont fresh = render_font_load({ .atlas_page_size = 64, .max_pages = 1, .max_glyphs = 32 }, &error);
	assert(fresh != 0 && fresh != font);
	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_text(&list, fresh, 16, "C", 0.0f, 0.0f, white, &error));
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	assert(render_font_destroy(fresh));
}

fn void test_render_text_draw_missing_glyph_newlines_and_combining()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(text_draw_init(&error));
	RenderFont font = render_font_load({ .atlas_page_size = 128, .max_pages = 2, .max_glyphs = 128 }, &error);
	assert(font != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor white = { 255, 255, 255, 255 };

	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_text(&list, font, 16, "A\n中B", 5.0f, 7.0f, white, &error));
	assert(render_draw_text(&list, font, 16, "e\u0301", 5.0f, 7.0f, white, &error));
	assert(render_draw_text(&list, font, 16, "e\u0301x", 5.0f, 7.0f, white, &error));
	render_draw_list_end(&list);

	assert(list.commands.len() == 3);
	RenderDrawCommand multiline = list.commands.get(0);
	assert(multiline.kind == RenderDrawCommandKind.TEXT);
	assert(multiline.text_count == 3);
	assert(multiline.rect.height == 16.0f + (16.0f + 2.0f));
	float measured_width;
	float measured_height;
	assert(render_font_measure(font, 16, "A\n中B", &measured_width, &measured_height, &error));
	assert(math::abs(multiline.rect.width - measured_width) < 0.001f);
	assert(math::abs(multiline.rect.height - measured_height) < 0.001f);
	RenderTextGlyph first_line   = list.text_glyphs.get((sz)multiline.text_start);
	RenderTextGlyph missing_line = list.text_glyphs.get((sz)(multiline.text_start + 1));
	assert(first_line.codepoint == 'A' && !first_line.missing);
	assert(missing_line.codepoint == 0x4E2D && missing_line.missing);
	assert(missing_line.corners[0][1] > first_line.corners[0][1]);
	assert(math::abs(missing_line.corners[0][1] - first_line.corners[0][1] - 18.0f) < 1.5f);

	RenderDrawCommand combining_command = list.commands.get(1);
	assert(combining_command.text_count == 2);
	RenderTextGlyph base = list.text_glyphs.get((sz)combining_command.text_start);
	RenderTextGlyph mark = list.text_glyphs.get((sz)(combining_command.text_start + 1));
	assert(base.codepoint == 'e' && mark.codepoint == 0x301);
	assert(!base.missing && !mark.missing);
	assert(mark.corners[0][0] < base.corners[1][0]);
	float combining_width;
	assert(render_font_measure(font, 16, "e\u0301", &combining_width, &measured_height, &error));
	assert(math::abs(combining_command.rect.width - combining_width) < 0.001f);

	RenderDrawCommand following_command = list.commands.get(2);
	assert(following_command.kind == RenderDrawCommandKind.TEXT && following_command.text_count == 3);
	float following_width;
	assert(render_font_measure(font, 16, "e\u0301x", &following_width, &measured_height, &error));
	assert(math::abs(following_command.rect.width - following_width) < 0.001f);
	RenderTextGlyph e_glyph    = list.text_glyphs.get((sz)following_command.text_start);
	RenderTextGlyph mark_glyph = list.text_glyphs.get((sz)(following_command.text_start + 1));
	RenderTextGlyph x_glyph    = list.text_glyphs.get((sz)(following_command.text_start + 2));
	assert(e_glyph.codepoint == 'e' && mark_glyph.codepoint == 0x301 && x_glyph.codepoint == 'x');
	RenderGlyph e_metrics;
	RenderGlyph mark_metrics;
	RenderGlyph x_metrics;
	assert(render_font_glyph_ex(font, 16, 'e', &e_metrics, &error));
	assert(render_font_glyph_ex(font, 16, 0x301, &mark_metrics, &error));
	assert(render_font_glyph_ex(font, 16, 'x', &x_metrics, &error));
	float e_contribution    = e_metrics.advance > 0.0f
		? e_metrics.advance
		: e_metrics.bearing_x + (float)e_metrics.width;
	float mark_contribution = mark_metrics.advance > 0.0f
		? mark_metrics.advance
		: mark_metrics.bearing_x + (float)mark_metrics.width;
	assert(mark_metrics.advance <= 0.0f && mark_contribution < 0.0f);
	float expected_mark_x = 5.0f + e_contribution + mark_metrics.bearing_x;
	float expected_x_x    = 5.0f + e_contribution + mark_contribution + x_metrics.bearing_x;
	assert(math::abs(mark_glyph.corners[0][0] - expected_mark_x) < 0.01f);
	assert(math::abs(x_glyph.corners[0][0] - expected_x_x) < 0.01f);
	assert(math::abs(x_glyph.corners[0][0] - 5.0f - e_contribution - mark_contribution - x_metrics.bearing_x) < 0.01f);
	assert(math::abs(following_command.rect.width - (e_contribution + mark_contribution + x_metrics.advance)) < 0.01f);
	assert(render_font_destroy(font));
}

fn void test_render_text_draw_empty_validation_and_zero_scale_semantics()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(text_draw_init(&error));
	RenderFont font = render_font_load({ .atlas_page_size = 128, .max_pages = 2, .max_glyphs = 128 }, &error);
	assert(font != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor white = { 255, 255, 255, 255 };

	render_draw_list_begin(&list, 0, 0);
	assert(!render_draw_text(&list, 12345, 16, "", 0.0f, 0.0f, white, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(!render_draw_text(&list, font, RENDER_TEXT_MAX_PIXEL_SIZE + 1, "", 0.0f, 0.0f, white, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	RenderTextDraw empty_draw = {
		.font = font,
		.pixel_size = 16,
		.text = "",
		.position = { 0.0f, 0.0f },
		.scale = -1.0f,
		.color = white,
	};
	assert(!render_draw_list_text_ex(&list, empty_draw, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	empty_draw.scale = 0.0f;
	assert(render_draw_list_text_ex(&list, empty_draw, &error));
	assert(list.commands.len() == 0 && list.text_glyphs.len() == 0);
	RenderTextDraw draw_zero = {
		.font = font,
		.pixel_size = 16,
		.text = "A",
		.position = { 0.0f, 0.0f },
		.scale = 0.0f,
		.color = white,
	};
	RenderTextDraw draw_one = draw_zero;
	draw_one.scale = 1.0f;
	assert(render_draw_list_text_ex(&list, draw_zero, &error));
	assert(render_draw_list_text_ex(&list, draw_one, &error));
	render_draw_list_end(&list);
	assert(list.commands.len() == 2);
	assert(list.commands.get(0).text_scale == 1.0f);
	assert(list.commands.get(1).text_scale == 1.0f);
	assert(list.commands.get(0).rect.width == list.commands.get(1).rect.width);
	assert(list.commands.get(0).rect.height == list.commands.get(1).rect.height);
	assert(render_font_destroy(font));
}