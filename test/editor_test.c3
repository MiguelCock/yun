module yun::editor @test;

import yun::test_support;
import yun::text;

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

fn void test_expand_tabs()
{
	@pool()
	{
		assert(expand_tabs("\ta", 4, tmem).compare_to("    a") == 0);
		assert(expand_tabs("ab", 4, tmem).compare_to("ab") == 0);
	};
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