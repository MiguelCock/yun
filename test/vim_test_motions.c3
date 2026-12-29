module yun::vim @test;

import std::core::mem::alloc;
import yun::vim_test_helpers;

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