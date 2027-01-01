module yun::console @test;

import std::math::geometry;
import yun::ui;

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
	panel.close();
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