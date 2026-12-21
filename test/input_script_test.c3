module yun @test;

import raylib6::rl;
import std::collections::list;
import std::collections::object;
import std::encoding::json;
import std::io::path;
import std::os::env;
import std::thread;
import yun::browser;
import yun::canvas;
import yun::commands;
import yun::config;
import yun::connections;
import yun::console;
import yun::git;
import yun::input;
import yun::keymap;
import yun::notify;
import yun::palette;
import yun::project;
import yun::prompt;
import yun::search;
import yun::settings;
import yun::test_support;
import yun::text;
import yun::topbar;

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

		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true));
		assert(current.set_key(rl::RLKeyboardKey.LEFT_SHIFT, true));
		assert(current.set_key(rl::RLKeyboardKey.P, true));
		InputSnapshot palette_chord = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(palette_chord);
		assert(k.poll(commands::CTX_GLOBAL) == (int)commands::CommandId.SHOW_PALETTE);

		Palette p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		assert(p.open);
		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.ESCAPE, true));
		InputSnapshot escape_snap = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(escape_snap);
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

fn void test_input_script_asset_parses()
{
	@pool()
	{
		InputScriptParseResult parsed = input_script_load(tmem, "test/input/basic.input");
		if (!parsed.ok)
		{
			test_support::fail(parsed.error);
			return;
		}
		defer parsed.script.destroy();
		bool saw_wait     = false;
		bool saw_snapshot = false;
		bool saw_overlay  = false;
		bool saw_quit     = false;
		for (sz i = 0; i < parsed.script.commands.len(); i++)
		{
			InputScriptCommandKind kind = parsed.script.commands[i].kind;
			if (kind == InputScriptCommandKind.WAIT) saw_wait = true;
			if (kind == InputScriptCommandKind.SNAPSHOT) saw_snapshot = true;
			if (kind == InputScriptCommandKind.ASSERT_OVERLAY) saw_overlay = true;
			if (kind == InputScriptCommandKind.QUIT) saw_quit = true;
		}
		assert(saw_wait && saw_snapshot && saw_overlay && saw_quit);

		InputScriptParseResult browser_zoom = input_script_load(tmem, "test/input/browser_zoom.input");
		if (!browser_zoom.ok)
		{
			test_support::fail(browser_zoom.error);
			return;
		}
		defer browser_zoom.script.destroy();
		bool saw_mouse_down = false;
		bool saw_mouse_up   = false;
		for (sz i = 0; i < browser_zoom.script.commands.len(); i++)
		{
			InputScriptCommandKind kind = browser_zoom.script.commands[i].kind;
			if (kind == InputScriptCommandKind.MOUSE_DOWN) saw_mouse_down = true;
			if (kind == InputScriptCommandKind.MOUSE_UP) saw_mouse_up = true;
		}
		assert(saw_mouse_down && saw_mouse_up);
	};
}

fn void test_input_script_multi_select_asset_parses()
{
	@pool()
	{
		InputScriptParseResult parsed = input_script_load(tmem, "test/input/multi_select.input");
		if (!parsed.ok)
		{
			test_support::fail(parsed.error);
			return;
		}
		defer parsed.script.destroy();
		bool saw_mouse_right    = false;
		bool saw_shift          = false;
		bool saw_ctrl           = false;
		bool saw_snapshot       = false;
		bool saw_selected_count = false;
		for (sz i = 0; i < parsed.script.commands.len(); i++)
		{
			InputScriptCommand cmd = parsed.script.commands[i];
			if (cmd.kind == InputScriptCommandKind.MOUSE_DOWN
				&& cmd.button == rl::RLMouseButton.RIGHT) saw_mouse_right = true;
			if (cmd.kind == InputScriptCommandKind.KEY_DOWN
				&& cmd.key == rl::RLKeyboardKey.LEFT_SHIFT) saw_shift = true;
			if (cmd.kind == InputScriptCommandKind.KEY_DOWN
				&& cmd.key == rl::RLKeyboardKey.LEFT_CONTROL) saw_ctrl = true;
			if (cmd.kind == InputScriptCommandKind.SNAPSHOT) saw_snapshot = true;
			if (cmd.kind == InputScriptCommandKind.ASSERT_STATE && cmd.name.compare_to(
				"selected_count"
			) == 0) saw_selected_count = true;
		}
		assert(saw_mouse_right && saw_shift && saw_ctrl && saw_snapshot && saw_selected_count);
	};
}

fn void test_input_script_find_replace_asset_parses()
{
	@pool()
	{
		InputScriptParseResult parsed = input_script_load(tmem, "test/input/find_replace.input");
		if (!parsed.ok)
		{
			test_support::fail(parsed.error);
			return;
		}
		defer parsed.script.destroy();
		bool saw_query              = false;
		bool saw_replace            = false;
		bool saw_replaced_content   = false;
		bool saw_undone_content     = false;
		bool saw_dirty              = false;
		bool saw_next_after_replace = false;
		for (sz i = 0; i < parsed.script.commands.len(); i++)
		{
			InputScriptCommand cmd = parsed.script.commands[i];
			if (cmd.kind == InputScriptCommandKind.ASSERT_STATE && cmd.name.compare_to(
				"find_query"
			) == 0 && cmd.value.compare_to("hello") == 0) saw_query = true;
			if (cmd.kind == InputScriptCommandKind.ASSERT_STATE && cmd.name.compare_to(
				"find_replace"
			) == 0 && cmd.value.compare_to("hi") == 0) saw_replace = true;
			if (cmd.kind == InputScriptCommandKind.ASSERT_STATE && cmd.name.compare_to(
				"focused_dirty"
			) == 0 && cmd.value.compare_to("on") == 0) saw_dirty = true;
			if (cmd.kind == InputScriptCommandKind.ASSERT_STATE && cmd.name.compare_to(
				"find_current"
			) == 0 && cmd.value.compare_to("1") == 0) saw_next_after_replace = true;
			if (cmd.kind == InputScriptCommandKind.ASSERT_CONTENT && cmd.text.compare_to(
				"# hi\n\nhello again\n\nhello once more\n"
			) == 0) saw_replaced_content = true;
			if (cmd.kind == InputScriptCommandKind.ASSERT_CONTENT && cmd.text.compare_to(
				"# hello\n\nhello again\n\nhello once more\n"
			) == 0) saw_undone_content = true;
		}
		assert(saw_query && saw_replace && saw_replaced_content && saw_undone_content && saw_dirty);
		assert(saw_next_after_replace);
	};
}
fn void test_input_script_topbar_focus_asset_parses()
{
	@pool()
	{
		InputScriptParseResult parsed = input_script_load(tmem, "test/input/topbar_focus.input");
		if (!parsed.ok)
		{
			test_support::fail(parsed.error);
			return;
		}
		defer parsed.script.destroy();
		bool saw_f6     = false;
		bool saw_tab    = false;
		bool saw_topbar = false;
		bool saw_quit   = false;
		for (sz i = 0; i < parsed.script.commands.len(); i++)
		{
			InputScriptCommand cmd = parsed.script.commands[i];
			if (cmd.kind == InputScriptCommandKind.KEY_DOWN && cmd.key == rl::RLKeyboardKey.F6) saw_f6 = true;
			if (cmd.kind == InputScriptCommandKind.KEY_DOWN && cmd.key == rl::RLKeyboardKey.TAB) saw_tab = true;
			if (cmd.kind == InputScriptCommandKind.ASSERT_MODE && cmd.value.compare_to("topbar") == 0)
			{
				saw_topbar = true;
			}
			if (cmd.kind == InputScriptCommandKind.QUIT) saw_quit = true;
		}
		assert(saw_f6 && saw_tab && saw_topbar && saw_quit);
	};
}

fn void test_topbar_focus_mode_command_transitions()
{
	@pool()
	{
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::reset_topbar();
		defer test_support::reset_topbar();
		Project project;
		project.init(tmem);
		assert(project.append_card("/root/a.c3", { 200.0f, 150.0f }) == 0);
		project.selected = 0;

		Canvas canvas;
		canvas.init();
		topbar::TopBar bar;
		bar.init();
		bool project_open = true;
		UiMode mode       = UiMode.MOVE;
		App app = {
			.project = &project,
			.canvas = &canvas,
			.ui_mode = &mode,
			.project_open = &project_open,
			.bar = &bar,
		};

		run_command(commands::CommandId.CYCLE_FOCUS, &app);
		assert(project.grabbing);
		assert(mode == UiMode.MOVE);

		project.apply_grab_delta({ 7.0f, 0.0f }, 0.0f);
		assert(project.grab_moved);
		run_command(commands::CommandId.CYCLE_FOCUS, &app);
		assert(!project.grabbing);
		assert(!project.grab_moved);
		assert(mode == UiMode.MOVE);

		run_command(commands::CommandId.CYCLE_FOCUS, &app);
		assert(project.grabbing);
		assert(mode == UiMode.MOVE);
		run_command(commands::CommandId.CYCLE_FOCUS, &app);
		assert(!project.grabbing);
		assert(mode == UiMode.MOVE);

		project.clear_selection_explicit();
		run_command(commands::CommandId.CYCLE_FOCUS, &app);
		assert(mode == UiMode.MOVE);
		assert(!project.grabbing);
		assert(!project.has_selected_item());

		run_command(commands::CommandId.FOCUS_TOP_BAR, &app);
		assert(mode == UiMode.TOP_BAR);
		run_command(commands::CommandId.FOCUS_CANVAS, &app);
		assert(mode == UiMode.MOVE);

		mode = UiMode.TOP_BAR;
		run_command(commands::CommandId.CYCLE_FOCUS, &app);
		assert(mode == UiMode.MOVE);
		project.destroy();
	};
}

fn void test_panel_toggle_commands_close_visible_panels()
{
	@pool()
	{
		App app              = { };
		UiMode mode          = UiMode.MOVE;
		UiMode console_saved = UiMode.MOVE;
		UiMode scm_saved     = UiMode.MOVE;
		bool project_open    = true;
		console::ConsoleManager manager;
		manager.init(tmem);
		defer manager.destroy();
		git::Panel git_panel;
		git_panel.init(tmem);
		defer git_panel.destroy();
		connections::Connections connections;
		connections.init(tmem);
		defer connections.destroy();
		app.console_manager = &manager;
		app.console_panel = manager.active_panel();
		app.git_panel = &git_panel;
		app.connections = &connections;
		app.ui_mode = &mode;
		app.console_saved_mode = &console_saved;
		app.scm_saved_mode = &scm_saved;
		app.project_open = &project_open;

		// Console opens/focuses, then closes even if focus moved away from the console mode.
		run_command(commands::CommandId.TOGGLE_CONSOLE, &app);
		assert(manager.visible);
		assert(mode == UiMode.CONSOLE);
		assert(console_saved == UiMode.MOVE);
		mode = UiMode.MOVE;
		run_command(commands::CommandId.TOGGLE_CONSOLE, &app);
		assert(!manager.visible);
		assert(mode == UiMode.MOVE);

		console_saved = UiMode.EDIT;
		manager.open();
		mode = UiMode.CONSOLE;
		run_command(commands::CommandId.TOGGLE_CONSOLE, &app);
		assert(!manager.visible);
		assert(mode == UiMode.EDIT);

		// Git opens/focuses, then closes even if focus moved away from SCM mode.
		mode = UiMode.MOVE;
		run_command(commands::CommandId.TOGGLE_SCM, &app);
		assert(git_panel.visible);
		assert(mode == UiMode.SCM);
		assert(scm_saved == UiMode.MOVE);
		mode = UiMode.MOVE;
		run_command(commands::CommandId.TOGGLE_SCM, &app);
		assert(!git_panel.visible);
		assert(mode == UiMode.MOVE);

		scm_saved = UiMode.EDIT;
		git_panel.open();
		mode = UiMode.SCM;
		run_command(commands::CommandId.TOGGLE_SCM, &app);
		assert(!git_panel.visible);
		assert(mode == UiMode.EDIT);

		// Connections button toggles the panel as a project-scoped overlay.
		run_command(commands::CommandId.TOGGLE_CONNECTIONS, &app);
		assert(connections.open);
		run_command(commands::CommandId.TOGGLE_CONNECTIONS, &app);
		assert(!connections.open);
	};
}
fn void test_focus_blocks_canvas_navigation_commands()
{
	@pool()
	{
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		Project project;
		project.init(tmem);
		int index = project.append_card("/root/a.c3", { 0.0f, 0.0f });
		assert(index == 0);
		Canvas canvas;
		canvas.init();
		canvas.target = {
			.offset = { 400.0f, 300.0f },
			.target = { 10.0f, 20.0f },
			.rotation = 0.0f,
			.zoom = 1.0f,
		};
		canvas.camera = canvas.target;
		App app = { .project = &project, .canvas = &canvas };

		project.focus_card = 0;
		project.focused = 0;
		canvas.target.zoom = 2.0f;
		canvas.camera.zoom = 2.0f;
		canvas.target.target = { 10.0f, 20.0f };
		float zoom       = canvas.target.zoom;
		RLVector2 target = canvas.target.target;
		run_command(commands::CommandId.PAN_LEFT, &app);
		run_command(commands::CommandId.PAN_RIGHT, &app);
		run_command(commands::CommandId.PAN_UP, &app);
		run_command(commands::CommandId.PAN_DOWN, &app);
		run_command(commands::CommandId.ZOOM_IN, &app);
		run_command(commands::CommandId.ZOOM_OUT, &app);
		run_command(commands::CommandId.ZOOM_RESET, &app);
		run_command(commands::CommandId.ZOOM_FIT, &app);
		run_command(commands::CommandId.MINIMAP_FOCUS, &app);
		assert(canvas.target.zoom == zoom);
		assert(canvas.target.target[0] == target[0] && canvas.target.target[1] == target[1]);

		project.focus_card = -1;
		project.focused = -1;
		canvas.target.zoom = 1.0f;
		canvas.target.target = { 0.0f, 0.0f };
		float step = canvas::settings().key_pan_step;
		run_command(commands::CommandId.PAN_LEFT, &app);
		assert(canvas.target.target[0] == -step && canvas.target.target[1] == 0.0f);
		run_command(commands::CommandId.PAN_DOWN, &app);
		assert(canvas.target.target[1] == step);
		run_command(commands::CommandId.ZOOM_IN, &app);
		assert(canvas.target.zoom > 1.0f);
		project.selected = 0;
		canvas.free_camera();
		run_command(commands::CommandId.ZOOM_RESET, &app);
		assert(canvas.camera_mode == canvas::CameraMode.FREE);
		project.selected = -1;
		canvas.target.zoom = 1.0f;
		canvas.target.target = { 999.0f, 999.0f };
		run_command(commands::CommandId.MINIMAP_FOCUS, &app);
		assert(canvas.target.target[0] != 999.0f || canvas.target.target[1] != 999.0f);
		canvas.lock_camera();
		canvas.target.zoom = 2.0f;
		canvas.target.target = { 999.0f, 999.0f };
		canvas.block_zoom = true;
		run_command(commands::CommandId.ZOOM_FIT, &app);
		assert(canvas.camera_mode == canvas::CameraMode.FREE);
		assert(canvas.target.target[0] != 999.0f || canvas.target.target[1] != 999.0f);
		assert(canvas.target.zoom <= 1.0f);
		float fit_zoom = canvas.target.zoom;
		run_command(commands::CommandId.ZOOM_IN, &app);
		assert(canvas.target.zoom > fit_zoom);
		float zoomed = canvas.target.zoom;
		run_command(commands::CommandId.ZOOM_OUT, &app);
		assert(canvas.target.zoom < zoomed);
		canvas.block_zoom = false;
		project.destroy();
	};
}

fn void test_topbar_overlay_toggle_commands()
{
	@pool()
	{
		App app = { };
		Prompt prompt;
		prompt.init();
		Browser browser;
		browser.init(tmem);
		defer browser.destroy();
		Search search     = { };
		bool project_open = true;
		int pending_kind  = 0;
		app.name_prompt = &prompt;
		app.browser = &browser;
		app.search = &search;
		app.project_open = &project_open;
		app.pending_kind = &pending_kind;

		prompt.open_with("New file", "");
		run_command(commands::CommandId.NEW_FILE, &app);
		assert(!prompt.open);

		browser.open = true;
		run_command(commands::CommandId.OPEN, &app);
		assert(!browser.open);

		search.open = true;
		run_command(commands::CommandId.SEARCH_REPLACE_PROJECT, &app);
		assert(!search.open);
	};
}
fn void test_input_script_console_asset_parses()
{
	@pool()
	{
		InputScriptParseResult parsed = input_script_load(tmem, "test/input/console.input");
		if (!parsed.ok)
		{
			test_support::fail(parsed.error);
			return;
		}
		defer parsed.script.destroy();
		bool saw_console     = false;
		bool saw_snapshot    = false;
		bool saw_focus_path  = false;
		bool saw_replacement = false;
		for (sz i = 0; i < parsed.script.commands.len(); i++)
		{
			InputScriptCommand cmd = parsed.script.commands[i];
			if (cmd.kind == InputScriptCommandKind.ASSERT_OVERLAY && cmd.name.compare_to(
				"console"
			) == 0) saw_console = true;
			if (cmd.kind == InputScriptCommandKind.SNAPSHOT) saw_snapshot = true;
			if (cmd.kind == InputScriptCommandKind.KEY_DOWN && cmd.key == rl::RLKeyboardKey.L
				&& cmd.mods == (input::INPUT_MOD_CTRL | input::INPUT_MOD_SHIFT))
			{
				saw_focus_path = true;
			}
			if (cmd.kind == InputScriptCommandKind.TYPE && cmd.text.compare_to("missing-dir") == 0)
			{
				saw_replacement = true;
			}
		}
		assert(saw_console && saw_snapshot && saw_focus_path && saw_replacement);
	};
}
fn void test_run_profile_fresh_pty_terminal()
{
	$if env::WIN32:
		test_support::skip("run_profile fresh PTY test uses a POSIX fake shell");
		return;
	$endif
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "run-profile-fresh-pty");
		defer test_support::temp_dir_cleanup(&tmp);
		Path fake = tmp.write_text(
			tmem,
			"fake-shell",
			"#!/bin/sh\nprintf 'shell-ready\\n'\nIFS= read -r line\nprintf 'PROFILE:%s\\n' \"$line\"\nsleep 5\n"
		);
		assert(test_support::chmod_path((String)fake, 0x1ED) == 0);
		console::ConsoleSettings settings = console::settings();
		settings.pty = true;
		settings.shell = (String)fake;
		console::set_settings(settings);
		defer console::reset_settings();

		Project project;
		test_support::init_project(&project, tmem, tmp.path);
		defer project.destroy();
		bool project_open = true;
		UiMode mode       = UiMode.MOVE;
		UiMode saved      = UiMode.MOVE;
		console::ConsoleManager manager;
		manager.init(mem);
		defer manager.destroy();
		manager.reset((String)tmp.path);
		manager.apply_settings(console::settings());
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		App app = {
			.project = &project,
			.console_manager = &manager,
			.notifier = &notifier,
			.project_open = &project_open,
			.ui_mode = &mode,
			.console_saved_mode = &saved,
		};
		console::Console* console = manager.active_console();
		assert(console != null);
		assert(console.should_use_terminal());
		assert(!console.pty.running);
		assert(!console.terminal_active);
		List{config::RunEnv} env;
		env.init(tmem);
		defer env.free();
		config::RunProfile profile = {
			.name = "fresh",
			.command = "printf 'ok\\n'",
			.cwd = ".",
			.env = env,
		};
		run_profile(&app, &profile);
		assert(mode == UiMode.CONSOLE);
		assert(manager.visible);
		assert(console.pty.running);
		assert(console.terminal_active);
		assert(!console.runner.has_process);
		assert(!console.runner.running());
		bool found = false;
		for (int attempt = 0; attempt < 150 && !found; attempt++)
		{
			manager.pump();
			@pool()
			{
				String text = console.terminal.copy_text(tmem);
				if (text.contains("PROFILE:cd ")) found = true;
			};
			if (!found) (void)thread::sleep_ms(10);
		}
		assert(found);
		assert(console.pty.running);
		assert(console.terminal_active);
		assert(!console.runner.has_process);
	};
}

fn void test_input_script_editor_parity_asset_parses()
{
	@pool()
	{
		InputScriptParseResult parsed = input_script_load(tmem, "test/input/editor_parity.input");
		if (!parsed.ok)
		{
			test_support::fail(parsed.error);
			return;
		}
		defer parsed.script.destroy();
		bool saw_ctrl_a      = false;
		bool saw_ctrl_c      = false;
		bool saw_ctrl_x      = false;
		bool saw_ctrl_v      = false;
		bool saw_alt_down    = false;
		bool saw_alt_up      = false;
		bool saw_duplicate   = false;
		bool saw_delete_line = false;
		bool saw_comment     = false;
		bool saw_brace       = false;
		for (sz i = 0; i < parsed.script.commands.len(); i++)
		{
			InputScriptCommand cmd = parsed.script.commands[i];
			if (cmd.kind == InputScriptCommandKind.TYPE)
			{
				String text = cmd.text;
				if (text.compare_to("{") == 0) saw_brace = true;
			}
			if (cmd.kind == InputScriptCommandKind.KEY_DOWN)
			{
				if (cmd.key == rl::RLKeyboardKey.A && (cmd.mods & input::INPUT_MOD_CTRL) != 0) saw_ctrl_a = true;
				if (cmd.key == rl::RLKeyboardKey.C && (cmd.mods & input::INPUT_MOD_CTRL) != 0) saw_ctrl_c = true;
				if (cmd.key == rl::RLKeyboardKey.X && (cmd.mods & input::INPUT_MOD_CTRL) != 0) saw_ctrl_x = true;
				if (cmd.key == rl::RLKeyboardKey.V && (cmd.mods & input::INPUT_MOD_CTRL) != 0) saw_ctrl_v = true;
				if (cmd.key == rl::RLKeyboardKey.UP && (cmd.mods & input::INPUT_MOD_ALT) != 0) saw_alt_up = true;
				if (cmd.key == rl::RLKeyboardKey.DOWN && (cmd.mods & input::INPUT_MOD_ALT) != 0
					&& (cmd.mods & input::INPUT_MOD_SHIFT) == 0) saw_alt_down = true;
				if (cmd.key == rl::RLKeyboardKey.DOWN && (cmd.mods & input::INPUT_MOD_SHIFT) != 0
					&& (cmd.mods & input::INPUT_MOD_ALT) != 0) saw_duplicate = true;
				if (cmd.key == rl::RLKeyboardKey.K && (cmd.mods & input::INPUT_MOD_SHIFT) != 0
					&& (cmd.mods & input::INPUT_MOD_CTRL) != 0) saw_delete_line = true;
				if (cmd.key == rl::RLKeyboardKey.SLASH && (cmd.mods & input::INPUT_MOD_CTRL) != 0) saw_comment = true;
			}
		}
		assert(saw_ctrl_a);
		assert(saw_ctrl_c);
		assert(saw_ctrl_x);
		assert(saw_ctrl_v);
		assert(saw_brace);
		assert(saw_alt_up);
		assert(saw_alt_down);
		assert(saw_duplicate);
		assert(saw_delete_line);
		assert(saw_comment);
	};
}
fn void test_input_script_vim_asset_parses()
{
	@pool()
	{
		InputScriptParseResult parsed = input_script_load(tmem, "test/input/vim.input");
		if (!parsed.ok)
		{
			test_support::fail(parsed.error);
			return;
		}
		defer parsed.script.destroy();
		bool saw_vim_mode   = false;
		bool saw_vim_text   = false;
		bool saw_vim_cursor = false;
		bool saw_submit     = false;
		bool saw_snapshot   = false;
		for (sz i = 0; i < parsed.script.commands.len(); i++)
		{
			InputScriptCommand cmd = parsed.script.commands[i];
			if (cmd.kind == InputScriptCommandKind.ASSERT_STATE)
			{
				if (cmd.name.compare_to("vim_mode") == 0) saw_vim_mode = true;
				if (cmd.name.compare_to("vim_text") == 0) saw_vim_text = true;
				if (cmd.name.compare_to("vim_cursor") == 0) saw_vim_cursor = true;
			}
			if (cmd.kind == InputScriptCommandKind.KEY_DOWN && cmd.key == rl::RLKeyboardKey.ENTER)
			{
				saw_submit = true;
			}
			if (cmd.kind == InputScriptCommandKind.SNAPSHOT) saw_snapshot = true;
		}
		assert(saw_vim_mode && saw_vim_text && saw_vim_cursor && saw_submit && saw_snapshot);
	};
}

fn void test_input_script_vim_bar_asset_parses()
{
	@pool()
	{
		InputScriptParseResult parsed = input_script_load(tmem, "test/input/vim_bar.input");
		if (!parsed.ok)
		{
			test_support::fail(parsed.error);
			return;
		}
		defer parsed.script.destroy();
		bool saw_bar_visible = false;
		bool saw_bar_pending = false;
		bool saw_bar_prompt  = false;
		bool saw_bar_message = false;
		for (sz i = 0; i < parsed.script.commands.len(); i++)
		{
			InputScriptCommand cmd = parsed.script.commands[i];
			if (cmd.kind == InputScriptCommandKind.ASSERT_STATE)
			{
				if (cmd.name.compare_to("vim_bar_visible") == 0) saw_bar_visible = true;
				if (cmd.name.compare_to("vim_bar_pending") == 0) saw_bar_pending = true;
				if (cmd.name.compare_to("vim_bar_prompt") == 0) saw_bar_prompt = true;
				if (cmd.name.compare_to("vim_bar_message") == 0) saw_bar_message = true;
			}
		}
		assert(saw_bar_visible && saw_bar_pending && saw_bar_prompt && saw_bar_message);
	};
}

fn void test_input_script_ai_panel_fixture()
{
	@pool()
	{
		InputScriptParseResult parsed = input_script_load(tmem, "test/input/ai_panel.input");
		defer parsed.script.destroy();
		assert(parsed.ok);
		bool saw_overlay   = false;
		bool saw_sessions  = false;
		bool saw_proposals = false;
		bool saw_diff      = false;
		bool saw_content   = false;
		bool saw_slash     = false;
		bool saw_chooser   = false;
		bool saw_context   = false;
		bool saw_model     = false;
		for (sz i = 0; i < parsed.script.commands.len(); i++)
		{
			InputScriptCommand cmd = parsed.script.commands.get(i);
			if (cmd.kind == InputScriptCommandKind.ASSERT_OVERLAY && cmd.name.compare_to("ai-panel") == 0)
			{
				saw_overlay = true;
			}
			if (cmd.kind == InputScriptCommandKind.ASSERT_STATE)
			{
				if (cmd.name.compare_to("ai_sessions") == 0) saw_sessions = true;
				if (cmd.name.compare_to("ai_proposals") == 0) saw_proposals = true;
				if (cmd.name.compare_to("ai_diff") == 0) saw_diff = true;
				if (cmd.name.compare_to("ai_slash_open") == 0) saw_slash = true;
				if (cmd.name.compare_to("ai_chooser_open") == 0) saw_chooser = true;
				if (cmd.name.compare_to("ai_context_menu_open") == 0) saw_context = true;
				if (cmd.name.compare_to("ai_model") == 0) saw_model = true;
			}
			if (cmd.kind == InputScriptCommandKind.ASSERT_CONTENT) saw_content = true;
		}
		assert(saw_overlay && saw_sessions && saw_proposals && saw_diff && saw_content && saw_slash && saw_chooser
			&& saw_context
			&& saw_model);

		InputScriptParseResult bool_ok = input_script_parse(
			tmem,
			"wait 1\nassert overlay ai_panel on\nassert state ai_streaming on\nassert state ai_diff off\nassert state ai_entries 2\nquit\n"
		);
		defer bool_ok.script.destroy();
		assert(bool_ok.ok);

		InputScriptParseResult bool_bad = input_script_parse(tmem, "assert state ai_streaming maybe\n");
		defer bool_bad.script.destroy();
		assert(!bool_bad.ok && bool_bad.error.contains("on or off"));

		InputScriptParseResult int_bad = input_script_parse(tmem, "assert state ai_proposals x\n");
		defer int_bad.script.destroy();
		assert(!int_bad.ok && int_bad.error.contains("integer"));
	};
}