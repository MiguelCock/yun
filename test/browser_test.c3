module yun::browser @test;

import raylib6::rl;
import std::io::path;
import std::math::geometry;
import yun::config;
import yun::input;
import yun::keymap;
import yun::test_support;
import yun::ui;

fn void test_browser_lists_directories_only()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "browser");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		(void)tmp.make_dir(tmem, "alpha");
		(void)tmp.make_dir(tmem, "beta");
		(void)tmp.write_text(tmem, "note.txt", "x");

		Browser b;
		b.init(tmem);
		defer b.destroy();
		b.open_at((String)dir);
		assert(b.open);
		assert(b.entries.len() == 2);
		assert(b.rows() == 4);
		assert(b.selected == 0);

		b.move_selection(100);
		assert(b.selected == b.rows() - 1);
		b.move_selection(-100);
		assert(b.selected == 0);
	};
}

fn void test_browser_scroll_list_hit_and_click()
{
	defer input::virtual_activate(false);
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "browser-click");
		defer test_support::temp_dir_cleanup(&tmp);
		Path sub = tmp.make_dir(tmem, "sub");

		Browser b;
		b.init(tmem);
		defer b.destroy();
		b.open_at((String)tmp.path);
		assert(b.open);
		assert(b.rows() == 3);

		ui::ScrollList list = b.list_scroll();
		assert(list.visible_rows() == VISIBLE_ROWS);
		assert(list.row_count == 3);
		Rect row2       = list.row_rect(2);
		RLVector2 click = { row2.x + row2.width * 0.5f, row2.y + row2.height * 0.5f };
		assert(b.row_at(click) == 2);

		keymap::Keymap k = { };
		InputState previous;
		previous.reset();
		InputState current;
		current.reset();
		current.move_mouse(click[0], click[1]);
		assert(current.set_mouse_button(rl::RLMouseButton.LEFT, true));
		InputSnapshot press = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(press);
		assert(!b.update(&k, 0.0));
		assert(b.consumed);
		assert(b.dir.compare_to((String)sub) == 0);
		assert(b.selected == 0);

		list = b.list_scroll();
		assert(b.rows() == 2);
		Rect row1              = list.row_rect(1);
		RLVector2 parent_click = { row1.x + row1.width * 0.5f, row1.y + row1.height * 0.5f };
		assert(b.row_at(parent_click) == 1);
		previous.reset();
		current.reset();
		current.move_mouse(parent_click[0], parent_click[1]);
		assert(current.set_mouse_button(rl::RLMouseButton.LEFT, true));
		InputSnapshot parent_press = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(parent_press);
		assert(!b.update(&k, 0.0));
		assert(b.consumed);
		assert(b.dir.compare_to((String)tmp.path) == 0);

		list = b.list_scroll();
		Rect row0            = list.row_rect(0);
		RLVector2 open_click = { row0.x + row0.width * 0.5f, row0.y + row0.height * 0.5f };
		assert(b.row_at(open_click) == 0);
		previous.reset();
		current.reset();
		current.move_mouse(open_click[0], open_click[1]);
		assert(current.set_mouse_button(rl::RLMouseButton.LEFT, true));
		InputSnapshot open_press = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(open_press);
		assert(b.update(&k, 0.0));
		assert(!b.open);
		assert(b.consumed);
	};
}

fn void test_browser_wheel_scroll_bounds_selection_visibility()
{
	defer input::virtual_activate(false);
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "browser-wheel");
		defer test_support::temp_dir_cleanup(&tmp);
		for (int i = 0; i < 20; i++)
		{
			(void)tmp.make_dir(tmem, string::format(tmem, "d%02d", i));
		}

		Browser b;
		b.init(tmem);
		defer b.destroy();
		b.open_at((String)tmp.path);
		assert(b.open);
		assert(b.rows() == 22);
		keymap::Keymap k = { };

		ui::ScrollList list = b.list_scroll();
		assert(list.visible_rows() == VISIBLE_ROWS);
		assert(list.max_scroll() == 7);
		RLVector2 wheel_point = {
			list.bounds.x + list.bounds.width * 0.5f,
			list.bounds.y + list.bounds.height * 0.5f,
		};

		InputState previous;
		previous.reset();
		InputState current;
		current.reset();
		current.move_mouse(wheel_point[0], wheel_point[1]);
		assert(current.add_wheel(0.0f, -1.0f));
		InputSnapshot down = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(down);
		assert(!b.update(&k, 0.0));
		assert(b.consumed);
		assert(b.scroll == 3);
		assert(b.selected == 3);

		previous.reset();
		current.reset();
		current.move_mouse(wheel_point[0], wheel_point[1]);
		assert(current.add_wheel(0.0f, -10.0f));
		InputSnapshot far_down = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(far_down);
		assert(!b.update(&k, 0.0));
		assert(b.scroll == 7);
		assert(b.selected == 7);

		previous.reset();
		current.reset();
		current.move_mouse(wheel_point[0], wheel_point[1]);
		assert(current.add_wheel(0.0f, 10.0f));
		InputSnapshot up = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(up);
		assert(!b.update(&k, 0.0));
		assert(b.scroll == 0);
		assert(b.selected == 7);
	};
}

fn void test_browser_hold_and_page_keys()
{
	defer input::virtual_activate(false);
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "browser-keys");
		defer test_support::temp_dir_cleanup(&tmp);
		for (int i = 0; i < 20; i++)
		{
			(void)tmp.make_dir(tmem, string::format(tmem, "d%02d", i));
		}
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();
		keymap::Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);

		Browser b;
		b.init(tmem);
		defer b.destroy();
		b.open_at((String)tmp.path);
		assert(b.open);
		assert(b.rows() == 22);

		InputState previous;
		previous.reset();
		InputState current;
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.DOWN, true));
		InputSnapshot pressed = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(pressed);
		assert(!b.update(&k, 0.0));
		assert(b.selected == 1);
		assert(b.consumed);
		assert(b.hold.direction == 1);

		current.copy_held(&previous);
		InputSnapshot held = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(held);
		assert(!b.update(&k, 0.29));
		assert(b.selected == 1);
		assert(!b.update(&k, 0.31));
		assert(b.selected == 2);

		assert(current.set_key(rl::RLKeyboardKey.DOWN, false));
		InputSnapshot released = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(released);
		assert(!b.update(&k, 0.40));
		assert(b.selected == 2);
		assert(b.hold.direction == 0);

		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.PAGE_DOWN, true));
		InputSnapshot page_down = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(page_down);
		assert(!b.update(&k, 1.0));
		assert(b.selected == 2 + VISIBLE_ROWS);
		assert(b.consumed);

		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.HOME, true));
		InputSnapshot home = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(home);
		assert(!b.update(&k, 1.1));
		assert(b.selected == 0);
		assert(b.scroll == 0);
		assert(b.consumed);

		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.END, true));
		InputSnapshot end = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(end);
		assert(!b.update(&k, 1.2));
		assert(b.selected == 21);
		assert(b.scroll == 7);
		assert(b.consumed);

		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.PAGE_UP, true));
		InputSnapshot page_up = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(page_up);
		assert(!b.update(&k, 1.3));
		assert(b.selected == 21 - VISIBLE_ROWS);
		assert(b.consumed);
	};
}

fn void test_browser_keyboard_accept_parent_and_close_consumed()
{
	defer input::virtual_activate(false);
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "browser-keys-consume");
		defer test_support::temp_dir_cleanup(&tmp);
		Path sub = tmp.make_dir(tmem, "sub");
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();
		keymap::Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);

		Browser b;
		b.init(tmem);
		defer b.destroy();
		b.open_at((String)sub);
		assert(b.open);

		InputState previous;
		previous.reset();
		InputState current;
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.BACKSPACE, true));
		InputSnapshot parent = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(parent);
		assert(!b.update(&k, 0.0));
		assert(b.consumed);
		assert(b.open);
		assert(b.dir.compare_to((String)tmp.path) == 0);

		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.ENTER, true));
		InputSnapshot accept = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(accept);
		assert(b.update(&k, 0.0));
		assert(b.consumed);
		assert(!b.open);

		b.open_at((String)tmp.path);
		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.ESCAPE, true));
		InputSnapshot close = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(close);
		assert(!b.update(&k, 0.0));
		assert(b.consumed);
		assert(!b.open);
	};
}