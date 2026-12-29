module yun::console @test;

import yun::console_test_helpers;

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