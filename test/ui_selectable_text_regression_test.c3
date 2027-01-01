module yun::ui @test;

import yun::test_support;
import yun::ui_test_helpers;

fn void test_selectable_wrap_preserves_whitespace_and_monotonic_ranges()
{
	@pool()
	{
		SelectableTextLayout layout;
		ui_test_helpers::build_text_layout(&layout, "   indented word", 60.0f, true);
		defer selectable_text_layout_destroy(&layout);
		assert(selectable_text_layout_text(&layout).compare_to("   indented word") == 0);
		assert(layout.lines.len() > 1);
		SelectableTextLine first = layout.lines.get(0);
		assert(first.start == 0 && first.end >= 3);
		SelectableTextSegment seg0 = layout.segments.get(0);
		assert(seg0.start == 0 && seg0.len >= 3);
		SelectableTextState state;
		selectable_text_state_clear(&state);
		selectable_text_state_select_all(&state, &layout);
		assert(selectable_text_copy_selection(&layout, &state, tmem).compare_to("   indented word") == 0);

		ui_test_helpers::build_text_layout(&layout, "   \nok", 200.0f, true);
		assert(selectable_text_layout_text(&layout).compare_to("   \nok") == 0);
		assert(layout.lines.len() == 2);
		SelectableTextLine blank = layout.lines.get(0);
		assert(blank.start == 0 && blank.end == 3 && blank.width > 0.0f);
		SelectableTextLine next = layout.lines.get(1);
		assert(next.start == 4 && next.end == 6);
		assert(next.start >= blank.end);

		ui_test_helpers::build_text_layout(&layout, "alpha     beta", 36.0f, true);
		assert(selectable_text_layout_text(&layout).compare_to("alpha     beta") == 0);
		assert(layout.lines.len() > 1);
		usz prev_end = 0;
		for (sz i = 0; i < layout.lines.len(); i++)
		{
			SelectableTextLine line = layout.lines.get(i);
			assert(line.start <= line.end);
			if (i > 0) assert(line.start >= prev_end);
			prev_end = line.end;
			float prev_x   = -1.0f;
			usz prev_start =  0;
			for (usz s = 0; s < line.segment_count; s++)
			{
				SelectableTextSegment seg = layout.segments.get((sz)(line.first_segment + s));
				if (s > 0)
				{
					assert(seg.start >= prev_start);
					assert(seg.x >= prev_x);
				}
				prev_x = seg.x;
				prev_start = seg.start;
			}
		}
		selectable_text_state_select_all(&state, &layout);
		assert(selectable_text_copy_selection(&layout, &state, tmem).compare_to("alpha     beta") == 0);

		ui_test_helpers::build_text_layout(&layout, "word     ", 30.0f, true);
		assert(selectable_text_layout_text(&layout).compare_to("word     ") == 0);
		assert(layout.lines.len() >= 2);
		usz last_end = 0;
		for (sz i = 0; i < layout.lines.len(); i++)
		{
			SelectableTextLine line = layout.lines.get(i);
			assert(line.start <= line.end);
			assert(line.start >= last_end);
			if (line.segment_count == 0) assert(line.start >= 5);
			last_end = line.end;
		}
		selectable_text_state_select_all(&state, &layout);
		assert(selectable_text_copy_selection(&layout, &state, tmem).compare_to("word     ") == 0);
	};
}

fn void test_selectable_up_down_selection_and_empty_and_unicode()
{
	@pool()
	{
		SelectableTextLayout layout;
		ui_test_helpers::build_text_layout(&layout, "one\ntwo\nthree", 200.0f, false);
		defer selectable_text_layout_destroy(&layout);
		SelectableTextState state;
		selectable_text_state_clear(&state);
		selectable_text_state_set(&state, &layout, 1, 6);
		selectable_text_state_move(&state, &layout, TextCaretMove.UP, false);
		assert(state.selection.anchor == 1 && state.selection.focus == 1);
		selectable_text_state_set(&state, &layout, 2, 7);
		selectable_text_state_move(&state, &layout, TextCaretMove.DOWN, false);
		assert(state.selection.anchor == 7 && state.selection.focus == 7);
		selectable_text_state_set(&state, &layout, 0, 2);
		selectable_text_state_move(&state, &layout, TextCaretMove.UP, false);
		assert(state.selection.anchor == 0 && state.selection.focus == 2);
		selectable_text_state_set(&state, &layout, 8, 12);
		selectable_text_state_move(&state, &layout, TextCaretMove.DOWN, false);
		assert(state.selection.anchor == 8 && state.selection.focus == 12);

		SelectableTextLayout empty;
		ui_test_helpers::build_text_layout(&empty, "", 80.0f, true);
		defer selectable_text_layout_destroy(&empty);
		assert(empty.lines.len() == 1);
		SelectableTextLine empty_line = empty.lines.get(0);
		assert(empty_line.start == 0 && empty_line.end == 0);
		assert(selectable_text_offset_at(&empty, 20.0f, 20.0f) == 0);
		float y = 0.0f;
		float h = 0.0f;
		assert(selectable_text_x_for_offset(&empty, 0, &y, &h) == 0.0f);
		selectable_text_state_select_all(&state, &empty);
		assert(!selectable_text_state_has_selection(&state, &empty));
		assert(selectable_text_copy_selection(&empty, &state, tmem).len == 0);

		String unicode = "a\xF0\x9F\x98\x80 e\xCC\x81";
		assert(text_utf8_next(unicode, 0) == 1);
		assert(text_utf8_next(unicode, 1) == 5);
		assert(text_utf8_prev(unicode, 5) == 1);
		usz start = 0;
		usz end   = 0;
		assert(text_word_bounds(unicode, 2, &start, &end));
		assert(start == 0 && end == 5);
		assert(text_word_bounds(unicode, 7, &start, &end));
		assert(start == 6 && end == 9);
		SelectableTextLayout glyphs;
		ui_test_helpers::build_text_layout(&glyphs, unicode, 200.0f, true);
		defer selectable_text_layout_destroy(&glyphs);
		assert(selectable_text_offset_at(&glyphs, 2.0f, 1.0f) == 0);
		assert(selectable_text_offset_at(&glyphs, 9.0f, 1.0f) == 5);
		assert(selectable_text_offset_at(&glyphs, 13.0f, 1.0f) == 5);
		selectable_text_state_set(&state, &glyphs, 0, (usz)glyphs.buffer.len());
		assert(selectable_text_copy_selection(&glyphs, &state, tmem).compare_to(unicode) == 0);

		SelectableTextMetrics no_metrics = { .ctx = null, .measure = null };
		SelectableTextLayout fallback;
		selectable_text_layout_init(&fallback, tmem, no_metrics, 200.0f, 10.0f, 1.25f, 0.0f, false);
		defer selectable_text_layout_destroy(&fallback);
		SelectableTextRun[1] raw_runs = {
			{ .text = "\x1b[31mabcdef\x1b[0m", .style = ui_test_helpers::test_style(10.0f) },
		};
		selectable_text_layout_build_runs(&fallback, raw_runs[0:1]);
		assert(selectable_text_layout_text(&fallback).compare_to("abcdef") == 0);
		assert(fallback.segments.get(0).width > 0.0f);
	};
}

fn void test_selectable_clipboard_fallback_and_prewrapped_sanitize()
{
	@pool()
	{
		defer reset();
		SelectableTextLayout layout;
		ui_test_helpers::build_text_layout(&layout, "\x1b[31mred\x1b[0m\x07\tok", 400.0f, false);
		defer selectable_text_layout_destroy(&layout);
		assert(selectable_text_layout_text(&layout).compare_to("red    ok") == 0);
		SelectableTextState state;
		selectable_text_state_clear(&state);
		selectable_text_state_select_all(&state, &layout);
		assert(selectable_text_copy_to_clipboard(&layout, &state));
		assert(clipboard_read_text(tmem).compare_to("red    ok") == 0);

		SelectableTextLayout lines;
		selectable_text_layout_init(&lines, tmem, ui_test_helpers::fixed_metrics(), 400.0f, 10.0f, 1.25f, 0.0f, false);
		defer selectable_text_layout_destroy(&lines);
		SelectableTextRun[1] raw = {
			{ .text = "\x1b[31mstyled\x1b[0m\x07", .style = ui_test_helpers::test_style(10.0f) },
		};
		selectable_text_layout_add_line(&lines, 0.0f, 12.5f, raw[0:1]);
		assert(selectable_text_layout_text(&lines).compare_to("styled") == 0);
		selectable_text_state_clear(&state);
		selectable_text_state_select_all(&state, &lines);
		assert(selectable_text_copy_selection(&lines, &state, tmem).compare_to("styled") == 0);
		selectable_text_state_clear_selection(&state);
		assert(!selectable_text_copy_to_clipboard(&lines, &state));
		clipboard_reset();
		assert(clipboard_read_text(tmem).len == 0);
	};
}