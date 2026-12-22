module yun::editor;

import raylib6::rl;
import std::io::path;
import std::math::geometry;
import yun::card;
import yun::project;
import yun::test_support;
import yun::text;

fn bool has_fold(FileCard* card, usz start_line, usz end_line)
{
	FoldSet* set = card.folds;
	if (!set) return false;
	FoldRange range;
	return set.candidate_for_line(start_line, &range) && range.end_line == end_line;
}

fn bool is_fold_active(FileCard* card, usz start_line, usz end_line)
{
	if (!card || !card.folds) return false;
	return card.folds.is_folded_range(start_line, end_line);
}

fn void test_fold_c3_braces_toggle_and_visibility() @test
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "fold-c3");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file = tmp.write_text(
			tmem,
			"main.c3",
			"module demo;\n\nfn int foo()\n{\n\tif (x)\n\t{\n\t\treturn 1;\n\t}\n\treturn 2;\n}\n"
		);
		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		int idx        = p.append_card((String)file, { 0.0f, 0.0f });
		FileCard* card = &p.cards[idx];
		ensure_buffer(card, p.allocator);
		fold_sync_card(card, p.allocator);
		assert(card.folds != null);
		assert(has_fold(card, 3, 9), "missing outer brace fold");
		assert(has_fold(card, 5, 7), "missing inner brace fold");
		usz line_count = card.buffer.line_count();
		assert(line_count >= 10);

		card.cursor = card.buffer.line_start(3);
		card.selection_anchor = card.cursor;
		assert(fold_toggle_at_cursor(card, p.allocator, null));
		assert(is_fold_active(card, 3, 9));
		assert(card.folds.line_hidden(4));
		assert(card.folds.line_hidden(9));
		assert(!card.folds.line_hidden(3));
		usz visible = card.folds.visible_count(line_count);
		assert(visible == line_count - 6);
		assert(card.folds.doc_line_for_row(line_count, 3) == 3);
		assert(card.folds.doc_line_for_row(line_count, 4) == 10);
		assert(card.folds.visible_line_for(line_count, 6) == 3);

		assert(fold_toggle_at_cursor(card, p.allocator, null));
		assert(!is_fold_active(card, 3, 9));
		assert(!card.folds.line_hidden(4));
		assert(card.folds.visible_count(line_count) == line_count);

		assert(fold_fold_all(card, p.allocator));
		assert(is_fold_active(card, 3, 9));
		assert(is_fold_active(card, 5, 7));
		assert(fold_unfold_all(card, p.allocator));
		assert(card.folds.folded.len() == 0);
	};
}

fn void test_fold_python_syntax_blocks() @test
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "fold-py");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file = tmp.write_text(
			tmem,
			"main.py",
			"def foo(x):\n    if x:\n        return 1\n    return 2\n\nclass Bar:\n    def method(self):\n        return 3\n"
		);
		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		int idx        = p.append_card((String)file, { 0.0f, 0.0f });
		FileCard* card = &p.cards[idx];
		ensure_buffer(card, p.allocator);
		fold_sync_card(card, p.allocator);
		assert(has_fold(card, 0, 3), "missing python function fold");
		assert(has_fold(card, 1, 2), "missing python if fold");
		assert(has_fold(card, 5, 7), "missing python class fold");
		assert(has_fold(card, 6, 7), "missing python method fold");

		card.cursor = card.buffer.line_start(0);
		assert(fold_toggle_at_cursor(card, p.allocator, null));
		assert(is_fold_active(card, 0, 3));
		assert(card.folds.line_hidden(2));
		assert(!card.folds.line_hidden(4));
	};
}

fn void test_fold_shift_after_edit_and_delimiter_skip_comments_strings() @test
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "fold-shift");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file = tmp.write_text(
			tmem,
			"main.py",
			"def foo(x):\n    call(\n        1,\n        2\n    )\n    text = \"\"\"{\n        string brace\n    }\"\"\"\n    # {\n    # }\n    return 1\n"
		);
		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		int idx        = p.append_card((String)file, { 0.0f, 0.0f });
		FileCard* card = &p.cards[idx];
		ensure_buffer(card, p.allocator);
		fold_sync_card(card, p.allocator);
		assert(has_fold(card, 0, 10), "missing python function fold 0..10");
		assert(has_fold(card, 1, 4), "missing parenthesis fold");
		for (sz i = 0; i < card.folds.candidates.len(); i++)
		{
			FoldRange r = card.folds.candidates.entries[i];
			assert(!(r.start_line >= 5 && r.start_line <= 9 && r.end_line <= 9
				&& r.end_line >= 7), "string/comment brace produced fold %d..%d", (long)r.start_line, (long)r.end_line);
		}

		card.cursor = card.buffer.line_start(0);
		assert(fold_toggle_at_cursor(card, p.allocator, null));
		assert(is_fold_active(card, 0, 10));
		// insert a newline before the folded block; folded range should shift down one line
		usz offset = 0;
		(void)card.history.replace(card.buffer, offset, 0, "\n", 1.0);
		assert(card.buffer.line_count() >= 13);
		fold_sync_card(card, p.allocator);
		assert(is_fold_active(card, 1, 11), "fold did not shift after edit before fold");
		assert(!card.folds.line_hidden(1));
		assert(card.folds.line_hidden(2));
	};
}

fn void test_fold_gutter_click_and_cursor_clamp() @test
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "fold-gutter");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file = tmp.write_text(tmem, "main.c3", "module demo;\n\nfn void f()\n{\n\treturn;\n}\n");
		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		int idx        = p.append_card((String)file, { 0.0f, 0.0f });
		FileCard* card = &p.cards[idx];
		card.rect = { .x = 100.0f, .y = 80.0f, .width = 360.0f, .height = 320.0f };
		ensure_buffer(card, p.allocator);
		fold_sync_card(card, p.allocator);
		EditorMetrics metrics = {
			.char_width = 8.0f,
			.line_height = 16.0f,
			.padding_x = 8.0f,
			.padding_y = 6.0f,
			.font_size = 16.0f
		};
		Rect gutter = gutter_rect(card.rect, metrics, card.buffer.line_count(), 0.0f);
		RLVector2 marker = {
			.x = gutter.x + metrics.char_width * 0.5f,
			.y = gutter.y + 3.0f * metrics.line_height + metrics.line_height * 0.5f,
		};
		RLVector2 outside = { .x = gutter.x + metrics.char_width * 1.5f, .y = marker.y };
		assert(!fold_toggle_gutter_point(card, card.rect, metrics, outside, 0.0f));
		assert(!is_fold_active(card, 3, 5));
		assert(fold_toggle_gutter_point(card, card.rect, metrics, marker, 0.0f));
		assert(is_fold_active(card, 3, 5));
		card.cursor = card.buffer.line_start(4);
		card.selection_anchor = card.cursor;
		fold_clamp_cursor(card);
		assert(card.buffer.line_of(card.cursor) == 3);
		assert(fold_toggle_gutter_point(card, card.rect, metrics, marker, 0.0f));
		assert(!is_fold_active(card, 3, 5));
	};
}