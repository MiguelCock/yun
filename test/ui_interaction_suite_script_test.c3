module yun @test;

import raylib6::rl;
import yun::test_support;

fn void test_input_script_semantic_clipboard_and_state_assertions()
{
	@pool()
	{
		String source = "mouse move widget palette.row.2\n"
			"mouse click widget menu.row.1 right\n"
			"clipboard set \"hello yun\"\n"
			"clipboard clear\n"
			"assert clipboard \"hello yun\"\n"
			"assert state focused_widget palette\n"
			"assert state hovered_widget none\n"
			"assert state pointer_consumed on\n"
			"assert state selection_text \"hello\"\n"
			"assert state selection_start 2\n"
			"assert state palette_scroll 3\n"
			"assert state menu_selected_enabled off\n"
			"assert state pointer_x 1.5\n"
			"assert state clipboard_empty off\n"
			"assert state last_notification \"Error: sample\"\n";
		InputScriptParseResult parsed = input_script_parse(tmem, source);
		defer parsed.script.destroy();
		assert(parsed.ok);
		bool saw_widget_move  = false;
		bool saw_widget_click = false;
		bool saw_clip_set     = false;
		bool saw_clip_clear   = false;
		bool saw_assert_clip  = false;
		for (sz i = 0; i < parsed.script.commands.len(); i++)
		{
			InputScriptCommand cmd = parsed.script.commands[i];
			if (cmd.kind == InputScriptCommandKind.MOUSE_MOVE_WIDGET && cmd.name.compare_to(
				"palette.row.2"
			) == 0) saw_widget_move = true;
			if (cmd.kind == InputScriptCommandKind.MOUSE_MOVE_WIDGET && cmd.name.compare_to(
				"menu.row.1"
			) == 0) saw_widget_click = true;
			if (cmd.kind == InputScriptCommandKind.CLIPBOARD_SET && cmd.text.compare_to(
				"hello yun"
			) == 0) saw_clip_set = true;
			if (cmd.kind == InputScriptCommandKind.CLIPBOARD_CLEAR) saw_clip_clear = true;
			if (cmd.kind == InputScriptCommandKind.ASSERT_CLIPBOARD && cmd.text.compare_to(
				"hello yun"
			) == 0) saw_assert_clip = true;
		}
		assert(saw_widget_move && saw_widget_click && saw_clip_set && saw_clip_clear && saw_assert_clip);

		VisualSnapshot snap = {
			.ui_mode = "move",
			.focused_widget = "palette",
			.hovered_widget = "none",
			.pressed_widget = "none",
			.captured_widget = "none",
			.press_origin_widget = "none",
			.pointer_valid = true,
			.pointer_x = 1.5f,
			.pointer_y = 2.5f,
			.pointer_consumed = true,
			.focus_scope_active = true,
			.clip_active = false,
			.selection_anchor = 2,
			.selection_cursor = 7,
			.selection_start = 2,
			.selection_end = 7,
			.palette_scroll = 3,
			.palette_selected = 5,
			.menu_selected = 2,
			.menu_selected_enabled = false,
			.settings_scroll = 48,
			.settings_selected = 6,
			.clipboard = "hello",
			.last_notification = "Error: sample",
		};
		String selection = "hello";
		for (usz i = 0; i < selection.len; i++) snap.selection_text[i] = selection[i];
		snap.selection_text_len = (int)selection.len;
		String good = "assert mode move\n"
			"assert state focused_widget palette\n"
			"assert state hovered_widget none\n"
			"assert state pointer_consumed on\n"
			"assert state selection_text \"hello\"\n"
			"assert state selection_start 2\n"
			"assert state palette_scroll 3\n"
			"assert state menu_selected_enabled off\n"
			"assert state pointer_x 1.5\n"
			"assert state clipboard_empty off\n"
			"assert state last_notification \"Error: sample\"\n"
			"assert clipboard hello\n";
		InputScriptParseResult asserts = input_script_parse(tmem, good);
		defer asserts.script.destroy();
		assert(asserts.ok);
		for (sz i = 0; i < asserts.script.commands.len(); i++)
		{
			String error = "";
			bool matched = input_script_assert_matches(tmem, &snap, &asserts.script.commands[i], &error);
			if (!matched) test_support::fail(error);
			assert(error.len == 0);
		}
		String bad = "assert state focused_widget palette\n"
			"assert state pointer_consumed off\n"
			"assert state selection_text nope\n"
			"assert clipboard other\n"
			"assert state last_notification nope\n";
		InputScriptParseResult bad_parse = input_script_parse(tmem, bad);
		defer bad_parse.script.destroy();
		assert(bad_parse.ok);
		sz failed = 0;
		for (sz i = 0; i < bad_parse.script.commands.len(); i++)
		{
			String error = "";
			if (!input_script_assert_matches(tmem, &snap, &bad_parse.script.commands[i], &error))
			{
				failed++;
				assert(error.len > 0);
			}
		}
		assert(failed == 4);

		InputScriptParseResult errors = input_script_parse(tmem, "mouse move widget\n");
		defer errors.script.destroy();
		assert(!errors.ok && errors.error.contains("widget name"));
		InputScriptParseResult bad_clip = input_script_parse(tmem, "clipboard set\n");
		defer bad_clip.script.destroy();
		assert(!bad_clip.ok && bad_clip.error.contains("requires text"));
		InputScriptParseResult bad_assert_clip = input_script_parse(tmem, "assert clipboard\n");
		defer bad_assert_clip.script.destroy();
		assert(!bad_assert_clip.ok && bad_assert_clip.error.contains("requires text"));
		InputScriptParseResult bad_state = input_script_parse(tmem, "assert state pointer_x nope\n");
		defer bad_state.script.destroy();
		assert(!bad_state.ok && bad_state.error.contains("finite number"));
	};
}