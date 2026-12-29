module yun::vim @test;

import std::core::mem::alloc;
import yun::vim_test_helpers;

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