module yun @test;

import raylib6::rl;
import std::collections::object;
import std::encoding::json;
import std::io::path;
import yun::commands;
import yun::config;
import yun::input;
import yun::keymap;
import yun::palette;
import yun::test_support;
import yun::text;

struct BadScript
{
	String source;
	String needle;
}

fn void test_input_script_parse_valid()
{
	@pool()
	{
		String source = "# comment\n"
			"wait 2\n"
			"key down ctrl+shift+p\n"
			"key up ctrl+shift+p\n"
			"key press esc\n"
			"mouse move 10.5 -4.25\n"
			"mouse down left\n"
			"mouse up left\n"
			"mouse click right\n"
			"wheel 1.5\n"
			"wheel 0.25 -0.5\n"
			"type \"hello yun\"\n"
			"type plain text\n"
			"snapshot first\n"
			"assert mode move\n"
			"assert selected 0\n"
			"assert focused -1\n"
			"assert overlay settings off\n"
			"assert theme yun_dark\n"
			"assert state cards 3\n"
			"quit\n";
		InputScriptParseResult parsed = input_script_parse(tmem, source);
		defer parsed.script.destroy();
		assert(parsed.ok);
		assert(parsed.error.len == 0);
		assert(parsed.script.commands.len() == 26);

		assert(parsed.script.commands[0].kind == InputScriptCommandKind.WAIT);
		assert(parsed.script.commands[0].count == 2);
		assert(parsed.script.commands[1].kind == InputScriptCommandKind.KEY_DOWN);
		assert(parsed.script.commands[1].mods == (input::INPUT_MOD_CTRL | input::INPUT_MOD_SHIFT));
		assert(parsed.script.commands[1].key == rl::RLKeyboardKey.P);
		assert(parsed.script.commands[2].kind == InputScriptCommandKind.KEY_UP);
		assert(parsed.script.commands[3].kind == InputScriptCommandKind.KEY_DOWN);
		assert(parsed.script.commands[3].key == rl::RLKeyboardKey.ESCAPE);
		assert(parsed.script.commands[4].kind == InputScriptCommandKind.WAIT);
		assert(parsed.script.commands[5].kind == InputScriptCommandKind.KEY_UP);
		assert(parsed.script.commands[6].kind == InputScriptCommandKind.WAIT);
		assert(parsed.script.commands[7].kind == InputScriptCommandKind.MOUSE_MOVE);
		assert(parsed.script.commands[7].x == 10.5f && parsed.script.commands[7].y == -4.25f);
		assert(parsed.script.commands[8].kind == InputScriptCommandKind.MOUSE_DOWN);
		assert(parsed.script.commands[8].button == rl::RLMouseButton.LEFT);
		assert(parsed.script.commands[9].kind == InputScriptCommandKind.MOUSE_UP);
		assert(parsed.script.commands[10].kind == InputScriptCommandKind.MOUSE_DOWN);
		assert(parsed.script.commands[10].button == rl::RLMouseButton.RIGHT);
		assert(parsed.script.commands[11].kind == InputScriptCommandKind.WAIT);
		assert(parsed.script.commands[12].kind == InputScriptCommandKind.MOUSE_UP);
		assert(parsed.script.commands[13].kind == InputScriptCommandKind.WAIT);
		assert(parsed.script.commands[14].kind == InputScriptCommandKind.WHEEL);
		assert(parsed.script.commands[14].x == 0.0f && parsed.script.commands[14].y == 1.5f);
		assert(parsed.script.commands[15].kind == InputScriptCommandKind.WHEEL);
		assert(parsed.script.commands[15].x == 0.25f && parsed.script.commands[15].y == -0.5f);
		assert(parsed.script.commands[16].kind == InputScriptCommandKind.TYPE);
		assert(parsed.script.commands[16].text.compare_to("hello yun") == 0);
		assert(parsed.script.commands[17].kind == InputScriptCommandKind.TYPE);
		assert(parsed.script.commands[17].text.compare_to("plain text") == 0);
		assert(parsed.script.commands[18].kind == InputScriptCommandKind.SNAPSHOT);
		assert(parsed.script.commands[18].name.compare_to("first") == 0);
		assert(parsed.script.commands[19].kind == InputScriptCommandKind.ASSERT_MODE);
		assert(parsed.script.commands[19].value.compare_to("move") == 0);
		assert(parsed.script.commands[20].kind == InputScriptCommandKind.ASSERT_SELECTED);
		assert(parsed.script.commands[20].value.compare_to("0") == 0);
		assert(parsed.script.commands[21].kind == InputScriptCommandKind.ASSERT_FOCUSED);
		assert(parsed.script.commands[21].value.compare_to("-1") == 0);
		assert(parsed.script.commands[22].kind == InputScriptCommandKind.ASSERT_OVERLAY);
		assert(parsed.script.commands[22].name.compare_to("settings") == 0);
		assert(!parsed.script.commands[22].flag);
		assert(parsed.script.commands[23].kind == InputScriptCommandKind.ASSERT_THEME);
		assert(parsed.script.commands[24].kind == InputScriptCommandKind.ASSERT_STATE);
		assert(parsed.script.commands[24].name.compare_to("cards") == 0);
		assert(parsed.script.commands[24].value.compare_to("3") == 0);
		assert(parsed.script.commands[25].kind == InputScriptCommandKind.QUIT);
	};
}

fn void test_input_script_parse_errors()
{
	@pool()
	{
		BadScript[] cases = {
			{ .source = "bogus\n", .needle = "unknown command" },
			{ .source = "wait\n", .needle = "wait requires" },
			{ .source = "wait 0\n", .needle = "positive integer" },
			{ .source = "wait 1 2\n", .needle = "one argument" },
			{ .source = "key down notakey\n", .needle = "invalid key name" },
			{ .source = "key fly a\n", .needle = "key action must be" },
			{ .source = "key down a b\n", .needle = "two arguments" },
			{ .source = "mouse move 1\n", .needle = "mouse move requires" },
			{ .source = "mouse move 1 nope\n", .needle = "finite numbers" },
			{ .source = "mouse down none\n", .needle = "left, right, or middle" },
			{ .source = "mouse down left extra\n", .needle = "one argument" },
			{ .source = "wheel\n", .needle = "wheel requires" },
			{ .source = "wheel 1 2 3\n", .needle = "one or two" },
			{ .source = "wheel nope\n", .needle = "finite number" },
			{ .source = "type\n", .needle = "type requires text" },
			{ .source = "type \"unterminated\n", .needle = "unterminated quoted" },
			{ .source = "type \"a\\q\"\n", .needle = "invalid escape" },
			{ .source = "type 12345678901234567\n", .needle = "exceeds 16 codepoints" },
			{ .source = "snapshot\n", .needle = "snapshot requires" },
			{ .source = "snapshot bad/name\n", .needle = "safe filename" },
			{ .source = "snapshot dup\nsnapshot dup\n", .needle = "duplicate snapshot" },
			{ .source = "assert\n", .needle = "assert requires" },
			{ .source = "assert mode sideways\n", .needle = "invalid ui mode" },
			{ .source = "assert selected\n", .needle = "assert card requires" },
			{ .source = "assert overlay nope on\n", .needle = "unknown overlay" },
			{ .source = "assert overlay settings maybe\n", .needle = "on or off" },
			{ .source = "assert theme\n", .needle = "assert theme requires" },
			{ .source = "assert state nope x\n", .needle = "unknown state key" },
			{ .source = "assert state cards x\n", .needle = "must be an integer" },
			{ .source = "assert state zoom x\n", .needle = "finite number" },
			{ .source = "assert state focused_dirty maybe\n", .needle = "on or off" },
			{ .source = "assert content\n", .needle = "requires text" },
			{ .source = "assert content \"unterminated\n", .needle = "unterminated quoted content" },
			{ .source = "assert bogus x\n", .needle = "unknown assert kind" },
			{ .source = "quit now\n", .needle = "no arguments" },
		};
		foreach (bad : cases)
		{
			InputScriptParseResult parsed = input_script_parse(tmem, bad.source);
			if (parsed.ok) test_support::fail("invalid script was accepted");
			if (!parsed.error.contains(bad.needle)) test_support::fail(parsed.error);
			parsed.script.destroy();
		}
		char[6] bad_line              = { 't', 'y', 'p', 'e', ' ', (char)0xC3 };
		String source                 = (String)bad_line[0:6];
		InputScriptParseResult parsed = input_script_parse(tmem, source);
		if (parsed.ok)
		{
			parsed.script.destroy();
			test_support::fail("invalid UTF-8 type text was accepted");
			return;
		}
		assert(parsed.error.contains("valid UTF-8"));
		parsed.script.destroy();
	};
}

fn void test_input_script_manifest_and_load()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "input-script");
		defer test_support::temp_dir_cleanup(&dir);
		String script_text            = "snapshot start\nwait 1\nsnapshot done\nquit\n";
		Path script_path              = dir.write_text(tmem, "basic.input", script_text);
		InputScriptParseResult loaded = input_script_load(tmem, (String)script_path);
		defer loaded.script.destroy();
		assert(loaded.ok);
		assert(loaded.script.commands.len() == 4);
		String manifest = input_script_manifest_json_for(tmem, &loaded.script, "fixtures/basic.input");
		String again    = input_script_manifest_json_for(tmem, &loaded.script, "fixtures/basic.input");
		assert(manifest.compare_to(again) == 0);
		Object*? parsed_json = json::parse(tmem, manifest);
		if (catch err = parsed_json)
		{
			test_support::fail("manifest is not valid JSON");
			return;
		}
		Object* root  = parsed_json;
		String? suite = root.get_string("suite");
		if (catch err = suite)
		{
			test_support::fail("manifest missing suite");
			return;
		}
		assert(suite.compare_to("yun-input-script") == 0);
		int? version = root.get_int("version");
		if (catch err = version)
		{
			test_support::fail("manifest missing version");
			return;
		}
		assert(version == 1);
		String? script_name = root.get_string("script");
		if (catch err = script_name)
		{
			test_support::fail("manifest missing script");
			return;
		}
		assert(script_name.compare_to("fixtures/basic.input") == 0);
		Object*? snaps_opt = root.get("snapshots");
		if (catch err = snaps_opt)
		{
			test_support::fail("manifest missing snapshots");
			return;
		}
		Object* snaps = snaps_opt;
		assert(snaps.is_array() && snaps.get_len() == 2);
		Object* first = snaps.get_at(0);
		String? name  = first.get_string("name");
		if (catch err = name)
		{
			test_support::fail("manifest snapshot missing name");
			return;
		}
		assert(name.compare_to("start") == 0);
		int? index = first.get_int("index");
		if (catch err = index)
		{
			test_support::fail("manifest snapshot missing index");
			return;
		}
		assert(index == 0);
		String? snap_path = first.get_string("snapshot");
		if (catch err = snap_path)
		{
			test_support::fail("manifest snapshot missing path");
			return;
		}
		assert(snap_path.compare_to("snapshots/start.json") == 0);

		InputScriptParseResult missing = input_script_load(tmem, (String)dir.child(tmem, "missing.input"));
		defer missing.script.destroy();
		assert(!missing.ok);
		assert(missing.error.contains("could not read"));
	};
}

fn void test_input_script_assertions()
{
	@pool()
	{
		PieceTable buffer;
		buffer.init_from_buffer(tmem, "hello world");
		defer buffer.destroy();
		VisualSnapshot snap = {
			.name = "snapshot",
			.index = 0,
			.ui_mode = "move",
			.camera_mode = "locked",
			.topbar_position = "left",
			.theme = "yun_dark",
			.cards = 3,
			.folders = 1,
			.selected = 1,
			.selected_count = 3,
			.focused = 2,
			.selected_name = "src/a.c3",
			.focused_name = "src/b.c3",
			.zoom = 1.25f,
			.settings_open = true,
			.connections_open = false,
			.source_control_open = false,
			.console_open = false,
			.problems_open = false,
			.search_open = false,
			.symbols_open = false,
			.palette_open = false,
			.browser_open = false,
			.image_picker_open = false,
			.vim_command_open = false,
			.context_menu_open = true,
			.notifications = 0,
			.focused_dirty = true,
			.findbar_open = true,
			.find_query = "hello",
			.find_replace = "hi",
			.find_replace_field = true,
			.find_current = 0,
			.find_total = 1,
			.find_capped = false,
			.has_focused_buffer = true,
			.focused_buffer = &buffer,
			.skin_image_scope = "selected",
			.skin_app_image = false,
			.skin_card_image = false,
			.skin_card_opacity = 0.0f,
		};
		String good_source = "assert mode move\n"
			"assert selected 1\n"
			"assert selected src/a.c3\n"
			"assert focused src/b.c3\n"
			"assert focused 2\n"
			"assert state camera_mode locked\n"
			"assert overlay settings on\n"
			"assert overlay source-control off\n"
			"assert overlay image_picker off\n"
			"assert theme yun_dark\n"
			"assert state ui_mode move\n"
			"assert state topbar_position left\n"
			"assert state selected 1\n"
			"assert state selected_count 3\n"
			"assert state focused_name src/b.c3\n"
			"assert state cards 3\n"
			"assert state folders 1\n"
			"assert state notifications 0\n"
			"assert state zoom 1.25\n"
			"assert state focused_dirty on\n"
			"assert state findbar_open on\n"
			"assert state find_query hello\n"
			"assert state find_replace hi\n"
			"assert state find_replace_field on\n"
			"assert state find_current 0\n"
			"assert state find_total 1\n"
			"assert content \"hello world\"\n"
			"assert overlay context-menu on\n";
		InputScriptParseResult good = input_script_parse(tmem, good_source);
		defer good.script.destroy();
		assert(good.ok);
		for (sz i = 0; i < good.script.commands.len(); i++)
		{
			String error = "";
			bool matched = input_script_assert_matches(tmem, &snap, &good.script.commands[i], &error);
			if (!matched) test_support::fail(error);
			assert(error.len == 0);
		}

		String bad_source = "assert mode edit\n"
			"assert selected 0\n"
			"assert selected missing.c3\n"
			"assert focused -1\n"
			"assert overlay settings off\n"
			"assert theme dracula\n"
			"assert state camera_mode free\n"
			"assert state cards 4\n"
			"assert state selected_name nope\n"
			"assert state selected_count 2\n"
			"assert state zoom 2.0\n"
			"assert state topbar_position top\n"
			"assert state focused_dirty off\n"
			"assert state findbar_open off\n"
			"assert state find_query nope\n"
			"assert state find_replace nope\n"
			"assert state find_replace_field off\n"
			"assert state find_total 2\n"
			"assert content \"nope\"\n"
			"assert overlay context-menu off\n";
		InputScriptParseResult bad = input_script_parse(tmem, bad_source);
		defer bad.script.destroy();
		assert(bad.ok);
		for (sz i = 0; i < bad.script.commands.len(); i++)
		{
			String error = "";
			bool matched = input_script_assert_matches(tmem, &snap, &bad.script.commands[i], &error);
			assert(!matched);
			assert(error.len > 0);
			if (i == 4)
			{
				assert(error.contains("settings"));
				assert(error.contains("expected off"));
				assert(error.contains("got on"));
			}
		}
	};
}

fn void test_input_script_key_routing_and_overlay_transition()
{
	defer input::virtual_activate(false);
	defer test_support::reset_ui();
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

		InputState previous;
		previous.reset();
		InputState current;
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true));
		assert(current.set_key(rl::RLKeyboardKey.COMMA, true));
		InputSnapshot snap = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snap);
		assert(k.poll(commands::CTX_GLOBAL) == (int)commands::CommandId.TOGGLE_SETTINGS);

		current.copy_held(&previous);
		InputSnapshot held = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(held);
		assert(k.poll(commands::CTX_GLOBAL) == -1);

		assert(current.set_key(rl::RLKeyboardKey.LEFT_CONTROL, false));
		assert(current.set_key(rl::RLKeyboardKey.COMMA, false));
		InputSnapshot released = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(released);
		assert(k.poll(commands::CTX_GLOBAL) == -1);

		test_support::input_press_key(rl::RLKeyboardKey.P, true, true);
		assert(k.poll(commands::CTX_GLOBAL) == (int)commands::CommandId.SHOW_PALETTE);

		Palette p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		assert(p.open);
		test_support::input_press_key(rl::RLKeyboardKey.ESCAPE);
		int chosen = p.update(&k, false, false, 0.0);
		assert(chosen == -1);
		assert(!p.open);
		assert(p.consumed);
	};
}

fn void test_keypad_zoom_repeat_mapping()
{
	defer input::virtual_activate(false);
	InputState previous;
	previous.reset();
	InputState current;
	current.reset();
	assert(current.set_key(rl::RLKeyboardKey.KP_ADD, true));
	InputSnapshot pressed = input::input_snapshot_from_state(&current, &previous);
	input::virtual_begin_frame(pressed);
	assert(keypad_zoom_command() == (int)commands::CommandId.ZOOM_IN);

	current.copy_held(&previous);
	InputSnapshot held = input::input_snapshot_from_state(&current, &previous);
	input::virtual_begin_frame(held);
	assert(keypad_zoom_command() == -1);
	InputSnapshot repeated = held;
	repeated.keys_repeat[(int)rl::RLKeyboardKey.KP_ADD] = true;
	input::virtual_begin_frame(repeated);
	assert(keypad_zoom_command() == (int)commands::CommandId.ZOOM_IN);

	previous.reset();
	current.reset();
	assert(current.set_key(rl::RLKeyboardKey.KP_SUBTRACT, true));
	InputSnapshot pressed_sub = input::input_snapshot_from_state(&current, &previous);
	input::virtual_begin_frame(pressed_sub);
	assert(keypad_zoom_command() == (int)commands::CommandId.ZOOM_OUT);

	current.copy_held(&previous);
	InputSnapshot held_sub = input::input_snapshot_from_state(&current, &previous);
	input::virtual_begin_frame(held_sub);
	assert(keypad_zoom_command() == -1);
	InputSnapshot repeated_sub = held_sub;
	repeated_sub.keys_repeat[(int)rl::RLKeyboardKey.KP_SUBTRACT] = true;
	input::virtual_begin_frame(repeated_sub);
	assert(keypad_zoom_command() == (int)commands::CommandId.ZOOM_OUT);

	previous.reset();
	current.reset();
	InputSnapshot idle = input::input_snapshot_from_state(&current, &previous);
	input::virtual_begin_frame(idle);
	assert(keypad_zoom_command() == -1);
}