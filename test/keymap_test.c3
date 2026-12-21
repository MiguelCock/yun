module yun::keymap @test;

import raylib6::rl;
import yun::commands;
import yun::config;
import yun::input;
import yun::settings;

fn void test_parse_chord()
{
	Chord ctrl_s = parse_chord("Ctrl+S");
	assert(ctrl_s.valid);
	assert(ctrl_s.mods == MOD_CTRL);
	assert(ctrl_s.key == rl::RLKeyboardKey.S);

	Chord combo = parse_chord("ctrl+shift+p");
	assert(combo.valid);
	assert(combo.mods == (MOD_CTRL | MOD_SHIFT));
	assert(combo.key == rl::RLKeyboardKey.P);

	Chord f5 = parse_chord("F5");
	assert(f5.valid && f5.mods == 0 && f5.key == rl::RLKeyboardKey.F5);

	Chord escape = parse_chord("Escape");
	assert(escape.valid && escape.key == rl::RLKeyboardKey.ESCAPE);

	Chord del = parse_chord("Ctrl+Alt+Delete");
	assert(del.valid && del.mods == (MOD_CTRL | MOD_ALT) && del.key == rl::RLKeyboardKey.DELETE);
}

fn void test_parse_chord_invalid()
{
	assert(!parse_chord("").valid);
	assert(!parse_chord("Ctrl+").valid);
	assert(!parse_chord("+S").valid);
	assert(!parse_chord("Foo").valid);
	assert(!parse_chord("Ctrl+S+T").valid);
	assert(!parse_chord("F13").valid);
}

fn void test_format_chord()
{
	@pool()
	{
		Chord chord = parse_chord("Ctrl+Shift+P");
		assert(format_chord(tmem, chord, false).compare_to("Ctrl+Shift+P") == 0);
		assert(format_chord(tmem, chord, true).compare_to("Cmd+Shift+P") == 0);

		Chord plain = parse_chord("F5");
		assert(format_chord(tmem, plain, false).compare_to("F5") == 0);
	};
}

fn void test_chord_equals()
{
	assert(chord_equals(parse_chord("Ctrl+S"), parse_chord("ctrl+s")));
	assert(!chord_equals(parse_chord("Ctrl+S"), parse_chord("Ctrl+Shift+S")));
	assert(!chord_equals(parse_chord("Ctrl+S"), parse_chord("Ctrl+O")));
}

fn void test_defaults()
{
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

		assert(k.shortcut(commands::CommandId.SAVE).compare_to("Ctrl+S") == 0);
		assert(k.shortcut(commands::CommandId.OPEN).compare_to("Ctrl+O") == 0);
		assert(k.shortcut(commands::CommandId.SHOW_PALETTE).compare_to("Ctrl+Shift+P") == 0);
		assert(k.shortcut(commands::CommandId.FOCUS_TOP_BAR).compare_to("F6") == 0);
		assert(k.shortcut(commands::CommandId.CYCLE_FOCUS).compare_to("Tab") == 0);
		assert(k.shortcut(commands::CommandId.NEW_FOLDER).len == 0);
		assert(k.warnings.len() == 0);
	};
}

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

		InputState previous;
		previous.reset();
		InputState current;
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.F6, true));
		InputSnapshot f6 = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(f6);
		assert(k.poll_exact(commands::CTX_MOVE) == (int)commands::CommandId.FOCUS_TOP_BAR);

		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.TAB, true));
		InputSnapshot tab = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(tab);
		assert(k.poll_exact(commands::CTX_MOVE) == (int)commands::CommandId.CYCLE_FOCUS);

		assert(c.apply_json("{\"keymap\":{\"focus_top_bar\":\"F7\"}}", "", settings::SettingLayer.GLOBAL));
		k.build(&c);
		assert(k.shortcut(commands::CommandId.FOCUS_TOP_BAR).compare_to("F7") == 0);
		assert(k.shortcut(commands::CommandId.CYCLE_FOCUS).compare_to("Tab") == 0);
		assert(k.warnings.len() == 0);

		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.F7, true));
		InputSnapshot f7 = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(f7);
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

		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.MINUS, true));
		InputSnapshot minus = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(minus);
		assert(k.poll_exact(commands::CTX_MOVE) == (int)commands::CommandId.ZOOM_OUT);
	};
}

fn void test_override()
{
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();
		assert(c.apply_json("{\"keymap\":{\"save\":\"Ctrl+Alt+S\"}}", "", settings::SettingLayer.GLOBAL));

		Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);

		assert(k.shortcut(commands::CommandId.SAVE).compare_to("Ctrl+Alt+S") == 0);
		assert(k.warnings.len() == 0);
	};
}

fn void test_unknown_command_warns()
{
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();
		assert(c.apply_json("{\"keymap\":{\"nope\":\"Ctrl+K\"}}", "", settings::SettingLayer.GLOBAL));

		Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);

		assert(k.warnings.len() == 1);
		assert(k.warnings[0].compare_to("Unknown command in keymap: nope") == 0);
	};
}

fn void test_invalid_chord_warns()
{
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();
		assert(c.apply_json("{\"keymap\":{\"save\":\"Ctrl+\"}}", "", settings::SettingLayer.GLOBAL));

		Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);

		assert(k.warnings.len() == 1);
		assert(k.warnings[0].compare_to("Invalid shortcut for save: Ctrl+") == 0);
		assert(k.shortcut(commands::CommandId.SAVE).compare_to("Ctrl+S") == 0);
	};
}

fn void test_conflict_warns()
{
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();
		assert(c.apply_json("{\"keymap\":{\"save\":\"Ctrl+N\"}}", "", settings::SettingLayer.GLOBAL));

		Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);

		assert(k.warnings.len() == 1);
		assert(k.warnings[0].compare_to("Shortcut Ctrl+N is bound to both New and Save") == 0);
	};
}

fn void test_parse_punctuation()
{
	Chord comma = parse_chord("Ctrl+,");
	assert(comma.valid && comma.key == rl::RLKeyboardKey.COMMA && comma.mods == MOD_CTRL);

	Chord left = parse_chord("Ctrl+[");
	assert(left.valid && left.key == rl::RLKeyboardKey.LEFT_BRACKET);

	Chord right = parse_chord("]");
	assert(right.valid && right.key == rl::RLKeyboardKey.RIGHT_BRACKET && right.mods == 0);

	assert(parse_chord("Ctrl+-").key == rl::RLKeyboardKey.MINUS);
	assert(parse_chord("Ctrl+=").key == rl::RLKeyboardKey.EQUAL);
	assert(parse_chord("Ctrl+`").key == rl::RLKeyboardKey.GRAVE);
	assert(parse_chord("Ctrl+/").key == rl::RLKeyboardKey.SLASH);
	assert(parse_chord("Ctrl+.").key == rl::RLKeyboardKey.PERIOD);
}

fn void test_parse_named_and_keypad()
{
	assert(parse_chord("Insert").valid && parse_chord("Insert").key == rl::RLKeyboardKey.INSERT);
	assert(parse_chord("CapsLock").valid && parse_chord("CapsLock").key == rl::RLKeyboardKey.CAPS_LOCK);
	assert(parse_chord("PrintScreen").valid && parse_chord("PrintScreen").key == rl::RLKeyboardKey.PRINT_SCREEN);
	assert(parse_chord("KP_Add").valid && parse_chord("KP_Add").key == rl::RLKeyboardKey.KP_ADD);
	assert(parse_chord("KP_Subtract").valid && parse_chord("KP_Subtract").key == rl::RLKeyboardKey.KP_SUBTRACT);
	assert(parse_chord("KP_Enter").valid && parse_chord("KP_Enter").key == rl::RLKeyboardKey.KP_ENTER);
	assert(parse_chord("KP_5").valid && parse_chord("KP_5").key == rl::RLKeyboardKey.KP_5);
}

fn void test_format_punctuation_roundtrip()
{
	@pool()
	{
		assert(format_chord(tmem, parse_chord("Ctrl+,"), false).compare_to("Ctrl+,") == 0);
		assert(format_chord(tmem, parse_chord("Ctrl+["), false).compare_to("Ctrl+[") == 0);
		assert(format_chord(tmem, parse_chord("-"), false).compare_to("-") == 0);
		assert(format_chord(tmem, parse_chord("KP_Add"), false).compare_to("KP_Add") == 0);
		assert(format_chord(tmem, parse_chord("Insert"), false).compare_to("Insert") == 0);
	};
}

fn void test_context_matches()
{
	assert(context_matches(commands::CTX_GLOBAL, commands::CTX_MOVE));
	assert(context_matches(commands::CTX_GLOBAL, commands::CTX_SETTINGS));
	assert(context_matches(commands::CTX_EDIT, commands::CTX_EDIT));
	assert(!context_matches(commands::CTX_EDIT, commands::CTX_MOVE));
	assert(context_matches(commands::CTX_EDIT | commands::CTX_MOVE, commands::CTX_MOVE));
}

fn void test_contexts_overlap()
{
	assert(contexts_overlap(commands::CTX_GLOBAL, commands::CTX_MOVE));
	assert(contexts_overlap(commands::CTX_EDIT, commands::CTX_EDIT));
	assert(contexts_overlap(commands::CTX_EDIT | commands::CTX_MOVE, commands::CTX_MOVE));
	assert(!contexts_overlap(commands::CTX_EDIT, commands::CTX_COMPLETION));
	assert(!contexts_overlap(commands::CTX_EDIT, commands::CTX_MENU));
	assert(!contexts_overlap(commands::CTX_GLOBAL, commands::CTX_FIND));
	assert(!contexts_overlap(commands::CTX_FIND, commands::CTX_GLOBAL));
	assert(!contexts_overlap(commands::CTX_GLOBAL, commands::CTX_PALETTE));
	assert(contexts_overlap(commands::CTX_GLOBAL, commands::CTX_MOVE));
	assert(contexts_overlap(commands::CTX_GLOBAL, commands::CTX_GLOBAL));
}

fn void test_eligible_exact()
{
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

		int save = (int)commands::CommandId.SAVE;
		int pan  = (int)commands::CommandId.PAN_LEFT;

		assert(k.eligible(save, commands::CTX_GLOBAL, false));
		assert(!k.eligible(save, commands::CTX_MOVE, true));
		assert(k.eligible(save, commands::CTX_MOVE, false));
		assert(k.eligible(pan, commands::CTX_MOVE, true));
		assert(!k.eligible(pan, commands::CTX_TOP_BAR, true));
	};
}

fn void test_active_by_context()
{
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

		int save = (int)commands::CommandId.SAVE;
		assert(k.active(save, commands::CTX_MOVE));
		assert(k.active(save, commands::CTX_SETTINGS));
		k.unbind(save);
		assert(!k.active(save, commands::CTX_MOVE));
		assert(k.shortcut(commands::CommandId.SAVE).len == 0);
	};
}

fn void test_unbind_via_config()
{
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();
		assert(c.apply_json("{\"keymap\":{\"save\":\"\"}}", "", settings::SettingLayer.GLOBAL));

		Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);

		assert(k.shortcut(commands::CommandId.SAVE).len == 0);
		assert(k.shortcut(commands::CommandId.OPEN).compare_to("Ctrl+O") == 0);
		assert(k.warnings.len() == 0);
	};
}

fn void test_build_project_override()
{
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.set_key_binding("save", "", settings::SettingLayer.GLOBAL);
		c.set_key_binding("save", "Ctrl+J", settings::SettingLayer.PROJECT);

		Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);
		assert(k.shortcut(commands::CommandId.SAVE).compare_to("Ctrl+J") == 0);
	};
}

fn void test_conflicts()
{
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
		assert(!k.conflicts((int)commands::CommandId.SAVE));

		c.set_key_binding("open", "Ctrl+S", settings::SettingLayer.GLOBAL);
		k.build(&c);
		assert(k.conflicts((int)commands::CommandId.SAVE));
		assert(k.conflicts((int)commands::CommandId.OPEN));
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

		InputState previous;
		previous.reset();
		InputState current;
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true));
		assert(current.set_key(rl::RLKeyboardKey.LEFT_SHIFT, true));
		assert(current.set_key(rl::RLKeyboardKey.Z, true));
		InputSnapshot redo_alias = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(redo_alias);
		assert(k.pressed((int)commands::CommandId.REDO, commands::CTX_EDIT));
		assert(k.poll_exact(commands::CTX_EDIT) == (int)commands::CommandId.REDO);

		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true));
		assert(current.set_key(rl::RLKeyboardKey.Y, true));
		InputSnapshot redo_primary = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(redo_primary);
		assert(k.pressed((int)commands::CommandId.REDO, commands::CTX_EDIT));

		assert(c.apply_json("{\"keymap\":{\"redo\":\"Ctrl+R\"}}", "", settings::SettingLayer.GLOBAL));
		k.build(&c);
		assert(k.shortcut(commands::CommandId.REDO).compare_to("Ctrl+R") == 0);
		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true));
		assert(current.set_key(rl::RLKeyboardKey.LEFT_SHIFT, true));
		assert(current.set_key(rl::RLKeyboardKey.Z, true));
		InputSnapshot rebound_old_alias = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(rebound_old_alias);
		assert(!k.pressed((int)commands::CommandId.REDO, commands::CTX_EDIT));

		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true));
		assert(current.set_key(rl::RLKeyboardKey.Y, true));
		InputSnapshot rebound_old_primary = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(rebound_old_primary);
		assert(!k.pressed((int)commands::CommandId.REDO, commands::CTX_EDIT));

		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true));
		assert(current.set_key(rl::RLKeyboardKey.R, true));
		InputSnapshot rebound_new = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(rebound_new);
		assert(k.pressed((int)commands::CommandId.REDO, commands::CTX_EDIT));
	};
}

fn void test_alias_conflicts_and_display()
{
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
		assert(k.shortcut(commands::CommandId.REDO).compare_to("Ctrl+Y / Ctrl+Shift+Z") == 0);
		assert(!k.conflicts((int)commands::CommandId.REDO));
		assert(!k.conflicts((int)commands::CommandId.SAVE));

		c.set_key_binding("save", "Ctrl+Shift+Z", settings::SettingLayer.GLOBAL);
		k.build(&c);
		assert(k.shortcut(commands::CommandId.SAVE).compare_to("Ctrl+Shift+Z") == 0);
		assert(k.shortcut(commands::CommandId.REDO).compare_to("Ctrl+Y / Ctrl+Shift+Z") == 0);
		assert(k.conflicts((int)commands::CommandId.SAVE));
		assert(k.conflicts((int)commands::CommandId.REDO));
		assert(k.warnings.len() == 1);
		assert(k.warnings[0].compare_to("Shortcut Ctrl+Shift+Z is bound to both Save and Redo") == 0);
	};
}
fn void test_ai_commands_shortcuts_and_conflicts()
{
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
		assert(k.shortcut(commands::CommandId.AI_TOGGLE_PANEL).compare_to("Ctrl+Alt+A") == 0);
		assert(!k.conflicts((int)commands::CommandId.AI_TOGGLE_PANEL));
		commands::CommandId[] ids = {
			commands::CommandId.AI_INLINE_TRIGGER,
			commands::CommandId.AI_INLINE_ACCEPT,
			commands::CommandId.AI_INLINE_ACCEPT_WORD,
			commands::CommandId.AI_INLINE_REJECT,
			commands::CommandId.AI_STOP,
			commands::CommandId.AI_NEW_SESSION,
			commands::CommandId.AI_QUICK_EXPLAIN,
			commands::CommandId.AI_QUICK_FIX,
			commands::CommandId.AI_QUICK_REFACTOR,
			commands::CommandId.AI_QUICK_ADD_TESTS,
			commands::CommandId.AI_QUICK_DOCUMENT,
		};
		foreach (commands::CommandId id : ids)
		{
			assert(k.shortcut(id).len == 0);
			assert(!k.conflicts((int)id));
		}
		c.set_key_binding("save", "Ctrl+Alt+A", settings::SettingLayer.GLOBAL);
		k.build(&c);
		assert(k.conflicts((int)commands::CommandId.SAVE));
		assert(k.conflicts((int)commands::CommandId.AI_TOGGLE_PANEL));
		assert(k.warnings.len() == 1);
		assert(k.warnings[0].compare_to("Shortcut Ctrl+Alt+A is bound to both Save and Toggle AI Panel") == 0);

		c.reset();
		assert(c.apply_json("{\"keymap\":{\"ai_toggle_panel\":\"Ctrl+Alt+I\"}}", "", settings::SettingLayer.GLOBAL));
		k.build(&c);
		assert(k.shortcut(commands::CommandId.AI_TOGGLE_PANEL).compare_to("Ctrl+Alt+I") == 0);
		assert(k.warnings.len() == 0);
	};
}