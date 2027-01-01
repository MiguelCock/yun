module yun::render @test;

import std::math;
import yun::render_text_helpers;
import yun::test_support;
import yun::ui;

fn void test_render_text_utf8_decoder_boundaries_and_invalid_sequences()
{
	RenderUtf8Step step = render_utf8_next("A", 0);
	assert(step.codepoint == 'A' && step.bytes == 1 && step.valid);
	step = render_utf8_next("é", 0);
	assert(step.codepoint == 0xE9 && step.bytes == 2 && step.valid);
	step = render_utf8_next("中", 0);
	assert(step.codepoint == 0x4E2D && step.bytes == 3 && step.valid);
	step = render_utf8_next("😀", 0);
	assert(step.codepoint == 0x1F600 && step.bytes == 4 && step.valid);
	String combining = "e\u0301";
	step = render_utf8_next(combining, 0);
	assert(step.codepoint == 'e' && step.bytes == 1 && step.valid);
	step = render_utf8_next(combining, 1);
	assert(step.codepoint == 0x301 && step.bytes == 2 && step.valid);
	step = render_utf8_next(combining, 3);
	assert(step.bytes == 0 && !step.valid);
	assert(render_utf8_next("", 0).bytes == 0);

	char[1] lone_cont = { (char)0x80 };
	step = render_utf8_next((String)&lone_cont, 0);
	assert(step.codepoint == RENDER_TEXT_REPLACEMENT_CODEPOINT && step.bytes == 1 && !step.valid);
	char[1] bad_lead = { (char)0xFF };
	step = render_utf8_next((String)&bad_lead, 0);
	assert(step.codepoint == RENDER_TEXT_REPLACEMENT_CODEPOINT && step.bytes == 1 && !step.valid);
	char[2] overlong2 = { (char)0xC0, (char)0xAF };
	step = render_utf8_next((String)&overlong2, 0);
	assert(step.codepoint == RENDER_TEXT_REPLACEMENT_CODEPOINT && step.bytes == 1 && !step.valid);
	step = render_utf8_next((String)&overlong2, 1);
	assert(step.codepoint == RENDER_TEXT_REPLACEMENT_CODEPOINT && step.bytes == 1 && !step.valid);
	char[3] overlong3 = { (char)0xE0, (char)0x80, (char)0x80 };
	step = render_utf8_next((String)&overlong3, 0);
	assert(step.codepoint == RENDER_TEXT_REPLACEMENT_CODEPOINT && step.bytes == 1 && !step.valid);
	char[3] surrogate = { (char)0xED, (char)0xA0, (char)0x80 };
	step = render_utf8_next((String)&surrogate, 0);
	assert(step.codepoint == RENDER_TEXT_REPLACEMENT_CODEPOINT && step.bytes == 1 && !step.valid);
	char[4] too_high = { (char)0xF4, (char)0x90, (char)0x80, (char)0x80 };
	step = render_utf8_next((String)&too_high, 0);
	assert(step.codepoint == RENDER_TEXT_REPLACEMENT_CODEPOINT && step.bytes == 1 && !step.valid);
	char[2] truncated2 = { (char)0xC3, (char)0x28 };
	step = render_utf8_next((String)&truncated2, 0);
	assert(step.codepoint == RENDER_TEXT_REPLACEMENT_CODEPOINT && step.bytes == 1 && !step.valid);
	step = render_utf8_next((String)&truncated2, 1);
	assert(step.codepoint == '(' && step.bytes == 1 && step.valid);
	char[2] truncated3 = { (char)0xE2, (char)0x82 };
	step = render_utf8_next((String)&truncated3, 0);
	assert(step.codepoint == RENDER_TEXT_REPLACEMENT_CODEPOINT && step.bytes == 2 && !step.valid);
	char[3] truncated4 = { (char)0xF0, (char)0x9F, (char)0x98 };
	step = render_utf8_next((String)&truncated4, 0);
	assert(step.codepoint == RENDER_TEXT_REPLACEMENT_CODEPOINT && step.bytes == 3 && !step.valid);
}

fn void test_render_text_measure_parity_with_ui_font_metrics_at_dpi_scales()
{
	render_shutdown();
	defer render_shutdown();
	test_support::reset_ui();
	defer test_support::reset_ui();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	RenderFont font = render_font_load({ .atlas_page_size = 256, .max_pages = 4, .max_glyphs = 1024 }, &error);
	assert(font != 0);

	ui::set_dpi(1.0f, 1.0f);
	int px100 = ui::physical_text_px(16.0f);
	assert(px100 == 16);
	ui::set_dpi(1.25f, 1.0f);
	int px125 = ui::physical_text_px(16.0f);
	assert(px125 == 20);
	ui::set_dpi(1.5f, 1.0f);
	int px150 = ui::physical_text_px(16.0f);
	assert(px150 == 24);
	ui::set_dpi(1.25f, 1.25f);
	assert(ui::physical_text_px(16.0f) == 16);

	int[3] px_values = { 16, 20, 24 };
	for (int i = 0; i < 3; i++)
	{
		int px = px_values[i];
		render_text_helpers::RaylibMeasureFont reference;
		assert(render_text_helpers::raylib_measure_font_init(&reference, px));
		defer render_text_helpers::raylib_measure_font_destroy(&reference);
		assert(render_text_helpers::render_measure_matches(font, &reference, "Hello, world!"));
		assert(render_text_helpers::render_measure_matches(font, &reference, "AVWaTo iIl1|"));
		assert(render_text_helpers::render_measure_matches(font, &reference, "éñü"));
		assert(render_text_helpers::render_measure_matches(font, &reference, "line one\nline two"));
		assert(render_text_helpers::render_measure_matches(font, &reference, "missing 中?"));
		assert(render_text_helpers::render_measure_matches(font, &reference, "e\u0301"));
		assert(render_text_helpers::render_measure_matches(font, &reference, "e\u0301x"));
		assert(render_text_helpers::render_measure_matches(font, &reference, "😀?"));
	}
	float[3] scales    = { 1.0f, 1.25f, 1.5f };
	int[3] expected_px = { 16, 20, 24 };
	for (int i = 0; i < 3; i++)
	{
		ui::set_dpi(scales[i], 1.0f);
		assert(ui::physical_text_px(16.0f) == expected_px[i]);
		render_text_helpers::RaylibMeasureFont reference;
		assert(render_text_helpers::raylib_measure_font_init(&reference, expected_px[i]));
		assert(render_text_helpers::render_logical_measure_matches(
			font,
			&reference,
			"Hello, world!",
			16.0f,
			scales[i]
		));
		assert(render_text_helpers::render_logical_measure_matches(font, &reference, "AVWaTo iIl1|", 16.0f, scales[i]));
		assert(render_text_helpers::render_logical_measure_matches(
			font,
			&reference,
			"line one\nline two",
			16.0f,
			scales[i]
		));
		assert(render_text_helpers::render_logical_measure_matches(font, &reference, "e\u0301x", 16.0f, scales[i]));
		float physical_width;
		float physical_height;
		float logical_width;
		float logical_height;
		assert(render_font_measure(font, expected_px[i], "Hello, world!", &physical_width, &physical_height, &error));
		assert(render_font_measure_scaled(
			font,
			expected_px[i],
			1.0f / scales[i],
			"Hello, world!",
			&logical_width,
			&logical_height,
			&error
		));
		assert(math::abs(logical_width * scales[i] - physical_width) < 0.001f);
		float ui_width;
		float ui_height;
		assert(render_text_helpers::raylib_ui_measure_logical(
			&reference,
			"Hello, world!",
			16.0f,
			&ui_width,
			&ui_height
		));
		assert(math::abs(ui_width - logical_width) < 0.001f);
		if (scales[i] > 1.0f)
		{
			assert(math::abs(ui_width - physical_width) > 0.01f);
		}
		else
		{
			assert(math::abs(ui_width - physical_width) < 0.001f);
		}
		render_text_helpers::raylib_measure_font_destroy(&reference);
	}
	assert(render_font_destroy(font));
}

fn void test_render_text_measure_empty_lines_and_scaled_errors()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	RenderFont font = render_font_load({ .atlas_page_size = 256, .max_pages = 2, .max_glyphs = 512 }, &error);
	assert(font != 0);

	float width  = 123.0f;
	float height = 456.0f;
	assert(render_font_measure(font, 16, "", &width, &height, &error));
	assert(width == 0.0f && height == 0.0f);
	RenderError null_error;
	assert(render_font_measure(font, 16, "A", null, null, &null_error));
	assert(render_font_measure(font, 16, "AB", &width, &height, &error));
	assert(width > 0.0f && height == 16.0f);
	float width_scaled;
	float height_scaled;
	assert(render_font_measure_scaled(font, 16, 2.0f, "AB", &width_scaled, &height_scaled, &error));
	assert(width_scaled == width * 2.0f && height_scaled == 32.0f);
	float newline_height;
	assert(render_font_measure(font, 16, "A\nB", &width, &newline_height, &error));
	assert(newline_height == 16.0f + (16.0f + 2.0f));
	assert(render_font_measure_scaled(font, 16, 2.0f, "A\nB", &width_scaled, &height_scaled, &error));
	assert(height_scaled == 32.0f + (32.0f + 2.0f));
	float multi_width;
	float multi_height;
	assert(render_font_measure(font, 16, "long line\nx", &multi_width, &multi_height, &error));
	float long_line_width;
	assert(render_font_measure(font, 16, "long line", &long_line_width, &height, &error));
	assert(multi_width == long_line_width);
	assert(multi_width > width);

	float default_width;
	float default_height;
	float explicit_width;
	float explicit_height;
	assert(render_font_measure(font, 0, "A", &default_width, &default_height, &error));
	assert(render_font_measure(font, 16, "A", &explicit_width, &explicit_height, &error));
	assert(default_width == explicit_width && default_height == explicit_height);
	assert(!render_font_measure(font, -1, "A", &width, &height, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_font_measure(12345, 16, "A", &width, &height, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	float scale_zero_width;
	float scale_zero_height;
	float scale_one_width;
	float scale_one_height;
	assert(render_font_measure_scaled(font, 16, 0.0f, "AB", &scale_zero_width, &scale_zero_height, &error));
	assert(render_font_measure_scaled(font, 16, 1.0f, "AB", &scale_one_width, &scale_one_height, &error));
	assert(scale_zero_width == scale_one_width && scale_zero_height == scale_one_height);
	assert(!render_font_measure_scaled(font, 16, -1.0f, "A", &width, &height, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	RenderFontDiagnostics diag;
	assert(render_font_get_diagnostics(font, &diag));
	assert(diag.measure_calls >= 6);
	assert(render_font_destroy(font));
}

fn void test_render_text_selectable_seam_measure_contract()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	RenderFont font = render_font_load({ .atlas_page_size = 128, .max_pages = 2, .max_glyphs = 256 }, &error);
	assert(font != 0);
	test_support::reset_ui();
	defer test_support::reset_ui();
	float[3] scales = { 1.0f, 1.25f, 1.5f };
	for (int i = 0; i < 3; i++)
	{
		ui::set_dpi(scales[i], 1.0f);
		int px = ui::physical_text_px(16.0f);
		render_text_helpers::RaylibMeasureFont reference;
		assert(render_text_helpers::raylib_measure_font_init(&reference, px));
		@pool()
		{
			render_text_helpers::RenderTextUiMeasureContext ctx = { .font = font, .render_scale = scales[i] };
			ui::SelectableTextLayout layout;
			ui::selectable_text_layout_init(
				&layout,
				tmem,
				{ .ctx = &ctx, .measure = &render_text_helpers::render_text_ui_measure_cb },
				300.0f,
				16.0f,
				1.25f,
				0.0f,
				false
			);
			defer ui::selectable_text_layout_destroy(&layout);
			ui::SelectableTextStyle style = { .fg = { 255, 255, 255, 255 }, .size = 16.0f };
			ui::SelectableTextRun run     = { .text = "Hello seam", .style = style };
			ui::SelectableTextRun[1] runs = { run };
			ui::selectable_text_layout_add_line(&layout, 0.0f, 0.0f, runs[0:1]);
			assert(layout.lines.len() == 1 && layout.segments.len() == 1);
			float expected_width;
			float expected_height;
			assert(render_text_helpers::raylib_ui_measure_logical(
				&reference,
				"Hello seam",
				16.0f,
				&expected_width,
				&expected_height
			));
			ui::SelectableTextSegment segment = layout.segments.get(0);
			assert(math::abs(segment.width - expected_width) < 0.01f);
			float physical_width;
			float physical_height;
			assert(render_font_measure(font, px, "Hello seam", &physical_width, &physical_height, &error));
			assert(math::abs(physical_width / scales[i] - expected_width) < 0.01f);
			if (scales[i] > 1.0f) assert(math::abs(physical_width - expected_width) > 0.01f);
			float caret_x = ui::selectable_text_line_x_for_offset(&layout, 0, layout.lines.get(0).end);
			assert(math::abs(caret_x - expected_width) < 0.01f);
		};
		render_text_helpers::raylib_measure_font_destroy(&reference);
	}
	assert(render_font_destroy(font));
}