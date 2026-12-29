module yun::editor @test;

import raylib6::rl;
import std::math;
import yun::lsp;
import yun::text;

fn void test_visible_lines()
{
	VisibleRange r = visible_lines(100, 0.0f, 160.0f, 16.0f);
	assert(r.first == 0);
	assert(r.last == 11);

	VisibleRange scrolled = visible_lines(100, 160.0f, 160.0f, 16.0f);
	assert(scrolled.first == 10);
	assert(scrolled.last == 21);

	VisibleRange clamped = visible_lines(5, 0.0f, 160.0f, 16.0f);
	assert(clamped.first == 0);
	assert(clamped.last == 5);

	VisibleRange empty = visible_lines(0, 0.0f, 160.0f, 16.0f);
	assert(empty.first == 0 && empty.last == 0);
}

fn void test_line_text_and_length()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "ab\ncde\nf");
		assert(t.line_count() == 3);
		assert(line_length_bytes(&t, 0) == 2);
		assert(line_length_bytes(&t, 1) == 3);
		assert(line_length_bytes(&t, 2) == 1);
		assert(line_text(&t, 1, tmem).compare_to("cde") == 0);
		t.destroy();
	};
}

fn void test_columns_and_points()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "aé\nxy");
		EditorMetrics metrics = { .char_width = 10.0f, .line_height = 20.0f, .padding_x = 5.0f, .padding_y = 5.0f };

		usz end0 = t.line_start(0) + line_length_bytes(&t, 0);
		assert(column_for_offset(&t, 0, end0) == 2);
		assert(x_for_column(2, metrics) == 25.0f);

		usz off = offset_for_point(
			&t,
			x_for_column(1, metrics),
			line_y(1, 0.0f, metrics),
			0.0f,
			0.0f,
			metrics,
			lsp::NO_INLAY_HINTS
		);
		assert(off == t.line_start(1) + 1);

		usz clamped = offset_for_point(
			&t,
			x_for_column(50, metrics),
			line_y(1, 0.0f, metrics),
			0.0f,
			0.0f,
			metrics,
			lsp::NO_INLAY_HINTS
		);
		assert(clamped == t.line_start(1) + line_length_bytes(&t, 1));
		t.destroy();
	};
}

fn void test_line_top_y_matches_current_line_rect()
{
	@pool()
	{
		EditorMetrics metrics = { .char_width = 8.0f, .line_height = 16.0f, .padding_x = 8.0f, .padding_y = 6.0f };
		Rect card             = { .x = 10.0f, .y = 20.0f, .width = 240.0f, .height = 160.0f };
		Rect text             = text_rect(card, metrics, 3);
		PieceTable t;
		t.init_from_buffer(tmem, "one\ntwo\nthree");
		usz cursor   = t.line_start(1);
		Rect current = current_line_rect(&t, text, 12.0f, metrics, cursor);
		assert(line_top_y(1, 12.0f, metrics) == metrics.line_height - 12.0f);
		assert(current.y == text.y + metrics.line_height - 12.0f);
		assert(text.y + line_top_y(1, 12.0f, metrics) == current.y);
		t.destroy();
	};
}

fn void test_inner_rect()
{
	EditorMetrics metrics = { .char_width = 8.0f, .line_height = 16.0f, .padding_x = 8.0f, .padding_y = 6.0f };
	Rect card             = { .x = 10.0f, .y = 20.0f, .width = 240.0f, .height = 160.0f };
	Rect inner            = inner_rect(card, metrics);
	assert(inner.x == 18.0f);
	assert(inner.y == 60.0f);
	assert(inner.width == 224.0f);
	assert(inner.height == 114.0f);
}

fn void test_caret_rect_and_scroll()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "ab\ncdef");
		EditorMetrics metrics = { .char_width = 8.0f, .line_height = 16.0f, .padding_x = 0.0f, .padding_y = 0.0f };
		Rect area             = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 50.0f };

		usz cursor = 5;
		Rect caret = caret_rect(&t, area, 0.0f, 0.0f, metrics, cursor, lsp::NO_INLAY_HINTS);
		assert(caret.x == 26.0f && caret.y == 36.0f);
		assert(caret.height == 16.0f);
		t.destroy();
	};
}

fn void test_scroll_to_reveal()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "0\n1\n2\n3\n4\n5\n6\n7\n8\n9\n10\n11\n12\n13\n14\n15\n16\n17\n18\n19");
		EditorMetrics metrics = { .char_width = 8.0f, .line_height = 16.0f, .padding_x = 0.0f, .padding_y = 0.0f };
		usz cursor            = t.line_start(10);
		// one line of scroll margin keeps context below the cursor (92 = 176 - 100 + 16)
		assert(scroll_to_reveal(&t, metrics, 100.0f, cursor, 0.0f) == 92.0f);
		assert(scroll_to_reveal(&t, metrics, 100.0f, cursor, 76.0f) == 92.0f);
		assert(scroll_to_reveal(&t, metrics, 100.0f, 0, 100.0f) == 0.0f);
		t.destroy();
	};
}

fn void test_world_rect_to_screen()
{
	RLCamera2D camera = { .offset = { 0.0f, 0.0f }, .target = { 0.0f, 0.0f }, .rotation = 0.0f, .zoom = 1.0f };
	Rect area         = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 50.0f };
	Rect screen       = world_rect_to_screen(area, camera);
	assert(math::is_approx(screen.x, 10.0f, 0.001f));
	assert(math::is_approx(screen.y, 20.0f, 0.001f));
	assert(math::is_approx(screen.width, 100.0f, 0.001f));
	assert(math::is_approx(screen.height, 50.0f, 0.001f));

	RLCamera2D shifted_camera = {
		.offset = { 100.0f, 100.0f },
		.target = { 0.0f, 0.0f },
		.rotation = 0.0f,
		.zoom = 1.0f,
	};
	Rect shifted = world_rect_to_screen(area, shifted_camera);
	assert(math::is_approx(shifted.x, 110.0f, 0.001f));
	assert(math::is_approx(shifted.y, 120.0f, 0.001f));
}

fn void test_max_scroll()
{
	EditorMetrics metrics = { .char_width = 8.0f, .line_height = 16.0f, .padding_x = 8.0f, .padding_y = 6.0f };
	assert(max_scroll(10, metrics, 100.0f) == 72.0f);
	assert(max_scroll(1, metrics, 200.0f) == 0.0f);
}

fn void test_gutter_and_content_width()
{
	EditorMetrics metrics = { .char_width = 8.0f, .line_height = 16.0f, .padding_x = 4.0f, .padding_y = 4.0f };
	assert(gutter_width(9, metrics) == 18.0f);
	assert(gutter_width(10, metrics) == 26.0f);
	assert(gutter_width(100, metrics) == 34.0f);

	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "ab\ncdef");
		VisibleRange range = { .first = 0, .last = 2 };
		assert(max_line_columns(&t, range) == 4);
		assert(content_width(&t, range, metrics) == 36.0f);
		t.destroy();
	};
}

fn void test_scroll_x_to_reveal()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "abcdefghij");
		EditorMetrics metrics = { .char_width = 8.0f, .line_height = 16.0f, .padding_x = 0.0f, .padding_y = 0.0f };

		assert(scroll_x_to_reveal(&t, metrics, 40.0f, 0, 0.0f, lsp::NO_INLAY_HINTS) == 0.0f);
		assert(scroll_x_to_reveal(&t, metrics, 40.0f, 9, 0.0f, lsp::NO_INLAY_HINTS) == 72.0f);
		t.destroy();
	};
}

fn void test_selection_range()
{
	usz start = 9;
	usz end   = 9;

	selection_range(2, 5, &start, &end);
	assert(start == 2 && end == 5);

	selection_range(5, 2, &start, &end);
	assert(start == 2 && end == 5);

	selection_range(4, 4, &start, &end);
	assert(start == 4 && end == 4);

	assert(has_selection(1, 3));
	assert(!has_selection(3, 3));
}

fn void test_cursor_page()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "a\nb\nc\nd\ne");

		usz column = 0;
		usz offset = cursor_page(&t, 0, 2, 0, &column);
		assert(offset == 4);
		assert(column == 0);

		offset = cursor_page(&t, 4, -2, 0, &column);
		assert(offset == 0);

		offset = cursor_page(&t, 0, 50, 0, &column);
		assert(offset == 8);

		offset = cursor_page(&t, 8, -50, 0, &column);
		assert(offset == 0);
		t.destroy();
	};
}

fn void test_word_range()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "hello world");

		usz start = 0;
		usz end   = 0;
		word_range(&t, 2, &start, &end);
		assert(start == 0 && end == 5);

		word_range(&t, 7, &start, &end);
		assert(start == 6 && end == 11);

		word_range(&t, 11, &start, &end);
		assert(start == 6 && end == 11);

		PieceTable empty;
		empty.init_from_buffer(tmem, "");
		word_range(&empty, 0, &start, &end);
		assert(start == 0 && end == 0);
		empty.destroy();
		t.destroy();
	};
}

fn void test_smart_home()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "    foo\nbar\n\n  baz");
		usz line = t.line_of(5);
		assert(smart_home(&t, 7) == 4);
		assert(smart_home(&t, 4) == 0);
		assert(smart_home(&t, 0) == 4);
		assert(smart_home(&t, t.line_start(1)) == t.line_start(1));
		assert(smart_home(&t, t.line_start(1) + 2) == t.line_start(1));
		assert(smart_home(&t, t.line_start(2)) == t.line_start(2));
		usz baz_line = t.line_start(3);
		assert(smart_home(&t, baz_line + 5) == baz_line + 2);
		assert(smart_home(&t, baz_line + 2) == baz_line);
		(void)line;
		t.destroy();
	};
}

fn void test_smart_home_whitespace_only_lines()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "    \n\t\n    foo\n");
		usz line0 = t.line_start(0);
		assert(smart_home(&t, line0) == line0);
		assert(smart_home(&t, line0 + 2) == line0);
		assert(smart_home(&t, line0 + 4) == line0);
		usz line1 = t.line_start(1);
		assert(smart_home(&t, line1) == line1);
		assert(smart_home(&t, line1 + 1) == line1);
		usz line2 = t.line_start(2);
		assert(smart_home(&t, line2 + 6) == line2 + 4);
		assert(smart_home(&t, line2 + 4) == line2);
		assert(smart_home(&t, line2) == line2 + 4);
		usz line3 = t.line_start(3);
		assert(smart_home(&t, line3) == line3);
		assert(cursor_end(&t, line0 + 2) == line0 + 4);
		assert(cursor_end(&t, line1) == line1 + 1);
		assert(cursor_end(&t, line2) == line2 + 7);
		t.destroy();
	};
}