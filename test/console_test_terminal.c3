module yun::console @test;

import raylib6::rl;
import std::core::dstring;
import yun::test_support;

fn void test_terminal_text_and_utf8()
{
	ConsoleTerminal term;
	term.init(mem);
	term.resize(10, 3);
	term.feed("abc\r\ndef");
	TermCell* a = term.cell_at(0, 0);
	TermCell* b = term.cell_at(1, 0);
	TermCell* c = term.cell_at(2, 0);
	TermCell* d = term.cell_at(0, 1);
	assert(a && a.text[0] == 'a');
	assert(b && b.text[0] == 'b');
	assert(c && c.text[0] == 'c');
	assert(d && d.text[0] == 'd');
	assert(term.cursor_y == 1);
	assert(term.cursor_x == 3);

	term.feed("é");
	TermCell* utf = term.cell_at(3, 1);
	assert(utf && utf.len == 2);
	term.destroy();
}

fn void test_terminal_cursor_and_erase()
{
	ConsoleTerminal term;
	term.init(mem);
	term.resize(10, 4);
	term.feed("hello");
	term.feed("\x1b[2D");
	assert(term.cursor_x == 3);
	term.feed("\x1b[1;1H");
	assert(term.cursor_x == 0 && term.cursor_y == 0);
	term.feed("\x1b[3;5H");
	assert(term.cursor_x == 4 && term.cursor_y == 2);
	term.feed("\x1b[2J");
	TermCell* cleared = term.cell_at(0, 0);
	assert(cleared && cleared.len == 0);
	term.feed("one\ntwo");
	term.feed("\x1b[1;1H\x1b[K");
	TermCell* first = term.cell_at(0, 0);
	assert(first && first.len == 0);
	term.destroy();
}

fn void test_terminal_sgr()
{
	ConsoleTerminal term;
	term.init(mem);
	term.resize(10, 2);
	term.feed("\x1b[31mR\x1b[0mN");
	TermCell* red    = term.cell_at(0, 0);
	TermCell* normal = term.cell_at(1, 0);
	assert(red && red.text[0] == 'R');
	assert(normal && normal.text[0] == 'N');
	assert(red.fg.r != normal.fg.r || red.fg.g != normal.fg.g || red.fg.b != normal.fg.b);
	term.destroy();
}

fn void test_terminal_alt_screen()
{
	ConsoleTerminal term;
	term.init(mem);
	term.resize(10, 2);
	term.feed("main");
	assert(term.cell_at(0, 0).text[0] == 'm');
	term.feed("\x1b[?1049h");
	term.feed("alt");
	assert(term.alt_screen);
	assert(term.cell_at(0, 0).text[0] == 'a');
	term.feed("\x1b[?1049l");
	assert(!term.alt_screen);
	assert(term.cell_at(0, 0).text[0] == 'm');
	term.destroy();
}

fn void test_terminal_alt_resize_exit_safety()
{
	ConsoleTerminal grown;
	grown.init(mem);
	grown.resize(6, 2);
	grown.feed("\x1b[1;1Hmain");
	grown.feed("\x1b[2;1Hx");
	grown.feed("\x1b[2;5H");
	grown.feed("\x1b[?1049h");
	grown.feed("\x1b[1;1HALT");
	grown.resize(10, 4);
	grown.feed("\x1b[4;10HZ");
	grown.feed("\x1b[?1049l");
	assert(!grown.alt_screen);
	assert(grown.cols == 10 && grown.rows == 4);
	assert(grown.cells.len() == 10 * 4);
	assert(grown.main_cells.len() == 0);
	assert(grown.cursor_x == 4 && grown.cursor_y == 1);
	assert(grown.scroll_top >= 0 && grown.scroll_top <= grown.rows - 1);
	assert(grown.scroll_bottom >= grown.scroll_top && grown.scroll_bottom <= grown.rows - 1);
	assert(grown.cell_at(0, 0) != null && grown.cell_at(0, 0).text[0] == 'm');
	assert(grown.cell_at(3, 0) != null && grown.cell_at(3, 0).text[0] == 'n');
	assert(grown.cell_at(0, 1) != null && grown.cell_at(0, 1).text[0] == 'x');
	for (int y = 0; y < grown.rows; y++)
	{
		for (int x = 0; x < grown.cols; x++) assert(grown.cell_at(x, y) != null);
	}
	grown.destroy();

	ConsoleTerminal shrunk;
	shrunk.init(mem);
	shrunk.resize(10, 4);
	shrunk.feed("\x1b[1;1Hmain");
	shrunk.feed("\x1b[2;1Hx");
	shrunk.feed("\x1b[2;4r");
	shrunk.feed("\x1b[4;10H");
	shrunk.feed("\x1b[?1049h");
	shrunk.feed("\x1b[1;1HALT");
	shrunk.resize(6, 2);
	shrunk.feed("\x1b[2;6HZ");
	shrunk.feed("\x1b[?1049l");
	assert(!shrunk.alt_screen);
	assert(shrunk.cols == 6 && shrunk.rows == 2);
	assert(shrunk.cells.len() == 6 * 2);
	assert(shrunk.main_cells.len() == 0);
	assert(shrunk.cursor_x == 5 && shrunk.cursor_y == 1);
	assert(shrunk.scroll_top >= 0 && shrunk.scroll_top <= shrunk.rows - 1);
	assert(shrunk.scroll_bottom >= shrunk.scroll_top && shrunk.scroll_bottom <= shrunk.rows - 1);
	assert(shrunk.cell_at(0, 0) != null && shrunk.cell_at(0, 0).text[0] == 'm');
	assert(shrunk.cell_at(3, 0) != null && shrunk.cell_at(3, 0).text[0] == 'n');
	assert(shrunk.cell_at(0, 1) != null && shrunk.cell_at(0, 1).text[0] == 'x');
	for (int y = 0; y < shrunk.rows; y++)
	{
		for (int x = 0; x < shrunk.cols; x++) assert(shrunk.cell_at(x, y) != null);
	}
	shrunk.destroy();
}

fn void test_terminal_scroll_region()
{
	ConsoleTerminal term;
	term.init(mem);
	term.resize(8, 3);
	term.feed("\x1b[1;1Ha\x1b[2;1Hb\x1b[3;1Hc");
	term.feed("\x1b[1;2r");
	term.feed("\x1b[2;1H\nX");
	assert(term.scroll_top == 0);
	assert(term.scroll_bottom == 1);
	TermCell* bottom = term.cell_at(0, 2);
	assert(bottom && bottom.text[0] == 'c');
	term.destroy();
}

fn void test_terminal_copy_and_resize()
{
	ConsoleTerminal term;
	term.init(mem);
	term.resize(6, 3);
	term.feed("\x1b[1;1Hab\x1b[2;1Hcd");
	@pool()
	{
		String text = term.copy_text(tmem);
		assert(text.starts_with("ab"));
		assert(text.contains("cd"));
	};
	term.resize(8, 4);
	TermCell* a = term.cell_at(0, 0);
	TermCell* c = term.cell_at(0, 1);
	assert(a && a.text[0] == 'a');
	assert(c && c.text[0] == 'c');
	term.destroy();
}

fn void test_console_terminal_resize_reflow()
{
	ConsoleTerminal term;
	term.init(mem);
	defer term.destroy();
	term.resize(5, 3);
	term.feed("abcdefgh");
	assert(term.cursor_y == 1 && term.cursor_x == 3);
	@pool()
	{
		assert(term.line_text_copy(tmem, 0).compare_to("abcde") == 0);
		assert(term.line_text_copy(tmem, 1).compare_to("fgh") == 0);
	};
	term.resize(10, 3);
	assert(term.cursor_y == 0 && term.cursor_x == 8);
	@pool()
	{
		assert(term.line_text_copy(tmem, 0).compare_to("abcdefgh") == 0);
		assert(term.line_text_copy(tmem, 1).len == 0);
	};
	term.resize(4, 4);
	@pool()
	{
		assert(term.line_text_copy(tmem, 0).compare_to("abcd") == 0);
		assert(term.line_text_copy(tmem, 1).compare_to("efgh") == 0);
	};
	assert(term.cells.len() == 4 * 4);
	assert(term.cursor_x >= 0 && term.cursor_x < term.cols);
	assert(term.cursor_y >= 0 && term.cursor_y < term.rows);
}

fn void test_console_terminal_param_overflow_bounded()
{
	ConsoleTerminal term;
	term.init(mem);
	defer term.destroy();
	term.resize(10, 2);

	DString sgr;
	sgr.init(tmem, 128);
	sgr.append_string("\x1b[");
	for (int i = 0; i < 15; i++) sgr.append_string("0;");
	sgr.append_string("31;1mX");
	term.feed(sgr.str_view());
	TermCell* cell = term.cell_at(0, 0);
	assert(cell && cell.text[0] == 'X');
	RLColor red = ansi_basic(1, false);
	assert(test_support::color_same_rgb(cell.fg, red));
	assert((cell.attrs & TERM_BOLD) == 0);

	DString priv;
	priv.init(tmem, 128);
	priv.append_string("\x1b[?25");
	for (int i = 0; i < 15; i++) priv.append_string(";1");
	priv.append_string(";7l");
	term.feed(priv.str_view());
	assert(!term.cursor_visible);
	assert(term.wrap_enabled);
}

fn void test_console_terminal_da1_does_not_reset()
{
	ConsoleTerminal term;
	term.init(mem);
	defer term.destroy();
	term.resize(12, 3);
	term.feed("abc");
	term.feed("\x1b[?25l\x1b[?1049l\x1b[?7l\x1b[?2004h");
	term.feed("\x1b[2;3H");
	term.feed("\x1b[c");
	assert(term.has_response());
	String response = term.take_response(tmem);
	assert(response.compare_to("\x1b[?1;2c") == 0);
	assert(term.cell_at(0, 0).text[0] == 'a');
	assert(term.cell_at(2, 0).text[0] == 'c');
	assert(term.cursor_x == 2 && term.cursor_y == 1);
	assert(!term.cursor_visible);
	assert(!term.wrap_enabled);
	assert(term.bracketed_paste);
}

fn void test_console_terminal_scroll_region_resize_clamp()
{
	ConsoleTerminal term;
	term.init(mem);
	defer term.destroy();
	term.resize(10, 6);
	term.feed("\x1b[5;6r");
	assert(term.scroll_top == 4 && term.scroll_bottom == 5);
	term.resize(10, 4);
	assert(term.scroll_top >= 0 && term.scroll_top < term.rows);
	assert(term.scroll_bottom >= term.scroll_top && term.scroll_bottom < term.rows);
	assert(term.scroll_top == 3 && term.scroll_bottom == 3);
	term.feed("\x1b[4;1Holdold");
	term.feed("\x1b[4;1H\nnew");
	@pool()
	{
		assert(term.line_text_copy(tmem, 3).compare_to("new") == 0);
	};
}

fn void test_console_terminal_alt_wrap_and_clear()
{
	ConsoleTerminal term;
	term.init(mem);
	defer term.destroy();
	term.resize(5, 3);
	term.feed("abcdef");
	assert(term.row_wrapped.get(0));
	term.feed("\x1b[?1049h");
	assert(!term.row_wrapped.get(0));
	term.feed("xyz");
	assert(!term.row_wrapped.get(0));
	term.feed("\x1b[2J");
	for (int y = 0; y < term.rows; y++) assert(!term.row_wrapped.get((sz)y));
	term.feed("\x1b[?1049l");
	assert(term.row_wrapped.get(0));
	term.resize(10, 3);
	@pool()
	{
		assert(term.line_text_copy(tmem, 0).compare_to("abcdef") == 0);
		assert(term.line_text_copy(tmem, 1).len == 0);
	};

	ConsoleTerminal cleared;
	cleared.init(mem);
	defer cleared.destroy();
	cleared.resize(5, 3);
	cleared.feed("abcdef");
	assert(cleared.row_wrapped.get(0));
	cleared.feed("\x1b[2J");
	for (int y = 0; y < cleared.rows; y++) assert(!cleared.row_wrapped.get((sz)y));
	cleared.feed("\x1b[1;1Habcdef");
	assert(cleared.row_wrapped.get(0));
	cleared.clear_screen();
	for (int y = 0; y < cleared.rows; y++) assert(!cleared.row_wrapped.get((sz)y));
	cleared.feed("\x1b[1;1Habcdef");
	cleared.hard_reset();
	for (int y = 0; y < cleared.rows; y++) assert(!cleared.row_wrapped.get((sz)y));
}

fn void test_console_terminal_sgr_wrap_and_truecolor()
{
	ConsoleTerminal wrap;
	wrap.init(mem);
	defer wrap.destroy();
	wrap.resize(5, 2);
	wrap.feed("\x1b[31mabcde\x1b[0mX");
	assert(wrap.cell_at(4, 0).text[0] == 'e');
	assert(wrap.cell_at(0, 1).text[0] == 'X');

	ConsoleTerminal semi;
	semi.init(mem);
	defer semi.destroy();
	semi.resize(10, 2);
	semi.feed("\x1b[38;2;0;128;255;1mZ");
	TermCell* cell = semi.cell_at(0, 0);
	assert(cell && test_support::color_is_rgb(cell.fg, 0, 128, 255));
	assert((cell.attrs & TERM_BOLD) != 0);

	ConsoleTerminal colon;
	colon.init(mem);
	defer colon.destroy();
	colon.resize(10, 2);
	colon.feed("\x1b[38:2::0:128:255;4mC");
	cell = colon.cell_at(0, 0);
	assert(cell && test_support::color_is_rgb(cell.fg, 0, 128, 255));
	assert((cell.attrs & TERM_UNDERLINE) != 0);
	colon.feed("\x1b[38:2:10:20:30mD");
	cell = colon.cell_at(1, 0);
	assert(cell && test_support::color_is_rgb(cell.fg, 10, 20, 30));
}