module yun::vim @test;

import std::core::mem::alloc;
import yun::text;
import yun::vim_test_helpers;

fn void test_normal_motions_and_counts()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "one two three\nfour five\nsix");
		History h;
		h.init(mem);
		State s;
		s.init(mem);
		usz cursor = 0;
		usz anchor = 0;

		(void)s.handle(&t, &h, &cursor, &anchor, 'w', 0);
		assert(cursor == 4);
		(void)s.handle(&t, &h, &cursor, &anchor, 'w', 0);
		assert(cursor == 8);
		(void)s.handle(&t, &h, &cursor, &anchor, '2', 0);
		(void)s.handle(&t, &h, &cursor, &anchor, 'b', 0);
		assert(cursor == 0);

		cursor = 0;
		(void)s.handle(&t, &h, &cursor, &anchor, 'e', 0);
		assert(cursor == 2);
		(void)s.handle(&t, &h, &cursor, &anchor, 'l', 0);
		assert(cursor == 3);
		(void)s.handle(&t, &h, &cursor, &anchor, '3', 0);
		(void)s.handle(&t, &h, &cursor, &anchor, 'l', 0);
		assert(cursor == 6);
		(void)s.handle(&t, &h, &cursor, &anchor, '$', 0);
		assert(cursor == 12);
		(void)s.handle(&t, &h, &cursor, &anchor, '0', 0);
		assert(cursor == 0);

		(void)s.handle(&t, &h, &cursor, &anchor, 'j', 0);
		assert(cursor == 14);
		(void)s.handle(&t, &h, &cursor, &anchor, 'G', 0);
		assert(cursor == t.line_start(2));
		(void)s.handle(&t, &h, &cursor, &anchor, '2', 0);
		(void)s.handle(&t, &h, &cursor, &anchor, 'g', 0);
		(void)s.handle(&t, &h, &cursor, &anchor, 'g', 0);
		assert(cursor == t.line_start(1));

		s.destroy();
		h.free();
		t.destroy();
	};
}

fn void test_insert_mode_transitions()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "abc\ndef");
		History h;
		h.init(mem);
		State s;
		s.init(mem);
		usz cursor = 0;
		usz anchor = 0;

		(void)s.handle(&t, &h, &cursor, &anchor, 'i', 0);
		assert(s.mode == Mode.INSERT);
		(void)s.handle(&t, &h, &cursor, &anchor, 27, 0);
		assert(s.mode == Mode.NORMAL);
		assert(cursor == 0);

		(void)s.handle(&t, &h, &cursor, &anchor, 'a', 0);
		assert(s.mode == Mode.INSERT);
		assert(cursor == 1);
		(void)s.handle(&t, &h, &cursor, &anchor, 27, 0);
		assert(s.mode == Mode.NORMAL);

		(void)s.handle(&t, &h, &cursor, &anchor, 'I', 0);
		assert(cursor == 0);
		(void)s.handle(&t, &h, &cursor, &anchor, 27, 0);
		(void)s.handle(&t, &h, &cursor, &anchor, 'A', 0);
		assert(cursor == 3);
		(void)s.handle(&t, &h, &cursor, &anchor, 27, 0);

		(void)s.handle(&t, &h, &cursor, &anchor, 'o', 0);
		assert(s.mode == Mode.INSERT);
		assert(t.line_count() == 3);
		(void)s.handle(&t, &h, &cursor, &anchor, 27, 0);
		(void)s.handle(&t, &h, &cursor, &anchor, 'O', 0);
		assert(s.mode == Mode.INSERT);
		assert(t.line_count() == 4);
		(void)s.handle(&t, &h, &cursor, &anchor, 27, 0);

		(void)s.handle(&t, &h, &cursor, &anchor, 'v', 0);
		assert(s.mode == Mode.VISUAL);
		(void)s.handle(&t, &h, &cursor, &anchor, 'v', 0);
		assert(s.mode == Mode.NORMAL);

		s.destroy();
		h.free();
		t.destroy();
	};
}

fn void test_operators_and_registers()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "abc\ndef\nghi");
		History h;
		h.init(mem);
		State s;
		s.init(mem);
		usz cursor = 0;
		usz anchor = 0;

		assert(s.handle(&t, &h, &cursor, &anchor, 'x', 0));
		assert(t.slice(0, t.length(), tmem).compare_to("bc\ndef\nghi") == 0);
		assert(s.register_text.compare_to("a") == 0);
		assert(s.handle(&t, &h, &cursor, &anchor, 'u', 0));
		assert(t.slice(0, t.length(), tmem).compare_to("abc\ndef\nghi") == 0);
		assert(s.handle(&t, &h, &cursor, &anchor, 18, 0));
		assert(t.slice(0, t.length(), tmem).compare_to("bc\ndef\nghi") == 0);

		s.destroy();
		h.free();
		t.destroy();
	};

	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "abc\ndef\nghi");
		History h;
		h.init(mem);
		State s;
		s.init(mem);
		usz cursor = 0;
		usz anchor = 0;

		(void)s.handle(&t, &h, &cursor, &anchor, 'd', 0);
		(void)s.handle(&t, &h, &cursor, &anchor, 'd', 0);
		assert(t.slice(0, t.length(), tmem).compare_to("def\nghi") == 0);
		assert(s.register_text.compare_to("abc") == 0);
		assert(s.register_linewise);

		(void)s.handle(&t, &h, &cursor, &anchor, 'y', 0);
		(void)s.handle(&t, &h, &cursor, &anchor, 'y', 0);
		assert(s.handle(&t, &h, &cursor, &anchor, 'p', 0));
		assert(t.slice(0, t.length(), tmem).compare_to("def\ndef\nghi") == 0);

		s.destroy();
		h.free();
		t.destroy();
	};

	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "abc");
		History h;
		h.init(mem);
		State s;
		s.init(mem);
		usz cursor = 0;
		usz anchor = 0;

		(void)s.handle(&t, &h, &cursor, &anchor, '3', 0);
		(void)s.handle(&t, &h, &cursor, &anchor, 'x', 0);
		assert(t.length() == 0);

		s.destroy();
		h.free();
		t.destroy();
	};
}

fn void test_visual_selection()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "abc\ndef");
		History h;
		h.init(mem);
		State s;
		s.init(mem);
		usz cursor = 0;
		usz anchor = 0;

		(void)s.handle(&t, &h, &cursor, &anchor, 'v', 0);
		(void)s.handle(&t, &h, &cursor, &anchor, 'l', 0);
		(void)s.handle(&t, &h, &cursor, &anchor, 'l', 0);
		assert(cursor == 2);
		assert(anchor == 0);
		assert(s.handle(&t, &h, &cursor, &anchor, 'd', 0));
		assert(t.slice(0, t.length(), tmem).compare_to("\ndef") == 0);
		assert(s.mode == Mode.NORMAL);
		assert(cursor == 0);

		s.destroy();
		h.free();
		t.destroy();
	};

	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "abc\ndef");
		History h;
		h.init(mem);
		State s;
		s.init(mem);
		usz cursor = 0;
		usz anchor = 0;

		(void)s.handle(&t, &h, &cursor, &anchor, 'v', 0);
		(void)s.handle(&t, &h, &cursor, &anchor, 'l', 0);
		(void)s.handle(&t, &h, &cursor, &anchor, 'y', 0);
		assert(s.register_text.compare_to("ab") == 0);
		assert(s.mode == Mode.NORMAL);

		s.destroy();
		h.free();
		t.destroy();
	};
}

fn void test_change_line_enters_insert()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "abc\ndef");
		History h;
		h.init(mem);
		State s;
		s.init(mem);
		usz cursor = 4;
		usz anchor = 4;

		(void)s.handle(&t, &h, &cursor, &anchor, 'c', 0);
		(void)s.handle(&t, &h, &cursor, &anchor, 'c', 0);
		assert(s.mode == Mode.INSERT);
		assert(t.slice(0, t.length(), tmem).compare_to("abc\n") == 0);
		assert(cursor == 4);

		s.destroy();
		h.free();
		t.destroy();
	};
}
fn void test_search_requests()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "abc");
		History h;
		h.init(mem);
		State s;
		s.init(mem);
		usz cursor = 0;
		usz anchor = 0;

		assert(!s.handle(&t, &h, &cursor, &anchor, '/', 0));
		assert(s.take_request() == Request.SEARCH_FORWARD);
		assert(!s.handle(&t, &h, &cursor, &anchor, '?', 0));
		assert(s.take_request() == Request.SEARCH_BACKWARD);
		assert(!s.handle(&t, &h, &cursor, &anchor, ':', 0));
		assert(s.take_request() == Request.COMMAND);
		assert(!s.handle(&t, &h, &cursor, &anchor, 'n', 0));
		assert(s.take_request() == Request.SEARCH_NEXT);
		assert(!s.handle(&t, &h, &cursor, &anchor, 'N', 0));
		assert(s.take_request() == Request.SEARCH_PREV);
		assert(s.take_request() == Request.NONE);

		s.destroy();
		h.free();
		t.destroy();
	};
}
fn void test_motion_matrix_and_bounds()
{
	@pool()
	{
		Harness h;
		h.init(mem, "  one two\nthree-four\n\nlast");
		defer h.destroy();
		(void)h.send("$");
		assert(h.cursor == 8);
		(void)h.send("0");
		assert(h.cursor == 0);
		(void)h.send("^");
		assert(h.cursor == 2);
		(void)h.send("w");
		assert(h.cursor == 6);
		(void)h.send("w");
		assert(h.cursor == 10);
		(void)h.send("e");
		assert(h.cursor == 14);
		(void)h.send("b");
		assert(h.cursor == 10);
		(void)h.press('2');
		(void)h.send("j");
		assert(h.cursor == 22);
		(void)h.send("gg");
		assert(h.cursor == 2);
		(void)h.send("2G");
		assert(h.cursor == 10);
		(void)h.send("G");
		assert(h.cursor == 22);
		(void)h.send("3gg");
		assert(h.cursor == h.table.line_start(2));
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "foo(bar baz)");
		defer h.destroy();
		(void)h.send("w");
		assert(h.cursor == 3);
		(void)h.send("w");
		assert(h.cursor == 4);
		(void)h.send("0");
		(void)h.send("e");
		assert(h.cursor == 2);
		(void)h.send("0");
		(void)h.send("E");
		assert(h.cursor == 6);
		(void)h.send("0");
		(void)h.send("W");
		assert(h.cursor == 8);
		(void)h.send("B");
		assert(h.cursor == 0);
		(void)h.send("W");
		assert(h.cursor == 8);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "one two");
		defer h.destroy();
		(void)h.send("3l");
		assert(h.cursor == 3);
		(void)h.send("l");
		assert(h.cursor == 4);
		(void)h.send("$");
		assert(h.cursor == 6);
		(void)h.send("ge");
		assert(h.cursor == 2);
		(void)h.send("gE");
		assert(h.cursor == 2);
		(void)h.send("3l");
		(void)h.send("gE");
		assert(h.cursor == 2);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc-def-ghi");
		defer h.destroy();
		(void)h.send("f-");
		assert(h.cursor == 3);
		(void)h.send(";");
		assert(h.cursor == 7);
		(void)h.send("$2F-");
		assert(h.cursor == 3);
		(void)h.send("0");
		(void)h.send("2t-");
		assert(h.cursor == 6);
		(void)h.send("$");
		(void)h.send("T-");
		assert(h.cursor == 8);
		(void)h.send("0");
		(void)h.send("2f-");
		assert(h.cursor == 7);
		(void)h.send(",");
		assert(h.cursor == 3);
		(void)h.send("n");
		assert(h.cursor == 3);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "a(b[c]{d})e");
		defer h.destroy();
		(void)h.send("l");
		assert(h.cursor == 1);
		(void)h.send("%");
		assert(h.cursor == 9);
		(void)h.send("%");
		assert(h.cursor == 1);
		(void)h.send("5l");
		assert(h.cursor == 6);
		(void)h.send("%");
		assert(h.cursor == 8);
		(void)h.send("%");
		assert(h.cursor == 6);
		(void)h.send("0");
		(void)h.send("h");
		assert(h.cursor == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "aé😀z");
		defer h.destroy();
		(void)h.send("l");
		assert(h.cursor == 1);
		(void)h.send("l");
		assert(h.cursor == 3);
		(void)h.send("l");
		assert(h.cursor == 7);
		(void)h.send("$");
		assert(h.cursor == 7);
		(void)h.send("h");
		assert(h.cursor == 3);
		(void)h.send("h");
		assert(h.cursor == 1);
		(void)h.send("0");
		assert(h.cursor == 0);
		(void)h.send("lll");
		(void)h.send("j");
		assert(h.cursor == 7);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "");
		defer h.destroy();
		assert(!h.send("hjklwbeGgg0$^%"));
		assert(!h.send("gg"));
		assert(!h.send("G"));
		assert(h.cursor == 0);
		assert(h.cursor_valid());
	};
}

fn void test_insert_mode_keys_and_replace()
{
	@pool()
	{
		Harness h;
		h.init(mem, "one\n two");
		defer h.destroy();
		(void)h.press('i');
		assert(h.type_text("AB"));
		(void)h.key(vim::KeyKind.LEFT);
		(void)h.key(vim::KeyKind.BACKSPACE);
		(void)h.key(vim::KeyKind.DELETE);
		assert(h.text(tmem).compare_to("one\n two") == 0);
		(void)h.key(vim::KeyKind.HOME);
		(void)h.key(vim::KeyKind.END);
		(void)h.key(vim::KeyKind.UP);
		(void)h.key(vim::KeyKind.DOWN);
		(void)h.key(vim::KeyKind.ESC);
		assert(h.state.mode == Mode.NORMAL);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc def");
		defer h.destroy();
		(void)h.press('A');
		(void)h.type_text("  ghi");
		(void)h.key(vim::KeyKind.CTRL_W);
		assert(h.text(tmem).compare_to("abc def  ") == 0);
		(void)h.key(vim::KeyKind.CTRL_U);
		assert(h.text(tmem).compare_to("") == 0);
		(void)h.key(vim::KeyKind.ENTER);
		(void)h.type_text("next");
		(void)h.key(vim::KeyKind.TAB);
		(void)h.key(vim::KeyKind.ESC);
		assert(h.text(tmem).compare_to("\nnext\t") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		(void)h.send("\"ayl");
		assert(h.text(tmem).compare_to("abc") == 0);
		assert(h.state.register_text.compare_to("a") == 0);
		(void)h.press('i');
		(void)h.key(vim::KeyKind.CTRL_R);
		(void)h.press('a');
		(void)h.key(vim::KeyKind.ESC);
		assert(h.text(tmem).compare_to("aabc") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc\nxyz");
		defer h.destroy();
		(void)h.send("j0");
		(void)h.press('R');
		assert(h.state.mode == Mode.REPLACE);
		(void)h.type_text("1234");
		(void)h.key(vim::KeyKind.ESC);
		assert(h.text(tmem).compare_to("abc\n1234") == 0);
		assert(h.cursor == 7);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "aé");
		defer h.destroy();
		(void)h.press('i');
		(void)h.type_text("X");
		(void)h.key(vim::KeyKind.BACKSPACE);
		(void)h.key(vim::KeyKind.DELETE);
		(void)h.key(vim::KeyKind.ESC);
		assert(h.text(tmem).compare_to("é") == 0);
		assert(h.cursor_valid());
	};
}

fn void test_operator_matrix()
{
	@pool()
	{
		Harness h;
		h.init(mem, "abc def\nghi");
		defer h.destroy();
		assert(h.send("x"));
		assert(h.text(tmem).compare_to("bc def\nghi") == 0);
		assert(h.send("2x"));
		assert(h.text(tmem).compare_to(" def\nghi") == 0);
		(void)h.send("l");
		assert(h.send("X"));
		assert(h.text(tmem).compare_to("def\nghi") == 0);
		assert(h.send("sZ"));
		assert(h.state.mode == Mode.INSERT);
		(void)h.key(vim::KeyKind.ESC);
		assert(h.text(tmem).compare_to("Zef\nghi") == 0);
		assert(h.send("D"));
		assert(h.text(tmem).compare_to("\nghi") == 0);
		(void)h.send("C");
		assert(h.state.mode == Mode.INSERT);
		(void)h.type_text("AB");
		(void)h.key(vim::KeyKind.ESC);
		assert(h.text(tmem).compare_to("AB\nghi") == 0);
		(void)h.send("Y");
		assert(h.send("P"));
		assert(h.text(tmem).compare_to("AB\nAB\nghi") == 0);
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("AB\nghi") == 0);
		(void)h.send("G");
		assert(h.send("dd"));
		assert(h.text(tmem).compare_to("AB") == 0);
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("AB\nghi") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc def\nghi");
		defer h.destroy();
		assert(h.send("rZ"));
		assert(h.text(tmem).compare_to("Zbc def\nghi") == 0);
		assert(h.send("3rX"));
		assert(h.text(tmem).compare_to("XXX def\nghi") == 0);
		(void)h.send("0l");
		(void)h.send("9rQ");
		assert(h.text(tmem).compare_to("XXX def\nghi") == 0);
		(void)h.send("0");
		assert(h.send("~"));
		assert(h.text(tmem).compare_to("xXX def\nghi") == 0);
		(void)h.send("0gU$");
		assert(h.text(tmem).compare_to("XXX DEF\nghi") == 0);
		(void)h.send("0g~$");
		assert(h.text(tmem).compare_to("xxx def\nghi") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "one\ntwo\nthree");
		defer h.destroy();
		assert(h.send("J"));
		assert(h.text(tmem).compare_to("one two\nthree") == 0);
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("one\ntwo\nthree") == 0);
		(void)h.send("gg");
		assert(h.send("3J"));
		assert(h.text(tmem).compare_to("one two three") == 0);
		assert(h.send(">>"));
		assert(h.text(tmem).compare_to("\tone two three") == 0);
		assert(h.send("<<"));
		assert(h.text(tmem).compare_to("one two three") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		assert(h.send("x"));
		assert(h.text(tmem).compare_to("bc") == 0);
		assert(h.send("."));
		assert(h.text(tmem).compare_to("c") == 0);
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("bc") == 0);
		(void)h.send("0");
		assert(h.send("2."));
		assert(h.text(tmem).compare_to("") == 0);
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("bc") == 0);
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("abc") == 0);
		assert(h.cursor_valid());
	};
}

fn void test_text_objects_matrix()
{
	@pool()
	{
		Harness h;
		h.init(mem, "one two");
		defer h.destroy();
		assert(h.send("diw"));
		assert(h.text(tmem).compare_to(" two") == 0);
		assert(h.state.register_text.compare_to("one") == 0);
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("one two") == 0);
		(void)h.send("0");
		assert(h.send("daw"));
		assert(h.text(tmem).compare_to("two") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "one  two");
		defer h.destroy();
		(void)h.send("0lll");
		assert(h.send("diw"));
		assert(h.text(tmem).compare_to("onetwo") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "foo(bar)");
		defer h.destroy();
		(void)h.send("0lll");
		assert(h.send("diw"));
		assert(h.text(tmem).compare_to("foobar)") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "a(b[c]d)e");
		defer h.destroy();
		(void)h.send("0l");
		assert(h.send("di("));
		assert(h.text(tmem).compare_to("a()e") == 0);
		assert(h.send("u"));
		(void)h.send("0l");
		assert(h.send("da("));
		assert(h.text(tmem).compare_to("ae") == 0);
		assert(h.send("u"));
		(void)h.send("0lll");
		assert(h.send("di["));
		assert(h.text(tmem).compare_to("a(b[]d)e") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "x{a[b]c}y");
		defer h.destroy();
		(void)h.send("0ll");
		assert(h.send("di{"));
		assert(h.text(tmem).compare_to("x{}y") == 0);
		assert(h.send("u"));
		(void)h.send("0ll");
		assert(h.send("da{"));
		assert(h.text(tmem).compare_to("xy") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "say \"hello\" now");
		defer h.destroy();
		(void)h.send("0lll");
		assert(h.send("di\""));
		assert(h.text(tmem).compare_to("say \"\" now") == 0);
		assert(h.send("u"));
		(void)h.send("0");
		assert(h.send("da\""));
		assert(h.text(tmem).compare_to("say  now") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "a 'bc' d `ef` g");
		defer h.destroy();
		assert(h.send("0f'di'"));
		assert(h.text(tmem).compare_to("a '' d `ef` g") == 0);
		assert(h.send("u"));
		assert(h.send("0f`di`"));
		assert(h.text(tmem).compare_to("a 'bc' d `` g") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		assert(!h.send("di(di[di{di\"di'"));
		assert(h.text(tmem).compare_to("abc") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "one\ntwo\n\nthree\nfour\n");
		defer h.destroy();
		(void)h.send("j");
		assert(h.send("dip"));
		assert(h.text(tmem).compare_to("\nthree\nfour\n") == 0);
		assert(h.state.register_linewise);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "one\ntwo\n\nthree\nfour\n");
		defer h.destroy();
		(void)h.send("j");
		assert(h.send("dap"));
		assert(h.text(tmem).compare_to("three\nfour\n") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "one\ntwo\n\nthree\nfour\n");
		defer h.destroy();
		(void)h.send("3j");
		assert(h.send("dap"));
		assert(h.text(tmem).compare_to("one\ntwo\n\n") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "one two");
		defer h.destroy();
		assert(h.send("ciwX"));
		assert(h.state.mode == Mode.INSERT);
		(void)h.key(vim::KeyKind.ESC);
		assert(h.text(tmem).compare_to("X two") == 0);
		(void)h.send("0");
		assert(!h.send("yiw"));
		assert(h.state.register_text.compare_to("X") == 0);
		assert(h.cursor_valid());
	};
}

fn void test_registers_and_clipboard()
{
	@pool()
	{
		Harness h;
		h.init(mem, "one two");
		defer h.destroy();
		(void)h.send("\"aye");
		(void)h.send("w");
		(void)h.send("\"Aye");
		assert(h.state.named[0].text.compare_to("onetwo") == 0);
		(void)h.send("0");
		assert(h.send("\"aP"));
		assert(h.text(tmem).compare_to("onetwoone two") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc def");
		defer h.destroy();
		(void)h.send("ye");
		assert(h.state.yank_valid);
		assert(h.state.yank_text.compare_to("abc") == 0);
		assert(h.state.register_text.compare_to("abc") == 0);
		(void)h.send("w");
		assert(h.send("x"));
		assert(h.state.register_text.compare_to("d") == 0);
		assert(h.state.yank_text.compare_to("abc") == 0);
		assert(h.send("\"0P"));
		assert(h.text(tmem).compare_to("abc abcef") == 0);
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("abc ef") == 0);
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("abc def") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc\ndef");
		defer h.destroy();
		(void)h.send("ye");
		assert(h.state.register_text.compare_to("abc") == 0);
		assert(h.send("\"_dd"));
		assert(h.text(tmem).compare_to("def") == 0);
		assert(h.state.register_text.compare_to("abc") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "one two");
		defer h.destroy();
		(void)h.send("\"aye");
		(void)h.send("w");
		(void)h.send("\"Aye");
		assert(h.state.named[0].text.compare_to("onetwo") == 0);
		(void)h.send("0");
		assert(h.send("\"aP"));
		assert(h.text(tmem).compare_to("onetwoone two") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		vim_test_helpers::test_clipboard_reset();
		Harness h;
		h.init(mem, "hi there");
		defer h.destroy();
		vim_test_helpers::test_clipboard_enable(&h.state);
		(void)h.send("\"+ye");
		assert(vim_test_helpers::test_clipboard_view().compare_to("hi") == 0);
		assert(h.state.clipboard_plus.text.compare_to("hi") == 0);
		vim_test_helpers::test_clipboard_set("XYZ");
		assert(h.send("\"*P"));
		assert(h.text(tmem).compare_to("XYZhi there") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		vim_test_helpers::test_clipboard_reset();
		Harness h;
		h.init(mem, "line1\nline2");
		defer h.destroy();
		vim_test_helpers::test_clipboard_enable(&h.state);
		(void)h.send("\"+yy");
		assert(vim_test_helpers::test_clipboard_view().compare_to("line1\n") == 0);
		(void)h.send("j");
		assert(h.send("\"+p"));
		assert(h.text(tmem).compare_to("line1\nline2\nline1") == 0);
		assert(h.cursor_valid());
	};
}

fn void test_visual_matrix()
{
	@pool()
	{
		Harness h;
		h.init(mem, "abcd");
		defer h.destroy();
		(void)h.send("vllo");
		assert(h.state.mode == Mode.VISUAL);
		assert(h.cursor == 0);
		assert(h.anchor == 2);
		(void)h.send("y");
		assert(h.state.mode == Mode.NORMAL);
		assert(h.state.register_text.compare_to("abc") == 0);
		assert(h.cursor == 0);
		(void)h.send("gv");
		assert(h.state.mode == Mode.VISUAL);
		assert(h.send("d"));
		assert(h.text(tmem).compare_to("d") == 0);
		assert(h.state.mode == Mode.NORMAL);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "one\ntwo\nthree");
		defer h.destroy();
		(void)h.send("Vjd");
		assert(h.text(tmem).compare_to("three") == 0);
		assert(h.state.register_text.compare_to("one\ntwo") == 0);
		assert(h.state.register_linewise);
		assert(h.state.mode == Mode.NORMAL);
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("one\ntwo\nthree") == 0);
		(void)h.send("ggVjy");
		assert(h.state.register_text.compare_to("one\ntwo") == 0);
		assert(h.state.mode == Mode.NORMAL);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		(void)h.send("vlc");
		assert(h.state.mode == Mode.INSERT);
		(void)h.type_text("X");
		(void)h.key(vim::KeyKind.ESC);
		assert(h.text(tmem).compare_to("Xc") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abcd");
		defer h.destroy();
		(void)h.send("vly");
		assert(h.state.register_text.compare_to("ab") == 0);
		(void)h.send("0llvlp");
		assert(h.text(tmem).compare_to("abab") == 0);
		assert(h.state.mode == Mode.NORMAL);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		(void)h.send("v");
		assert(h.state.mode == Mode.VISUAL);
		(void)h.key(vim::KeyKind.ESC);
		assert(h.state.mode == Mode.NORMAL);
		(void)h.send("V");
		assert(h.state.mode == Mode.VISUAL_LINE);
		(void)h.press('v');
		assert(h.state.mode == Mode.VISUAL);
		(void)h.press('V');
		assert(h.state.mode == Mode.VISUAL_LINE);
		(void)h.press('V');
		assert(h.state.mode == Mode.NORMAL);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc def");
		defer h.destroy();
		(void)h.send("Vjjj");
		assert(h.state.mode == Mode.VISUAL_LINE);
		(void)h.send(">");
		assert(h.text(tmem).compare_to("\tabc def") == 0);
		assert(h.state.mode == Mode.NORMAL);
		assert(h.cursor_valid());
	};
}

fn void test_repeat_macros_and_undo_groups()
{
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		assert(h.send("o"));
		(void)h.type_text("def");
		(void)h.key(vim::KeyKind.ESC);
		assert(h.text(tmem).compare_to("abc\ndef") == 0);
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("abc") == 0);
		assert(!h.send(""));
		(void)h.key(vim::KeyKind.CTRL_R);
		assert(h.text(tmem).compare_to("abc\ndef") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc def");
		defer h.destroy();
		(void)h.send("cwXYZ");
		assert(h.state.mode == Mode.INSERT);
		(void)h.key(vim::KeyKind.ESC);
		assert(h.text(tmem).compare_to("XYZ def") == 0);
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("abc def") == 0);
		(void)h.key(vim::KeyKind.CTRL_R);
		assert(h.text(tmem).compare_to("XYZ def") == 0);
		(void)h.send("w");
		assert(h.send("."));
		assert(h.text(tmem).compare_to("XYZ XYZ") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		(void)h.send("A");
		(void)h.type_text("!");
		(void)h.key(vim::KeyKind.ESC);
		assert(h.text(tmem).compare_to("abc!") == 0);
		(void)h.send("0");
		assert(h.send("."));
		assert(h.text(tmem).compare_to("abc!!") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		(void)h.send("yy");
		assert(h.send("2p"));
		assert(h.text(tmem).compare_to("abc\nabc\nabc") == 0);
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("abc") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		assert(h.send("x"));
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("abc") == 0);
		(void)h.send("0");
		assert(h.send("x"));
		assert(h.text(tmem).compare_to("bc") == 0);
		assert(!h.key(vim::KeyKind.CTRL_R));
		assert(h.text(tmem).compare_to("bc") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abcdef");
		defer h.destroy();
		assert(h.send("qaxq"));
		assert(h.text(tmem).compare_to("bcdef") == 0);
		assert(h.send("2@a"));
		assert(h.text(tmem).compare_to("def") == 0);
		assert(h.send("@@"));
		assert(h.text(tmem).compare_to("ef") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		assert(h.send("x"));
		assert(h.text(tmem).compare_to("bc") == 0);
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("abc") == 0);
		(void)h.send("0");
		assert(h.send("x"));
		assert(h.text(tmem).compare_to("bc") == 0);
		assert(!h.key(vim::KeyKind.CTRL_R));
		assert(h.text(tmem).compare_to("bc") == 0);
		assert(h.cursor_valid());
	};
}

fn void test_search_word_and_helpers()
{
	@pool()
	{
		Harness h;
		h.init(mem, "foo bar foo baz foo");
		defer h.destroy();
		(void)h.send("*");
		assert(h.cursor == 8);
		assert(h.state.search_pattern.compare_to("foo") == 0);
		(void)h.send("*");
		assert(h.cursor == 16);
		(void)h.send("#");
		assert(h.cursor == 8);
		(void)h.send("#");
		assert(h.cursor == 0);
		(void)h.send("#");
		assert(h.cursor == 16);
		(void)h.send("*");
		assert(h.cursor == 0);
		(void)h.send("n");
		assert(h.cursor == 8);
		(void)h.send("N");
		assert(h.cursor == 0);
		(void)h.send("2n");
		assert(h.cursor == 16);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc xyz abc");
		defer h.destroy();
		(void)h.send("0w");
		assert(h.cursor == 4);
		(void)h.send("*");
		assert(h.state.search_pattern.compare_to("xyz") == 0);
		assert(h.cursor == 4);
		(void)h.send("#");
		assert(h.cursor == 4);
		usz start;
		assert(search_find(&h.table, 0, "abc", true, false, false, &start));
		assert(start == 0);
		assert(search_find(&h.table, 1, "abc", true, true, true, &start));
		assert(start == 8);
		assert(!search_find(&h.table, 9, "abc", true, false, true, &start));
		assert(search_find(&h.table, 9, "abc", true, true, true, &start));
		assert(start == 0);
		assert(search_find(&h.table, 8, "abc", false, true, false, &start));
		assert(start == 0);
		assert(!search_find(&h.table, 0, "zzz", true, true, false, &start));
		assert(search_find(&h.table, 0, "a.c", false, true, false, &start) == false);
		@pool()
		{
			String word = search_word_at(&h.table, 0, tmem);
			assert(word.compare_to("abc") == 0);
		};
	};
}

fn void test_ex_ranges_and_substitution()
{
	@pool()
	{
		ExRange r;
		usz pos = 0;
		assert(ex_parse_range("%s/a/b/g", &pos, &r));
		assert(r.present && r.percent);
		assert(pos == 1);
		pos = 0;
		assert(ex_parse_range("1,3s/a/b/", &pos, &r));
		assert(r.present && !r.percent && r.start_line == 1 && r.end_line == 3);
		pos = 0;
		assert(ex_parse_range(".,$s/a/b/", &pos, &r));
		assert(r.present && r.start_line == 0 && r.end_line == -1);
		pos = 0;
		assert(ex_parse_range("$s/a/b/", &pos, &r));
		assert(r.present && r.start_line == -1 && r.end_line == -1);
		pos = 0;
		assert(ex_parse_range("s/a/b/", &pos, &r));
		assert(!r.present);
		assert(pos == 0);
		pos = 0;
		assert(!ex_parse_range("1,s/a/b/", &pos, &r));
		usz first;
		usz last;
		assert(ex_range_resolve({ .present = true, .start_line = 1, .end_line = 3 }, 1, 5, &first, &last));
		assert(first == 0 && last == 2);
		assert(ex_range_resolve({ .present = true, .percent = true }, 3, 5, &first, &last));
		assert(first == 0 && last == 4);
		assert(ex_range_resolve({ .present = true, .start_line = 0, .end_line = -1 }, 2, 5, &first, &last));
		assert(first == 2 && last == 4);
		assert(ex_range_resolve({ }, 2, 5, &first, &last));
		assert(first == 2 && last == 2);
		assert(ex_range_resolve({ .present = true, .start_line = 4, .end_line = 2 }, 0, 5, &first, &last));
		assert(first == 1 && last == 3);
	};
	@pool()
	{
		ExSubstitution sub;
		assert(ex_parse_substitute("/foo/bar/g", tmem, &sub));
		assert(sub.pattern.compare_to("foo") == 0 && sub.replacement.compare_to("bar") == 0 && sub.global);
		assert(ex_parse_substitute("#a/b#x/y#", tmem, &sub));
		assert(sub.pattern.compare_to("a/b") == 0 && sub.replacement.compare_to("x/y") == 0 && !sub.global);
		assert(ex_parse_substitute("/a\\/b/c/", tmem, &sub));
		assert(sub.pattern.compare_to("a/b") == 0 && sub.replacement.compare_to("c") == 0);
		assert(ex_parse_substitute("/a//", tmem, &sub));
		assert(sub.replacement.len == 0);
		assert(ex_parse_substitute("/a/b", tmem, &sub));
		assert(sub.pattern.compare_to("a") == 0 && sub.replacement.compare_to("b") == 0);
		assert(!ex_parse_substitute("/a/b/x", tmem, &sub));
		assert(!ex_parse_substitute("/a", tmem, &sub));
		assert(!ex_parse_substitute("", tmem, &sub));
		assert(!ex_parse_substitute(" /a/b/", tmem, &sub));
	};
	@pool()
	{
		Harness h;
		h.init(mem, "foo bar foo\nfoo");
		defer h.destroy();
		int count = ex_substitute(&h.table, &h.history, &h.cursor, { }, "foo", "baz", false, 0, tmem);
		assert(count == 1);
		assert(h.text(tmem).compare_to("baz bar foo\nfoo") == 0);
		count = ex_substitute(&h.table, &h.history, &h.cursor, { }, "foo", "qux", true, 0, tmem);
		assert(count == 1);
		assert(h.text(tmem).compare_to("baz bar qux\nfoo") == 0);
		count = ex_substitute(
			&h.table,
			&h.history,
			&h.cursor,
			{ .present = true, .percent = true },
			"foo",
			"z",
			true,
			0,
			tmem
		);
		assert(count == 1);
		assert(h.text(tmem).compare_to("baz bar qux\nz") == 0);
		h.cursor = 0;
		count = ex_substitute(
			&h.table,
			&h.history,
			&h.cursor,
			{ .present = true, .start_line = 2, .end_line = 2 },
			"z",
			"line",
			false,
			0,
			tmem
		);
		assert(count == 1);
		assert(h.text(tmem).compare_to("baz bar qux\nline") == 0);
		count = ex_substitute(
			&h.table,
			&h.history,
			&h.cursor,
			{ .present = true, .percent = true },
			"missing",
			"x",
			true,
			0,
			tmem
		);
		assert(count == 0);
		assert(h.text(tmem).compare_to("baz bar qux\nline") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "aé b aé\né");
		defer h.destroy();
		int count = ex_substitute(
			&h.table,
			&h.history,
			&h.cursor,
			{ .present = true, .percent = true },
			"é",
			"ü",
			true,
			0,
			tmem
		);
		assert(count == 3);
		assert(h.text(tmem).compare_to("aü b aü\nü") == 0);
		assert(h.cursor_valid());
	};
}

fn void test_noop_and_last_line_edge_cases()
{
	@pool()
	{
		Harness h;
		h.init(mem, "");
		defer h.destroy();
		assert(!h.send("x"));
		assert(!h.send("X"));
		assert(!h.send("dd"));
		assert(!h.send("D"));
		assert(!h.send("p"));
		assert(!h.send("P"));
		assert(!h.send("J"));
		assert(!h.send("~"));
		assert(!h.send("rX"));
		assert(!h.send("diw"));
		assert(!h.send("di("));
		assert(!h.send("u"));
		assert(!h.key(vim::KeyKind.CTRL_R));
		assert(!h.send("."));
		assert(!h.send("dd"));
		(void)h.send("gg");
		(void)h.send("G");
		assert(h.cursor == 0);
		assert(h.text(tmem).len == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc\n");
		defer h.destroy();
		(void)h.send("G");
		assert(h.cursor == 4);
		assert(h.send("x") == false);
		assert(h.send("dd"));
		assert(h.text(tmem).compare_to("abc") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "line1\nline2");
		defer h.destroy();
		assert(h.send("dd"));
		assert(h.text(tmem).compare_to("line2") == 0);
		assert(h.cursor == 0);
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("line1\nline2") == 0);
		(void)h.send("j");
		assert(h.send("dd"));
		assert(h.text(tmem).compare_to("line1") == 0);
		assert(h.cursor == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		assert(h.send("cc"));
		assert(h.state.mode == Mode.INSERT);
		(void)h.key(vim::KeyKind.ESC);
		assert(h.text(tmem).compare_to("") == 0);
		assert(h.cursor == 0);
		assert(h.cursor_valid());
	};
}

fn void test_linewise_charwise_and_counts()
{
	@pool()
	{
		Harness h;
		h.init(mem, "a\nb\nc\nd");
		defer h.destroy();
		assert(h.send("2dd"));
		assert(h.text(tmem).compare_to("c\nd") == 0);
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("a\nb\nc\nd") == 0);
		(void)h.send("gg");
		(void)h.send("2yy");
		assert(h.state.register_text.compare_to("a\nb") == 0);
		assert(h.state.register_linewise);
		assert(h.send("p"));
		assert(h.text(tmem).compare_to("a\na\nb\nb\nc\nd") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "a\nb\nc\nd");
		defer h.destroy();
		(void)h.send("3cc");
		assert(h.state.mode == Mode.INSERT);
		(void)h.type_text("X");
		(void)h.key(vim::KeyKind.ESC);
		assert(h.text(tmem).compare_to("X\nd") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc\ndef");
		defer h.destroy();
		(void)h.press('S');
		assert(h.state.mode == Mode.INSERT);
		(void)h.type_text("X");
		(void)h.key(vim::KeyKind.ESC);
		assert(h.text(tmem).compare_to("X\ndef") == 0);
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("abc\ndef") == 0);
		(void)h.send("0");
		assert(h.send("C"));
		assert(h.state.mode == Mode.INSERT);
		(void)h.type_text("Y");
		(void)h.key(vim::KeyKind.ESC);
		assert(h.text(tmem).compare_to("Y\ndef") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc\ndef");
		defer h.destroy();
		(void)h.send("Y");
		assert(h.send("p"));
		assert(h.text(tmem).compare_to("abc\nabc\ndef") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abcd");
		defer h.destroy();
		(void)h.send("yl");
		assert(h.state.register_text.compare_to("a") == 0);
		assert(h.send("p"));
		assert(h.text(tmem).compare_to("aabcd") == 0);
		assert(h.cursor == 1);
		assert(h.send("u"));
		(void)h.send("0");
		assert(h.send("P"));
		assert(h.text(tmem).compare_to("aabcd") == 0);
		assert(h.cursor == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "a\nb\nc");
		defer h.destroy();
		assert(h.send("2>>"));
		assert(h.text(tmem).compare_to("\ta\n\tb\nc") == 0);
		assert(h.send("u"));
		(void)h.send("gg");
		assert(h.send(">j"));
		assert(h.text(tmem).compare_to("\ta\n\tb\nc") == 0);
		assert(h.send("u"));
		(void)h.send("gg");
		assert(h.send("2>>"));
		assert(h.send("2<<"));
		assert(h.text(tmem).compare_to("a\nb\nc") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abcd");
		defer h.destroy();
		(void)h.send("yy");
		(void)h.send("j");
		(void)h.send("Vp");
		assert(h.text(tmem).compare_to("abcd") == 0);
		assert(h.state.mode == Mode.NORMAL);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "one\ntwo");
		defer h.destroy();
		(void)h.send("yy");
		(void)h.send("j");
		(void)h.send("Vp");
		assert(h.text(tmem).compare_to("one\none") == 0);
		assert(h.state.mode == Mode.NORMAL);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abcd");
		defer h.destroy();
		(void)h.key(vim::KeyKind.ESC);
		(void)h.send("d");
		(void)h.key(vim::KeyKind.ESC);
		assert(h.send("x"));
		assert(h.text(tmem).compare_to("bcd") == 0);
		(void)h.send("g");
		(void)h.press('Z');
		(void)h.send("j");
		(void)h.send("\"?");
		assert(h.send("x"));
		assert(h.text(tmem).compare_to("cd") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		(void)h.press('i');
		(void)h.type_text("XY");
		(void)h.key(vim::KeyKind.CTRL_H);
		assert(h.text(tmem).compare_to("Xabc") == 0);
		(void)h.key(vim::KeyKind.ESC);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc\ndef");
		defer h.destroy();
		assert(h.send("dd"));
		assert(h.text(tmem).compare_to("def") == 0);
		assert(h.send("."));
		assert(h.text(tmem).compare_to("") == 0);
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("def") == 0);
		assert(h.cursor_valid());
	};
}
fn void test_ex_substitution_undo_grouping_and_utf8_cursor()
{
	@pool()
	{
		Harness h;
		h.init(mem, "a\nb\nc\nd");
		defer h.destroy();
		assert(h.send("3J"));
		assert(h.text(tmem).compare_to("a b c\nd") == 0);
		int count = h.state.apply_substitution(
			&h.table,
			&h.history,
			&h.cursor,
			&h.anchor,
			{ },
			"a b c",
			"X",
			false,
			0,
			tmem
		);
		assert(count == 1);
		assert(h.text(tmem).compare_to("X\nd") == 0);
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("a b c\nd") == 0);
		assert(h.key(vim::KeyKind.CTRL_R));
		assert(h.text(tmem).compare_to("X\nd") == 0);
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("a b c\nd") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "aéx");
		defer h.destroy();
		(void)h.send("$");
		assert(h.cursor == 3);
		int count = h.state.apply_substitution(
			&h.table,
			&h.history,
			&h.cursor,
			&h.anchor,
			{ },
			"a",
			"zz",
			false,
			0,
			tmem
		);
		assert(count == 1);
		assert(h.text(tmem).compare_to("zzéx") == 0);
		assert(h.cursor == 2);
		assert(h.cursor_valid());
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("aéx") == 0);
		assert(h.cursor_valid());
	};
}

fn void test_counts_text_objects_registers_and_inserts()
{
	@pool()
	{
		Harness h;
		h.init(mem, "one two three");
		defer h.destroy();
		assert(h.send("d2iw"));
		assert(h.text(tmem).compare_to(" three") == 0);
		assert(h.state.count == 0);
		assert(h.send("x"));
		assert(h.text(tmem).compare_to("three") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "one two three");
		defer h.destroy();
		assert(h.send("2diw"));
		assert(h.text(tmem).compare_to(" three") == 0);
		assert(h.state.count == 0);
		assert(h.send("x"));
		assert(h.text(tmem).compare_to("three") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		(void)h.send("\"ayl");
		assert(h.send("2\"aP"));
		assert(h.state.count == 0);
		assert(h.text(tmem).compare_to("aaabc") == 0);
		assert(h.send("x"));
		assert(h.text(tmem).compare_to("aabc") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abcd\nefgh\nijkl");
		defer h.destroy();
		assert(h.send("2D"));
		assert(h.state.count == 0);
		assert(h.text(tmem).compare_to("\nijkl") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abcd\nefgh\nijkl");
		defer h.destroy();
		(void)h.send("ll");
		assert(h.send("2C"));
		assert(h.state.count == 0);
		assert(h.state.mode == Mode.INSERT);
		(void)h.type_text("X");
		(void)h.key(vim::KeyKind.ESC);
		assert(h.text(tmem).compare_to("abX\nijkl") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		(void)h.send("3i");
		(void)h.type_text("XY");
		(void)h.key(vim::KeyKind.ESC);
		assert(h.text(tmem).compare_to("XYXYXYabc") == 0);
		assert(h.state.mode == Mode.NORMAL);
		assert(h.state.count == 0);
		assert(h.send("u"));
		assert(h.text(tmem).compare_to("abc") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "x");
		defer h.destroy();
		(void)h.send("iA");
		(void)h.key(vim::KeyKind.ESC);
		assert(h.text(tmem).compare_to("Ax") == 0);
		(void)h.send("0");
		assert(h.send("3."));
		assert(h.text(tmem).compare_to("AAAAx") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		(void)h.send("2o");
		assert(h.text(tmem).compare_to("abc\n\n") == 0);
		(void)h.type_text("X");
		(void)h.key(vim::KeyKind.ESC);
		assert(h.text(tmem).compare_to("abc\nX\n") == 0);
		assert(h.state.count == 0);
		assert(h.cursor_valid());
	};
}

fn void test_visual_register_blank_line_paste_and_arming()
{
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		(void)h.send("vl\"ad");
		assert(h.state.mode == Mode.NORMAL);
		assert(h.text(tmem).compare_to("c") == 0);
		assert(h.state.named[0].valid);
		assert(h.state.named[0].text.compare_to("ab") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "a\n\nb");
		defer h.destroy();
		(void)h.send("jyy");
		assert(h.state.register_valid && h.state.register_linewise);
		assert(h.state.register_text.len == 0);
		assert(h.send("p"));
		assert(h.text(tmem).compare_to("a\n\n\nb") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "a\n\nb");
		defer h.destroy();
		(void)h.send("jdd");
		assert(h.text(tmem).compare_to("a\nb") == 0);
		assert(h.send("P"));
		assert(h.text(tmem).compare_to("a\n\nb") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "a\nb");
		defer h.destroy();
		vim_test_helpers::test_clipboard_reset();
		vim_test_helpers::test_clipboard_enable(&h.state);
		vim_test_helpers::test_clipboard_set("\n");
		bool linewise;
		bool valid;
		String clip = h.state.read_register('+', tmem, &linewise, &valid);
		assert(valid && linewise && clip.len == 0);
		assert(h.send("\"+p"));
		assert(h.text(tmem).compare_to("a\n\nb") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "a\nb");
		defer h.destroy();
		(void)h.send("\"ayy");
		(void)h.send("\"bJ");
		assert(h.text(tmem).compare_to("a b") == 0);
		assert(h.state.register_name == 0 && !h.state.register_armed);
		assert(h.send("p"));
		assert(h.text(tmem).compare_to("a b\na") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		(void)h.send("\"ayl");
		(void)h.send("\"b~");
		assert(h.text(tmem).compare_to("Abc") == 0);
		assert(h.state.register_name == 0 && !h.state.register_armed);
		assert(h.send("p"));
		assert(h.text(tmem).compare_to("Abac") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "a\n\nb");
		defer h.destroy();
		(void)h.send("\"ayy");
		(void)h.send("j");
		(void)h.send("\"bx");
		(void)h.send("\"bD");
		assert(h.state.register_name == 0 && !h.state.register_armed);
		assert(h.send("p"));
		assert(h.text(tmem).compare_to("a\n\na\nb") == 0);
		assert(h.cursor_valid());
	};
}

fn void test_replace_restore_and_tab_overwrite()
{
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		(void)h.press('R');
		(void)h.type_text("12");
		(void)h.key(vim::KeyKind.BACKSPACE);
		assert(h.text(tmem).compare_to("1bc") == 0);
		(void)h.key(vim::KeyKind.ESC);
		assert(h.state.mode == Mode.NORMAL);
		assert(h.text(tmem).compare_to("1bc") == 0);
		assert(h.cursor == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		(void)h.press('R');
		(void)h.type_text("12");
		(void)h.key(vim::KeyKind.BACKSPACE);
		(void)h.key(vim::KeyKind.BACKSPACE);
		assert(h.text(tmem).compare_to("abc") == 0);
		(void)h.key(vim::KeyKind.ESC);
		assert(h.cursor == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abcdef");
		defer h.destroy();
		(void)h.press('R');
		(void)h.key(vim::KeyKind.TAB);
		(void)h.key(vim::KeyKind.TAB);
		assert(h.text(tmem).compare_to("\t\tcdef") == 0);
		(void)h.key(vim::KeyKind.ESC);
		assert(h.state.mode == Mode.NORMAL);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		(void)h.send("ll");
		(void)h.press('R');
		(void)h.type_text("XY");
		assert(h.text(tmem).compare_to("abXY") == 0);
		(void)h.key(vim::KeyKind.BACKSPACE);
		assert(h.text(tmem).compare_to("abX") == 0);
		(void)h.key(vim::KeyKind.BACKSPACE);
		assert(h.text(tmem).compare_to("abc") == 0);
		(void)h.key(vim::KeyKind.ESC);
		assert(h.cursor_valid());
	};
}

fn void test_pending_special_keys_and_table_switch()
{
	@pool()
	{
		Harness h;
		h.init(mem, "abcdef");
		defer h.destroy();
		(void)h.send("ll");
		(void)h.press('d');
		assert(h.state.pending == Pending.DELETE);
		(void)h.key(vim::KeyKind.LEFT);
		assert(h.state.pending == Pending.NONE);
		assert(h.text(tmem).compare_to("acdef") == 0);
		assert(h.send("x"));
		assert(h.text(tmem).compare_to("adef") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abcdef");
		defer h.destroy();
		(void)h.send("ll");
		(void)h.press('d');
		(void)h.press('g');
		assert(h.state.pending_g);
		(void)h.key(vim::KeyKind.LEFT);
		assert(h.state.pending == Pending.NONE && !h.state.pending_g);
		assert(h.text(tmem).compare_to("abcdef") == 0);
		assert(h.send("x"));
		assert(h.text(tmem).compare_to("abdef") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abcdef");
		defer h.destroy();
		(void)h.send("lll");
		(void)h.press('d');
		(void)h.key(vim::KeyKind.END);
		assert(h.text(tmem).compare_to("abc") == 0);
		assert(h.state.pending == Pending.NONE);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abcdef");
		defer h.destroy();
		(void)h.send("lll");
		(void)h.press('d');
		(void)h.key(vim::KeyKind.BACKSPACE);
		assert(h.text(tmem).compare_to("abdef") == 0);
		assert(h.state.pending == Pending.NONE);
		assert(h.cursor_valid());
	};
	@pool()
	{
		State s;
		s.init(mem);
		defer s.destroy();
		PieceTable t1;
		t1.init_from_buffer(tmem, "abc");
		History h1;
		h1.init(mem);
		PieceTable t2;
		t2.init_from_buffer(tmem, "xyz");
		History h2;
		h2.init(mem);
		usz cursor = 0;
		usz anchor = 0;
		(void)s.handle(&t1, &h1, &cursor, &anchor, 'w', 0);
		assert(s.table_identity == t1.identity);
		s.mode = Mode.INSERT;
		s.pending = Pending.DELETE;
		s.pending_g = true;
		s.awaiting = AwaitKind.REGISTER;
		s.register_name = 'b';
		s.register_armed = true;
		s.count = 3;
		cursor = 0;
		anchor = 0;
		KeyEvent event = { .kind = KeyKind.CHAR, .codepoint = 'x' };
		assert(s.handle_event(&t2, &h2, &cursor, &anchor, event, 0));
		assert(t2.slice(0, t2.length(), tmem).compare_to("yz") == 0);
		assert(s.mode == Mode.NORMAL);
		assert(s.pending == Pending.NONE);
		assert(!s.pending_g);
		assert(s.awaiting == AwaitKind.NONE);
		assert(!s.register_armed);
		assert(s.register_name == 0);
		assert(s.count == 0);
		s.destroy();
		h1.free();
		h2.free();
		t1.destroy();
		t2.destroy();
	};
}

fn void test_adjacent_find_operators()
{
	@pool()
	{
		Harness h;
		h.init(mem, "abcdef");
		defer h.destroy();
		assert(h.send("dtb"));
		assert(h.text(tmem).compare_to("bcdef") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abcdef");
		defer h.destroy();
		assert(h.send("dfb"));
		assert(h.text(tmem).compare_to("cdef") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abcdef");
		defer h.destroy();
		(void)h.send("l");
		assert(h.send("dTa"));
		assert(h.text(tmem).compare_to("acdef") == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abcdef");
		defer h.destroy();
		(void)h.send("l");
		assert(h.send("dFa"));
		assert(h.text(tmem).compare_to("cdef") == 0);
		assert(h.cursor_valid());
	};
}

fn void test_search_repeat_word_mode_and_requests()
{
	@pool()
	{
		Harness h;
		h.init(mem, "old new old new");
		defer h.destroy();
		(void)h.send("*");
		assert(h.state.search_word_mode);
		assert(h.cursor == 8);
		h.state.set_search_pattern("new", true, false);
		assert(!h.state.search_word_mode);
		usz before = h.cursor;
		(void)h.send("n");
		assert(h.cursor == before);
		assert(h.state.take_request() == Request.SEARCH_NEXT);
		(void)h.send("/");
		assert(h.state.take_request() == Request.SEARCH_FORWARD);
		assert(h.state.last_search_valid);
		assert(h.state.search_pattern.compare_to("new") == 0);
		assert(!h.state.search_word_mode);
		assert(h.cursor_valid());
	};
}
fn void test_replace_enter_delete_backspace_positional()
{
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		(void)h.press('R');
		(void)h.type_text("1");
		(void)h.key(vim::KeyKind.ENTER);
		(void)h.key(vim::KeyKind.BACKSPACE);
		(void)h.key(vim::KeyKind.ESC);
		assert(h.state.mode == Mode.NORMAL);
		assert(h.text(tmem).compare_to("1bc") == 0);
		assert(h.cursor == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		(void)h.press('R');
		(void)h.type_text("1");
		(void)h.key(vim::KeyKind.DELETE);
		(void)h.key(vim::KeyKind.BACKSPACE);
		(void)h.key(vim::KeyKind.ESC);
		assert(h.state.mode == Mode.NORMAL);
		assert(h.text(tmem).compare_to("1c") == 0);
		assert(h.cursor == 0);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "abc");
		defer h.destroy();
		(void)h.press('R');
		(void)h.type_text("1");
		(void)h.key(vim::KeyKind.LEFT);
		(void)h.key(vim::KeyKind.BACKSPACE);
		(void)h.key(vim::KeyKind.ESC);
		assert(h.state.mode == Mode.NORMAL);
		assert(h.text(tmem).compare_to("1bc") == 0);
		assert(h.cursor == 0);
		assert(h.cursor_valid());
	};
}

fn void test_register_arming_cleared_in_dot_and_macro_replay()
{
	@pool()
	{
		Harness h;
		h.init(mem, "one\ntwo\nthree\nfour");
		defer h.destroy();
		(void)h.send("\"ayy");
		(void)h.send("j");
		assert(h.send("x"));
		assert(h.state.register_text.compare_to("t") == 0);
		(void)h.send("\"bJ");
		assert(!h.state.register_armed);
		assert(h.state.register_name == 0);
		assert(h.send("."));
		assert(!h.state.register_armed);
		assert(h.state.register_name == 0);
		usz before = h.table.length();
		(void)h.send("p");
		assert(h.table.length() > before);
		assert(h.cursor_valid());
	};
	@pool()
	{
		Harness h;
		h.init(mem, "one\ntwo\nthree\nfour");
		defer h.destroy();
		(void)h.send("\"ayy");
		(void)h.send("j");
		assert(h.send("x"));
		assert(h.state.register_text.compare_to("t") == 0);
		(void)h.send("qa\"bJq");
		assert(!h.state.register_armed);
		assert(h.state.register_name == 0);
		(void)h.send("@a");
		assert(!h.state.register_armed);
		assert(h.state.register_name == 0);
		usz before = h.table.length();
		(void)h.send("p");
		assert(h.table.length() > before);
		assert(h.cursor_valid());
	};
}