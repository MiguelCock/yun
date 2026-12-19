module yun::editor @test;

import raylib6::rl;
import std::io::file;
import std::io::path;
import std::math;
import yun::card;
import yun::highlight;
import yun::lsp;
import yun::language;
import yun::markdown;
import yun::test_support;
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

fn void test_placeholder_bar_width()
{
	assert(placeholder_bar_width(0, 400.0f, 8.0f) == 256.0f);
	assert(placeholder_bar_width(1, 400.0f, 8.0f) == 160.0f);
	assert(placeholder_bar_width(3, 400.0f, 8.0f) == 96.0f);
	assert(placeholder_bar_width(0, 100.0f, 8.0f) == 96.0f);
	assert(placeholder_bar_width(0, 8.0f, 8.0f) == 8.0f);
}

fn void test_cursor_navigation()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "ab\ncde");
		assert(cursor_prev(&t, 0) == 0);
		assert(cursor_next(&t, 0) == 1);
		assert(cursor_next(&t, 2) == 3);
		assert(cursor_home(&t, 5) == 3);
		assert(cursor_end(&t, 0) == 2);
		assert(cursor_end(&t, 3) == 6);

		usz column = 0;
		assert(cursor_up(&t, 5, 5, &column) == 2);
		assert(column == 2);
		assert(cursor_down(&t, 0, 0, &column) == 3);
		assert(column == 0);
		t.destroy();
	};
}

fn void test_insert_backspace_delete()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "ab\ncde");

		usz cursor = insert_text(&t, 2, "X");
		assert(cursor == 3);
		assert(t.slice(0, t.length(), tmem).compare_to("abX\ncde") == 0);

		cursor = backspace(&t, cursor);
		assert(cursor == 2);
		assert(t.slice(0, t.length(), tmem).compare_to("ab\ncde") == 0);

		cursor = delete_forward(&t, 2);
		assert(cursor == 2);
		assert(t.slice(0, t.length(), tmem).compare_to("abcde") == 0);
		t.destroy();
	};
}

fn void test_utf8_and_cursor()
{
	@pool()
	{
		char[4] encoded;
		int count = utf8_encode(0xE9, &encoded[0]);
		assert(count == 2);
		assert((int)encoded[0] == 0xC3 && (int)encoded[1] == 0xA9);

		PieceTable t;
		t.init_from_buffer(tmem, "aé b");
		assert(t.length() == 5);
		usz cursor = insert_text(&t, 3, (String)encoded[0:count]);
		assert(t.length() == 7);
		cursor = backspace(&t, cursor);
		assert(t.length() == 5);
		assert(t.slice(0, t.length(), tmem).compare_to("aé b") == 0);
		t.destroy();
	};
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

fn void test_ensure_buffer()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "editor-ensure");
		defer test_support::temp_dir_cleanup(&dir);
		Path f = dir.write_text(tmem, "x.txt", "hello");

		FileCard card = { .path = (Path)((String)f).copy(tmem) };
		ensure_buffer(&card, tmem);
		assert(card.buffer != null);
		assert(card.buffer.length() == 5);
		assert(line_text(card.buffer, 0, tmem).compare_to("hello") == 0);

		PieceTable* first = card.buffer;
		ensure_buffer(&card, tmem);
		assert(card.buffer == first);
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

fn void test_effective_rect_and_marker()
{
	FileCard card = { .rect = { .x = 0.0f, .y = 0.0f, .width = 240.0f, .height = 160.0f }, .open = true };
	assert(card.effective_rect().height == 160.0f);
	assert(card.minimize_marker_hit({ 230.0f, 10.0f }, 1.0f, true));

	card.open = false;
	assert(card.effective_rect().height > card::CARD_TITLE_HEIGHT);
	assert(!card.contains({ 50.0f, 100.0f }));
	assert(card.contains({ 50.0f, 10.0f }));
}

fn void test_gutter_and_content_width()
{
	EditorMetrics metrics = { .char_width = 8.0f, .line_height = 16.0f, .padding_x = 4.0f, .padding_y = 4.0f };
	assert(gutter_width(9, metrics) == 10.0f);
	assert(gutter_width(10, metrics) == 18.0f);
	assert(gutter_width(100, metrics) == 26.0f);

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
fn void test_gutter_and_text_rects()
{
	EditorMetrics metrics = { .char_width = 8.0f, .line_height = 16.0f, .padding_x = 8.0f, .padding_y = 6.0f };
	Rect card             = { .x = 10.0f, .y = 20.0f, .width = 240.0f, .height = 160.0f };
	Rect gutter           = gutter_rect(card, metrics, 9);
	Rect text             = text_rect(card, metrics, 9);
	assert(gutter.x == 18.0f && gutter.y == 60.0f);
	assert(gutter.width == 12.0f);
	assert(text.x == 30.0f);
	assert(text.width == 212.0f);
	assert(gutter_rect(card, metrics, 100).width == 28.0f);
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
fn void test_file_changed()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "editor-changed");
		defer test_support::temp_dir_cleanup(&dir);
		Path f = dir.write_text(tmem, "f.txt", "abc");

		FileCard card = { .path = (Path)((String)f).copy(tmem) };
		stamp_file(&card);
		assert(!card.missing);
		assert(!file_changed(&card));

		(void)dir.write_text(tmem, "f.txt", "abcdef");
		assert(file_changed(&card));

		stamp_file(&card);
		assert(!file_changed(&card));
	};
}

fn void test_reload_buffer()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "editor-reload");
		defer test_support::temp_dir_cleanup(&dir);
		Path f = dir.write_text(tmem, "g.txt", "abc");

		FileCard card = { .path = (Path)((String)f).copy(tmem) };
		ensure_buffer(&card, tmem);
		assert(card.buffer.length() == 3);

		usz cursor = card.history.insert(card.buffer, 3, "X", 1.0);
		assert(cursor == 4 && card.buffer.length() == 4);
		card.dirty = true;
		card.cursor = 4;

		assert(reload_buffer(&card, tmem));
		assert(card.buffer.length() == 3);
		assert(line_text(card.buffer, 0, tmem).compare_to("abc") == 0);
		assert(card.history.commands.len() == 0);
		assert(!card.dirty);
		assert(card.cursor == 0);
	};
}

fn void test_reload_buffer_failure_preserves_state()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "editor-reload-fail");
		defer test_support::temp_dir_cleanup(&dir);
		Path f = dir.write_text(tmem, "r.txt", "abc");

		FileCard card = { .path = (Path)((String)f).copy(tmem) };
		ensure_buffer(&card, tmem);
		usz cursor = card.history.insert(card.buffer, 3, "X", 1.0);
		assert(cursor == 4);
		card.dirty = true;
		card.cursor = 4;
		card.selection_anchor = 1;
		card.scroll = 12.0f;
		usz history_memory = card.history.memory;

		if (catch err = file::delete((String)f))
		{
			test_support::fail("test setup: could not remove file before reload failure");
			return;
		}
		assert(!reload_buffer(&card, tmem));
		assert(card.buffer.length() == 4);
		assert(line_text(card.buffer, 0, tmem).compare_to("abcX") == 0);
		assert(card.history.commands.len() == 1);
		assert(card.history.memory == history_memory);
		assert(card.dirty);
		assert(card.cursor == 4);
		assert(card.selection_anchor == 1);
		assert(card.scroll == 12.0f);

		(void)dir.write_text(tmem, "r.txt", "new\ntext");
		assert(reload_buffer(&card, tmem));
		assert(card.buffer.length() == 8);
		assert(line_text(card.buffer, 0, tmem).compare_to("new") == 0);
		assert(card.history.commands.len() == 0);
		assert(!card.dirty);
		assert(card.cursor == 0);
		assert(card.selection_anchor == 0);
		assert(card.scroll == 0.0f);
	};
}
fn void test_min_card_size()
{
	EditorMetrics metrics = { .char_width = 8.0f, .line_height = 16.0f, .padding_x = 8.0f, .padding_y = 6.0f };
	assert(min_card_width(metrics) == 704.0f);
	assert(min_card_height(metrics) == 526.0f);
}

fn void test_resize_handle_at()
{
	RLCamera2D camera = { .offset = { 0.0f, 0.0f }, .target = { 0.0f, 0.0f }, .rotation = 0.0f, .zoom = 1.0f };
	FileCard card     = { .rect = { .x = 0.0f, .y = 0.0f, .width = 200.0f, .height = 100.0f }, .open = true };
	assert(card.resize_handle_at({ 0.0f, 0.0f }, camera) == 0);
	assert(card.resize_handle_at({ 200.0f, 50.0f }, camera) == 3);
	assert(card.resize_handle_at({ 100.0f, 100.0f }, camera) == 5);
	assert(card.resize_handle_at({ 100.0f, 50.0f }, camera) == -1);
	assert(card.resize_handle_at({ 300.0f, 300.0f }, camera) == -1);

	card.open = false;
	assert(card.resize_handle_at({ 0.0f, 0.0f }, camera) == -1);
}

fn void test_resize_from()
{
	FileCard card = { .rect = { .x = 100.0f, .y = 100.0f, .width = 400.0f, .height = 300.0f }, .open = true };
	float min_w   = 200.0f;
	float min_h   = 150.0f;

	card.resize_from(3, { 50.0f, 0.0f }, min_w, min_h);
	assert(card.rect.x == 100.0f && card.rect.width == 450.0f);

	card.resize_from(7, { 50.0f, 0.0f }, min_w, min_h);
	assert(card.rect.x == 150.0f && card.rect.width == 400.0f);

	card.resize_from(5, { 0.0f, 50.0f }, min_w, min_h);
	assert(card.rect.y == 100.0f && card.rect.height == 350.0f);

	card.resize_from(1, { 0.0f, 50.0f }, min_w, min_h);
	assert(card.rect.y == 150.0f && card.rect.height == 300.0f);

	card.resize_from(7, { 10000.0f, 0.0f }, min_w, min_h);
	assert(card.rect.width == min_w);
}
fn void test_title_markers()
{
	FileCard card = { .rect = { .x = 0.0f, .y = 0.0f, .width = 240.0f, .height = 160.0f }, .open = true };
	assert(!card.preview_marker_hit({ 175.0f, 10.0f }, 1.0f, true));
	card.path = (Path)"note.md";
	assert(card.preview_marker_hit({ 175.0f, 10.0f }, 1.0f, true));
	assert(card.maximize_marker_hit({ 200.0f, 10.0f }, 1.0f, true));
	assert(card.minimize_marker_hit({ 225.0f, 10.0f }, 1.0f, true));
	assert(!card.maximize_marker_hit({ 225.0f, 10.0f }, 1.0f, true));
	assert(!card.minimize_marker_hit({ 200.0f, 10.0f }, 1.0f, true));
	assert(!card.preview_marker_hit({ 100.0f, 10.0f }, 1.0f, true));
}

fn void test_unload_buffer()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "editor-unload");
		defer test_support::temp_dir_cleanup(&dir);
		Path f = dir.write_text(tmem, "h.txt", "abc");

		FileCard card = { .path = (Path)((String)f).copy(tmem) };
		ensure_buffer(&card, tmem);
		card.dirty = true;
		assert(!unload_buffer(&card, tmem));
		assert(card.buffer != null);

		card.dirty = false;
		assert(unload_buffer(&card, tmem));
		assert(card.buffer == null && card.history == null);
		assert(card.cursor == 0 && card.scroll == 0.0f);

		ensure_buffer(&card, tmem);
		assert(card.buffer != null);
		assert(line_text(card.buffer, 0, tmem).compare_to("abc") == 0);
	};
}
fn void test_save_buffer()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "editor-save");
		defer test_support::temp_dir_cleanup(&dir);
		Path f = dir.write_text(tmem, "s.txt", "one");

		FileCard card = { .path = (Path)((String)f).copy(tmem) };
		ensure_buffer(&card, tmem);
		card.buffer.insert(card.buffer.length(), " two");
		card.dirty = true;
		assert(save_buffer(&card, tmem));
		assert(card.dirty == false);

		PieceTable check;
		assert(check.init_from_file(tmem, (String)f));
		assert(check.slice(0, check.length(), tmem).compare_to("one two") == 0);
		check.destroy();

		FileCard empty;
		assert(!save_buffer(&empty, tmem));
	};
}
fn void test_destroy_buffer()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "editor-destroy");
		defer test_support::temp_dir_cleanup(&dir);
		Path f = dir.write_text(tmem, "d.txt", "abc");

		FileCard card = { .path = (Path)((String)f).copy(tmem) };
		ensure_buffer(&card, tmem);
		card.dirty = true;
		assert(card.buffer != null && card.history != null);

		destroy_buffer(&card, tmem);
		assert(card.buffer == null && card.history == null);
		assert(card.dirty == false && card.cursor == 0 && card.scroll == 0.0f);
	};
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

fn void test_region_at()
{
	EditorMetrics metrics = { .char_width = 8.0f, .line_height = 16.0f, .padding_x = 8.0f, .padding_y = 6.0f };
	RLCamera2D camera     = { .offset = { 0.0f, 0.0f }, .target = { 0.0f, 0.0f }, .rotation = 0.0f, .zoom = 1.0f };
	FileCard card         = { .rect = { .x = 0.0f, .y = 0.0f, .width = 240.0f, .height = 160.0f }, .open = true };
	assert(region_at(&card, { 175.0f, 10.0f }, metrics, camera, true) == CardRegion.TITLE);
	card.path = (Path)"note.md";

	assert(region_at(&card, { 100.0f, 10.0f }, metrics, camera, true) == CardRegion.TITLE);
	assert(region_at(&card, { 100.0f, 80.0f }, metrics, camera, true) == CardRegion.BODY);
	assert(region_at(&card, { 230.0f, 10.0f }, metrics, camera, true) == CardRegion.MINIMIZE);
	assert(region_at(&card, { 205.0f, 10.0f }, metrics, camera, true) == CardRegion.MAXIMIZE);
	assert(region_at(&card, { 175.0f, 10.0f }, metrics, camera, true) == CardRegion.PREVIEW);
	assert(region_at(&card, { 5.0f, 5.0f }, metrics, camera, true) == CardRegion.HANDLE);
	assert(region_at(&card, { 400.0f, 400.0f }, metrics, camera, true) == CardRegion.NONE);

	card.open = false;
	assert(region_at(&card, { 100.0f, 120.0f }, metrics, camera, true) == CardRegion.NONE);
	assert(region_at(&card, { 100.0f, 10.0f }, metrics, camera, true) == CardRegion.TITLE);
}
fn void test_region_at_hides_unfit_title_buttons()
{
	EditorMetrics metrics = { .char_width = 8.0f, .line_height = 16.0f, .padding_x = 8.0f, .padding_y = 6.0f };
	RLCamera2D camera     = { .offset = { 0.0f, 0.0f }, .target = { 0.0f, 0.0f }, .rotation = 0.0f, .zoom = 1.0f };
	FileCard card = {
		.rect = { .x = 0.0f, .y = 0.0f, .width = 80.0f, .height = 160.0f },
		.open = true,
		.path = (Path)"note.md",
	};
	assert(region_at(&card, { 9.0f, 10.0f }, metrics, camera, true) == CardRegion.TITLE);
	assert(region_at(&card, { 38.0f, 10.0f }, metrics, camera, true) == CardRegion.MAXIMIZE);
	assert(region_at(&card, { 67.0f, 10.0f }, metrics, camera, true) == CardRegion.MINIMIZE);
	card.path = (Path)"main.c3";
	assert(region_at(&card, { 38.0f, 10.0f }, metrics, camera, true) == CardRegion.MAXIMIZE);
	assert(region_at(&card, { 9.0f, 10.0f }, metrics, camera, true) == CardRegion.TITLE);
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
fn void test_clamp_font_size()
{
	assert(clamp_font_size(FONT_SIZE_MIN - 10) == FONT_SIZE_MIN);
	assert(clamp_font_size(FONT_SIZE_MIN) == FONT_SIZE_MIN);
	assert(clamp_font_size(20) == 20);
	assert(clamp_font_size(FONT_SIZE_MAX + 100) == FONT_SIZE_MAX);
	assert(clamp_font_size(FONT_SIZE_MAX) == FONT_SIZE_MAX);
}

fn void test_indent_unit()
{
	@pool()
	{
		assert(indent_unit(tmem, false, 4).compare_to("\t") == 0);
		assert(indent_unit(tmem, true, 3).compare_to("   ") == 0);
	};
}

fn void test_newline_auto_indent()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "  foo");
		usz cursor = t.line_start(0) + line_length_bytes(&t, 0);
		assert(newline_text(&t, cursor, true, false, 4, tmem).compare_to("\n  ") == 0);
		assert(newline_text(&t, cursor, false, false, 4, tmem).compare_to("\n") == 0);
		t.destroy();

		PieceTable b;
		b.init_from_buffer(tmem, "if (x) {");
		usz bcursor = b.line_start(0) + line_length_bytes(&b, 0);
		assert(newline_text(&b, bcursor, true, true, 4, tmem).compare_to("\n    ") == 0);
		b.destroy();
	};
}

fn void test_outdent_count()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "\tfoo");
		assert(outdent_count(&t, 1, false, 4) == 1);
		t.destroy();

		PieceTable s;
		s.init_from_buffer(tmem, "    foo");
		assert(outdent_count(&s, 5, true, 4) == 4);
		s.destroy();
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

fn void test_expand_tabs()
{
	@pool()
	{
		assert(expand_tabs("\ta", 4, tmem).compare_to("    a") == 0);
		assert(expand_tabs("ab", 4, tmem).compare_to("ab") == 0);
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
fn void test_title_button_rects()
{
	FileCard card = { .rect = { .x = 0.0f, .y = 0.0f, .width = 240.0f, .height = 160.0f }, .open = true };
	Rect preview  = card.title_button_rect(0, 1.0f);
	Rect maximize = card.title_button_rect(1, 1.0f);
	Rect minimize = card.title_button_rect(2, 1.0f);
	assert(preview.x == 156.0f);
	assert(maximize.x == 185.0f);
	assert(minimize.x == 214.0f);
	assert(minimize.x + minimize.width == 240.0f);
	assert(preview.x + preview.width < maximize.x);
	assert(maximize.x + maximize.width < minimize.x);
}
fn void test_word_navigation()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "foo bar_baz!\nqux");
		assert(cursor_word_right(&t, 0) == 3);
		assert(cursor_word_right(&t, 3) == 4);
		assert(cursor_word_right(&t, 4) == 11);
		assert(cursor_word_right(&t, 11) == 12);
		assert(cursor_word_right(&t, 12) == 13);
		assert(cursor_word_left(&t, 16) == 13);
		assert(cursor_word_left(&t, 13) == 11);
		assert(cursor_word_left(&t, 11) == 4);

		usz start  = 0;
		usz length = 0;
		word_delete_range(&t, 16, true, &start, &length);
		assert(start == 13 && length == 3);
		word_delete_range(&t, 4, false, &start, &length);
		assert(start == 4 && length == 7);
		t.destroy();
	};
}

fn void test_word_navigation_utf8()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "café x");
		assert(cursor_word_right(&t, 0) == 5);
		assert(cursor_word_left(&t, 7) == 6);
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
fn void test_reload_buffer_invalidates_caches()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "editor-reload-cache");
		defer test_support::temp_dir_cleanup(&dir);
		Path f = dir.write_text(tmem, "doc.md", "# One\n");

		FileCard card = { .path = (Path)((String)f).copy(tmem) };
		ensure_buffer(&card, tmem);
		assert(card.highlight != null && card.view != null);
		markdown::view_ensure(card.view, card.buffer, 80.0f, 8.0f, 10.0f, 10.0f);
		assert(card.view.doc.blocks.len() == 1);
		assert(card.view.doc.blocks[0].text.compare_to("One") == 0);
		card.highlight.ensure_parsed();
		assert(card.highlight.source.compare_to("# One\n") == 0);

		(void)dir.write_text(tmem, "doc.md", "# Two\n");
		assert(reload_buffer(&card, tmem));
		markdown::view_ensure(card.view, card.buffer, 80.0f, 8.0f, 10.0f, 10.0f);
		assert(card.view.doc.blocks.len() == 1);
		assert(card.view.doc.blocks[0].text.compare_to("Two") == 0);
		card.highlight.ensure_parsed();
		assert(card.highlight.source.compare_to("# Two\n") == 0);

		destroy_buffer(&card, tmem);
	};
}
fn void test_region_at_disables_hidden_title_buttons()
{
	EditorMetrics metrics = { .char_width = 8.0f, .line_height = 16.0f, .padding_x = 8.0f, .padding_y = 6.0f };
	RLCamera2D camera     = { .offset = { 0.0f, 0.0f }, .target = { 0.0f, 0.0f }, .rotation = 0.0f, .zoom = 1.0f };
	FileCard card = {
		.rect = { .x = 0.0f, .y = 0.0f, .width = 240.0f, .height = 160.0f },
		.open = true,
		.path = (Path)"note.md",
	};
	assert(region_at(&card, { 175.0f, 10.0f }, metrics, camera, true) == CardRegion.PREVIEW);
	assert(region_at(&card, { 175.0f, 10.0f }, metrics, camera, false) == CardRegion.TITLE);
	assert(region_at(&card, { 205.0f, 10.0f }, metrics, camera, true) == CardRegion.MAXIMIZE);
	assert(region_at(&card, { 205.0f, 10.0f }, metrics, camera, false) == CardRegion.TITLE);
	assert(region_at(&card, { 230.0f, 10.0f }, metrics, camera, true) == CardRegion.MINIMIZE);
	assert(region_at(&card, { 230.0f, 10.0f }, metrics, camera, false) == CardRegion.TITLE);
}

fn void test_auto_pairs_table()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		EditorSettings es = settings();
		es.auto_closing_pairs = true;
		es.auto_indent = true;
		es.indent_spaces = true;
		es.indent_width = 4;
		String[] opens  = { "(", "[", "{", "\"", "'", "`" };
		String[] closes = { ")", "]", "}", "\"", "'", "`" };
		for (usz i = 0; i < opens.len; i++)
		{
			PieceTable t;
			History h;
			t.init_from_buffer(tmem, "");
			h.init(tmem);
			usz cursor          = 0;
			usz anchor          = 0;
			TypeResult open_res = type_text(&t, &h, &cursor, &anchor, opens[i], es, tmem, 1.0);
			assert(open_res.handled && open_res.changed);
			assert(t.slice(0, t.length(), tmem).compare_to(string::format(tmem, "%s%s", opens[i], closes[i])) == 0);
			assert(cursor == 1 && anchor == 1);
			TypeResult inner_res = type_text(&t, &h, &cursor, &anchor, "x", es, tmem, 1.1);
			assert(inner_res.changed);
			assert(t.slice(0, t.length(), tmem).compare_to(string::format(tmem, "%sx%s", opens[i], closes[i])) == 0);
			TypeResult close_res = type_text(&t, &h, &cursor, &anchor, closes[i], es, tmem, 1.2);
			assert(close_res.handled && !close_res.changed);
			assert(t.slice(0, t.length(), tmem).compare_to(string::format(tmem, "%sx%s", opens[i], closes[i])) == 0);
			assert(cursor == 3 && anchor == 3);
			t.destroy();
			h.free();
		}
	};
}

fn void test_auto_pairs_smart_quotes_and_wrap()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		EditorSettings es = settings();
		es.auto_closing_pairs = true;
		PieceTable t;
		History h;
		t.init_from_buffer(tmem, "don");
		h.init(tmem);
		usz cursor = 3;
		usz anchor = 3;
		(void)type_text(&t, &h, &cursor, &anchor, "'", es, tmem, 1.0);
		assert(t.slice(0, t.length(), tmem).compare_to("don'") == 0);
		assert(cursor == 4);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "a\\");
		h.init(tmem);
		cursor = 2;
		anchor = 2;
		(void)type_text(&t, &h, &cursor, &anchor, "\"", es, tmem, 1.0);
		assert(t.slice(0, t.length(), tmem).compare_to("a\\\"") == 0);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "foo bar");
		h.init(tmem);
		anchor = 0;
		cursor = 3;
		TypeResult wrapped = type_text(&t, &h, &cursor, &anchor, "(", es, tmem, 1.0);
		assert(wrapped.changed);
		assert(t.slice(0, t.length(), tmem).compare_to("(foo) bar") == 0);
		assert(anchor == 1 && cursor == 4);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "");
		h.init(tmem);
		cursor = 0;
		anchor = 0;
		(void)type_text(&t, &h, &cursor, &anchor, "\"", es, tmem, 1.0);
		(void)type_text(&t, &h, &cursor, &anchor, "x", es, tmem, 1.1);
		TypeResult skip = type_text(&t, &h, &cursor, &anchor, "\"", es, tmem, 1.2);
		assert(!skip.changed);
		assert(t.slice(0, t.length(), tmem).compare_to("\"x\"") == 0);
		assert(cursor == 3);
		t.destroy();
		h.free();
	};
}

fn void test_auto_pairs_disabled_and_backspace()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		EditorSettings es = settings();
		es.auto_closing_pairs = false;
		PieceTable t;
		History h;
		t.init_from_buffer(tmem, "");
		h.init(tmem);
		usz cursor = 0;
		usz anchor = 0;
		(void)type_text(&t, &h, &cursor, &anchor, "(", es, tmem, 1.0);
		(void)type_text(&t, &h, &cursor, &anchor, ")", es, tmem, 1.1);
		assert(t.slice(0, t.length(), tmem).compare_to("()") == 0);
		assert(cursor == 2);
		t.destroy();
		h.free();

		es.auto_closing_pairs = true;
		t.init_from_buffer(tmem, "()");
		h.init(tmem);
		cursor = 1;
		anchor = 1;
		assert(delete_edit(&t, &h, &cursor, &anchor, true, true, 1.0));
		assert(t.length() == 0 && cursor == 0 && anchor == 0);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "''");
		h.init(tmem);
		cursor = 1;
		anchor = 1;
		assert(delete_edit(&t, &h, &cursor, &anchor, true, true, 1.0));
		assert(t.length() == 0);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "(]");
		h.init(tmem);
		cursor = 1;
		anchor = 1;
		assert(delete_edit(&t, &h, &cursor, &anchor, true, true, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("]") == 0);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "()");
		h.init(tmem);
		cursor = 1;
		anchor = 1;
		assert(delete_edit(&t, &h, &cursor, &anchor, true, false, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to(")") == 0);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "aé");
		h.init(tmem);
		cursor = t.length();
		anchor = cursor;
		assert(delete_edit(&t, &h, &cursor, &anchor, true, true, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("a") == 0);
		assert(cursor == 1);
		t.destroy();
		h.free();
	};
}

fn void test_text_normalization_and_utf8()
{
	@pool()
	{
		assert(normalize_newlines("a\r\nb\rc\nd", tmem).compare_to("a\nb\nc\nd") == 0);
		test_support::reset_editor();
		defer test_support::reset_editor();
		EditorSettings es = settings();
		PieceTable t;
		History h;
		t.init_from_buffer(tmem, "");
		h.init(tmem);
		usz cursor = 0;
		usz anchor = 0;
		(void)type_text(&t, &h, &cursor, &anchor, "é", es, tmem, 1.0);
		assert(t.length() == 2 && cursor == 2);
		assert(t.slice(0, t.length(), tmem).compare_to("é") == 0);
		t.destroy();
		h.free();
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

fn void test_newline_pairs_and_brackets()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		EditorSettings es = settings();
		es.auto_closing_pairs = true;
		es.auto_indent = true;
		es.indent_spaces = true;
		es.indent_width = 4;
		PieceTable t;
		History h;
		t.init_from_buffer(tmem, "{}");
		h.init(tmem);
		usz cursor = 1;
		usz anchor = 1;
		assert(newline_edit(&t, &h, &cursor, &anchor, es, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("{\n    \n}") == 0);
		assert(cursor == 6);
		t.destroy();
		h.free();

		es.indent_spaces = false;
		t.init_from_buffer(tmem, "  {}");
		h.init(tmem);
		cursor = 3;
		anchor = 3;
		assert(newline_edit(&t, &h, &cursor, &anchor, es, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("  {\n  \t\n  }") == 0);
		assert(cursor == 7);
		t.destroy();
		h.free();

		es.auto_closing_pairs = false;
		es.indent_spaces = true;
		t.init_from_buffer(tmem, "{}");
		h.init(tmem);
		cursor = 1;
		anchor = 1;
		assert(newline_edit(&t, &h, &cursor, &anchor, es, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("{\n    }") == 0);
		t.destroy();
		h.free();

		es.auto_indent = false;
		t.init_from_buffer(tmem, "{}");
		h.init(tmem);
		cursor = 1;
		anchor = 1;
		assert(newline_edit(&t, &h, &cursor, &anchor, es, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("{\n}") == 0);
		assert(cursor == 2);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "\"\"");
		h.init(tmem);
		es.auto_closing_pairs = true;
		es.auto_indent = true;
		es.indent_spaces = true;
		cursor = 1;
		anchor = 1;
		assert(newline_edit(&t, &h, &cursor, &anchor, es, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("\"\n\"") == 0);
		t.destroy();
		h.free();
	};
}

fn void test_smart_closing_brace_outdent()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		EditorSettings es = settings();
		es.auto_closing_pairs = true;
		es.auto_indent = true;
		es.indent_spaces = true;
		es.indent_width = 4;
		PieceTable t;
		History h;
		t.init_from_buffer(tmem, "        ");
		h.init(tmem);
		usz cursor   = t.length();
		usz anchor   = cursor;
		TypeResult r = type_text(&t, &h, &cursor, &anchor, "}", es, tmem, 1.0);
		assert(r.changed);
		assert(t.slice(0, t.length(), tmem).compare_to("    }") == 0);
		assert(cursor == 5);
		t.destroy();
		h.free();
	};
}

fn void test_indent_outdent_selection_and_undo()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		PieceTable t;
		History h;
		t.init_from_buffer(tmem, "a\n  b\n\nc");
		h.init(tmem);
		usz anchor = 0;
		usz cursor = t.length();
		assert(indent_edit(&t, &h, &cursor, &anchor, true, 2, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("  a\n    b\n\n  c") == 0);
		assert(anchor == 2);
		assert(cursor == t.length());
		assert(outdent_edit(&t, &h, &cursor, &anchor, true, 2, tmem, 2.0));
		assert(t.slice(0, t.length(), tmem).compare_to("a\n  b\n\nc") == 0);
		assert(h.commands.len() == 2);
		usz undo_cursor = cursor;
		assert(h.undo(&t, &undo_cursor));
		assert(t.slice(0, t.length(), tmem).compare_to("  a\n    b\n\n  c") == 0);
		assert(h.undo(&t, &undo_cursor));
		assert(t.slice(0, t.length(), tmem).compare_to("a\n  b\n\nc") == 0);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "\ta\n\t\tb");
		h.init(tmem);
		anchor = 0;
		cursor = t.length();
		assert(outdent_edit(&t, &h, &cursor, &anchor, false, 4, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("a\n\tb") == 0);
		assert(indent_edit(&t, &h, &cursor, &anchor, false, 4, tmem, 2.0));
		assert(t.slice(0, t.length(), tmem).compare_to("\ta\n\t\tb") == 0);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "abc");
		h.init(tmem);
		anchor = 0;
		cursor = 0;
		assert(indent_edit(&t, &h, &cursor, &anchor, false, 4, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("\tabc") == 0);
		assert(cursor == 1 && anchor == 1);
		assert(outdent_edit(&t, &h, &cursor, &anchor, false, 4, tmem, 2.0));
		assert(t.slice(0, t.length(), tmem).compare_to("abc") == 0);
		assert(cursor == 0 && anchor == 0);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "    x");
		h.init(tmem);
		anchor = 5;
		cursor = 5;
		assert(outdent_edit(&t, &h, &cursor, &anchor, true, 4, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("x") == 0);
		assert(cursor == 1 && anchor == 1);
		t.destroy();
		h.free();
	};
}

fn void test_line_move_duplicate_delete_join()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		PieceTable t;
		History h;
		t.init_from_buffer(tmem, "A\nB\nC");
		h.init(tmem);
		usz anchor = 3;
		usz cursor = 3;
		assert(move_lines_up(&t, &h, &cursor, &anchor, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("B\nA\nC") == 0);
		assert(cursor == 1 && anchor == 1);
		assert(move_lines_down(&t, &h, &cursor, &anchor, tmem, 2.0));
		assert(t.slice(0, t.length(), tmem).compare_to("A\nB\nC") == 0);
		assert(cursor == 3 && anchor == 3);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "A\nB\nC\nD");
		h.init(tmem);
		anchor = t.line_start(1);
		cursor = t.line_start(2) + 1;
		assert(move_lines_up(&t, &h, &cursor, &anchor, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("B\nC\nA\nD") == 0);
		assert(anchor == 0 && cursor == 3);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "A\nB");
		h.init(tmem);
		anchor = 0;
		cursor = 0;
		assert(!move_lines_up(&t, &h, &cursor, &anchor, tmem, 1.0));
		assert(move_lines_down(&t, &h, &cursor, &anchor, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("B\nA") == 0);
		assert(cursor == 2);
		assert(!move_lines_down(&t, &h, &cursor, &anchor, tmem, 2.0));
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "A\nB\nC");
		h.init(tmem);
		anchor = 0;
		cursor = 0;
		assert(duplicate_lines(&t, &h, &cursor, &anchor, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("A\nA\nB\nC") == 0);
		assert(cursor == 2 && anchor == 2);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "A\nB\nC");
		h.init(tmem);
		anchor = 0;
		cursor = 3;
		assert(duplicate_lines(&t, &h, &cursor, &anchor, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("A\nB\nA\nB\nC") == 0);
		assert(anchor == 4 && cursor == 7);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "A\nB");
		h.init(tmem);
		anchor = 3;
		cursor = 3;
		assert(duplicate_lines(&t, &h, &cursor, &anchor, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("A\nB\nB") == 0);
		assert(cursor == 5 && anchor == 5);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "");
		h.init(tmem);
		anchor = 0;
		cursor = 0;
		assert(!duplicate_lines(&t, &h, &cursor, &anchor, tmem, 1.0));
		assert(!delete_lines(&t, &h, &cursor, &anchor, 1.0));
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "A\nB\nC");
		h.init(tmem);
		anchor = 3;
		cursor = 3;
		assert(delete_lines(&t, &h, &cursor, &anchor, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("A\nC") == 0);
		assert(cursor == 2 && anchor == 2);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "A\nB");
		h.init(tmem);
		anchor = 3;
		cursor = 3;
		assert(delete_lines(&t, &h, &cursor, &anchor, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("A") == 0);
		assert(cursor == 1);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "A\n");
		h.init(tmem);
		anchor = 2;
		cursor = 2;
		assert(delete_lines(&t, &h, &cursor, &anchor, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("A") == 0);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "foo\n    bar\nbaz");
		h.init(tmem);
		anchor = 0;
		cursor = 0;
		assert(join_lines(&t, &h, &cursor, &anchor, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("foo bar\nbaz") == 0);
		assert(cursor == 7);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "foo(\n  bar\n)");
		h.init(tmem);
		anchor = 0;
		cursor = 0;
		assert(join_lines(&t, &h, &cursor, &anchor, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("foo(bar\n)") == 0);
		anchor = 0;
		cursor = 0;
		assert(join_lines(&t, &h, &cursor, &anchor, tmem, 2.0));
		assert(t.slice(0, t.length(), tmem).compare_to("foo(bar)") == 0);
		assert(cursor == 8);
		assert(!join_lines(&t, &h, &cursor, &anchor, tmem, 3.0));
		t.destroy();
		h.free();
	};
}

fn void test_line_and_block_comment_toggle()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		Language[] langs = {
			Language.C3,
			Language.CPP,
			Language.PYTHON,
			Language.SQL,
			Language.LUA,
			Language.YAML,
			Language.JULIA,
			Language.NIM,
		};
		String[] prefixes = { "//", "//", "#", "--", "--", "#", "#", "#" };
		for (usz i = 0; i < langs.len; i++)
		{
			PieceTable t;
			History h;
			t.init_from_buffer(tmem, "  one\n  two");
			h.init(tmem);
			usz anchor = 0;
			usz cursor = t.length();
			assert(toggle_line_comment(&t, &h, &cursor, &anchor, langs[i], tmem, 1.0));
			String[] lines = {
				string::format(tmem, "  %s one", prefixes[i]),
				string::format(tmem, "  %s two", prefixes[i]),
			};
			assert(t.slice(0, t.length(), tmem).compare_to(string::format(tmem, "%s\n%s", lines[0], lines[1])) == 0);
			assert(toggle_line_comment(&t, &h, &cursor, &anchor, langs[i], tmem, 2.0));
			assert(t.slice(0, t.length(), tmem).compare_to("  one\n  two") == 0);
			t.destroy();
			h.free();
		}

		PieceTable t;
		History h;
		t.init_from_buffer(tmem, "a\nb");
		h.init(tmem);
		usz anchor = 0;
		usz cursor = t.length();
		assert(toggle_line_comment(&t, &h, &cursor, &anchor, Language.HTML, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("<!--a\nb-->") == 0);
		assert(toggle_line_comment(&t, &h, &cursor, &anchor, Language.HTML, tmem, 2.0));
		assert(t.slice(0, t.length(), tmem).compare_to("a\nb") == 0);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "selector");
		h.init(tmem);
		anchor = 0;
		cursor = 0;
		assert(toggle_line_comment(&t, &h, &cursor, &anchor, Language.CSS, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("/*selector*/") == 0);
		assert(toggle_block_comment(&t, &h, &cursor, &anchor, Language.CSS, tmem, 2.0));
		assert(t.slice(0, t.length(), tmem).compare_to("selector") == 0);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "foo bar");
		h.init(tmem);
		anchor = 0;
		cursor = 7;
		assert(toggle_block_comment(&t, &h, &cursor, &anchor, Language.C3, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("/*foo bar*/") == 0);
		assert(anchor == 2 && cursor == 9);
		assert(toggle_block_comment(&t, &h, &cursor, &anchor, Language.C3, tmem, 2.0));
		assert(t.slice(0, t.length(), tmem).compare_to("foo bar") == 0);
		assert(anchor == 0 && cursor == 7);
		assert(!toggle_block_comment(&t, &h, &cursor, &anchor, Language.PYTHON, tmem, 3.0));
		assert(!toggle_line_comment(&t, &h, &cursor, &anchor, Language.NONE, tmem, 4.0));
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "");
		h.init(tmem);
		anchor = 0;
		cursor = 0;
		assert(!toggle_line_comment(&t, &h, &cursor, &anchor, Language.C3, tmem, 1.0));
		assert(!toggle_block_comment(&t, &h, &cursor, &anchor, Language.C3, tmem, 1.0));
		t.destroy();
		h.free();
	};
}

fn void test_block_comment_unwrap_offsets_and_typing()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		PieceTable t;
		History h;
		t.init_from_buffer(tmem, "foo bar");
		h.init(tmem);
		usz anchor = 0;
		usz cursor = 7;
		assert(toggle_block_comment(&t, &h, &cursor, &anchor, Language.C3, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("/*foo bar*/") == 0);
		assert(anchor == 2 && cursor == 9);
		assert(toggle_block_comment(&t, &h, &cursor, &anchor, Language.C3, tmem, 2.0));
		assert(t.slice(0, t.length(), tmem).compare_to("foo bar") == 0);
		assert(anchor == 0 && cursor == 7);
		EditorSettings es = settings();
		TypeResult typed  = type_text(&t, &h, &cursor, &anchor, "X", es, tmem, 3.0);
		assert(typed.changed);
		assert(t.slice(0, t.length(), tmem).compare_to("X") == 0);
		assert(cursor == 1 && anchor == 1);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "selector");
		h.init(tmem);
		anchor = 0;
		cursor = 0;
		assert(toggle_line_comment(&t, &h, &cursor, &anchor, Language.CSS, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("/*selector*/") == 0);
		assert(cursor <= t.length() && anchor <= t.length());
		assert(toggle_line_comment(&t, &h, &cursor, &anchor, Language.CSS, tmem, 2.0));
		assert(t.slice(0, t.length(), tmem).compare_to("selector") == 0);
		assert(cursor == 8 && anchor == 8);
		TypeResult typed2 = type_text(&t, &h, &cursor, &anchor, "!", settings(), tmem, 3.0);
		assert(typed2.changed);
		assert(t.slice(0, t.length(), tmem).compare_to("selector!") == 0);
		assert(cursor == 9 && anchor == 9);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "x");
		h.init(tmem);
		anchor = 0;
		cursor = 1;
		assert(toggle_block_comment(&t, &h, &cursor, &anchor, Language.HTML, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("<!--x-->") == 0);
		assert(anchor == 4 && cursor == 5);
		assert(toggle_block_comment(&t, &h, &cursor, &anchor, Language.HTML, tmem, 2.0));
		assert(t.slice(0, t.length(), tmem).compare_to("x") == 0);
		assert(anchor == 0 && cursor == 1);
		t.destroy();
		h.free();
	};
}

fn void test_enter_between_pairs_then_close_reuses_closer()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		EditorSettings es = settings();
		es.auto_closing_pairs = true;
		es.auto_indent = true;
		es.indent_spaces = false;
		PieceTable t;
		History h;
		t.init_from_buffer(tmem, "{}");
		h.init(tmem);
		usz anchor = 1;
		usz cursor = 1;
		assert(newline_edit(&t, &h, &cursor, &anchor, es, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("{\n\t\n}") == 0);
		assert(cursor == 3);
		TypeResult typed = type_text(&t, &h, &cursor, &anchor, "}", es, tmem, 2.0);
		assert(typed.changed);
		assert(t.slice(0, t.length(), tmem).compare_to("{\n}") == 0);
		assert(cursor == 3 && anchor == 3);
		t.destroy();
		h.free();

		es.indent_spaces = true;
		es.indent_width = 4;
		t.init_from_buffer(tmem, "    {}");
		h.init(tmem);
		anchor = 5;
		cursor = 5;
		assert(newline_edit(&t, &h, &cursor, &anchor, es, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("    {\n        \n    }") == 0);
		assert(cursor == 14);
		TypeResult nested = type_text(&t, &h, &cursor, &anchor, "}", es, tmem, 2.0);
		assert(nested.changed);
		assert(t.slice(0, t.length(), tmem).compare_to("    {\n    }") == 0);
		assert(cursor == 11 && anchor == 11);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "{\n\t\n}\nnext");
		h.init(tmem);
		anchor = 3;
		cursor = 3;
		TypeResult consumed = type_text(&t, &h, &cursor, &anchor, "}", es, tmem, 1.0);
		assert(consumed.changed);
		assert(t.slice(0, t.length(), tmem).compare_to("{\n}\nnext") == 0);
		assert(cursor == 3 && anchor == 3);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "{\n\t\n}\n");
		h.init(tmem);
		anchor = 3;
		cursor = 3;
		TypeResult trailing_nl = type_text(&t, &h, &cursor, &anchor, "}", es, tmem, 1.0);
		assert(trailing_nl.changed);
		assert(t.slice(0, t.length(), tmem).compare_to("{\n}\n") == 0);
		assert(cursor == 3 && anchor == 3);
		t.destroy();
		h.free();

		es.indent_spaces = false;
		t.init_from_buffer(tmem, "{\n\t{}\n}");
		h.init(tmem);
		usz inner_cursor = 4;
		anchor = inner_cursor;
		cursor = inner_cursor;
		assert(newline_edit(&t, &h, &cursor, &anchor, es, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("{\n\t{\n\t\t\n\t}\n}") == 0);
		TypeResult nested_tab = type_text(&t, &h, &cursor, &anchor, "}", es, tmem, 2.0);
		assert(nested_tab.changed);
		assert(t.slice(0, t.length(), tmem).compare_to("{\n\t{\n\t}\n}") == 0);
		t.destroy();
		h.free();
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

fn void test_quote_escape_parity()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		EditorSettings es = settings();
		es.auto_closing_pairs = true;
		char[4] slashes = { '\\', '\\', '\\', '\\' };
		for (usz n = 0; n < 4; n++)
		{
			String prefix = (String)slashes[0:n];
			PieceTable t;
			History h;
			t.init_from_buffer(tmem, prefix);
			h.init(tmem);
			usz cursor        = n;
			usz anchor        = n;
			TypeResult result = type_text(&t, &h, &cursor, &anchor, "\"", es, tmem, 1.0);
			assert(result.changed);
			usz expected_len = n + ((n % 2) == 0 ? (usz)2 : (usz)1);
			assert(t.length() == expected_len);
			assert(t.slice(0, n, tmem).compare_to(prefix) == 0);
			assert(t.byte_at(n) == '"');
			if ((n % 2) == 0) assert(t.byte_at(n + (usz)1) == '"');
			assert(cursor == n + (usz)1 && anchor == n + (usz)1);
			t.destroy();
			h.free();
		}
	};
}

fn void test_auto_pair_undo_redo_cursor()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		EditorSettings es = settings();
		es.auto_closing_pairs = true;
		PieceTable t;
		History h;
		t.init_from_buffer(tmem, "");
		h.init(tmem);
		usz cursor = 0;
		usz anchor = 0;
		(void)type_text(&t, &h, &cursor, &anchor, "a(", es, tmem, 1.0);
		assert(t.slice(0, t.length(), tmem).compare_to("a()") == 0);
		assert(cursor == 2 && anchor == 2);
		assert(h.commands.len() == 1);
		usz undo_cursor = cursor;
		assert(h.undo(&t, &undo_cursor));
		assert(t.length() == 0);
		assert(!h.undo(&t, &undo_cursor));
		assert(t.length() == 0);
		usz redo_cursor = 0;
		assert(h.redo(&t, &redo_cursor));
		assert(t.slice(0, t.length(), tmem).compare_to("a()") == 0);
		assert(redo_cursor == 2);
		usz undo_cursor2 = redo_cursor;
		assert(h.undo(&t, &undo_cursor2));
		usz undo_cursor3 = 0;
		assert(h.redo(&t, &undo_cursor3));
		assert(undo_cursor3 == 2);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "a");
		h.init(tmem);
		cursor = 1;
		anchor = 1;
		(void)type_text(&t, &h, &cursor, &anchor, "(", es, tmem, 1.0);
		assert(t.slice(0, t.length(), tmem).compare_to("a()") == 0);
		assert(cursor == 2);
		usz u = cursor;
		assert(h.undo(&t, &u));
		assert(t.slice(0, t.length(), tmem).compare_to("a") == 0);
		usz r = 0;
		assert(h.redo(&t, &r));
		assert(t.slice(0, t.length(), tmem).compare_to("a()") == 0);
		assert(r == 2);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "");
		h.init(tmem);
		cursor = 0;
		anchor = 0;
		(void)type_text(&t, &h, &cursor, &anchor, " \"", es, tmem, 1.0);
		assert(t.slice(0, t.length(), tmem).compare_to(" \"\"") == 0);
		assert(cursor == 2);
		usz qu = cursor;
		assert(h.undo(&t, &qu));
		assert(h.commands.len() == 1);
		usz qr = 0;
		assert(h.redo(&t, &qr));
		assert(t.slice(0, t.length(), tmem).compare_to(" \"\"") == 0);
		assert(qr == 2);
		t.destroy();
		h.free();
	};
}

fn void test_move_line_selection_boundary()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		PieceTable t;
		History h;
		t.init_from_buffer(tmem, "A\nB\nC");
		h.init(tmem);
		usz anchor = 2;
		usz cursor = 4;
		assert(move_lines_up(&t, &h, &cursor, &anchor, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("B\nA\nC") == 0);
		assert(anchor == 0 && cursor == 2);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "A\nB\nC");
		h.init(tmem);
		anchor = 2;
		cursor = 4;
		assert(move_lines_down(&t, &h, &cursor, &anchor, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("A\nC\nB") == 0);
		assert(anchor == 4 && cursor == 5);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "A\nB\nC\nD");
		h.init(tmem);
		anchor = 2;
		cursor = 6;
		assert(move_lines_up(&t, &h, &cursor, &anchor, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("B\nC\nA\nD") == 0);
		assert(anchor == 0 && cursor == 4);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "A\nB\nC\nD");
		h.init(tmem);
		anchor = 2;
		cursor = 6;
		assert(move_lines_down(&t, &h, &cursor, &anchor, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("A\nD\nB\nC") == 0);
		assert(anchor == 4 && cursor == 7);
		t.destroy();
		h.free();
	};
}