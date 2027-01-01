module yun @test;

import raylib6::rl;
import yun::input;
import yun::test_support;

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

fn void test_input_script_interaction_asset_parses()
{
	@pool()
	{
		InputScriptParseResult parsed = input_script_load(tmem, "test/input/interaction.input");
		if (!parsed.ok)
		{
			test_support::fail(parsed.error);
			return;
		}
		defer parsed.script.destroy();
		bool saw_widget_target    = false;
		bool saw_clipboard_set    = false;
		bool saw_clipboard_clear  = false;
		bool saw_assert_clipboard = false;
		bool saw_selection_state  = false;
		bool saw_focus_scope      = false;
		for (sz i = 0; i < parsed.script.commands.len(); i++)
		{
			InputScriptCommand cmd = parsed.script.commands[i];
			if (cmd.kind == InputScriptCommandKind.MOUSE_MOVE_WIDGET && cmd.name.compare_to(
				"palette.row.0"
			) == 0) saw_widget_target = true;
			if (cmd.kind == InputScriptCommandKind.CLIPBOARD_SET && cmd.text.compare_to(
				"yun clipboard"
			) == 0) saw_clipboard_set = true;
			if (cmd.kind == InputScriptCommandKind.CLIPBOARD_CLEAR) saw_clipboard_clear = true;
			if (cmd.kind == InputScriptCommandKind.ASSERT_CLIPBOARD) saw_assert_clipboard = true;
			if (cmd.kind == InputScriptCommandKind.ASSERT_STATE && cmd.name.compare_to(
				"selection_text"
			) == 0) saw_selection_state = true;
			if (cmd.kind == InputScriptCommandKind.ASSERT_STATE && cmd.name.compare_to(
				"focus_scope"
			) == 0) saw_focus_scope = true;
		}
		assert(saw_widget_target && saw_clipboard_set && saw_clipboard_clear && saw_assert_clipboard);
		assert(saw_selection_state && saw_focus_scope);
	};
}

fn void test_input_script_components_asset_parses()
{
	@pool()
	{
		InputScriptParseResult parsed = input_script_load(tmem, "test/input/components.input");
		if (!parsed.ok)
		{
			test_support::fail(parsed.error);
			return;
		}
		defer parsed.script.destroy();
		bool saw_row_target   = false;
		bool saw_hover_state  = false;
		bool saw_clip_state   = false;
		bool saw_settings     = false;
		bool saw_settings_off = false;
		bool saw_second_hover = false;
		for (sz i = 0; i < parsed.script.commands.len(); i++)
		{
			InputScriptCommand cmd = parsed.script.commands[i];
			if (cmd.kind == InputScriptCommandKind.MOUSE_MOVE_WIDGET && cmd.name.compare_to("palette.row.0") == 0)
			{
				saw_row_target = true;
			}
			if (cmd.kind == InputScriptCommandKind.MOUSE_MOVE_WIDGET && cmd.name.compare_to("palette.row.2") == 0)
			{
				saw_second_hover = true;
			}
			if (cmd.kind == InputScriptCommandKind.ASSERT_STATE)
			{
				if (cmd.name.compare_to("hovered_widget") == 0 && cmd.value.compare_to("palette.row.0") == 0)
				{
					saw_hover_state = true;
				}
				if (cmd.name.compare_to("hovered_widget") == 0 && cmd.value.compare_to("palette.row.2") == 0)
				{
					saw_second_hover = true;
				}
				if (cmd.name.compare_to("clip_active") == 0) saw_clip_state = true;
			}
			if (cmd.kind == InputScriptCommandKind.ASSERT_OVERLAY && cmd.name.compare_to("settings") == 0)
			{
				if (cmd.flag)
				{
					saw_settings = true;
				}
				else
				{
					saw_settings_off = true;
				}
			}
		}
		assert(saw_row_target && saw_hover_state && saw_clip_state);
		assert(saw_settings && saw_settings_off && saw_second_hover);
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
		InputScriptParseResult actions = input_script_load(tmem, "test/input/topbar.input");
		if (!actions.ok)
		{
			test_support::fail(actions.error);
			return;
		}
		defer actions.script.destroy();
		int seen = 0;
		for (sz i = 0; i < actions.script.commands.len(); i++)
		{
			InputScriptCommand cmd = actions.script.commands[i];
			if (cmd.kind == InputScriptCommandKind.MOUSE_MOVE_WIDGET && cmd.name.compare_to(
				"topbar.action.1"
			) == 0) seen |= 1;
			if (cmd.kind == InputScriptCommandKind.MOUSE_MOVE_WIDGET && cmd.name.compare_to(
				"topbar.action.10"
			) == 0) seen |= 2;
			if (cmd.kind == InputScriptCommandKind.MOUSE_DOWN) seen |= 4;
			if (cmd.kind == InputScriptCommandKind.ASSERT_STATE && cmd.name.compare_to(
				"focused_widget"
			) == 0 && cmd.value.compare_to("none") == 0) seen |= 8;
			if (cmd.kind == InputScriptCommandKind.QUIT) seen |= 16;
		}
		assert(seen == 31);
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

fn void test_input_script_surface_targets_asset_parses()
{
	@pool()
	{
		InputScriptParseResult parsed = input_script_load(tmem, "test/input/surface_targets.input");
		if (!parsed.ok)
		{
			test_support::fail(parsed.error);
			return;
		}
		defer parsed.script.destroy();
		bool saw_findbar_query  = false;
		bool saw_findbar_word   = false;
		bool saw_search_query   = false;
		bool saw_search_replace = false;
		bool saw_symbols_field  = false;
		bool saw_symbols_click  = false;
		bool saw_problems       = false;
		bool saw_problems_click = false;
		for (sz i = 0; i < parsed.script.commands.len(); i++)
		{
			InputScriptCommand cmd = parsed.script.commands[i];
			if (cmd.kind == InputScriptCommandKind.MOUSE_MOVE_WIDGET)
			{
				if (cmd.name.compare_to("findbar.query") == 0) saw_findbar_query = true;
				if (cmd.name.compare_to("findbar.word") == 0) saw_findbar_word = true;
				if (cmd.name.compare_to("search.query") == 0) saw_search_query = true;
				if (cmd.name.compare_to("search.replace") == 0) saw_search_replace = true;
				if (cmd.name.compare_to("symbols.field") == 0) saw_symbols_field = true;
				if (cmd.name.compare_to("symbols.list") == 0) saw_symbols_click = true;
				if (cmd.name.compare_to("problems") == 0) saw_problems = true;
				if (cmd.name.compare_to("problems.list") == 0) saw_problems_click = true;
			}
		}
		assert(saw_findbar_query && saw_findbar_word && saw_search_query && saw_search_replace);
		assert(saw_symbols_field && saw_symbols_click && saw_problems && saw_problems_click);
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
		bool saw_mode      = false;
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
				if (cmd.name.compare_to("ai_mode") == 0) saw_mode = true;
			}
			if (cmd.kind == InputScriptCommandKind.ASSERT_CONTENT) saw_content = true;
		}
		assert(saw_overlay && saw_sessions && saw_proposals && saw_diff && saw_content && saw_slash && saw_chooser
			&& saw_context
			&& saw_model
			&& saw_mode);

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