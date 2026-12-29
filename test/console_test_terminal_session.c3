module yun::console @test;

import raylib6::rl;
import std::core::dstring;
import std::io::path;
import std::os::env;
import std::thread;
import yun::test_support;

fn void test_console_osc_title_and_cwd()
{
	ConsoleTerminal term;
	term.init(mem);
	defer term.destroy();
	term.resize(20, 3);

	term.feed("\x1b]0;build title\x07");
	assert(term.title.compare_to("build title") == 0);
	assert(term.title_changed);
	term.title_changed = false;

	term.feed("\x1b]2;st title\x1b\\");
	assert(term.title.compare_to("st title") == 0);
	assert(term.title_changed);

	term.feed("\x1b]7;file://host/tmp/a%20b\x07");
	assert(term.cwd.compare_to("/tmp/a b") == 0);
	assert(term.cwd_changed);
	term.cwd_changed = false;

	term.feed("\x1b]7;file:///var/log/\x07");
	assert(term.cwd.compare_to("/var/log/") == 0);
	assert(term.cwd_changed);

	term.feed("\x1b]633;P;Cwd=/opt/tool\x1b\\");
	assert(term.cwd.compare_to("/opt/tool") == 0);
	term.feed("\x1b]633;P;Title=ps title\x1b\\");
	assert(term.title.compare_to("ps title") == 0);
	assert(term.cell_at(0, 0).len == 0);

	DString huge;
	huge.init(tmem, 1200);
	huge.append_string("\x1b]0;");
	for (int i = 0; i < 1200; i++) huge.append_char('x');
	huge.append_char('\x07');
	term.feed(huge.str_view());
	assert(term.title.compare_to("ps title") == 0);
}

fn void test_console_utf8_wide_combining_and_split()
{
	ConsoleTerminal term;
	term.init(mem);
	defer term.destroy();
	term.resize(6, 3);

	char[3] wide = { (char)0xE4, (char)0xB8, (char)0xAD };
	term.feed((String)wide[0:2]);
	term.feed((String)wide[2..]);
	TermCell* lead = term.cell_at(0, 0);
	TermCell* cont = term.cell_at(1, 0);
	assert(lead && lead.len == 3 && lead.width == 1);
	assert(cont && cont.len == 0 && cont.width == 2);
	assert(term.cursor_x == 2);
	@pool()
	{
		assert(term.line_text_copy(tmem, 0).compare_to("中") == 0);
	};

	char[4] combined = { 'e', (char)0xCC, (char)0x81, 'x' };
	term.feed((String)combined[0:2]);
	term.feed((String)combined[2:2]);
	TermCell* combo = term.cell_at(2, 0);
	assert(combo && combo.len == 3 && combo.text[0] == 'e');
	@pool()
	{
		assert(term.line_text_copy(tmem, 0).compare_to("中e\u0301x") == 0);
	};

	term.feed("\x1b[1;1HA");
	lead = term.cell_at(0, 0);
	cont = term.cell_at(1, 0);
	assert(lead && lead.text[0] == 'A' && lead.width == 0);
	assert(cont && cont.len == 0 && cont.width == 0);

	term.resize(3, 2);
	term.feed("\x1b[1;1H\x1b[2;3H\x1b[2;1H");
	term.feed("\x1b[1;3H");
	term.feed((String)wide[0:3]);
	TermCell* wrapped      = term.cell_at(0, 1);
	TermCell* wrapped_cont = term.cell_at(1, 1);
	assert(wrapped && wrapped.width == 1 && wrapped.len == 3);
	assert(wrapped_cont && wrapped_cont.width == 2);
	assert(term.cell_at(0, 0).text[0] == 'A');
}

fn void test_console_terminal_csi_erase_scroll_and_history()
{
	ConsoleTerminal term;
	term.init(mem);
	defer term.destroy();
	term.resize(8, 4);
	term.feed("\x1b[1;1Ha\x1b[2;1Hb\x1b[3;1Hc\x1b[4;1Hd");
	term.feed("\x1b[2;1H\x1b[L");
	assert(term.cell_at(0, 0).text[0] == 'a');
	assert(term.cell_at(0, 1).len == 0);
	assert(term.cell_at(0, 2).text[0] == 'b');
	assert(term.cell_at(0, 3).text[0] == 'c');
	term.feed("\x1b[2;1H\x1b[M");
	assert(term.cell_at(0, 1).text[0] == 'b');
	assert(term.cell_at(0, 2).text[0] == 'c');

	term.feed("\x1b[2J\x1b[1;1Habcdef");
	term.feed("\x1b[1;2H\x1b[2P");
	assert(term.cell_at(0, 0).text[0] == 'a');
	assert(term.cell_at(1, 0).text[0] == 'd');
	assert(term.cell_at(2, 0).text[0] == 'e');
	assert(term.cell_at(3, 0).text[0] == 'f');
	assert(term.cell_at(4, 0).len == 0);
	term.feed("\x1b[1;2H\x1b[2@");
	assert(term.cell_at(1, 0).len == 0);
	assert(term.cell_at(3, 0).text[0] == 'd');
	assert(term.cell_at(4, 0).text[0] == 'e');
	term.feed("\x1b[1;3H\x1b[2X");
	assert(term.cell_at(2, 0).len == 0);
	assert(term.cell_at(3, 0).len == 0);
	assert(term.cell_at(4, 0).text[0] == 'e');

	term.feed("\x1b[3;3H\x1b7\x1b[1;1HZ\x1b8Q");
	assert(term.cell_at(0, 0).text[0] == 'Z');
	assert(term.cell_at(2, 2).text[0] == 'Q');

	term.feed("\x1b[6n");
	assert(term.has_response());
	String response = term.take_response(tmem);
	assert(response.contains("3;"));
	assert(!term.has_response());

	term.feed("\x1b[?2004h\x1b[?1h");
	assert(term.bracketed_paste);
	assert(term.application_cursor);
	term.feed("\x1b[?2004l\x1b[?1l");
	assert(!term.bracketed_paste);
	assert(!term.application_cursor);

	term.resize(6, 2);
	term.feed("\x1b[2J\x1b[1;1H1\r\n2\r\n3\r\n4");
	assert(term.history_line_count() > 0);
	assert(term.logical_line_count() == term.history_line_count() + term.rows);
	@pool()
	{
		assert(term.line_text_copy(tmem, 0).compare_to("1") == 0);
	};
	for (int i = 0; i < 1100; i++) term.feed("x\r\n");
	assert(term.history_line_count() <= TERM_HISTORY_LINES);
	assert(term.history_line_count() * term.cols <= TERM_HISTORY_CELLS);
	term.resize(9, 3);
	assert(term.cells.len() == 9 * 3);
	assert(term.history_line_count() * term.cols <= TERM_HISTORY_CELLS);
	assert(term.cursor_x >= 0 && term.cursor_x < term.cols);
	assert(term.cursor_y >= 0 && term.cursor_y < term.rows);
	term.feed("\x1b[3J");
	assert(term.history_line_count() == 0);
}

fn void test_console_terminal_selection_find_and_input_sequences()
{
	Console console;
	console.init(mem);
	defer console.destroy();
	console.terminal_active = true;
	console.terminal.resize(20, 4);
	console.terminal.feed("alpha beta\r\nsecond line\r\nthird");

	ConsolePanel panel;
	panel.init();
	panel.visible = true;
	panel.has_selection = true;
	panel.sel_first_line = 0;
	panel.sel_anchor_line = 0;
	panel.sel_anchor_offset = 0;
	panel.sel_cursor_line = 1;
	panel.sel_cursor_offset = 6;
	assert(panel.selection_text(&console, tmem).compare_to("alpha beta\nsecond") == 0);

	panel.find_open = true;
	panel.find_set("SECOND");
	panel.find_refresh(&console);
	assert(panel.find_count == 1);
	assert(panel.find_matches[0].line == 1);
	assert(panel.find_matches[0].start == 0);
	panel.find_set("third");
	panel.find_refresh(&console);
	assert(panel.find_count == 1);
	assert(panel.find_matches[0].line == 2);

	ConsoleTerminal term;
	term.init(mem);
	defer term.destroy();
	term.resize(10, 2);
	term.feed("\x1b[?1h");
	assert(terminal_key_sequence(&term, rl::RLKeyboardKey.ENTER, false, false, false).compare_to("\r") == 0);
	assert(terminal_key_sequence(&term, rl::RLKeyboardKey.TAB, true, false, false).compare_to("\x1b[Z") == 0);
	assert(terminal_key_sequence(&term, rl::RLKeyboardKey.UP, false, false, false).compare_to("\x1bOA") == 0);
	assert(terminal_key_sequence(&term, rl::RLKeyboardKey.LEFT, false, false, false).compare_to("\x1bOD") == 0);
	assert(terminal_key_sequence(&term, rl::RLKeyboardKey.F5, false, false, false).compare_to("\x1b[15~") == 0);
	assert(terminal_key_sequence(&term, rl::RLKeyboardKey.C, false, true, false).len == 0);
}

fn void test_console_terminal_osc_and_change_cwd_to_shell()
{
	$if env::WIN32:
		test_support::skip("interactive shell cwd test is POSIX-only");
		return;
	$else
		@pool()
		{
			test_support::TempDir tmp = test_support::temp_dir(tmem, "console-shell-cd");
			defer test_support::temp_dir_cleanup(&tmp);
			Path sub = tmp.make_dir(tmem, "sub");
			Path fake = tmp.write_text(
				tmem,
				"fake-shell",
				"#!/bin/sh\nprintf '\\033]2;fake title\\007\\033]7;file://host%s\\007ready\\n' \"$PWD\"\nIFS= read -r line\nprintf 'LINE:%s\\n' \"$line\"\nsleep 1\n"
			);
			assert(test_support::chmod_path((String)fake, 0x1ED) == 0);
			ConsoleSettings settings = console::settings();
			settings.pty = true;
			settings.shell = (String)fake;
			console::set_settings(settings);
			defer console::reset_settings();

			Console console;
			console.init(mem);
			defer console.destroy();
			console.set_root((String)tmp.path);
			console.apply_settings(settings);
			assert(console.start_terminal(200, 6));
			bool ready = false;
			for (int attempt = 0; attempt < 100 && !ready; attempt++)
			{
				thread::sleep_ms(10);
				console.pump();
				@pool()
				{
					String text = console.terminal.copy_text(tmem);
					if (text.contains("ready")) ready = true;
				};
			}
			assert(ready);
			assert(console.title.compare_to("fake title") == 0);
			assert(console.change_cwd("sub"));
			assert(console.cwd.compare_to((String)sub) == 0);
			bool echoed = false;
			for (int attempt = 0; attempt < 100 && !echoed; attempt++)
			{
				thread::sleep_ms(10);
				console.pump();
				@pool()
				{
					String text = console.terminal.copy_text(tmem);
					if (text.contains("LINE:cd '") && text.contains((String)sub)) echoed = true;
				};
			}
			assert(echoed);
			console.kill();
		};
	$endif
}