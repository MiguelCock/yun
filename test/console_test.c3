module yun::console @test;

import libc;
import raylib6::rl;
import std::core::dstring;
import std::io::file;
import std::io::path;
import std::math::geometry;
import std::os::env;
import std::os::posix;
import std::thread;
import yun::ui;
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

fn void test_shell_quoting()
{
	assert(shell_quote_posix(tmem, "/work/proj").compare_to("'/work/proj'") == 0);
	assert(shell_quote_posix(tmem, "a b").compare_to("'a b'") == 0);
	assert(shell_quote_posix(tmem, "it's").compare_to("'it'\\''s'") == 0);
	assert(console_posix_command(tmem, "/work/proj", "echo hi").compare_to("cd '/work/proj' && echo hi") == 0);
	assert(console_windows_command(tmem, "C:\\proj", "echo hi")
		.compare_to("chcp 65001 >nul & cd /D \"C:\\proj\" && echo hi") == 0);
	assert(console_windows_command(tmem, "C:\\bad&whoami", "echo hi").len == 0);
}

fn void test_runner_stdout_stderr_exit()
{
	ConsoleBuffer buffer;
	buffer.init(mem);
	defer buffer.destroy();

	ConsoleRunner runner;
	runner.init(mem);
	defer runner.destroy(&buffer);

	String command = console_test_helpers::test_command(false);
	assert(runner.start(&buffer, ".", command));
	assert(console_test_helpers::wait_runner(&runner, &buffer, 500));
	assert(runner.status == ConsoleStatus.EXITED);
	assert(runner.exit_code == 3);
	assert(console_test_helpers::has_line(&buffer, "out"));
	assert(console_test_helpers::has_line(&buffer, "err"));
}

fn void test_runner_rejects_concurrent()
{
	ConsoleBuffer buffer;
	buffer.init(mem);
	defer buffer.destroy();

	ConsoleRunner runner;
	runner.init(mem);
	defer runner.destroy(&buffer);

	assert(runner.start(&buffer, ".", console_test_helpers::test_command(true)));
	(void)thread::sleep_ms(50);
	assert(runner.running());
	assert(!runner.start(&buffer, ".", "echo second"));
	assert(runner.kill());
	assert(console_test_helpers::wait_runner(&runner, &buffer, 500));
	assert(runner.status == ConsoleStatus.KILLED);
	assert(runner.exit_code != 0);
}

fn void test_runner_empty_output()
{
	ConsoleBuffer buffer;
	buffer.init(mem);
	defer buffer.destroy();

	ConsoleRunner runner;
	runner.init(mem);
	defer runner.destroy(&buffer);

	$if env::WIN32:
		String command = "ver >nul";
	$else
		String command = "true";
	$endif
	assert(runner.start(&buffer, ".", command));
	assert(console_test_helpers::wait_runner(&runner, &buffer, 500));
	assert(runner.status == ConsoleStatus.EXITED);
	assert(runner.exit_code == 0);
	assert(buffer.line_count() == 1);
	console_test_helpers::expect_line(&buffer, 0, ConsoleStream.COMMAND, string::format(tmem, "$ %s", command));
}

fn void test_console_requires_root()
{
	Console console;
	console.init(mem);
	defer console.destroy();

	assert(!console.run("echo hi"));
	assert(console.buffer.line_count() == 2);
	console_test_helpers::expect_line(&console.buffer, 0, ConsoleStream.COMMAND, "$ echo hi");
	console_test_helpers::expect_line(&console.buffer, 1, ConsoleStream.STDERR, "No project open");
}
fn void test_input_editing()
{
	ConsoleInput input;
	input.init(mem);
	defer input.destroy();

	input.set("abc");
	assert(input.len() == 3);
	input.move_left();
	input.insert_codepoint('X');
	assert(input.text_view().compare_to("abXc") == 0);
	input.backspace();
	assert(input.text_view().compare_to("abc") == 0);
	input.delete_forward();
	assert(input.text_view().compare_to("ab") == 0);

	input.home();
	input.insert_codepoint('Z');
	assert(input.text_view().compare_to("Zab") == 0);
	input.end();
	input.move_left();
	input.backspace();
	assert(input.text_view().compare_to("Zb") == 0);

	input.set("ad");
	input.home();
	input.move_right();
	input.insert_string("bc");
	assert(input.text_view().compare_to("abcd") == 0);
}

fn void test_input_utf8_boundaries()
{
	ConsoleInput input;
	input.init(mem);
	defer input.destroy();

	input.set("é");
	assert(input.len() == 2);
	input.move_left();
	assert(input.cursor == 0);
	input.insert_codepoint('a');
	assert(input.text_view().compare_to("aé") == 0);
	input.backspace();
	assert(input.text_view().compare_to("é") == 0);
	input.end();
	input.backspace();
	assert(input.len() == 0);
	assert(input.cursor == 0);
}

fn void test_history_navigation()
{
	ConsoleInput input;
	input.init(mem);
	defer input.destroy();

	ConsoleHistory history;
	history.init(mem, 3);
	defer history.destroy();

	history.add("one");
	history.add("two");
	history.add("two");
	assert(history.entries.len() == 2);

	input.set("draft");
	assert(history.previous(&input));
	assert(input.text_view().compare_to("two") == 0);
	assert(history.previous(&input));
	assert(input.text_view().compare_to("one") == 0);
	assert(history.previous(&input));
	assert(input.text_view().compare_to("one") == 0);
	assert(history.next(&input));
	assert(input.text_view().compare_to("two") == 0);
	assert(history.next(&input));
	assert(input.text_view().compare_to("draft") == 0);
	assert(!history.next(&input));
}

fn void test_history_capacity_and_empty()
{
	ConsoleInput input;
	input.init(mem);
	defer input.destroy();

	ConsoleHistory history;
	history.init(mem, 2);
	defer history.destroy();

	assert(!history.previous(&input));
	history.add("a");
	history.add("b");
	history.add("c");
	assert(history.entries.len() == 2);
	assert(history.entries[0].compare_to("b") == 0);
	assert(history.entries[1].compare_to("c") == 0);
}

fn void test_console_submit_records_history()
{
	Console console;
	console.init(mem);
	defer console.destroy();

	console.input.set("  echo hi  ");
	assert(!console.submit());
	assert(console.input.len() == 0);
	assert(console.history.entries.len() == 1);
	assert(console.history.entries[0].compare_to("echo hi") == 0);
	assert(console.buffer.line_count() == 2);
	console_test_helpers::expect_line(&console.buffer, 0, ConsoleStream.COMMAND, "$ echo hi");
	console_test_helpers::expect_line(&console.buffer, 1, ConsoleStream.STDERR, "No project open");
}
fn void test_panel_geometry()
{
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);

	Rect panel = console_panel_rect(220.0f, 1000, 800);
	assert(panel.x == 0.0f && panel.y == 580.0f);
	assert(panel.width == 1000.0f && panel.height == 220.0f);

	Rect full = console_panel_rect(1000.0f, 1000, 800);
	assert(full.y == 120.0f);
	assert(full.height == 680.0f);
}

fn void test_panel_scroll_math()
{
	assert(console_max_scroll(10, 4) == 6);
	assert(console_max_scroll(3, 4) == 0);
	assert(console_clamp_scroll(-2, 10, 4) == 0);
	assert(console_clamp_scroll(8, 10, 4) == 6);
	assert(console_clamp_scroll(2, 10, 4) == 2);
}

fn void test_panel_status_labels()
{
	assert(console_status_label(ConsoleStatus.IDLE).compare_to("Ready") == 0);
	assert(console_status_label(ConsoleStatus.RUNNING).compare_to("Running") == 0);
	assert(console_status_label(ConsoleStatus.EXITED).compare_to("Exit") == 0);
	assert(console_status_label(ConsoleStatus.KILLED).compare_to("Killed") == 0);
}

fn void test_panel_open_close()
{
	ConsolePanel panel;
	panel.init();
	assert(!panel.visible);
	panel.open();
	assert(panel.visible && panel.focused && panel.pinned);
	panel.close();
	assert(!panel.visible && !panel.focused);
}
fn void test_input_zstr_view_clears()
{
	ConsoleInput input;
	input.init(mem);
	defer input.destroy();

	input.set("hello");
	assert(input.zstr_view().str_view().compare_to("hello") == 0);
	input.clear();
	assert(input.zstr_view().str_view().len == 0);

	input.set("abcdef");
	input.set("xy");
	String value = input.zstr_view().str_view();
	assert(value.compare_to("xy") == 0);
	assert(value.len == 2);

	input.set("abcd");
	input.backspace();
	input.backspace();
	assert(input.zstr_view().str_view().compare_to("ab") == 0);
}
fn void test_console_settings_limits()
{
	ConsoleBuffer buffer;
	buffer.init(mem, 10, 1024 * 1024);
	defer buffer.destroy();
	buffer.append_stdout("1\n2\n3\n4\n5\n");
	buffer.set_limits(2, 1024 * 1024);
	assert(buffer.line_count() == 2);
	console_test_helpers::expect_line(&buffer, 0, ConsoleStream.STDOUT, "4");
	console_test_helpers::expect_line(&buffer, 1, ConsoleStream.STDOUT, "5");
	assert(buffer.truncated);

	ConsoleHistory history;
	history.init(mem, 5);
	defer history.destroy();
	history.add("a");
	history.add("b");
	history.add("c");
	history.set_max(2);
	assert(history.entries.len() == 2);
	assert(history.entries[0].compare_to("b") == 0);
	assert(history.entries[1].compare_to("c") == 0);
}

fn void test_panel_apply_settings()
{
	ConsolePanel panel;
	panel.init();

	ConsoleSettings settings = {
		.max_lines = 2000,
		.max_output_kb = 1024,
		.history_size = 100,
		.panel_height = 320.0f,
		.auto_scroll = false,
	};
	panel.apply_settings(settings);
	assert(panel.height == 320.0f);
	assert(!panel.auto_scroll);
	panel.open();
	assert(!panel.pinned);

	settings.auto_scroll = true;
	panel.apply_settings(settings);
	assert(panel.pinned);
}
fn void test_runner_kills_process_tree()
{
	$if env::WIN32:
		test_support::skip("process-tree kill test requires POSIX process groups");
		return;
	$endif
	$if env::DARWIN:
		test_support::skip("process-tree kill test requires POSIX process groups");
		return;
	$endif
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "console-tree");
		defer test_support::temp_dir_cleanup(&dir);
		Path leaked = dir.child(tmem, "leaked.txt");

		ConsoleBuffer buffer;
		buffer.init(mem);
		defer buffer.destroy();

		ConsoleRunner runner;
		runner.init(mem);
		defer runner.destroy(&buffer);

		String command = string::format(tmem, "sh -c 'sleep 1; echo leaked > %s' & wait", (String)leaked);
		assert(runner.start(&buffer, (String)dir.path, command));
		(void)thread::sleep_ms(100);
		assert(runner.kill());
		assert(console_test_helpers::wait_runner(&runner, &buffer, 500));
		assert(runner.status == ConsoleStatus.KILLED);
		(void)thread::sleep_ms(1500);
		assert(!file::exists(leaked));
	};
}
fn void test_panel_horizontal_clamp()
{
	assert(console_clamp_hscroll(-10.0f, 500.0f, 200.0f) == 0.0f);
	assert(console_clamp_hscroll(100.0f, 500.0f, 200.0f) == 100.0f);
	assert(console_clamp_hscroll(400.0f, 500.0f, 200.0f) == 300.0f);
	assert(console_clamp_hscroll(50.0f, 100.0f, 200.0f) == 0.0f);
}
fn void test_console_offset_at_x()
{
	assert(console_offset_at_x("abcdef", -5.0f, 10.0f) == 0);
	assert(console_offset_at_x("abcdef", 0.0f, 10.0f) == 0);
	assert(console_offset_at_x("abcdef", 4.0f, 10.0f) == 0);
	assert(console_offset_at_x("abcdef", 6.0f, 10.0f) == 1);
	assert(console_offset_at_x("abcdef", 25.0f, 10.0f) == 2);
	assert(console_offset_at_x("abcdef", 500.0f, 10.0f) == 6);
}

fn void test_console_word_range()
{
	usz start = 0;
	usz end   = 0;
	console_word_range("foo bar_baz!", 5, &start, &end);
	assert(start == 4 && end == 11);
	console_word_range("foo bar_baz!", 0, &start, &end);
	assert(start == 0 && end == 3);
	console_word_range("foo bar_baz!", 3, &start, &end);
	assert(start == 0 && end == 0);
	console_word_range("", 0, &start, &end);
	assert(start == 0 && end == 0);
}

fn void test_console_selection_text()
{
	Console console;
	console.init(mem);
	defer console.destroy();
	console.buffer.append_stdout("hello\nworld\n");

	ConsolePanel panel;
	panel.init();
	panel.has_selection = true;
	panel.sel_first_line = console.buffer.first;
	panel.sel_anchor_line = 0;
	panel.sel_anchor_offset = 1;
	panel.sel_cursor_line = 1;
	panel.sel_cursor_offset = 3;

	String text = panel.selection_text(&console, tmem);
	assert(text.compare_to("ello\nwor") == 0);

	panel.sel_anchor_line = 1;
	panel.sel_anchor_offset = 3;
	panel.sel_cursor_line = 0;
	panel.sel_cursor_offset = 1;
	text = panel.selection_text(&console, tmem);
	assert(text.compare_to("ello\nwor") == 0);

	panel.clear_selection();
	assert(panel.selection_text(&console, tmem).len == 0);
}
fn void test_console_find_matches()
{
	Console console;
	console.init(mem);
	defer console.destroy();
	console.buffer.append_stdout("foo\nbar foo\nFOO\n");

	ConsolePanel panel;
	panel.init();
	panel.find_open = true;
	panel.find_set("foo");
	panel.find_refresh(&console);
	assert(panel.find_count == 3);
	assert(panel.find_matches[0].line == 0 && panel.find_matches[0].start == 0);
	assert(panel.find_matches[1].line == 1 && panel.find_matches[1].start == 4);
	assert(panel.find_matches[2].line == 2 && panel.find_matches[2].start == 0);

	panel.find_backspace();
	panel.find_refresh(&console);
	assert(panel.find_count == 3);
	assert(panel.find_query_view().compare_to("fo") == 0);

	panel.find_close();
	assert(!panel.find_open);
	assert(panel.find_count == 0);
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
fn void test_console_autocomplete()
{
	Console console;
	console.init(mem);
	defer console.destroy();

	ConsolePanel panel;
	panel.init();

	assert(!panel.completion_active);
	console.history.add("git status");
	console.history.add("git stash");
	console.input.set("git st");
	panel.refresh_completion(&console);
	assert(panel.completion_active);
	assert(panel.completion_candidate(&console).compare_to("git stash") == 0);
	assert(panel.completion_suffix(&console).compare_to("ash") == 0);

	console.input.set("git s");
	panel.refresh_completion(&console);
	assert(panel.completion_suffix(&console).compare_to("tash") == 0);

	panel.accept_completion(&console);
	assert(console.input.text_view().compare_to("git stash") == 0);
	assert(console.input.cursor == console.input.len());

	console.history.clear();
	console.history.add("Git Status");
	console.input.set("git s");
	panel.refresh_completion(&console);
	assert(panel.completion_active);
	assert(panel.completion_candidate(&console).compare_to("Git Status") == 0);

	console.input.set("git status");
	panel.refresh_completion(&console);
	assert(!panel.completion_active);

	console.input.set("git");
	console.input.move_left();
	panel.refresh_completion(&console);
	assert(!panel.completion_active);
	console.input.end();

	panel.refresh_completion(&console);
	assert(panel.completion_active);
	panel.dismiss_completion();
	assert(!panel.completion_active);
	panel.refresh_completion(&console);
	assert(!panel.completion_active);
	panel.completion_dismissed = false;
	panel.refresh_completion(&console);
	assert(panel.completion_active);

	console.history.browsing = true;
	panel.refresh_completion(&console);
	assert(!panel.completion_active);

	console.history.browsing = false;
	ConsoleSettings settings = console::settings();
	settings.autocomplete = false;
	panel.apply_settings(settings);
	panel.refresh_completion(&console);
	assert(!panel.completion_active);
}
fn void test_console_manager_sessions()
{
	ConsoleManager manager;
	manager.init(mem);
	defer manager.destroy();

	assert(manager.sessions.len() == 1);
	assert(manager.active == 0);
	Console* first = manager.active_console();
	assert(first != null);
	first.buffer.append_stdout("one\n");

	int second = manager.add_session();
	assert(second == 1);
	Console* second_console = manager.active_console();
	assert(second_console != null);
	second_console.buffer.append_stdout("two\n");
	assert(first.buffer.line_count() == 1);
	assert(second_console.buffer.line_count() == 1);

	manager.select(0);
	assert(manager.active == 0);
	assert(manager.active_console() == first);
	assert(manager.active_console().buffer.line_count() == 1);

	manager.open();
	assert(manager.visible);
	assert(manager.active_panel().visible);
	manager.active_panel().height = 300.0f;
	manager.sync_height();
	assert(manager.height == 300.0f);

	assert(manager.close_session(0));
	assert(manager.sessions.len() == 1);
	assert(manager.active == 0);
	assert(manager.active_panel().height == 300.0f);
	manager.flush_pending();

	assert(manager.close_session(0));
	assert(manager.sessions.len() == 1);
	assert(!manager.visible);
	manager.flush_pending();
}

fn void test_console_manager_pump_flushes_pending()
{
	ConsoleManager manager;
	manager.init(mem);
	defer manager.destroy();

	(void)manager.add_session();
	assert(manager.sessions.len() == 2);
	assert(manager.close_session(0));
	assert(manager.sessions.len() == 1);
	assert(manager.pending_free.len() == 1);
	manager.pump();
	assert(manager.pending_free.len() == 0);
}

fn void test_console_manager_close_reaps_process()
{
	$if env::WIN32:
		test_support::skip("console close process test uses POSIX process teardown");
		return;
	$else
		@pool()
		{
			test_support::TempDir dir = test_support::temp_dir(tmem, "console-close");
			defer test_support::temp_dir_cleanup(&dir);
			Path marker = dir.child(tmem, "leaked.txt");

			ConsoleManager manager;
			manager.init(mem);
			defer manager.destroy();
			manager.set_root((String)dir.path);
			(void)manager.add_session();
			manager.select(0);
			Console* running = manager.active_console();
			assert(running != null);
			String quoted = shell_quote_posix(tmem, (String)marker);
			assert(running.run(string::format(tmem, "sleep 1; echo leaked > %s", quoted)));
			assert(running.running());
			assert(manager.close_session(0));
			assert(manager.pending_free.len() == 1);
			manager.pump();
			assert(manager.pending_free.len() == 0);
			(void)thread::sleep_ms(1500);
			assert(!file::exists(marker));
		};
	$endif
}

fn void test_console_manager_root()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "console-root");
		defer test_support::temp_dir_cleanup(&dir);
		Path project_path   = dir.child(tmem, "project");
		Path other_path     = dir.child(tmem, "other");
		String project_root = (String)project_path;
		String other_root   = (String)other_path;

		ConsoleManager manager;
		manager.init(mem);
		defer manager.destroy();

		manager.set_root(project_root);
		assert(manager.root.compare_to(project_root) == 0);
		assert(manager.active_console().root.compare_to(project_root) == 0);
		(void)manager.add_session();
		assert(manager.active_console().root.compare_to(project_root) == 0);

		manager.reset(other_root);
		assert(manager.sessions.len() == 1);
		assert(manager.root.compare_to(other_root) == 0);
		assert(manager.active_console().root.compare_to(other_root) == 0);
	};
}
fn void test_console_profile_command()
{
	ConsoleEnvVar[1] env = { { .key = "MODE", .value = "debug" } };
	String posix         = console_profile_command(tmem, "src", env[0:1], "c3c build");
	assert(posix.compare_to("cd 'src' && export MODE='debug' && c3c build") == 0);
	String windows = console_profile_command(tmem, "src", env[0:1], "c3c build");
	// Same function on this platform; Windows formatting is compile-time.
	$if env::WIN32:
		assert(windows.compare_to("cd /D \"src\" && set \"MODE=debug\" && c3c build") == 0);
	$else
		assert(windows.compare_to(posix) == 0);
	$endif
}
fn void test_console_profile_run()
{
	Console console;
	console.init(mem);
	defer console.destroy();
	console.set_root(".");

	ConsoleEnvVar[] env = { };
	String wrapped      = console_profile_command(tmem, ".", env[0:0], "printf 'profile\\n'");
	assert(console.run_display("build", wrapped));
	for (int i = 0; i < 500 && console.running(); i++)
	{
		console.pump();
		(void)thread::sleep_ms(10);
	}
	console.pump();
	assert(!console.running());
	assert(console.buffer.line_count() >= 2);
	ConsoleLine* header = console.buffer.line_at(0);
	assert(header.text.compare_to("$ build") == 0);
	bool found = false;
	for (sz i = 0; i < console.buffer.line_count(); i++)
	{
		if (console.buffer.line_at(i).text.compare_to("profile") == 0) found = true;
	}
	assert(found);
}
fn void test_console_input_word_nav()
{
	ConsoleInput input;
	input.init(mem);
	defer input.destroy();

	input.set("foo bar_baz!");
	input.end();
	input.move_word_left();
	assert(input.cursor == 11);
	input.move_word_left();
	assert(input.cursor == 4);
	input.move_word_left();
	assert(input.cursor == 0);
	input.move_word_right();
	assert(input.cursor == 3);
	input.move_word_right();
	assert(input.cursor == 4);
	input.move_word_right();
	assert(input.cursor == 11);

	input.set("foo bar");
	input.home();
	input.delete_word_forward();
	assert(input.text_view().compare_to(" bar") == 0);
	input.home();
	input.delete_word_forward();
	assert(input.text_view().compare_to("bar") == 0);
	input.end();
	input.delete_word_back();
	assert(input.len() == 0);

	input.set("café x");
	input.end();
	input.move_word_left();
	assert(input.cursor == 6);
	input.move_word_left();
	assert(input.cursor == 0);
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

fn void test_console_notify_policy()
{
	assert(!console_should_notify(ConsoleNotify.NEVER, ConsoleStatus.EXITED, 1));
	assert(!console_should_notify(ConsoleNotify.FAILURE, ConsoleStatus.EXITED, 0));
	assert(console_should_notify(ConsoleNotify.FAILURE, ConsoleStatus.EXITED, 1));
	assert(console_should_notify(ConsoleNotify.FAILURE, ConsoleStatus.FAILED, -1));
	assert(console_should_notify(ConsoleNotify.ALWAYS, ConsoleStatus.EXITED, 0));
	assert(console_should_notify(ConsoleNotify.ALWAYS, ConsoleStatus.KILLED, 1));
}

fn void test_panel_console_settings()
{
	ConsolePanel panel;
	panel.init();
	ConsoleSettings settings = console::settings();
	settings.wheel_lines = 7;
	settings.autocomplete = false;
	panel.apply_settings(settings);
	assert(panel.wheel_lines == 7);
	assert(!panel.completion_enabled);
}

fn void test_console_kill_on_close()
{
	test_support::reset_console();
	defer test_support::reset_console();
	ConsoleManager manager;
	manager.init(mem);
	defer manager.destroy();

	ConsoleSettings settings = console::settings();
	settings.kill_on_close = true;
	console::set_settings(settings);

	manager.set_root(".");
	manager.open();
	Console* console = manager.active_console();
	$if env::WIN32:
		assert(console.run("ping -n 20 127.0.0.1 >nul"));
	$else
		assert(console.run("sleep 10"));
	$endif
	manager.close();
	assert(console.runner.status == ConsoleStatus.KILLING);
}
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

fn void test_pty_lifecycle()
{
	$if env::WIN32:
		test_support::skip("PTY lifecycle test is POSIX-only");
		return;
	$else
		@pool()
		{
			ConsolePty pty;
			pty.init(mem);
			assert(pty.start("", 80, 24));
			assert(pty.running);
			pty.write("printf 'pty-ok\\n'\n");
			char[4096] buffer;
			bool found = false;
			for (int attempt = 0; attempt < 40 && !found; attempt++)
			{
				thread::sleep_ms(25);
				usz count = pty.read(buffer[0:buffer.len]);
				if (count == 0) continue;
				String output = (String)buffer[0:count];
				if (output.contains("pty-ok")) found = true;
			}
			assert(found);
			pty.resize(100, 30);
			pty.stop();
			assert(!pty.running);
			pty.destroy();
		};
	$endif
}
fn void test_pty_write_retries_eagain()
{
	$if env::WIN32:
		test_support::skip("PTY EAGAIN write test uses a POSIX nonblocking pipe");
		return;
	$else
		@pool()
		{
			CInt[2] fds;
			assert(posix::pipe(&fds) == 0);
			int read_flags = test_support::fcntl_fd(fds[0], 3, 0);
			assert(read_flags >= 0);
			assert(test_support::fcntl_fd(fds[0], 4, read_flags | PTY_O_NONBLOCK) >= 0);
			int write_flags = test_support::fcntl_fd(fds[1], 3, 0);
			assert(write_flags >= 0);
			assert(test_support::fcntl_fd(fds[1], 4, write_flags | PTY_O_NONBLOCK) >= 0);

			char[4096] filler;
			for (int i = 0; i < (int)filler.len; i++) filler[i] = 'f';
			usz filled = 0;
			while (true)
			{
				sz count = libc::write(fds[1], &filler[0], filler.len);
				if (count > 0)
				{
					filled += (usz)count;
					continue;
				}
				assert(count < 0);
				assert(libc::errno() == libc::Errno.EAGAIN);
				break;
			}
			assert(filled > 0);

			ConsolePty pty;
			pty.init(mem);
			pty.running = true;
			pty.master = fds[1];

			usz payload_len = filled + 128;
			DString payload;
			payload.init(tmem, (sz)payload_len);
			for (usz i = 0; i < payload_len; i++)
			{
				payload.append_char((char)('a' + (int)(i % 26)));
			}
			String payload_text = payload.str_view();
			DString expected;
			expected.init(tmem, (sz)payload_len + 7);
			expected.append_string(payload_text);
			expected.append_string("tail");
			expected.append_string("mid");

			pty.write(payload_text);
			pty.write("tail");

			usz drained = 0;
			char[4096] buffer;
			while (drained < filled)
			{
				usz want = filled - drained;
				if (want > buffer.len) want = buffer.len;
				sz count = libc::read(fds[0], &buffer[0], want);
				assert(count > 0);
				drained += (usz)count;
			}

			DString received;
			received.init(tmem, 4096);
			pty.write("");
			pty.write("mid");
			for (int step = 0; step < 100 && received.len() < expected.len(); step++)
			{
				if (step > 0) pty.write("");
				while (true)
				{
					sz count = libc::read(fds[0], &buffer[0], buffer.len);
					if (count > 0)
					{
						received.append_bytes(buffer[0:(usz)count]);
						continue;
					}
					assert(count < 0);
					assert(libc::errno() == libc::Errno.EAGAIN);
					break;
				}
			}
			assert(received.str_view().compare_to(expected.str_view()) == 0);

			pty.running = false;
			pty.master = -1;
			pty.destroy();
			assert(libc::close(fds[0]) == 0);
			assert(libc::close(fds[1]) == 0);
		};
	$endif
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
macro bool console_test_same_rgb(a, b)
{
	return (((int)(a)[0] & 0xFF) == ((int)(b)[0] & 0xFF)) && (((int)(a)[1] & 0xFF) == ((int)(b)[1] & 0xFF))
		&& (((int)(a)[2] & 0xFF) == ((int)(b)[2] & 0xFF));
}

macro bool console_test_is_rgb(color, r, g, b)
{
	return (((int)(color)[0] & 0xFF) == (r)) && (((int)(color)[1] & 0xFF) == (g)) && (((int)(color)[2] & 0xFF) == (b));
}

fn void test_ansi_256_cube_and_ramp_values()
{
	assert(console_test_is_rgb(ansi_256(21), 0, 0, 255));
	assert(console_test_is_rgb(ansi_256(46), 0, 255, 0));
	assert(console_test_is_rgb(ansi_256(196), 255, 0, 0));
	assert(console_test_is_rgb(ansi_256(231), 255, 255, 255));
	assert(console_test_is_rgb(ansi_256(232), 8, 8, 8));
	assert(console_test_is_rgb(ansi_256(255), 238, 238, 238));
	assert(console_test_is_rgb(ansi_truecolor(-5, 128, 300), 0, 128, 255));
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
	assert(console_test_same_rgb(line.spans[0].fg, dark_red));
	assert(console_test_is_rgb(line.spans[1].fg, 255, 0, 0));
	assert(console_test_same_rgb(line.spans[2].fg, dark_red));
	assert(console_test_is_rgb(line.spans[3].fg, 1, 2, 3));
	assert(console_test_is_rgb(line.spans[4].bg, 0, 0, 255));

	assert(theme::set_by_name("yun_light"));
	RLColor light_red = theme::current().palette_red;
	assert(!console_test_same_rgb(dark_red, light_red));
	line = buffer.line_at(0);
	assert(console_test_same_rgb(line.spans[0].fg, light_red));
	assert(console_test_is_rgb(line.spans[1].fg, 255, 0, 0));
	assert(console_test_same_rgb(line.spans[2].fg, light_red));
	assert(console_test_is_rgb(line.spans[3].fg, 1, 2, 3));
	assert(console_test_is_rgb(line.spans[4].bg, 0, 0, 255));

	assert(theme::set_by_name("dracula"));
	RLColor dracula_red = theme::current().palette_red;
	assert(console_test_same_rgb(buffer.line_at(0).spans[0].fg, dracula_red));
	assert(console_test_same_rgb(buffer.line_at(0).spans[2].fg, dracula_red));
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
	assert(cell_r && console_test_same_rgb(cell_r.fg, dark_red));
	assert(cell_i && console_test_same_rgb(cell_i.fg, dark_red));
	assert(cell_t && console_test_is_rgb(cell_t.fg, 1, 2, 3));
	assert(cell_b && console_test_is_rgb(cell_b.bg, 0, 0, 255));
	assert(cell_d && console_test_same_rgb(cell_d.fg, dark_text));
	assert(cell_d && console_test_same_rgb(cell_d.bg, dark_bg));

	assert(theme::set_by_name("yun_light"));
	RLColor light_red  = theme::current().palette_red;
	RLColor light_text = theme::current().panel_text;
	RLColor light_bg   = theme::current().panel_bg;
	assert(!console_test_same_rgb(dark_red, light_red));
	cell_r = term.cell_at(0, 0);
	cell_i = term.cell_at(1, 0);
	cell_t = term.cell_at(2, 0);
	cell_b = term.cell_at(3, 0);
	cell_d = term.cell_at(4, 0);
	assert(cell_r && console_test_same_rgb(cell_r.fg, light_red));
	assert(cell_i && console_test_same_rgb(cell_i.fg, light_red));
	assert(cell_t && console_test_is_rgb(cell_t.fg, 1, 2, 3));
	assert(cell_b && console_test_is_rgb(cell_b.bg, 0, 0, 255));
	assert(cell_d && console_test_same_rgb(cell_d.fg, light_text));
	assert(cell_d && console_test_same_rgb(cell_d.bg, light_bg));
	assert(console_test_same_rgb(term.default_fg, light_text));
	assert(console_test_same_rgb(term.default_bg, light_bg));

	assert(theme::set_by_name("catppuccin_mocha"));
	term.sync_theme();
	RLColor mocha_red = theme::current().palette_red;
	assert(console_test_same_rgb(term.cell_at(0, 0).fg, mocha_red));
	assert(console_test_same_rgb(term.cell_at(1, 0).fg, mocha_red));
	assert(console_test_is_rgb(term.cell_at(2, 0).fg, 1, 2, 3));
}
fn void test_console_cwd_display_and_resolve()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "console-cwd");
		defer test_support::temp_dir_cleanup(&tmp);
		Path sub    = tmp.make_dir(tmem, "src");
		Path file   = tmp.write_text(tmem, "file.txt", "x");
		String root = (String)tmp.path;

		assert(console_display_cwd(tmem, root, root).compare_to(".") == 0);
		assert(console_display_cwd(tmem, string::format(tmem, "%s/", root), (String)sub).compare_to("src") == 0);
		assert(console_display_cwd(tmem, root, (String)sub).compare_to("src") == 0);
		assert(console_display_cwd(tmem, root, "/outside/path").compare_to("/outside/path") == 0);
		assert(console_display_cwd(tmem, root, "").compare_to(".") == 0);

		String? resolved = console_resolve_cwd(tmem, root, root, "src");
		if (catch err = resolved)
		{
			test_support::fail("relative cwd should resolve");
			return;
		}
		assert(((String)resolved).compare_to((String)sub) == 0);

		String? dot = console_resolve_cwd(tmem, root, (String)sub, ".");
		if (catch err = dot)
		{
			test_support::fail("dot cwd should resolve");
			return;
		}
		assert(((String)dot).compare_to(root) == 0);

		String? absolute = console_resolve_cwd(tmem, root, root, (String)sub);
		if (catch err = absolute)
		{
			test_support::fail("absolute cwd should resolve");
			return;
		}
		assert(((String)absolute).compare_to((String)sub) == 0);

		bool failed     = false;
		String? missing = console_resolve_cwd(tmem, root, root, "missing-dir");
		if (catch err = missing) failed = true;
		assert(failed);
		failed = false;
		String? not_dir = console_resolve_cwd(tmem, root, root, "file.txt");
		if (catch err = not_dir) failed = true;
		assert(failed);
		failed = false;
		String? blank = console_resolve_cwd(tmem, root, root, "   ");
		if (catch err = blank) failed = true;
		assert(failed);
	};
}

fn void test_console_change_cwd_and_path_edit()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "console-path-edit");
		defer test_support::temp_dir_cleanup(&tmp);
		Path sub    = tmp.make_dir(tmem, "src");
		String root = (String)tmp.path;

		Console console;
		console.init(mem);
		defer console.destroy();
		console.set_root(root);
		assert(console.cwd.compare_to(root) == 0);

		ConsolePanel panel;
		panel.init();
		panel.start_path_edit(&console);
		assert(panel.path_editing);
		assert(panel.path_view().compare_to(".") == 0);
		panel.path_home();
		panel.path_delete();
		panel.path_insert_string("src");
		assert(panel.path_view().compare_to("src") == 0);
		panel.clear_path_edit();
		panel.start_path_edit(&console);
		panel.path_home();
		panel.path_delete();
		panel.path_insert_string("src");
		assert(panel.commit_path(&console));
		assert(!panel.path_editing);
		assert(console.cwd.compare_to((String)sub) == 0);
		assert(console.cwd_error.len == 0);

		panel.start_path_edit(&console);
		panel.path_home();
		panel.path_delete();
		panel.path_delete();
		panel.path_delete();
		panel.path_insert_string("missing");
		assert(!panel.commit_path(&console));
		assert(panel.path_editing);
		assert(console.cwd.compare_to((String)sub) == 0);
		assert(console.cwd_error.contains("Not a directory"));
		panel.clear_path_edit();
		console.clear_cwd_error();
		assert(console.cwd_error.len == 0);

		panel.path_buf[0] = 's';
		panel.path_buf[1] = 'r';
		panel.path_buf[2] = 'c';
		panel.path_len = 3;
		panel.path_cursor = 2;
		panel.path_backspace();
		assert(panel.path_view().compare_to("sc") == 0);
		panel.path_cursor = 1;
		panel.path_insert_codepoint('x');
		assert(panel.path_view().compare_to("sxc") == 0);
		panel.path_move_left();
		panel.path_delete();
		assert(panel.path_view().compare_to("sc") == 0);
	};
}

fn void test_console_shell_detection_cd_and_profile_workdir()
{
	assert(console_shell_basename("/usr/bin/zsh").compare_to("zsh") == 0);
	assert(console_shell_basename("C:\\Windows\\System32\\cmd.exe").compare_to("cmd.exe") == 0);
	assert(console_shell_kind("bash") == ConsoleShellKind.POSIX);
	assert(console_shell_kind("/usr/bin/fish") == ConsoleShellKind.POSIX);
	assert(console_shell_kind("pwsh") == ConsoleShellKind.POWERSHELL);
	assert(console_shell_kind("/opt/powershell") == ConsoleShellKind.POWERSHELL);
	assert(console_shell_kind("cmd.exe") == ConsoleShellKind.CMD);
	assert(console_shell_supported_name("/bin/bash"));
	assert(console_shell_supported_name("zsh"));
	assert(!console_shell_supported_name("/bin/echo"));
	assert(!console_shell_supported_name(""));

	String quoted = console_cd_command_for_kind(tmem, ConsoleShellKind.POSIX, "/tmp/a b'c");
	assert(quoted.compare_to("cd '/tmp/a b'\\''c'\r") == 0);
	String powershell = console_cd_command_for_kind(tmem, ConsoleShellKind.POWERSHELL, "C:\\a b'c");
	assert(powershell.compare_to("Set-Location -LiteralPath 'C:\\a b''c'\r") == 0);
	String cmd = console_cd_command_for_kind(tmem, ConsoleShellKind.CMD, "C:\\a b");
	assert(cmd.compare_to("cd /D \"C:\\a b\"\r") == 0);

	assert(console_profile_workdir(tmem, "/proj", "/proj/src", ".").compare_to("/proj/src") == 0);
	assert(console_profile_workdir(tmem, "/proj", "/proj/src", "").compare_to("/proj/src") == 0);
	assert(console_profile_workdir(tmem, "/proj", "/proj/src", "sub").compare_to("/proj/sub") == 0);
	assert(console_profile_workdir(tmem, "/proj", "/proj/src", "/tmp/out").compare_to("/tmp/out") == 0);

	ConsoleEnvVar[1] env = { { .key = "MODE", .value = "debug" } };
	String ps_command    = console_profile_command_for_shell(tmem, "pwsh", "C:\\proj", env[0:1], "c3c build");
	assert(ps_command.compare_to("Set-Location -LiteralPath 'C:\\proj'; $env:MODE = 'debug'; c3c build") == 0);
	String cmd_command = console_profile_command_for_shell(tmem, "cmd.exe", "C:\\proj", env[0:1], "c3c build");
	assert(cmd_command.compare_to("cd /D \"C:\\proj\" && set \"MODE=debug\" && c3c build") == 0);
	String sh_command = console_profile_command_for_shell(tmem, "/bin/sh", "/proj/src", env[0:1], "c3c build");
	assert(sh_command.compare_to("cd '/proj/src' && export MODE='debug' && c3c build") == 0);

	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "console-shell");
		defer test_support::temp_dir_cleanup(&tmp);
		Path fake = tmp.write_text(tmem, "fake-shell", "#!/bin/sh\nexit 0\n");
		$if !env::WIN32:
			assert(test_support::chmod_path((String)fake, 0x1ED) == 0);
		$endif
		String chosen = console_resolve_shell(tmem, (String)fake);
		assert(chosen.compare_to((String)fake) == 0);
		String auto = console_resolve_shell(tmem, "");
		assert(auto.len > 0);
		String fallback = console_resolve_shell(tmem, "definitely-not-a-real-shell-xyz");
		assert(fallback.compare_to(auto) == 0);
	};

	Console no_project;
	no_project.init(mem);
	defer no_project.destroy();
	ConsoleSettings settings = console::settings();
	settings.pty = true;
	settings.shell = "";
	no_project.apply_settings(settings);
	assert(!no_project.start_terminal(80, 24));
	assert(no_project.pty_failed);
	assert(!no_project.should_use_terminal());
}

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

fn void test_pty_shell_selection_and_cwd()
{
	$if env::WIN32:
		test_support::skip("PTY shell selection test is POSIX-only");
		return;
	$else
		@pool()
		{
			test_support::TempDir tmp = test_support::temp_dir(tmem, "console-pty-shell");
			defer test_support::temp_dir_cleanup(&tmp);
			Path sub  = tmp.make_dir(tmem, "sub");
			Path fake = tmp.write_text(tmem, "fake-shell", "#!/bin/sh\nprintf 'fake-shell:%s:%s\\n' \"$PWD\" \"$1\"\n");
			assert(test_support::chmod_path((String)fake, 0x1ED) == 0);
			ConsolePty pty;
			pty.init(mem);
			assert(pty.start_shell((String)sub, (String)fake, 80, 24));
			char[4096] output;
			int total  = 0;
			bool found = false;
			for (int attempt = 0; attempt < 80 && !found; attempt++)
			{
				thread::sleep_ms(10);
				if (total < (int)output.len)
				{
					usz want  = (usz)((int)output.len - total);
					usz count = pty.read(output[(usz)total:(usz)total + want]);
					total += (int)count;
				}
				String seen = (String)output[0:(usz)total];
				if (seen.contains("fake-shell:"))
				{
					assert(seen.contains((String)sub));
					assert(seen.contains(":-i"));
					found = true;
				}
			}
			assert(found);
			pty.stop();
			pty.destroy();

			Console console;
			console.init(mem);
			defer console.destroy();
			console.set_root((String)tmp.path);
			ConsoleSettings settings = console::settings();
			settings.pty = true;
			settings.shell = (String)fake;
			console::set_settings(settings);
			console.apply_settings(settings);
			assert(console.change_cwd("sub"));
			assert(console.cwd.compare_to((String)sub) == 0);
			assert(console.start_terminal(40, 4));
			assert(console.pty.running);
			bool started = false;
			for (int attempt = 0; attempt < 80 && !started; attempt++)
			{
				thread::sleep_ms(10);
				console.pump();
				@pool()
				{
					String text = console.terminal.copy_text(tmem);
					if (text.contains("fake-shell:")) started = true;
				};
			}
			assert(started);
			console.kill();
			assert(!console.pty.running);
			console::reset_settings();
		};
	$endif
}

fn void test_pty_child_cwd_linux()
{
	$if env::LINUX:
		@pool()
		{
			test_support::TempDir tmp = test_support::temp_dir(tmem, "console-pty-proc-cwd");
			defer test_support::temp_dir_cleanup(&tmp);
			Path sub = tmp.make_dir(tmem, "sub");
			ConsolePty pty;
			pty.init(mem);
			if (!pty.start_shell((String)sub, "/bin/sh", 80, 24))
			{
				test_support::fail("could not start /bin/sh PTY");
				return;
			}
			bool found = false;
			for (int attempt = 0; attempt < 80 && !found; attempt++)
			{
				thread::sleep_ms(10);
				String cwd = "";
				if (pty.child_cwd(tmem, &cwd) && cwd.compare_to((String)sub) == 0) found = true;
			}
			pty.stop();
			pty.destroy();
			assert(found);
		};
	$else
		test_support::skip("Linux /proc child cwd test is Linux-only");
		return;
	$endif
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
	assert(console_test_same_rgb(cell.fg, red));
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
	assert(cell && console_test_is_rgb(cell.fg, 0, 128, 255));
	assert((cell.attrs & TERM_BOLD) != 0);

	ConsoleTerminal colon;
	colon.init(mem);
	defer colon.destroy();
	colon.resize(10, 2);
	colon.feed("\x1b[38:2::0:128:255;4mC");
	cell = colon.cell_at(0, 0);
	assert(cell && console_test_is_rgb(cell.fg, 0, 128, 255));
	assert((cell.attrs & TERM_UNDERLINE) != 0);
	colon.feed("\x1b[38:2:10:20:30mD");
	cell = colon.cell_at(1, 0);
	assert(cell && console_test_is_rgb(cell.fg, 10, 20, 30));
}

fn void test_console_pty_setting_toggle_runner_lifecycle()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "console-toggle");
		defer test_support::temp_dir_cleanup(&tmp);
		ConsoleSettings settings = console::settings();
		settings.pty = false;
		settings.shell = "";
		console::set_settings(settings);
		defer console::reset_settings();

		Console console;
		console.init(mem);
		defer console.destroy();
		console.set_root((String)tmp.path);
		console.apply_settings(settings);
		assert(console.run_display("long", console_test_helpers::test_command(true)));
		assert(console.runner.running());
		assert(console.runner.has_process);
		ConsoleSettings on = settings;
		on.pty = true;
		console.apply_settings(on);
		assert(!console.runner.running());
		assert(!console.runner.has_process);
		assert(console.runner.status == ConsoleStatus.IDLE);
		assert(console.runner.exit_code == 0);
		assert(!console.terminal_active);

		Console terminal;
		terminal.init(mem);
		defer terminal.destroy();
		terminal.set_root((String)tmp.path);
		terminal.apply_settings(on);
		terminal.pty.running = true;
		terminal.terminal_active = true;
		terminal.runner.status = ConsoleStatus.RUNNING;
		terminal.runner.exit_code = 7;
		ConsoleSettings off = on;
		off.pty = false;
		terminal.apply_settings(off);
		assert(!terminal.pty.running);
		assert(!terminal.terminal_active);
		assert(terminal.runner.status == ConsoleStatus.IDLE);
		assert(terminal.runner.exit_code == 0);
		assert(!terminal.runner.running());
	};
}

fn void test_console_pty_resize_clamps_shared_dims()
{
	ConsolePty pty;
	pty.init(mem);
	defer pty.destroy();
	pty.resize(10000, 5000);
	assert(pty.cols == TERM_MAX_COLS);
	assert(pty.rows == TERM_MAX_ROWS);

	Console console;
	console.init(mem);
	defer console.destroy();
	console.pty_enabled = true;
	console.terminal.resize(10, 10);
	console.pty.running = true;
	console.resize_terminal(1000, 500);
	assert(console.terminal.cols == TERM_MAX_COLS);
	assert(console.terminal.rows == TERM_MAX_ROWS);
	assert(console.pty.cols == TERM_MAX_COLS);
	assert(console.pty.rows == TERM_MAX_ROWS);
	console.pty.running = false;
}

fn void test_console_terminal_buttons_disabled()
{
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	Console console;
	console.init(mem);
	defer console.destroy();
	console.buffer.append_stdout("output\n");
	ConsolePanel panel;
	panel.init();
	panel.visible = true;
	assert(panel.button_enabled(ConsoleButton.COPY, &console));
	Rect copy_rect = panel.button_rect(ConsoleButton.COPY);
	assert(panel.button_at(
		{ copy_rect.x + copy_rect.width / 2.0f, copy_rect.y + copy_rect.height / 2.0f },
		&console
	) == (int)ConsoleButton.COPY);
	console.terminal_active = true;
	for (int i = 0; i < BUTTON_COUNT; i++)
	{
		ConsoleButton button = (ConsoleButton)i;
		assert(!panel.button_enabled(button, &console));
		Rect r = panel.button_rect(button);
		assert(panel.button_at({ r.x + r.width / 2.0f, r.y + r.height / 2.0f }, &console) == -1);
	}
}

fn void test_console_cmd_quoting_validation()
{
	assert(console_cmd_value_safe("C:\\Users\\dev\\proj"));
	assert(console_cmd_value_safe("C:\\Program Files (x86)\\proj"));
	assert(!console_cmd_value_safe("C:\\bad\"&whoami"));
	assert(!console_cmd_value_safe("C:\\bad%PATH%"));
	assert(!console_cmd_value_safe("C:\\bad!PATH!"));
	assert(!console_cmd_value_safe("C:\\bad^name"));
	assert(!console_cmd_value_safe("C:\\bad&whoami"));
	assert(!console_cmd_value_safe("C:\\bad|whoami"));
	assert(!console_cmd_value_safe("C:\\bad<in"));
	assert(!console_cmd_value_safe("C:\\bad>out"));
	assert(!console_cmd_value_safe("C:\\bad\nnewline"));
	assert(!console_cmd_env_key_safe("BAD KEY"));
	assert(!console_cmd_env_key_safe("1MODE"));
	assert(console_cmd_env_key_safe("MODE_1"));
	assert(console_cd_command_for_kind(tmem, ConsoleShellKind.CMD, "C:\\bad&whoami").len == 0);
	assert(console_cd_command_for_kind(tmem, ConsoleShellKind.CMD, "C:\\bad%PATH%").len == 0);
	assert(console_cd_command_for_kind(tmem, ConsoleShellKind.CMD, "C:\\bad\"quoted").len == 0);
	assert(console_cd_command(tmem, "/bin/sh", "a&b").compare_to("cd 'a&b'\r") == 0);
	assert(console_cd_command(tmem, "pwsh", "C:\\a&b").compare_to("Set-Location -LiteralPath 'C:\\a&b'\r") == 0);

	ConsoleEnvVar[] bad_env = { { .key = "MODE", .value = "x&whoami" } };
	assert(console_cmd_profile_command(tmem, "C:\\proj", bad_env, "echo hi").len == 0);
	ConsoleEnvVar[] bad_key = { { .key = "BAD KEY", .value = "x" } };
	assert(console_cmd_profile_command(tmem, "C:\\proj", bad_key, "echo hi").len == 0);
	assert(console_cmd_profile_command(tmem, "C:\\bad\"x", bad_env[0:0], "echo hi").len == 0);
	assert(console_cmd_profile_command(tmem, "C:\\proj", bad_env[0:0], "echo hi")
		.compare_to("cd /D \"C:\\proj\" && echo hi") == 0);
	ConsoleEnvVar[] good_env = { { .key = "MODE", .value = "debug" } };
	assert(console_cmd_profile_command(tmem, "C:\\proj", good_env, "c3c build")
		.compare_to("cd /D \"C:\\proj\" && set \"MODE=debug\" && c3c build") == 0);
	assert(console_profile_command_for_shell(tmem, "cmd.exe", "C:\\bad%PATH%", good_env, "echo hi").len == 0);
	ConsoleEnvVar[] bad_key_env = { { .key = "BAD;KEY", .value = "x" } };
	assert(console_profile_command_for_shell(tmem, "/bin/sh", "/proj", bad_key_env, "echo hi").len == 0);
	assert(console_profile_command_for_shell(tmem, "pwsh", "C:\\proj", bad_key_env, "echo hi").len == 0);

	String win_cmd = console_windows_shell_command(tmem, "C:\\Windows\\System32\\cmd.exe");
	assert(win_cmd.compare_to("\"C:\\Windows\\System32\\cmd.exe\" /Q") == 0);
	String win_ps = console_windows_shell_command(tmem, "C:\\Program Files\\PowerShell\\7\\pwsh.exe");
	assert(win_ps.compare_to("\"C:\\Program Files\\PowerShell\\7\\pwsh.exe\" -NoLogo") == 0);
	String win_bash = console_windows_shell_command(tmem, "C:\\Program Files\\Git\\bin\\bash.exe");
	assert(win_bash.compare_to("\"C:\\Program Files\\Git\\bin\\bash.exe\" -i") == 0);
	String win_quoted = console_quote_windows_arg(tmem, "C:\\a\"b");
	assert(win_quoted.starts_with("\"") && win_quoted[^1] == '"' && win_quoted.contains("\\\""));

	$if env::WIN32:
		ConsoleBuffer buffer;
		buffer.init(mem);
		defer buffer.destroy();
		ConsoleRunner runner;
		runner.init(mem);
		defer runner.destroy(&buffer);
		assert(!runner.start_display(&buffer, "C:\\bad&whoami", "echo hi", "echo hi"));
		assert(runner.status == ConsoleStatus.FAILED);
		assert(runner.exit_code == -1);
		assert(!runner.running());
		assert(runner.error.contains("unsafe"));
		assert(buffer.line_count() >= 2);
	$endif
}

fn void test_console_change_cwd_rejects_cmd_metacharacters()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "console-cmd-cwd");
		defer test_support::temp_dir_cleanup(&tmp);
		Path bad_dir = tmp.make_dir(tmem, "bad&dir");
		(void)bad_dir;
		Console console;
		console.init(mem);
		defer console.destroy();
		console.set_root((String)tmp.path);
		console.shell = "cmd.exe".copy(mem);
		assert(!console.change_cwd("bad&dir"));
		assert(console.cwd.compare_to((String)tmp.path) == 0);
		assert(console.cwd_error.contains("unsafe"));
	};
}

fn void test_console_path_edit_selection_and_utf8_truncation()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "console-path-select");
		defer test_support::temp_dir_cleanup(&tmp);
		Path sub = tmp.make_dir(tmem, "src");
		Console console;
		console.init(mem);
		defer console.destroy();
		console.set_root((String)tmp.path);
		ConsolePanel panel;
		panel.init();
		panel.start_path_edit(&console);
		assert(panel.path_editing && panel.path_select_all);
		assert(panel.path_view().compare_to(".") == 0);
		panel.path_insert_string("missing-dir");
		assert(!panel.path_select_all);
		assert(panel.path_view().compare_to("missing-dir") == 0);

		panel.start_path_edit(&console);
		panel.path_insert_string("src");
		assert(panel.path_view().compare_to("src") == 0);
		assert(panel.commit_path(&console));
		assert(console.cwd.compare_to((String)sub) == 0);

		panel.start_path_edit(&console);
		panel.path_backspace();
		assert(panel.path_view().len == 0);
		assert(!panel.path_select_all);

		panel.start_path_edit(&console);
		panel.path_move_left();
		assert(!panel.path_select_all);
		assert(panel.path_cursor == 0);

		DString long_name;
		long_name.init(tmem, 700);
		for (int i = 0; i < 200; i++) long_name.append_string("中");
		String long_cwd = console_path_join(tmem, (String)tmp.path, long_name.str_view());
		console.set_cwd_internal(long_cwd);
		panel.start_path_edit(&console);
		assert(panel.path_editing && panel.path_select_all);
		assert(panel.path_len <= PATH_EDIT_MAX);
		assert(panel.path_len % 3 == 0);
		assert(panel.path_len == 510);
		assert(ui::utf8_count(panel.path_view()) == 170);
		panel.path_insert_codepoint('a');
		assert(panel.path_view().compare_to("a") == 0);
	};
}