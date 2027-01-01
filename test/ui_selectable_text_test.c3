module yun::ui @test;

import raylib6::rl;
import std::math;
import std::math::geometry;
import std::math::vector;
import yun::input;
import yun::test_support;
import yun::ui_test_helpers;

fn void test_text_selection_utf8_navigation_and_sanitize()
{
	@pool()
	{
		String text = "h\xC3\xA9llo w\xC3\xB6rld\nsecond";
		assert(text_utf8_next(text, 0) == 1);
		assert(text_utf8_next(text, 1) == 3);
		assert(text_utf8_prev(text, 3) == 1);
		assert(text_utf8_prev(text, 1) == 0);
		assert(text_utf8_align(text, 2) == 1);
		assert(text_utf8_align(text, text.len) == text.len);
		usz start = 0;
		usz end   = 0;
		assert(text_word_bounds(text, 9, &start, &end));
		assert(start == 7 && end == 13);
		assert(text[7:end - start].compare_to("w\xC3\xB6rld") == 0);
		assert(text_word_bounds(text, 13, &start, &end));
		assert(start == 7 && end == 13);
		assert(text_word_left(text, 13) == 7);
		assert(text_word_right(text, 7) == 14);
		assert(text_line_start(text, 10) == 0);
		assert(text_line_end(text, 10) == 13);
		assert(text_line_start(text, 15) == 14);
		assert(text_line_end(text, 15) == text.len);
		assert(text_caret_move(text, 13, TextCaretMove.RIGHT) == 14);
		assert(text_caret_move(text, 14, TextCaretMove.LEFT) == 13);
		assert(text_caret_move(text, 10, TextCaretMove.LINE_START) == 0);
		assert(text_caret_move(text, 10, TextCaretMove.LINE_END) == 13);
		assert(text_caret_move(text, 10, TextCaretMove.DOC_START) == 0);
		assert(text_caret_move(text, 10, TextCaretMove.DOC_END) == text.len);

		String raw   = "\x1b[31mred\x1b[0m\tok\r\nline\xE2\x80\x8B";
		String clean = text_plain_sanitize(tmem, raw);
		assert(clean.compare_to("red    ok\nline") == 0);
	};
}

fn void test_selectable_layout_wrap_utf8_hit_map_and_sanitize()
{
	@pool()
	{
		SelectableTextRun run;
		SelectableTextStyle style = ui_test_helpers::test_style(10.0f);
		SelectableTextLayout layout;
		selectable_text_layout_init(&layout, tmem, ui_test_helpers::fixed_metrics(), 66.0f, 10.0f);
		defer selectable_text_layout_destroy(&layout);
		selectable_text_layout_build_runs(&layout, ui_test_helpers::single_run(&run, "alpha beta gamma", style));
		assert(layout.lines.len() == 2);
		SelectableTextLine line0 = layout.lines.get(0);
		SelectableTextLine line1 = layout.lines.get(1);
		assert(line0.start == 0 && line0.end == 11);
		assert(line1.start == 11 && line1.end == 16);
		assert(selectable_text_offset_at(&layout, 0.0f, 1.0f) == 0);
		assert(selectable_text_offset_at(&layout, 6.0f, 1.0f) == 1);
		assert(selectable_text_offset_at(&layout, 36.0f, 1.0f) == 6);
		assert(selectable_text_offset_at(&layout, 60.0f, 1.0f) == 10);
		assert(selectable_text_offset_at(&layout, 0.0f, line1.y + 1.0f) == 11);
		assert(selectable_text_offset_at(&layout, 6.0f, line1.y + 1.0f) == 12);
		float y      = 0.0f;
		float height = 0.0f;
		assert(math::is_approx(selectable_text_x_for_offset(&layout, 6, &y, &height), 36.0f, 0.01f));
		assert(math::is_approx(selectable_text_x_for_offset(&layout, 11, &y, &height), 0.0f, 0.01f));
		assert(math::is_approx(y, line1.y, 0.01f));

		SelectableTextLayout utf8;
		selectable_text_layout_init(&utf8, tmem, ui_test_helpers::fixed_metrics(), 200.0f, 10.0f, 1.25f, 0.0f, false);
		defer selectable_text_layout_destroy(&utf8);
		selectable_text_layout_build_runs(&utf8, ui_test_helpers::single_run(&run, "h\xC3\xA9llo", style));
		assert(selectable_text_offset_at(&utf8, 7.0f, 1.0f) == 1);
		assert(selectable_text_offset_at(&utf8, 11.0f, 1.0f) == 3);
		assert(math::is_approx(selectable_text_x_for_offset(&utf8, 3, &y, &height), 12.0f, 0.01f));

		SelectableTextLayout clean;
		selectable_text_layout_init(&clean, tmem, ui_test_helpers::fixed_metrics(), 400.0f, 10.0f, 1.25f, 0.0f, false);
		defer selectable_text_layout_destroy(&clean);
		selectable_text_layout_build_runs(
			&clean,
			ui_test_helpers::single_run(&run, "\x1b[31mred\x1b[0m\tok\r\nline\xE2\x80\x8B", style)
		);
		assert(selectable_text_layout_text(&clean).compare_to("red    ok\nline") == 0);
		TextSelection all = { .anchor = 0, .focus = (usz)clean.buffer.len() };
		String copied     = selectable_text_selected_text(&clean, all, tmem);
		assert(copied.compare_to("red    ok\nline") == 0);
	};
}

fn void test_selectable_selection_state_moves_and_extract()
{
	@pool()
	{
		SelectableTextRun run;
		SelectableTextStyle style = ui_test_helpers::test_style(10.0f);
		SelectableTextLayout layout;
		selectable_text_layout_init(&layout, tmem, ui_test_helpers::fixed_metrics(), 200.0f, 10.0f, 1.25f, 0.0f, false);
		defer selectable_text_layout_destroy(&layout);
		selectable_text_layout_build_runs(&layout, ui_test_helpers::single_run(&run, "alpha beta\ngamma delta", style));
		SelectableTextState state;
		selectable_text_state_clear(&state);
		selectable_text_state_select_word(&state, &layout, 7);
		usz start = 0;
		usz end   = 0;
		assert(text_selection_bounds(state.selection, &start, &end));
		assert(start == 6
			&& end == 10, "start %d end %d text '%s'", (long)start, (long)end, selectable_text_layout_text(
			&layout
		));
		assert(selectable_text_copy_selection(&layout, &state, tmem).compare_to("beta") == 0);

		selectable_text_state_select_line(&state, &layout, 0);
		assert(text_selection_bounds(state.selection, &start, &end));
		assert(start == 0 && end == 10);
		assert(selectable_text_copy_selection(&layout, &state, tmem).compare_to("alpha beta") == 0);

		selectable_text_state_clear(&state);
		selectable_text_state_set_caret(&state, &layout, 0, false);
		selectable_text_state_move(&state, &layout, TextCaretMove.RIGHT, true);
		assert(state.selection.anchor == 0 && state.selection.focus == 1);
		selectable_text_state_move(&state, &layout, TextCaretMove.WORD_RIGHT, true);
		assert(state.selection.anchor == 0 && state.selection.focus == 6);
		selectable_text_state_move(&state, &layout, TextCaretMove.LINE_END, true);
		assert(state.selection.focus == 10);
		selectable_text_state_select_all(&state, &layout);
		assert(state.selection.anchor == 0 && state.selection.focus == 22);
		assert(selectable_text_copy_selection(&layout, &state, tmem).compare_to("alpha beta\ngamma delta") == 0);

		SelectableTextLayout wrapped;
		selectable_text_layout_init(&wrapped, tmem, ui_test_helpers::fixed_metrics(), 66.0f, 10.0f);
		defer selectable_text_layout_destroy(&wrapped);
		selectable_text_layout_build_runs(&wrapped, ui_test_helpers::single_run(&run, "alpha beta gamma", style));
		assert(wrapped.lines.len() == 2);
		selectable_text_state_clear(&state);
		selectable_text_state_set_caret(&state, &wrapped, 11, false);
		selectable_text_state_move(&state, &wrapped, TextCaretMove.UP, false);
		assert(state.selection.focus == 0 && state.has_preferred_x);
		selectable_text_state_move(&state, &wrapped, TextCaretMove.DOWN, false);
		assert(state.selection.focus == 11);
		selectable_text_state_select_line(&state, &wrapped, 12);
		assert(selectable_text_copy_selection(&wrapped, &state, tmem).compare_to("gamma") == 0);
	};
}

fn void test_selectable_selection_rects_clip_scroll_and_dpi()
{
	@pool()
	{
		SelectableTextRun run;
		SelectableTextStyle style = ui_test_helpers::test_style(10.0f);
		SelectableTextLayout layout;
		selectable_text_layout_init(&layout, tmem, ui_test_helpers::fixed_metrics(), 200.0f, 10.0f, 1.25f, 0.0f, false);
		defer selectable_text_layout_destroy(&layout);
		selectable_text_layout_build_runs(
			&layout,
			ui_test_helpers::single_run(&run, "line one\nline two\nline three", style)
		);
		SelectableTextState state;
		selectable_text_state_clear(&state);
		selectable_text_state_select_all(&state, &layout);
		Rect view = { .x = 100.0f, .y = 50.0f, .width = 120.0f, .height = 30.0f };
		Rect clip = { .x = 105.0f, .y = 55.0f, .width = 60.0f, .height = 20.0f };
		int count = 0;
		for (sz i = 0; i < layout.lines.len(); i++)
		{
			Rect rect;
			if (selectable_text_line_selection_rect(&layout, state.selection, i, view, 5.0f, clip, &rect))
			{
				count++;
				assert(rect.x >= clip.x - 0.01f && rect.y >= clip.y - 0.01f);
				assert(rect.x + rect.width <= clip.x + clip.width + 0.01f);
				assert(rect.y + rect.height <= clip.y + clip.height + 0.01f);
			}
		}
		assert(count == 3, "count %d lines %d", (long)count, (long)layout.lines.len());
		Rect nothing;
		SelectableTextLine last = layout.lines.get(2);
		assert(!selectable_text_line_selection_rect(&layout, state.selection, 2, view, last.y + 20.0f, clip, &nothing));

		float scale1 = 1.0f;
		float scale2 = 2.0f;
		SelectableTextLayout scaled1;
		selectable_text_layout_init(&scaled1, tmem, ui_test_helpers::fixed_metrics(&scale1), 30.0f, 10.0f);
		defer selectable_text_layout_destroy(&scaled1);
		selectable_text_layout_build_runs(&scaled1, ui_test_helpers::single_run(&run, "abcdef", style));
		assert(scaled1.lines.len() == 2);
		assert(selectable_text_offset_at(&scaled1, 10.0f, 1.0f) == 2);

		SelectableTextLayout scaled2;
		selectable_text_layout_init(&scaled2, tmem, ui_test_helpers::fixed_metrics(&scale2), 30.0f, 10.0f);
		defer selectable_text_layout_destroy(&scaled2);
		selectable_text_layout_build_runs(&scaled2, ui_test_helpers::single_run(&run, "abcdef", style));
		assert(scaled2.lines.len() == 3);
		assert(selectable_text_offset_at(&scaled2, 10.0f, 1.0f) == 1);
	};
}

fn void test_selectable_interaction_drag_double_click_and_shift()
{
	@pool()
	{
		defer interaction_reset();
		SelectableTextRun run;
		SelectableTextStyle style = ui_test_helpers::test_style(10.0f);
		SelectableTextLayout layout;
		selectable_text_layout_init(&layout, tmem, ui_test_helpers::fixed_metrics(), 300.0f, 10.0f, 1.25f, 0.0f, false);
		defer selectable_text_layout_destroy(&layout);
		selectable_text_layout_build_runs(&layout, ui_test_helpers::single_run(&run, "alpha beta gamma", style));
		SelectableTextState state;
		selectable_text_state_clear(&state);
		WidgetId id = interaction_widget_id((uint)InteractionLayer.PANEL, 77);
		Rect bounds = { .x = 20.0f, .y = 30.0f, .width = 200.0f, .height = 12.5f };
		Vec2 start  = { bounds.x + 36.0f, bounds.y + 5.0f };
		Vec2 end    = { bounds.x + 60.0f, bounds.y + 5.0f };
		interaction_begin_frame(ui_test_helpers::pointer_frame(start, true, true, false, 1.0));
		SelectableTextPointerResult result = selectable_text_pointer_update(&state, &layout, id, bounds, 0.0f, 1.0);
		assert(result.handled && result.started_drag);
		assert(state.dragging && state.selection.anchor == 6 && state.selection.focus == 6);
		assert(interaction_pointer_captured_by(id));

		interaction_begin_frame(ui_test_helpers::pointer_frame(end, true, false, false, 1.1));
		result = selectable_text_pointer_update(&state, &layout, id, bounds, 0.0f, 1.1);
		assert(result.handled && result.selection_changed);
		assert(state.selection.anchor == 6 && state.selection.focus == 10);
		assert(selectable_text_copy_selection(&layout, &state, tmem).compare_to("beta") == 0);

		interaction_begin_frame(ui_test_helpers::pointer_frame(end, false, false, true, 1.2));
		result = selectable_text_pointer_update(&state, &layout, id, bounds, 0.0f, 1.2);
		assert(result.handled && !result.clicked && !state.dragging);
		assert(!interaction_pointer_captured_by(id));

		interaction_begin_frame(ui_test_helpers::pointer_frame(end, true, true, false, 2.0));
		result = selectable_text_pointer_update(&state, &layout, id, bounds, 0.0f, 2.0);
		interaction_begin_frame(ui_test_helpers::pointer_frame(end, false, false, true, 2.1));
		result = selectable_text_pointer_update(&state, &layout, id, bounds, 0.0f, 2.1);
		assert(result.clicked && !text_selection_has(state.selection));

		interaction_begin_frame(ui_test_helpers::pointer_frame(start, true, true, false, 3.0));
		selectable_text_pointer_update(&state, &layout, id, bounds, 0.0f, 3.0);
		interaction_begin_frame(ui_test_helpers::pointer_frame(start, false, false, true, 3.1));
		selectable_text_pointer_update(&state, &layout, id, bounds, 0.0f, 3.1);
		interaction_begin_frame(ui_test_helpers::pointer_frame(start, true, true, false, 3.2));
		selectable_text_pointer_update(&state, &layout, id, bounds, 0.0f, 3.2);
		interaction_begin_frame(ui_test_helpers::pointer_frame(start, false, false, true, 3.3));
		selectable_text_pointer_update(&state, &layout, id, bounds, 0.0f, 3.3);
		assert(selectable_text_copy_selection(&layout, &state, tmem).compare_to("beta") == 0);

		interaction_begin_frame(ui_test_helpers::pointer_frame(start, true, true, false, 3.4));
		selectable_text_pointer_update(&state, &layout, id, bounds, 0.0f, 3.4);
		interaction_begin_frame(ui_test_helpers::pointer_frame(start, false, false, true, 3.5));
		selectable_text_pointer_update(&state, &layout, id, bounds, 0.0f, 3.5);
		assert(selectable_text_copy_selection(&layout, &state, tmem).compare_to("alpha beta gamma") == 0);

		selectable_text_state_clear(&state);
		selectable_text_state_set_caret(&state, &layout, 2, false);
		interaction_begin_frame(ui_test_helpers::pointer_frame(start, true, true, false, 5.0, true));
		result = selectable_text_pointer_update(&state, &layout, id, bounds, 0.0f, 5.0);
		assert(result.handled && state.selection.anchor == 2 && state.selection.focus == 6);
		assert(selectable_text_copy_selection(&layout, &state, tmem).compare_to("pha ") == 0);
	};
}

fn void test_selectable_interaction_keyboard_selection_and_copy()
{
	@pool()
	{
		defer input::virtual_activate(false);
		SelectableTextRun run;
		SelectableTextStyle style = ui_test_helpers::test_style(10.0f);
		SelectableTextLayout layout;
		selectable_text_layout_init(&layout, tmem, ui_test_helpers::fixed_metrics(), 300.0f, 10.0f, 1.25f, 0.0f, false);
		defer selectable_text_layout_destroy(&layout);
		selectable_text_layout_build_runs(&layout, ui_test_helpers::single_run(&run, "alpha beta\ngamma", style));
		SelectableTextState state;
		selectable_text_state_clear(&state);
		selectable_text_state_set_caret(&state, &layout, 0, false);
		test_support::input_press_key(rl::RLKeyboardKey.RIGHT, false, true);
		SelectableTextKeyResult key = selectable_text_handle_keyboard(&state, &layout, true);
		assert(key.handled && !key.copy);
		assert(state.selection.anchor == 0 && state.selection.focus == 1);
		test_support::input_press_key(rl::RLKeyboardKey.RIGHT, true, true);
		key = selectable_text_handle_keyboard(&state, &layout, true);
		assert(key.handled && state.selection.focus == 6);
		test_support::input_press_key(rl::RLKeyboardKey.END, false, true);
		key = selectable_text_handle_keyboard(&state, &layout, true);
		assert(key.handled
			&& state.selection.focus == 10, "focus %d handled %b", (long)state.selection.focus, key.handled);
		test_support::input_press_key(rl::RLKeyboardKey.A, true, false);
		key = selectable_text_handle_keyboard(&state, &layout, true);
		assert(key.handled && !key.copy);
		assert(selectable_text_copy_selection(&layout, &state, tmem).compare_to("alpha beta\ngamma") == 0);
		test_support::input_press_key(rl::RLKeyboardKey.C, true, false);
		key = selectable_text_handle_keyboard(&state, &layout, true);
		assert(key.handled && key.copy);
		selectable_text_state_clear_selection(&state);
		test_support::input_press_key(rl::RLKeyboardKey.C, true, false);
		key = selectable_text_handle_keyboard(&state, &layout, true);
		assert(!key.handled && !key.copy);
		test_support::input_press_key(rl::RLKeyboardKey.RIGHT, false, false);
		key = selectable_text_handle_keyboard(&state, &layout, false);
		assert(!key.handled);
	};
}