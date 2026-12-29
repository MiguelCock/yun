module yun::vim @test;

import std::core::mem::alloc;
import yun::text;
import yun::vim_test_helpers;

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