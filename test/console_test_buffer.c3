module yun::console @test;

import raylib6::rl;
import yun::console_test_helpers;
import yun::test_support;
import yun::theme;

fn void test_buffer_partial_lines()
{
	ConsoleBuffer buffer;
	buffer.init(mem);
	defer buffer.destroy();

	buffer.append_stdout("hel");
	assert(buffer.line_count() == 0);
	buffer.append_stdout("lo\nwor");
	assert(buffer.line_count() == 1);
	console_test_helpers::expect_line(&buffer, 0, ConsoleStream.STDOUT, "hello");
	buffer.append_stdout("ld\n");
	assert(buffer.line_count() == 2);
	console_test_helpers::expect_line(&buffer, 1, ConsoleStream.STDOUT, "world");
}

fn void test_buffer_crlf_and_cr()
{
	ConsoleBuffer buffer;
	buffer.init(mem);
	defer buffer.destroy();

	buffer.append_stdout("a\r\nb\rc\n");
	assert(buffer.line_count() == 3);
	console_test_helpers::expect_line(&buffer, 0, ConsoleStream.STDOUT, "a");
	console_test_helpers::expect_line(&buffer, 1, ConsoleStream.STDOUT, "b");
	console_test_helpers::expect_line(&buffer, 2, ConsoleStream.STDOUT, "c");
}

fn void test_buffer_flushes_partial_line()
{
	ConsoleBuffer buffer;
	buffer.init(mem);
	defer buffer.destroy();

	buffer.append_stderr("warning");
	assert(buffer.line_count() == 0);
	buffer.flush();
	assert(buffer.line_count() == 1);
	console_test_helpers::expect_line(&buffer, 0, ConsoleStream.STDERR, "warning");
}

fn void test_buffer_ansi_csi_and_osc()
{
	ConsoleBuffer buffer;
	buffer.init(mem);
	defer buffer.destroy();

	buffer.append_stdout("\x1b[31mred\x1b[0m\n");
	console_test_helpers::expect_line(&buffer, 0, ConsoleStream.STDOUT, "red");
	buffer.append_stdout("a\x1b]0;title\x07b\n");
	console_test_helpers::expect_line(&buffer, 1, ConsoleStream.STDOUT, "ab");
	buffer.append_stdout("x\x1b[3");
	buffer.append_stdout("2mz\n");
	console_test_helpers::expect_line(&buffer, 2, ConsoleStream.STDOUT, "xz");
}

fn void test_buffer_utf8()
{
	ConsoleBuffer buffer;
	buffer.init(mem);
	defer buffer.destroy();

	buffer.append_stdout("héllo\n");
	console_test_helpers::expect_line(&buffer, 0, ConsoleStream.STDOUT, "héllo");

	char[3] bad = { (char)0xFF, 'x', '\n' };
	buffer.append_stdout((String)bad[0:3]);
	char[5] expected = { (char)0xEF, (char)0xBF, (char)0xBD, 'x', 0 };
	console_test_helpers::expect_line(&buffer, 1, ConsoleStream.STDOUT, (String)expected[0:4]);
}

fn void test_buffer_tabs()
{
	ConsoleBuffer buffer;
	buffer.init(mem);
	defer buffer.destroy();

	buffer.append_stdout("a\tb\n");
	console_test_helpers::expect_line(&buffer, 0, ConsoleStream.STDOUT, "a    b");
}

fn void test_buffer_line_cap()
{
	ConsoleBuffer buffer;
	buffer.init(mem, 3, 1024 * 1024);
	defer buffer.destroy();

	buffer.append_stdout("1\n2\n3\n4\n5\n");
	assert(buffer.line_count() == 3);
	console_test_helpers::expect_line(&buffer, 0, ConsoleStream.STDOUT, "3");
	console_test_helpers::expect_line(&buffer, 1, ConsoleStream.STDOUT, "4");
	console_test_helpers::expect_line(&buffer, 2, ConsoleStream.STDOUT, "5");
	assert(buffer.truncated);
}

fn void test_buffer_byte_cap()
{
	ConsoleBuffer buffer;
	buffer.init(mem, 100, 8);
	defer buffer.destroy();

	buffer.append_stdout("aaaa\nbbbb\ncccc\n");
	assert(buffer.line_count() == 2);
	console_test_helpers::expect_line(&buffer, 0, ConsoleStream.STDOUT, "bbbb");
	console_test_helpers::expect_line(&buffer, 1, ConsoleStream.STDOUT, "cccc");
	assert(buffer.truncated);
}

fn void test_buffer_command_flushes_output()
{
	ConsoleBuffer buffer;
	buffer.init(mem);
	defer buffer.destroy();

	buffer.append_stdout("partial");
	buffer.append_command("make");
	assert(buffer.line_count() == 2);
	console_test_helpers::expect_line(&buffer, 0, ConsoleStream.STDOUT, "partial");
	console_test_helpers::expect_line(&buffer, 1, ConsoleStream.COMMAND, "$ make");
}

fn void test_buffer_clear()
{
	ConsoleBuffer buffer;
	buffer.init(mem, 2, 1024);
	defer buffer.destroy();

	buffer.append_stdout("a\nb\nc\n");
	assert(buffer.line_count() == 2);
	assert(buffer.truncated);
	buffer.clear();
	assert(buffer.line_count() == 0);
	assert(buffer.total_bytes == 0);
	assert(!buffer.truncated);
	buffer.append_stdout("d\n");
	console_test_helpers::expect_line(&buffer, 0, ConsoleStream.STDOUT, "d");
}

fn void test_buffer_ansi_spans()
{
	ConsoleBuffer buffer;
	buffer.init(mem);
	defer buffer.destroy();

	buffer.append_stdout("\x1b[31mred\x1b[0m plain\n");
	console_test_helpers::expect_line(&buffer, 0, ConsoleStream.STDOUT, "red plain");
	ConsoleLine* line = buffer.line_at(0);
	assert(line.span_count == 1);
	assert(line.spans[0].start == 0 && line.spans[0].len == 3);
	RLColor expect_red = ansi_basic(1, false);
	assert(((int)line.spans[0].fg[0] & 0xFF) == ((int)expect_red[0] & 0xFF));
	assert(((int)line.spans[0].fg[1] & 0xFF) == ((int)expect_red[1] & 0xFF));
	assert(((int)line.spans[0].fg[2] & 0xFF) == ((int)expect_red[2] & 0xFF));

	buffer.append_stdout("\x1b[1;4mbold\nstill\x1b[0m\n");
	ConsoleLine* first = buffer.line_at(1);
	assert(first.text.compare_to("bold") == 0);
	assert(first.span_count == 1);
	assert((first.spans[0].attrs & SPAN_BOLD) != 0);
	assert((first.spans[0].attrs & SPAN_UNDERLINE) != 0);
	ConsoleLine* second = buffer.line_at(2);
	assert(second.text.compare_to("still") == 0);
	assert(second.span_count == 1);
	assert((second.spans[0].attrs & SPAN_BOLD) != 0);

	buffer.append_stdout("\x1b[38;5;196mindexed\x1b[0m\n");
	ConsoleLine* indexed = buffer.line_at(3);
	assert(indexed.span_count == 1);
	RLColor expect = ansi_256(196);
	assert(indexed.spans[0].fg[0] == expect[0] && indexed.spans[0].fg[1] == expect[1]);

	buffer.append_stdout("\x1b[38;2;1;2;3mtrue\x1b[0m\n");
	ConsoleLine* truecolor = buffer.line_at(4);
	assert(truecolor.span_count == 1);
	assert(((int)truecolor.spans[0].fg[0] & 0xFF) == 1);
	assert(((int)truecolor.spans[0].fg[1] & 0xFF) == 2);
	assert(((int)truecolor.spans[0].fg[2] & 0xFF) == 3);
}

fn void test_console_buffer_flags()
{
	ConsoleBuffer buffer;
	buffer.init(mem);
	defer buffer.destroy();

	buffer.set_render_ansi(false);
	buffer.append_stdout("\x1b[31mred\x1b[0m\n");
	ConsoleLine* line = buffer.line_at(0);
	assert(line.text.compare_to("red") == 0);
	assert(line.span_count == 0);

	buffer.set_show_headers(false);
	buffer.append_command("echo hello");
	assert(buffer.line_count() == 1);

	buffer.set_show_headers(true);
	buffer.append_command("echo hello");
	assert(buffer.line_count() == 2);
	assert(buffer.line_at(1).text.compare_to("$ echo hello") == 0);
}

fn void test_ansi_256_cube_and_ramp_values()
{
	assert(test_support::color_is_rgb(ansi_256(21), 0, 0, 255));
	assert(test_support::color_is_rgb(ansi_256(46), 0, 255, 0));
	assert(test_support::color_is_rgb(ansi_256(196), 255, 0, 0));
	assert(test_support::color_is_rgb(ansi_256(231), 255, 255, 255));
	assert(test_support::color_is_rgb(ansi_256(232), 8, 8, 8));
	assert(test_support::color_is_rgb(ansi_256(255), 238, 238, 238));
	assert(test_support::color_is_rgb(ansi_truecolor(-5, 128, 300), 0, 128, 255));
}

fn void test_buffer_ansi_colors_follow_theme_changes()
{
	defer test_support::reset_theme();
	assert(theme::set_by_name("yun_dark"));
	ConsoleBuffer buffer;
	buffer.init(mem);
	defer buffer.destroy();
	buffer.append_stdout(
		"\x1b[31mred\x1b[0m \x1b[38;5;196mcube\x1b[0m \x1b[38;5;1mindex\x1b[0m \x1b[38;2;1;2;3mrgb\x1b[0m \x1b[48;5;21mbg\x1b[0m\n"
	);
	ConsoleLine* line = buffer.line_at(0);
	assert(line != null && line.span_count == 5);
	RLColor dark_red = theme::current().palette_red;
	assert(test_support::color_same_rgb(line.spans[0].fg, dark_red));
	assert(test_support::color_is_rgb(line.spans[1].fg, 255, 0, 0));
	assert(test_support::color_same_rgb(line.spans[2].fg, dark_red));
	assert(test_support::color_is_rgb(line.spans[3].fg, 1, 2, 3));
	assert(test_support::color_is_rgb(line.spans[4].bg, 0, 0, 255));

	assert(theme::set_by_name("yun_light"));
	RLColor light_red = theme::current().palette_red;
	assert(!test_support::color_same_rgb(dark_red, light_red));
	line = buffer.line_at(0);
	assert(test_support::color_same_rgb(line.spans[0].fg, light_red));
	assert(test_support::color_is_rgb(line.spans[1].fg, 255, 0, 0));
	assert(test_support::color_same_rgb(line.spans[2].fg, light_red));
	assert(test_support::color_is_rgb(line.spans[3].fg, 1, 2, 3));
	assert(test_support::color_is_rgb(line.spans[4].bg, 0, 0, 255));

	assert(theme::set_by_name("dracula"));
	RLColor dracula_red = theme::current().palette_red;
	assert(test_support::color_same_rgb(buffer.line_at(0).spans[0].fg, dracula_red));
	assert(test_support::color_same_rgb(buffer.line_at(0).spans[2].fg, dracula_red));
}

fn void test_terminal_ansi_colors_follow_theme_changes()
{
	defer test_support::reset_theme();
	assert(theme::set_by_name("yun_dark"));
	ConsoleTerminal term;
	term.init(mem);
	defer term.destroy();
	term.resize(10, 2);
	term.feed("\x1b[31mR\x1b[38;5;1mI\x1b[38;2;1;2;3mT\x1b[48;5;21mB\x1b[49;39mD");
	RLColor dark_red  = theme::current().palette_red;
	RLColor dark_text = theme::current().panel_text;
	RLColor dark_bg   = theme::current().panel_bg;
	TermCell* cell_r  = term.cell_at(0, 0);
	TermCell* cell_i  = term.cell_at(1, 0);
	TermCell* cell_t  = term.cell_at(2, 0);
	TermCell* cell_b  = term.cell_at(3, 0);
	TermCell* cell_d  = term.cell_at(4, 0);
	assert(cell_r && test_support::color_same_rgb(cell_r.fg, dark_red));
	assert(cell_i && test_support::color_same_rgb(cell_i.fg, dark_red));
	assert(cell_t && test_support::color_is_rgb(cell_t.fg, 1, 2, 3));
	assert(cell_b && test_support::color_is_rgb(cell_b.bg, 0, 0, 255));
	assert(cell_d && test_support::color_same_rgb(cell_d.fg, dark_text));
	assert(cell_d && test_support::color_same_rgb(cell_d.bg, dark_bg));

	assert(theme::set_by_name("yun_light"));
	RLColor light_red  = theme::current().palette_red;
	RLColor light_text = theme::current().panel_text;
	RLColor light_bg   = theme::current().panel_bg;
	assert(!test_support::color_same_rgb(dark_red, light_red));
	cell_r = term.cell_at(0, 0);
	cell_i = term.cell_at(1, 0);
	cell_t = term.cell_at(2, 0);
	cell_b = term.cell_at(3, 0);
	cell_d = term.cell_at(4, 0);
	assert(cell_r && test_support::color_same_rgb(cell_r.fg, light_red));
	assert(cell_i && test_support::color_same_rgb(cell_i.fg, light_red));
	assert(cell_t && test_support::color_is_rgb(cell_t.fg, 1, 2, 3));
	assert(cell_b && test_support::color_is_rgb(cell_b.bg, 0, 0, 255));
	assert(cell_d && test_support::color_same_rgb(cell_d.fg, light_text));
	assert(cell_d && test_support::color_same_rgb(cell_d.bg, light_bg));
	assert(test_support::color_same_rgb(term.default_fg, light_text));
	assert(test_support::color_same_rgb(term.default_bg, light_bg));

	assert(theme::set_by_name("catppuccin_mocha"));
	term.sync_theme();
	RLColor mocha_red = theme::current().palette_red;
	assert(test_support::color_same_rgb(term.cell_at(0, 0).fg, mocha_red));
	assert(test_support::color_same_rgb(term.cell_at(1, 0).fg, mocha_red));
	assert(test_support::color_is_rgb(term.cell_at(2, 0).fg, 1, 2, 3));
}