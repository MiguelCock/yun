module yun::vim @test;

import std::core::mem::alloc;
import yun::vim_test_helpers;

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