module yun::vim @test;

import std::core::mem::alloc;
import yun::vim_test_helpers;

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