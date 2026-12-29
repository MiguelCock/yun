module yun::keymap @test;

import raylib6::rl;
import yun::commands;
import yun::config;
import yun::input;
import yun::settings;
import yun::test_support;

fn void test_focus_top_bar_keymap_poll_and_rebind()
{
	defer input::virtual_activate(false);
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();

		Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);
		assert(k.shortcut(commands::CommandId.FOCUS_TOP_BAR).compare_to("F6") == 0);
		assert(k.shortcut(commands::CommandId.CYCLE_FOCUS).compare_to("Tab") == 0);
		assert(k.warnings.len() == 0);

		test_support::input_press_key(rl::RLKeyboardKey.F6);
		assert(k.poll_exact(commands::CTX_MOVE) == (int)commands::CommandId.FOCUS_TOP_BAR);

		test_support::input_press_key(rl::RLKeyboardKey.TAB);
		assert(k.poll_exact(commands::CTX_MOVE) == (int)commands::CommandId.CYCLE_FOCUS);

		assert(c.apply_json("{\"keymap\":{\"focus_top_bar\":\"F7\"}}", "", settings::SettingLayer.GLOBAL));
		k.build(&c);
		assert(k.shortcut(commands::CommandId.FOCUS_TOP_BAR).compare_to("F7") == 0);
		assert(k.shortcut(commands::CommandId.CYCLE_FOCUS).compare_to("Tab") == 0);
		assert(k.warnings.len() == 0);

		test_support::input_press_key(rl::RLKeyboardKey.F7);
		assert(k.poll_exact(commands::CTX_MOVE) == (int)commands::CommandId.FOCUS_TOP_BAR);
	};
}

fn void test_zoom_commands_repeat_on_key_repeat()
{
	defer input::virtual_activate(false);
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();

		Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);

		InputState previous;
		previous.reset();
		InputState current;
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.EQUAL, true));
		InputSnapshot pressed = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(pressed);
		assert(k.poll_exact(commands::CTX_MOVE) == (int)commands::CommandId.ZOOM_IN);

		current.copy_held(&previous);
		InputSnapshot held = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(held);
		assert(k.poll_exact(commands::CTX_MOVE) == -1);

		InputSnapshot repeated = held;
		repeated.keys_repeat[(int)rl::RLKeyboardKey.EQUAL] = true;
		input::virtual_begin_frame(repeated);
		assert(k.poll_exact(commands::CTX_MOVE) == (int)commands::CommandId.ZOOM_IN);

		test_support::input_press_key(rl::RLKeyboardKey.MINUS);
		assert(k.poll_exact(commands::CTX_MOVE) == (int)commands::CommandId.ZOOM_OUT);
	};
}

fn void test_redo_alias_and_override()
{
	defer input::virtual_activate(false);
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();

		Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);
		assert(k.warnings.len() == 0);
		assert(k.shortcut(commands::CommandId.REDO).compare_to("Ctrl+Y / Ctrl+Shift+Z") == 0);

		test_support::input_press_key(rl::RLKeyboardKey.Z, true, true);
		assert(k.pressed((int)commands::CommandId.REDO, commands::CTX_EDIT));
		assert(k.poll_exact(commands::CTX_EDIT) == (int)commands::CommandId.REDO);

		test_support::input_press_key(rl::RLKeyboardKey.Y, true);
		assert(k.pressed((int)commands::CommandId.REDO, commands::CTX_EDIT));

		assert(c.apply_json("{\"keymap\":{\"redo\":\"Ctrl+R\"}}", "", settings::SettingLayer.GLOBAL));
		k.build(&c);
		assert(k.shortcut(commands::CommandId.REDO).compare_to("Ctrl+R") == 0);
		test_support::input_press_key(rl::RLKeyboardKey.Z, true, true);
		assert(!k.pressed((int)commands::CommandId.REDO, commands::CTX_EDIT));

		test_support::input_press_key(rl::RLKeyboardKey.Y, true);
		assert(!k.pressed((int)commands::CommandId.REDO, commands::CTX_EDIT));

		test_support::input_press_key(rl::RLKeyboardKey.R, true);
		assert(k.pressed((int)commands::CommandId.REDO, commands::CTX_EDIT));
	};
}