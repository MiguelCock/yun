module yun::editor @test;

import yun::language;
import yun::test_support;
import yun::text;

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