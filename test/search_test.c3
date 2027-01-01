module yun::search @test;

import raylib6::rl;
import std::collections::list;
import std::io::path;
import yun::config;
import yun::editor;
import yun::input;
import yun::keymap;
import yun::project;
import yun::test_support;
import yun::theme;
import yun::ui;

fn void test_search_query_buffer_max_fill()
{
	@pool()
	{
		Search s = { };
		s.query_len = 0;
		s.query[0] = 0;
		for (int i = 0; i < QUERY_MAX; i++)
		{
			assert(ui::field_text_append_sz(&s.query[0], &s.query_len, QUERY_MAX, 'a'));
		}
		assert(s.query_len == (usz)QUERY_MAX);
		assert(s.query[QUERY_MAX] == 0);
		assert(!ui::field_text_append_sz(&s.query[0], &s.query_len, QUERY_MAX, 'b'));
		assert(s.query_len == (usz)QUERY_MAX);
		assert(s.query[QUERY_MAX] == 0);
	};
}

fn void test_find_in_line_case_insensitive()
{
	defer test_support::reset_search();
	usz[8] cols;
	String line = "Foo foo FOO";
	usz n       = find_in_line(line, "foo", false, false, cols[0:8], 8);
	assert(n == 3);
	assert(cols[0] == 0 && cols[1] == 4 && cols[2] == 8);
}

fn void test_find_in_line_case_sensitive()
{
	defer test_support::reset_search();
	usz[8] cols;
	String line = "Foo foo FOO";
	usz n       = find_in_line(line, "foo", true, false, cols[0:8], 8);
	assert(n == 1);
	assert(cols[0] == 4);
}

fn void test_find_in_line_whole_word()
{
	defer test_support::reset_search();
	usz[8] cols;
	String line = "foo foobar foo";
	usz n       = find_in_line(line, "foo", true, true, cols[0:8], 8);
	assert(n == 2);
	assert(cols[0] == 0 && cols[1] == 11);
}

fn void test_find_in_line_empty_query()
{
	defer test_support::reset_search();
	usz[4] cols;
	assert(find_in_line("abc", "", false, false, cols[0:4], 4) == 0);
}

fn void test_find_in_line_cap()
{
	defer test_support::reset_search();
	usz[2] cols;
	String line = "a a a a";
	assert(find_in_line(line, "a", false, false, cols[0:2], 2) == 2);
}

fn void test_scan_file_path()
{
	defer test_support::reset_search();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "search-scan");
		defer test_support::temp_dir_cleanup(&tmp);
		Path f = tmp.write_text(tmem, "a.txt", "hello world\nsecond hello\n");

		List{SearchMatch} out;
		out.init(mem);
		scan_file_path(mem, (String)f, "hello", false, false, &out);
		assert(out.len() == 2);
		assert(out[0].line == 0 && out[0].column == 0);
		assert(out[1].line == 1 && out[1].column == 7);

		for (sz i = 0; i < out.len(); i++) out[i].preview.free(mem);
		out.free();
	};
}
fn void test_search_hold_navigation_uses_shared_timer()
{
	defer input::virtual_activate(false);
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();
		keymap::Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);

		Search s;
		s.init(mem);
		defer s.destroy();
		s.open = true;
		s.total_matches = 3;
		s.selected = 0;

		InputState previous;
		previous.reset();
		InputState current;
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.DOWN, true));
		InputSnapshot pressed = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(pressed);
		s.update(&k, null, 10.0);
		assert(s.selected == 1);
		assert(s.consumed);
		assert(s.hold.direction == 1);

		current.copy_held(&previous);
		InputSnapshot held = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(held);
		s.update(&k, null, 10.29);
		assert(s.selected == 1);
		s.update(&k, null, 10.31);
		assert(s.selected == 2);
		assert(s.consumed);

		assert(current.set_key(rl::RLKeyboardKey.DOWN, false));
		InputSnapshot released = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(released);
		s.update(&k, null, 10.40);
		assert(s.selected == 2);
		assert(s.hold.direction == 0);
	};
}
fn void test_replace_closed_file_on_disk()
{
	defer test_support::reset_search();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "search-replace");
		defer test_support::temp_dir_cleanup(&tmp);
		Path f = tmp.write_text(tmem, "a.txt", "foo bar\nfoo baz\n");

		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		int card = p.append_card((String)f, { 0.0f, 0.0f });
		assert(card == 0);
		assert(p.cards[0].buffer == null);

		Search s;
		s.init(mem);
		s.query_len = 3;
		s.query[0] = 'f';
		s.query[1] = 'o';
		s.query[2] = 'o';
		s.query[3] = 0;
		s.replace_len = 3;
		s.replacement[0] = 'b';
		s.replacement[1] = 'a';
		s.replacement[2] = 'r';
		s.replacement[3] = 0;

		SearchGroup group;
		group.path = ((String)f).copy(mem);
		group.matches.init(mem);
		group.matches.push({ .line = 0, .column = 0, .preview = "" });
		group.matches.push({ .line = 1, .column = 0, .preview = "" });
		s.groups.push(group);
		s.group_index.set(group.path, 0);
		s.total_matches = 2;

		String error = "";
		int files    = 0;
		int replaced = s.replace_all_matches(&p, 0.0, &error, &files);
		assert(replaced == 2);
		assert(files == 1);
		assert(error.len == 0);
		assert(p.cards[0].buffer == null);

		char[] data = test_support::read_file(tmem, f);
		assert(((String)data).compare_to("bar bar\nbar baz\n") == 0);
		s.destroy();
	};
}
fn void test_replace_keeps_open_file_dirty()
{
	defer test_support::reset_search();
	defer test_support::reset_editor();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "search-replace-open");
		defer test_support::temp_dir_cleanup(&tmp);
		Path f = tmp.write_text(tmem, "a.txt", "foo\n");

		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		int card = p.append_card((String)f, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[card], p.allocator);
		assert(p.cards[card].buffer != null);

		Search s;
		s.init(mem);
		s.query_len = 3;
		s.query[0] = 'f';
		s.query[1] = 'o';
		s.query[2] = 'o';
		s.query[3] = 0;
		s.replace_len = 3;
		s.replacement[0] = 'b';
		s.replacement[1] = 'a';
		s.replacement[2] = 'r';
		s.replacement[3] = 0;

		SearchGroup group;
		group.path = ((String)f).copy(mem);
		group.matches.init(mem);
		group.matches.push({ .line = 0, .column = 0, .preview = "" });
		s.groups.push(group);
		s.group_index.set(group.path, 0);
		s.total_matches = 1;

		String error = "";
		int files    = 0;
		int replaced = s.replace_all_matches(&p, 0.0, &error, &files);
		assert(replaced == 1);
		assert(error.len == 0);
		assert(p.cards[card].dirty);
		assert(p.cards[card].buffer != null);
		assert(p.cards[card].buffer.slice(0, p.cards[card].buffer.length(), tmem).compare_to("bar\n") == 0);

		char[] data = test_support::read_file(tmem, f);
		assert(((String)data).compare_to("foo\n") == 0);

		s.destroy();
	};
}
fn void test_search_row_state_selected_text_and_hover()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	ui::ListRowStyle style = ui::list_row_style();
	assert(search_row_state(false, false, false) == ui::ControlState.NORMAL);
	assert(search_row_state(false, true, false) == ui::ControlState.HOVER);
	assert(search_row_state(false, true, true) == ui::ControlState.PRESSED);
	assert(search_row_state(true, false, false) == ui::ControlState.SELECTED);
	assert(search_row_state(true, true, true) == ui::ControlState.SELECTED);
	ui::ControlState selected = search_row_state(true, true, true);
	assert(test_support::color_same_rgba(search_row_text_color(selected, style), style.text_selected));
	assert(test_support::color_same_rgba(search_row_text_color(ui::ControlState.NORMAL, style), style.text));
	assert(theme::contrast(search_row_text_color(selected, style), style.selected) >= 4.5f);
}