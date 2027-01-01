module yun;

import raylib6::rl;
import std::math;
import yun::ai;
import yun::input;
import yun::ui;

fn void ai_panel_prompt_word_left(ai::AiPanel* panel)
{
	if (panel.caret == 0) return;
	usz pos = ui::text_word_left(panel.prompt, panel.caret);
	if (pos == panel.caret) pos = ui::text_utf8_prev(panel.prompt, panel.caret);
	panel.prompt_caret_to(pos, false);
}

fn void ai_panel_prompt_word_right(ai::AiPanel* panel)
{
	usz len = panel.prompt.len;
	if (panel.caret >= len) return;
	usz pos = ui::text_word_right(panel.prompt, panel.caret);
	if (pos == panel.caret) pos = ui::text_utf8_next(panel.prompt, panel.caret);
	panel.prompt_caret_to(pos, false);
}

fn usz ai_panel_prompt_column_offset(String text, usz start, usz end, usz column)
{
	usz pos = start;
	usz col = 0;
	while (pos < end && col < column)
	{
		pos = ui::text_utf8_next(text, pos);
		col++;
	}
	return pos > end ? end : pos;
}

fn bool ai_panel_prompt_move_vertical(ai::AiPanel* panel, bool down, bool select)
{
	String text    = panel.prompt;
	usz caret      = panel.caret;
	usz line_start = ui::text_line_start(text, caret);
	usz column     = ui::text_utf8_count(text[line_start:caret - line_start]);
	if (!down)
	{
		if (line_start == 0) return false;
		usz prev_end   = line_start - 1;
		usz prev_start = ui::text_line_start(text, prev_end);
		usz target     = ai_panel_prompt_column_offset(text, prev_start, prev_end, column);
		panel.prompt_caret_to(target, select);
		return true;
	}
	usz line_end = ui::text_line_end(text, caret);
	if (line_end >= text.len) return false;
	usz next_start = line_end + 1;
	usz next_end   = ui::text_line_end(text, next_start);
	usz target     = ai_panel_prompt_column_offset(text, next_start, next_end, column);
	panel.prompt_caret_to(target, select);
	return true;
}

fn bool ai_panel_prompt_on_first_line(ai::AiPanel* panel)
{
	return ui::text_line_start(panel.prompt, panel.caret) == 0;
}

fn bool ai_panel_prompt_on_last_line(ai::AiPanel* panel)
{
	return ui::text_line_end(panel.prompt, panel.caret) >= panel.prompt.len;
}

fn bool ai_panel_handle_rename_key(App* app, double now)
{
	(void)now;
	ai::AiPanel* panel = app.ai_panel;
	if (!panel.renaming) return false;
	if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		panel.cancel_rename();
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
	{
		(void)panel.commit_rename_session();
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.BACKSPACE) || input::key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
	{
		ai::ai_panel_rename_backspace(panel, panel.allocator);
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.DELETE) || input::key_pressed_repeat(rl::RLKeyboardKey.DELETE))
	{
		ai::ai_panel_rename_delete(panel, panel.allocator);
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.LEFT) || input::key_pressed_repeat(rl::RLKeyboardKey.LEFT))
	{
		ai::ai_panel_rename_move(panel, -1);
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.RIGHT) || input::key_pressed_repeat(rl::RLKeyboardKey.RIGHT))
	{
		ai::ai_panel_rename_move(panel, 1);
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.HOME))
	{
		panel.rename_caret = 0;
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.END))
	{
		panel.rename_caret = panel.rename_text.len;
		ai_panel_drain_chars();
		return true;
	}
	bool ctrl  = ai_panel_ctrl_down();
	bool alt   = ai_panel_alt_down();
	bool super = ai_panel_super_down();
	if (!ctrl && !alt && !super)
	{
		int codepoint = input::char_pressed();
		bool inserted = false;
		while (codepoint != 0)
		{
			if (codepoint >= 32 && codepoint != 127)
			{
				char[4] encoded;
				int count = ui::encode_utf8(codepoint, &encoded[0]);
				if (count > 0)
				{
					ai::ai_panel_rename_insert_text(panel, panel.allocator, (String)encoded[0:count]);
					inserted = true;
				}
			}
			codepoint = input::char_pressed();
		}
		if (inserted) return true;
	}
	else
	{
		ai_panel_drain_chars();
	}
	return true;
}

fn bool ai_panel_handle_prompt_key(App* app, double now)
{
	ai::AiPanel* panel = app.ai_panel;
	bool ctrl          = ai_panel_ctrl_down();
	bool shift         = ai_panel_shift_down();
	bool alt           = ai_panel_alt_down();
	bool super         = ai_panel_super_down();
	bool enabled       = app.ai && app.ai.enabled();
	if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		if (panel.transcript_has_selection || panel.transcript_selecting || panel.transcript_text_focused)
		{
			panel.clear_transcript_selection();
			ai_panel_drain_chars();
			return true;
		}
		int slash_count = 0;
		usz slash_start = 0;
		usz slash_end   = 0;
		if (ai_panel_slash_visible(
			app,
			panel,
			panel.active_session(),
			panel.prompt,
			panel.caret,
			&slash_count,
			&slash_start,
			&slash_end
		))
		{
			panel.slash_dismissed = true;
			panel.slash_dismissed_start = slash_start;
			panel.slash_selected = 0;
			panel.slash_scroll = 0;
			panel.slash_wheel_accum = 0.0f;
			ai_panel_drain_chars();
			return true;
		}
		panel.leave_focus();
		ai_panel_drain_chars();
		return true;
	}
	if (ctrl && input::key_pressed(
		rl::RLKeyboardKey.C
	) && !panel.prompt_has_selection() && panel.transcript_has_selection)
	{
		(void)ai_panel_copy_transcript_selection(app);
		ai_panel_drain_chars();
		return true;
	}
	if (ctrl && shift && input::key_pressed(rl::RLKeyboardKey.R))
	{
		panel.transcript_text_focused = false;
		panel.toggle_activity_expanded(panel.active_session());
		ai_panel_drain_chars();
		return true;
	}
	if (!enabled)
	{
		panel.transcript_text_focused = false;
		ai_panel_drain_chars();
		return false;
	}
	if (ai_panel_transcript_handle_keyboard(app))
	{
		ai_panel_drain_chars();
		return true;
	}
	int slash_count = 0;
	usz slash_start = 0;
	usz slash_end   = 0;
	bool slash_open = ai_panel_slash_visible(
		app,
		panel,
		panel.active_session(),
		panel.prompt,
		panel.caret,
		&slash_count,
		&slash_start,
		&slash_end
	);
	if (slash_open && !ctrl && input::key_pressed(rl::RLKeyboardKey.UP))
	{
		panel.transcript_text_focused = false;
		panel.slash_selected--;
		if (panel.slash_selected < 0) panel.slash_selected = slash_count - 1;
		ai_panel_slash_sync_scroll(panel, slash_count);
		ai_panel_drain_chars();
		return true;
	}
	if (slash_open && !ctrl && input::key_pressed(rl::RLKeyboardKey.DOWN))
	{
		panel.transcript_text_focused = false;
		panel.slash_selected++;
		if (panel.slash_selected >= slash_count) panel.slash_selected = 0;
		ai_panel_slash_sync_scroll(panel, slash_count);
		ai_panel_drain_chars();
		return true;
	}
	if (slash_open && (input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER)))
	{
		panel.transcript_text_focused = false;
		(void)ai_panel_slash_activate(app, false, now);
		ai_panel_drain_chars();
		return true;
	}
	if (shift && !ctrl && input::key_pressed(rl::RLKeyboardKey.TAB))
	{
		panel.transcript_text_focused = false;
		(void)ai_panel_cycle_mode(app, now);
		ai_panel_drain_chars();
		return true;
	}
	if (slash_open && !ctrl && input::key_pressed(rl::RLKeyboardKey.TAB))
	{
		panel.transcript_text_focused = false;
		(void)ai_panel_slash_activate(app, true, now);
		ai_panel_drain_chars();
		return true;
	}
	if (ctrl && input::key_pressed(rl::RLKeyboardKey.TAB))
	{
		panel.transcript_text_focused = false;
		panel.cycle_session(shift ? -1 : 1);
		ai_panel_drain_chars();
		return true;
	}
	if (ctrl && shift && input::key_pressed(rl::RLKeyboardKey.D) && panel.proposals.len() > 0)
	{
		panel.transcript_text_focused = false;
		ai_panel_open_latest_proposal(panel);
		ai_panel_drain_chars();
		return true;
	}
	if (ctrl && (input::key_pressed(
		rl::RLKeyboardKey.ONE
	) || input::key_pressed(rl::RLKeyboardKey.KP_1)) && panel.permissions.len() > 0)
	{
		panel.transcript_text_focused = false;
		(void)panel.respond_selected_permission(app.ai, ai::AiPermissionChoice.ALLOW_ONCE, (long)(now * 1000.0));
		ai_panel_drain_chars();
		return true;
	}
	if (ctrl && (input::key_pressed(
		rl::RLKeyboardKey.TWO
	) || input::key_pressed(rl::RLKeyboardKey.KP_2)) && panel.permissions.len() > 0)
	{
		panel.transcript_text_focused = false;
		(void)panel.respond_selected_permission(app.ai, ai::AiPermissionChoice.ALLOW_SESSION, (long)(now * 1000.0));
		ai_panel_drain_chars();
		return true;
	}
	if (ctrl && (input::key_pressed(
		rl::RLKeyboardKey.THREE
	) || input::key_pressed(rl::RLKeyboardKey.KP_3)) && panel.permissions.len() > 0)
	{
		panel.transcript_text_focused = false;
		(void)panel.respond_selected_permission(app.ai, ai::AiPermissionChoice.DENY, (long)(now * 1000.0));
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
	{
		panel.transcript_text_focused = false;
		if (shift)
		{
			panel.prompt_insert_text("\n");
		}
		else if (ctrl || !alt)
		{
			(void)ai_panel_send_input(app, now);
		}
		ai_panel_drain_chars();
		return true;
	}
	if (ctrl && input::key_pressed(rl::RLKeyboardKey.V))
	{
		panel.transcript_text_focused = false;
		ai_panel_paste_binding(app);
		ai_panel_drain_chars();
		return true;
	}
	if (shift && input::key_pressed(rl::RLKeyboardKey.INSERT))
	{
		panel.transcript_text_focused = false;
		ai_panel_paste_binding(app);
		ai_panel_drain_chars();
		return true;
	}
	if (ctrl && input::key_pressed(rl::RLKeyboardKey.C))
	{
		if (panel.prompt_has_selection())
		{
			ai_panel_copy_prompt(app, false);
		}
		else if (!ai_panel_copy_transcript_selection(app))
		{
			ai_panel_copy_prompt(app, false);
		}
		ai_panel_drain_chars();
		return true;
	}
	if (ctrl && input::key_pressed(rl::RLKeyboardKey.X))
	{
		panel.transcript_text_focused = false;
		ai_panel_copy_prompt(app, true);
		ai_panel_drain_chars();
		return true;
	}
	if (ctrl && input::key_pressed(rl::RLKeyboardKey.A))
	{
		panel.prompt_select_all();
		ai_panel_drain_chars();
		return true;
	}
	if (ctrl && (input::key_pressed(rl::RLKeyboardKey.Z) || input::key_pressed(rl::RLKeyboardKey.Y)))
	{
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.BACKSPACE) || input::key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
	{
		panel.transcript_text_focused = false;
		panel.prompt_backspace();
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.DELETE) || input::key_pressed_repeat(rl::RLKeyboardKey.DELETE))
	{
		panel.transcript_text_focused = false;
		panel.prompt_delete();
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.LEFT) || input::key_pressed_repeat(rl::RLKeyboardKey.LEFT))
	{
		if (ctrl)
		{
			ai_panel_prompt_word_left(panel);
		}
		else
		{
			panel.prompt_move_left(shift);
		}
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.RIGHT) || input::key_pressed_repeat(rl::RLKeyboardKey.RIGHT))
	{
		if (ctrl)
		{
			ai_panel_prompt_word_right(panel);
		}
		else
		{
			panel.prompt_move_right(shift);
		}
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.HOME))
	{
		panel.prompt_caret_to(ui::text_line_start(panel.prompt, panel.caret), shift);
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.END))
	{
		panel.prompt_caret_to(ui::text_line_end(panel.prompt, panel.caret), shift);
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.UP) || input::key_pressed_repeat(rl::RLKeyboardKey.UP))
	{
		bool handled = false;
		if (ctrl || ai_panel_prompt_on_first_line(panel))
		{
			handled = panel.prompt_history_previous();
		}
		if (!handled) handled = ai_panel_prompt_move_vertical(panel, false, shift);
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.DOWN) || input::key_pressed_repeat(rl::RLKeyboardKey.DOWN))
	{
		bool handled = false;
		if (ctrl || ai_panel_prompt_on_last_line(panel))
		{
			handled = panel.prompt_history_next();
		}
		if (!handled) handled = ai_panel_prompt_move_vertical(panel, true, shift);
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.TAB))
	{
		panel.transcript_text_focused = false;
		panel.prompt_insert_text("\t");
		ai_panel_drain_chars();
		return true;
	}
	if (!ctrl && !alt && !super)
	{
		bool inserted = false;
		int codepoint = input::char_pressed();
		while (codepoint != 0)
		{
			panel.prompt_insert_codepoint(codepoint);
			inserted = true;
			codepoint = input::char_pressed();
		}
		if (inserted)
		{
			panel.transcript_text_focused = false;
			return true;
		}
	}
	return false;
}