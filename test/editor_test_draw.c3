module yun::editor @test;

import std::math;
import yun::lsp;
import yun::test_support;
import yun::text;

fn void test_placeholder_bar_width()
{
	assert(placeholder_bar_width(0, 400.0f, 8.0f) == 256.0f);
	assert(placeholder_bar_width(1, 400.0f, 8.0f) == 160.0f);
	assert(placeholder_bar_width(3, 400.0f, 8.0f) == 96.0f);
	assert(placeholder_bar_width(0, 100.0f, 8.0f) == 96.0f);
	assert(placeholder_bar_width(0, 8.0f, 8.0f) == 8.0f);
}

fn void test_gutter_and_text_rects()
{
	EditorMetrics metrics = { .char_width = 8.0f, .line_height = 16.0f, .padding_x = 8.0f, .padding_y = 6.0f };
	Rect card             = { .x = 10.0f, .y = 20.0f, .width = 240.0f, .height = 160.0f };
	Rect gutter           = gutter_rect(card, metrics, 9);
	Rect text             = text_rect(card, metrics, 9);
	assert(gutter.x == 18.0f && gutter.y == 60.0f);
	assert(gutter.width == 20.0f);
	assert(text.x == 38.0f);
	assert(text.width == 204.0f);
	assert(gutter_rect(card, metrics, 100).width == 36.0f);
}

fn void test_current_line_rect()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "a\nb\nc");
		EditorMetrics metrics = { .char_width = 8.0f, .line_height = 16.0f, .padding_x = 0.0f, .padding_y = 0.0f };
		Rect area             = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f };

		Rect r1 = current_line_rect(&t, area, 0.0f, metrics, t.line_start(1));
		assert(r1.y == 16.0f && r1.height == 16.0f);
		Rect r2 = current_line_rect(&t, area, 10.0f, metrics, t.line_start(2));
		assert(r2.y == 22.0f);
		t.destroy();
	};
}

fn void test_scrollbar_thumb()
{
	Rect area = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f };
	Rect full = scrollbar_thumb(area, 50.0f, 0.0f);
	assert(full.height == 100.0f && full.x == 96.0f);

	Rect top = scrollbar_thumb(area, 400.0f, 0.0f);
	assert(top.height == 25.0f && top.y == 0.0f);

	Rect bottom = scrollbar_thumb(area, 400.0f, 300.0f);
	assert(bottom.y == 75.0f);
}

fn void test_match_rect()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "hello\nworld");
		EditorMetrics metrics = { .char_width = 8.0f, .line_height = 20.0f, .padding_x = 8.0f, .padding_y = 6.0f };
		Rect area             = { .x = 100.0f, .y = 50.0f, .width = 400.0f, .height = 200.0f };

		Rect r = match_rect(&t, area, 0.0f, 0.0f, metrics, 0, 5, lsp::NO_INLAY_HINTS);
		assert(r.x == 100.0f);
		assert(r.y == 50.0f);
		assert(r.width == 40.0f);

		Rect second = match_rect(&t, area, 0.0f, 0.0f, metrics, 6, 11, lsp::NO_INLAY_HINTS);
		assert(second.x == 100.0f);
		assert(second.y == 70.0f);
		assert(second.width == 40.0f);
		t.destroy();
	};
}

fn void test_selection_rect_for_line()
{
	EditorMetrics metrics = { .char_width = 8.0f, .line_height = 20.0f, .padding_x = 0.0f, .padding_y = 0.0f };
	Rect area             = { .x = 100.0f, .y = 50.0f, .width = 400.0f, .height = 200.0f };

	Rect r = selection_rect_for_line(1, 4, 2, area, 0.0f, 0.0f, metrics);
	assert(r.x == 108.0f && r.width == 24.0f);
	assert(r.y == 90.0f && r.height == 20.0f);

	Rect scrolled = selection_rect_for_line(0, 0, 0, area, 0.0f, 10.0f, metrics);
	assert(scrolled.x == 90.0f);
	assert(scrolled.width == metrics.char_width);
}

fn void test_diagnostic_offsets()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "abc\ndef");

		usz start = 0;
		usz end   = 0;

		lsp::LspDiagnostic single = {
			.start_line = 0,
			.start_character = 1,
			.end_line = 0,
			.end_character = 3,
		};
		diagnostic_offsets(&t, single, &start, &end);
		assert(start == 1 && end == 3);

		lsp::LspDiagnostic multiline = {
			.start_line = 0,
			.start_character = 2,
			.end_line = 1,
			.end_character = 1,
		};
		diagnostic_offsets(&t, multiline, &start, &end);
		assert(start == 2 && end == 5);

		lsp::LspDiagnostic reversed = {
			.start_line = 1,
			.start_character = 2,
			.end_line = 0,
			.end_character = 1,
		};
		diagnostic_offsets(&t, reversed, &start, &end);
		assert(start == end);

		t.destroy();
	};
}

fn void test_diagnostic_contains()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "hello world");

		lsp::LspDiagnostic span = {
			.start_line = 0,
			.start_character = 0,
			.end_line = 0,
			.end_character = 5,
		};
		assert(diagnostic_contains(&t, span, 0));
		assert(diagnostic_contains(&t, span, 4));
		assert(!diagnostic_contains(&t, span, 5));

		lsp::LspDiagnostic zero = {
			.start_line = 0,
			.start_character = 2,
			.end_line = 0,
			.end_character = 2,
		};
		assert(diagnostic_contains(&t, zero, 2));
		assert(!diagnostic_contains(&t, zero, 3));

		t.destroy();
	};
}

fn void test_tab_columns()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "\tabc");
		EditorSettings s = settings();
		s.indent_width = 4;
		set_settings(s);

		assert(column_for_offset(&t, 0, t.line_start(0) + 1) == 4);
		assert(column_for_offset(&t, 0, t.line_start(0) + 2) == 5);
		assert(offset_for_column(&t, 0, 4) == t.line_start(0) + 1);
		assert(offset_for_column(&t, 0, 2) == t.line_start(0));
		assert(offset_for_column(&t, 0, 5) == t.line_start(0) + 2);

		t.destroy();
	};
}

fn void test_advance_columns()
{
	String text = "ab\tcd \u00e9";
	usz col     = 0;
	col = advance_columns(text, 0, 2, 4, col);
	assert(col == 2);
	col = advance_columns(text, 2, 3, 4, col);
	assert(col == 6);
	col = advance_columns(text, 3, 5, 4, col);
	assert(col == 8);
	col = advance_columns(text, 5, 6, 4, col);
	assert(col == 9);
	col = advance_columns(text, 6, 8, 4, col);
	assert(col == 10);
}

fn void test_inlay_hint_visual_columns()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "abc");
		EditorMetrics metrics = { .char_width = 10.0f, .line_height = 20.0f };
		lsp::InlayHint[1] hints = {
			{
				.label = ": X",
				.line = 0,
				.character = 1,
				.kind = 1,
			},
		};
		lsp::InlayHint[] slice = hints[0:1];
		usz after_a            = t.line_start(0) + 1;
		assert(visual_column_for_offset(&t, 0, after_a, slice) == 4);
		assert(offset_for_visual_column(&t, 0, 4, slice) == after_a);
		assert(offset_for_visual_column(&t, 0, 4, slice) == after_a);
		assert(offset_for_visual_column(&t, 0, 1, slice) == after_a);
		assert(column_for_offset(&t, 0, t.length()) == 3);
		t.destroy();
	};
}

fn void test_inlay_hint_hides_binding_colon()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "x := foo");
		lsp::InlayHint[1] hints = {
			{ .label = ": T", .line = 0, .character = 1, .kind = 1 },
		};
		lsp::InlayHint[] slice = hints[0:1];
		assert(visual_column_for_offset(&t, 0, 3, slice) == 5);
		assert(visual_column_for_offset(&t, 0, 5, slice) == 7);
		assert(offset_for_visual_column(&t, 0, 5, slice) == 3);
		assert(offset_for_visual_column(&t, 0, 7, slice) == 5);
		t.destroy();
	};
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "$io :: init.io");
		lsp::InlayHint[1] hints = {
			{ .label = ": Io", .line = 0, .character = 3, .kind = 1 },
		};
		lsp::InlayHint[] slice = hints[0:1];
		assert(visual_column_for_offset(&t, 0, 5, slice) == 8);
		assert(offset_for_visual_column(&t, 0, 8, slice) == 5);
		t.destroy();
	};
}

fn void test_highlight_size_limit()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	EditorSettings es = settings();
	es.highlight_max_mb = 1;
	set_settings(es);

	PieceTable small;
	small.init_from_buffer(mem, "fn int main() { return 0; }\n");
	assert(highlight_allowed(&small));
	small.total = 2u * 1024u * 1024u;
	assert(!highlight_allowed(&small));
	small.destroy();

	es.highlight_max_mb = 0;
	set_settings(es);
	PieceTable unlimited;
	unlimited.init_from_buffer(mem, "x");
	unlimited.total = 64u * 1024u * 1024u;
	assert(highlight_allowed(&unlimited));
	unlimited.destroy();
}