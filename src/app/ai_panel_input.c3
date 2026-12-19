module yun;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::ai;
import yun::commands;
import yun::editor;
import yun::imports;
import yun::input;
import yun::language;
import yun::lsp;
import yun::project;
import yun::settings;
import yun::theme;
import yun::ui;

fn bool ai_panel_ctrl_down()
{
	return input::key_down(rl::RLKeyboardKey.LEFT_CONTROL) || input::key_down(rl::RLKeyboardKey.RIGHT_CONTROL);
}

fn bool ai_panel_shift_down()
{
	return input::key_down(rl::RLKeyboardKey.LEFT_SHIFT) || input::key_down(rl::RLKeyboardKey.RIGHT_SHIFT);
}

fn bool ai_panel_alt_down()
{
	return input::key_down(rl::RLKeyboardKey.LEFT_ALT) || input::key_down(rl::RLKeyboardKey.RIGHT_ALT);
}

fn bool ai_panel_super_down()
{
	return input::key_down(rl::RLKeyboardKey.LEFT_SUPER) || input::key_down(rl::RLKeyboardKey.RIGHT_SUPER);
}

fn void ai_panel_drain_chars()
{
	while (input::char_pressed() != 0)
	{
	}
}

fn void ai_panel_notify(App* app, String message)
{
	if (app && app.notifier) app.notifier.push(message);
}

fn void ai_panel_focus_proposal(ai::AiPanel* panel, int chosen)
{
	if (!panel || chosen < 0 || chosen >= (int)panel.proposals.len()) return;
	panel.selected_proposal = chosen;
	panel.selected_file = 0;
	panel.show_diff = true;
	panel.transcript_scroll = 0.0f;
	panel.transcript_pinned = true;
}

fn void ai_panel_open_latest_proposal(ai::AiPanel* panel)
{
	if (!panel || panel.proposals.len() == 0) return;
	int active_id              = -1;
	ai::AiPanelSession* active =  panel.active_session();
	if (active != null) active_id = active.id;
	bool use_active = false;
	if (active_id >= 0)
	{
		for (sz i = 0; i < panel.proposals.len(); i++)
		{
			ai::AiProposal* proposal = panel.proposals.get_ref(i);
			if (proposal.status == ai::AiProposalStatus.PENDING && proposal.session_id == active_id)
			{
				use_active = true;
				break;
			}
		}
	}
	int pending_count      =  0;
	int current_pending_at = -1;
	int last_pending       = -1;
	for (sz i = 0; i < panel.proposals.len(); i++)
	{
		ai::AiProposal* proposal = panel.proposals.get_ref(i);
		if (proposal.status != ai::AiProposalStatus.PENDING) continue;
		if (use_active && proposal.session_id != active_id) continue;
		if ((int)i == panel.selected_proposal) current_pending_at = pending_count;
		pending_count++;
		last_pending = (int)i;
	}
	int chosen = -1;
	if (pending_count > 0)
	{
		if (panel.show_diff && current_pending_at >= 0 && pending_count > 1)
		{
			int target = (current_pending_at + 1) % pending_count;
			int seen   = 0;
			for (sz i = 0; i < panel.proposals.len(); i++)
			{
				ai::AiProposal* proposal = panel.proposals.get_ref(i);
				if (proposal.status != ai::AiProposalStatus.PENDING) continue;
				if (use_active && proposal.session_id != active_id) continue;
				if (seen == target)
				{
					chosen = (int)i;
					break;
				}
				seen++;
			}
		}
		if (chosen < 0) chosen = last_pending;
	}
	else
	{
		if (active != null)
		{
			for (sz i = panel.proposals.len(); i > 0; i--)
			{
				if (panel.proposals.get(i - 1).session_id == active.id)
				{
					chosen = (int)(i - 1);
					break;
				}
			}
		}
		if (chosen < 0) chosen = (int)panel.proposals.len() - 1;
	}
	ai_panel_focus_proposal(panel, chosen);
}

fn void ai_panel_prompt_word_left(ai::AiPanel* panel)
{
	if (panel.caret == 0) return;
	usz pos = panel.caret;
	while (pos > 0)
	{
		char c = panel.prompt[pos - 1];
		if (c != ' ' && c != '\t' && c != '\n') break;
		pos--;
	}
	while (pos > 0)
	{
		char c = panel.prompt[pos - 1];
		if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_')
		{
			pos--;
		}
		else
		{
			break;
		}
	}
	if (pos == panel.caret) pos = panel.caret > 0 ? panel.caret - 1 : 0;
	panel.prompt_caret_to(pos, false);
}

fn void ai_panel_prompt_word_right(ai::AiPanel* panel)
{
	usz len = panel.prompt.len;
	if (panel.caret >= len) return;
	usz pos = panel.caret;
	while (pos < len)
	{
		char c = panel.prompt[pos];
		if (c == ' ' || c == '\t' || c == '\n') break;
		if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_')
		{
			pos++;
		}
		else
		{
			break;
		}
	}
	while (pos < len)
	{
		char c = panel.prompt[pos];
		if (c != ' ' && c != '\t' && c != '\n') break;
		pos++;
	}
	if (pos == panel.caret) pos = panel.caret < len ? panel.caret + 1 : len;
	panel.prompt_caret_to(pos, false);
}

fn bool ai_panel_prompt_move_vertical(ai::AiPanel* panel, bool down, bool select)
{
	String text    = panel.prompt;
	usz caret      = panel.caret;
	usz line_start = caret;
	while (line_start > 0 && text[line_start - 1] != '\n') line_start--;
	usz column = caret - line_start;
	if (!down)
	{
		if (line_start == 0) return false;
		usz prev_end   = line_start - 1;
		usz prev_start = prev_end;
		while (prev_start > 0 && text[prev_start - 1] != '\n') prev_start--;
		usz prev_len = prev_end - prev_start;
		usz target   = prev_start + math::min(column, prev_len);
		panel.prompt_caret_to(target, select);
		return true;
	}
	usz line_end = caret;
	while (line_end < text.len && text[line_end] != '\n') line_end++;
	if (line_end >= text.len) return false;
	usz next_start = line_end + 1;
	usz next_end   = next_start;
	while (next_end < text.len && text[next_end] != '\n') next_end++;
	usz target = next_start + math::min(column, next_end - next_start);
	panel.prompt_caret_to(target, select);
	return true;
}

fn bool ai_panel_prompt_on_first_line(ai::AiPanel* panel)
{
	for (usz i = 0; i < panel.caret && i < panel.prompt.len; i++)
	{
		if (panel.prompt[i] == '\n') return false;
	}
	return true;
}

fn bool ai_panel_prompt_on_last_line(ai::AiPanel* panel)
{
	for (usz i = panel.caret; i < panel.prompt.len; i++)
	{
		if (panel.prompt[i] == '\n') return false;
	}
	return true;
}

fn void ai_panel_copy_prompt(App* app, bool cut)
{
	ai::AiPanel* panel = app.ai_panel;
	String text        = "";
	if (panel.prompt_has_selection())
	{
		text = panel.prompt_selected_text(tmem);
	}
	else
	{
		text = panel.prompt;
	}
	if (text.len > 0)
	{
		@pool()
		{
			rl::set_clipboard_text(text.zstr_tcopy());
		};
	}
	if (cut)
	{
		if (panel.prompt_has_selection())
		{
			panel.prompt_replace_selection("");
		}
		else
		{
			panel.prompt_clear();
		}
	}
}

fn void ai_panel_paste_binding(App* app)
{
	ai::AiPanel* panel = app.ai_panel;
	ZString clip       = rl::get_clipboard_text();
	if (!clip) return;
	String text = clip.str_view();
	if (text.len > 0) panel.prompt_insert_text(text);
}

fn bool ai_panel_handle_diff_key(App* app, double now)
{
	ai::AiPanel* panel       = app.ai_panel;
	ai::AiProposal* proposal = panel.active_proposal();
	if (!proposal)
	{
		panel.show_diff = false;
		return false;
	}
	bool handled = false;
	if (ai_panel_ctrl_down() && ai_panel_shift_down() && input::key_pressed(rl::RLKeyboardKey.D))
	{
		ai_panel_open_latest_proposal(panel);
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		panel.show_diff = false;
		handled = true;
	}
	else if (input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
	{
		(void)ai_panel_apply_proposal(app, panel.selected_proposal, now);
		handled = true;
	}
	else if (input::key_pressed(rl::RLKeyboardKey.R))
	{
		(void)ai_panel_reject_proposal(app, panel.selected_proposal);
		handled = true;
	}
	else if (input::key_pressed(rl::RLKeyboardKey.U))
	{
		(void)ai_panel_undo_proposal(app, panel.selected_proposal, now);
		handled = true;
	}
	else if (input::key_pressed(rl::RLKeyboardKey.TAB) || input::key_pressed(rl::RLKeyboardKey.RIGHT))
	{
		if (proposal.files.len() > 0)
		{
			panel.selected_file = (panel.selected_file + 1) % (int)proposal.files.len();
		}
		handled = true;
	}
	else if (input::key_pressed(rl::RLKeyboardKey.LEFT))
	{
		if (proposal.files.len() > 0)
		{
			panel.selected_file = (panel.selected_file + (int)proposal.files.len() - 1) % (int)proposal.files.len();
		}
		handled = true;
	}
	else if (input::key_pressed(rl::RLKeyboardKey.UP) || input::key_pressed_repeat(rl::RLKeyboardKey.UP))
	{
		panel.transcript_scroll = math::max(0.0f, panel.transcript_scroll - 1.0f);
		handled = true;
	}
	else if (input::key_pressed(rl::RLKeyboardKey.DOWN) || input::key_pressed_repeat(rl::RLKeyboardKey.DOWN))
	{
		panel.transcript_scroll += 1.0f;
		handled = true;
	}
	ai_panel_drain_chars();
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
		panel.leave_focus();
		ai_panel_drain_chars();
		return true;
	}
	if (!enabled)
	{
		ai_panel_drain_chars();
		return false;
	}
	if (ctrl && input::key_pressed(rl::RLKeyboardKey.TAB))
	{
		panel.cycle_session(shift ? -1 : 1);
		ai_panel_drain_chars();
		return true;
	}
	if (ctrl && shift && input::key_pressed(rl::RLKeyboardKey.D) && panel.proposals.len() > 0)
	{
		ai_panel_open_latest_proposal(panel);
		ai_panel_drain_chars();
		return true;
	}
	if (ctrl && (input::key_pressed(
		rl::RLKeyboardKey.ONE
	) || input::key_pressed(rl::RLKeyboardKey.KP_1)) && panel.permissions.len() > 0)
	{
		(void)panel.respond_selected_permission(app.ai, ai::AiPermissionChoice.ALLOW_ONCE, (long)(now * 1000.0));
		ai_panel_drain_chars();
		return true;
	}
	if (ctrl && (input::key_pressed(
		rl::RLKeyboardKey.TWO
	) || input::key_pressed(rl::RLKeyboardKey.KP_2)) && panel.permissions.len() > 0)
	{
		(void)panel.respond_selected_permission(app.ai, ai::AiPermissionChoice.ALLOW_SESSION, (long)(now * 1000.0));
		ai_panel_drain_chars();
		return true;
	}
	if (ctrl && (input::key_pressed(
		rl::RLKeyboardKey.THREE
	) || input::key_pressed(rl::RLKeyboardKey.KP_3)) && panel.permissions.len() > 0)
	{
		(void)panel.respond_selected_permission(app.ai, ai::AiPermissionChoice.DENY, (long)(now * 1000.0));
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
	{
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
		ai_panel_paste_binding(app);
		ai_panel_drain_chars();
		return true;
	}
	if (shift && input::key_pressed(rl::RLKeyboardKey.INSERT))
	{
		ai_panel_paste_binding(app);
		ai_panel_drain_chars();
		return true;
	}
	if (ctrl && input::key_pressed(rl::RLKeyboardKey.C))
	{
		ai_panel_copy_prompt(app, false);
		ai_panel_drain_chars();
		return true;
	}
	if (ctrl && input::key_pressed(rl::RLKeyboardKey.X))
	{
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
		panel.prompt_backspace();
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.DELETE) || input::key_pressed_repeat(rl::RLKeyboardKey.DELETE))
	{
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
		panel.prompt_move_home(shift);
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.END))
	{
		panel.prompt_move_end(shift);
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
		if (inserted) return true;
	}
	return false;
}

fn bool ai_panel_handle_keyboard(App* app, double now)
{
	ai::AiPanel* panel = app.ai_panel;
	bool enabled       = app.ai != null && app.ai.enabled();
	if (panel.show_diff && panel.active_proposal() == null) panel.show_diff = false;
	if (panel.show_diff && panel.active_proposal() != null)
	{
		if (!enabled)
		{
			panel.show_diff = false;
			return false;
		}
		(void)ai_panel_handle_diff_key(app, now);
		return true;
	}
	return ai_panel_handle_prompt_key(app, now);
}

fn bool ai_panel_handle_mouse(App* app, double now)
{
	if (!app || !app.ai_panel || !app.ai_panel.visible) return false;
	ai::AiPanel* panel   = app.ai_panel;
	AiPanelLayout layout = ai_panel_layout(app);
	RLFont font          = ui::font();
	RLVector2 mouse      = input::mouse_position();
	bool inside_panel    = ui::pointer_in(layout.panel, mouse);
	bool handled         = false;
	if (panel.prompt_drag)
	{
		if (input::mouse_button_down(rl::RLMouseButton.LEFT))
		{
			if (ui::pointer_in(layout.input, mouse))
			{
				usz offset = ai_panel_prompt_offset_at(app, &layout, font, mouse);
				panel.prompt_caret_to(offset, true);
				handled = true;
			}
		}
		else
		{
			panel.prompt_drag = false;
		}
	}
	if (!inside_panel)
	{
		if (input::mouse_button_pressed(rl::RLMouseButton.LEFT) && panel.focused)
		{
			panel.leave_focus();
			return false;
		}
		return false;
	}
	bool enabled = app.ai != null && app.ai.enabled();
	float wheel  = input::mouse_wheel_move();
	if (wheel != 0.0f)
	{
		if (ui::pointer_in(layout.tabs, mouse))
		{
			panel.cycle_session(wheel > 0.0f ? -1 : 1);
		}
		else
		{
			panel.transcript_scroll = math::max(0.0f, panel.transcript_scroll - wheel * 3.0f);
			if (wheel > 0.0f) panel.transcript_pinned = false;
		}
		handled = true;
	}
	if (!input::mouse_button_pressed(rl::RLMouseButton.LEFT)) return handled;
	ai::AiPanelSession* session = panel.active_session();
	if (ui::pointer_in(layout.close_button, mouse))
	{
		panel.close();
		return true;
	}
	if (ui::pointer_in(layout.new_button, mouse))
	{
		if (enabled) ai_panel_command_new_session(app, now);
		return true;
	}
	if (ui::pointer_in(layout.diff_button, mouse))
	{
		if (enabled && panel.proposals.len() > 0) ai_panel_open_latest_proposal(panel);
		return true;
	}
	if (session != null && enabled)
	{
		if (ui::pointer_in(layout.mode_button, mouse))
		{
			session.mode = session.mode == ai::AiPanelMode.AGENT ? ai::AiPanelMode.MODEL : ai::AiPanelMode.AGENT;
			ai_panel_drain_chars();
			return true;
		}
		if (ui::pointer_in(layout.selector_a, mouse))
		{
			ai_panel_cycle_selector(app, 0, now);
			return true;
		}
		if (session.mode == ai::AiPanelMode.MODEL && ui::pointer_in(layout.selector_b, mouse))
		{
			ai_panel_cycle_selector(app, 1, now);
			return true;
		}
	}
	int tab_count = (int)panel.sessions.len();
	ai_panel_tabs_update_scroll(panel, &layout);
	int tab_visible = ai_panel_tab_visible_count(layout.tabs, layout.tab_new, tab_count);
	for (int i = panel.tabs_scroll; i < tab_count && i < panel.tabs_scroll + tab_visible; i++)
	{
		Rect tab = ai_panel_tab_rect(layout.tabs, layout.tab_new, i, tab_count, panel.tabs_scroll);
		if (tab.width <= 0.0f) break;
		if (ui::pointer_in(tab, mouse))
		{
			panel.select_session(i);
			return true;
		}
	}
	if (ui::pointer_in(layout.tab_new, mouse))
	{
		if (enabled) ai_panel_command_new_session(app, now);
		return true;
	}
	if (session != null && enabled)
	{
		for (int i = 0; i < (int)session.chips.len(); i++)
		{
			Rect chip = ai_panel_chip_rect(layout.chips, font, session, i);
			if (chip.x >= layout.chips.x + layout.chips.width) break;
			if (ui::pointer_in(chip, mouse))
			{
				panel.remove_chip(session, i);
				return true;
			}
		}
		for (int i = 0; i < 4; i++)
		{
			Rect add = ai_panel_chip_add_rect(layout.chips, i);
			if (!ui::pointer_in(add, mouse)) continue;
			if (i == 0)
			{
				ai_panel_chip_add_file(app);
			}
			else if (i == 1)
			{
				ai_panel_chip_add_selection(app);
			}
			else if (i == 2)
			{
				ai_panel_chip_add_diagnostics(app);
			}
			else
			{
				ai_panel_chip_add_open(app);
			}
			return true;
		}
	}
	if (enabled && panel.permissions.len() > 0)
	{
		if (ui::pointer_in(layout.perm_allow_once, mouse))
		{
			(void)panel.respond_selected_permission(app.ai, ai::AiPermissionChoice.ALLOW_ONCE, (long)(now * 1000.0));
			return true;
		}
		if (ui::pointer_in(layout.perm_allow_session, mouse))
		{
			(void)panel.respond_selected_permission(app.ai, ai::AiPermissionChoice.ALLOW_SESSION, (long)(now * 1000.0));
			return true;
		}
		if (ui::pointer_in(layout.perm_deny, mouse))
		{
			(void)panel.respond_selected_permission(app.ai, ai::AiPermissionChoice.DENY, (long)(now * 1000.0));
			return true;
		}
	}
	if (enabled && panel.show_diff && panel.active_proposal() != null)
	{
		ai::AiProposal* proposal = panel.active_proposal();
		int file_count           = (int)proposal.files.len();
		for (int i = 0; i < file_count; i++)
		{
			Rect tab = ai_panel_diff_file_rect(layout.diff, i, file_count);
			if (tab.x + tab.width > layout.diff.x + layout.diff.width) break;
			if (ui::pointer_in(tab, mouse))
			{
				panel.selected_file = i;
				panel.transcript_scroll = 0.0f;
				return true;
			}
		}
		if (ui::pointer_in(layout.diff_apply, mouse))
		{
			if (proposal.status == ai::AiProposalStatus.PENDING)
			{
				(void)ai_panel_apply_proposal(app, panel.selected_proposal, now);
			}
			return true;
		}
		if (ui::pointer_in(layout.diff_reject, mouse))
		{
			if (proposal.status == ai::AiProposalStatus.PENDING)
			{
				(void)ai_panel_reject_proposal(app, panel.selected_proposal);
			}
			return true;
		}
		if (ui::pointer_in(layout.diff_undo, mouse))
		{
			if (proposal.status == ai::AiProposalStatus.APPLIED)
			{
				(void)ai_panel_undo_proposal(app, panel.selected_proposal, now);
			}
			return true;
		}
		if (ui::pointer_in(layout.diff_close, mouse))
		{
			panel.show_diff = false;
			return true;
		}
		return true;
	}
	if (!enabled) return true;
	if (ui::pointer_in(layout.input, mouse))
	{
		usz offset = ai_panel_prompt_offset_at(app, &layout, font, mouse);
		panel.prompt_caret_to(offset, ai_panel_shift_down());
		panel.prompt_drag = true;
		return true;
	}
	if (ui::pointer_in(layout.send_button, mouse))
	{
		(void)ai_panel_send_input(app, now);
		return true;
	}
	if (ui::pointer_in(layout.stop_button, mouse))
	{
		if (session != null)
		{
			(void)panel.cancel_active(app.ai, (long)(now * 1000.0));
		}
		return true;
	}
	if (ui::pointer_in(layout.retry_button, mouse))
	{
		(void)ai_panel_retry_last(app, now);
		return true;
	}
	return true;
}

fn void ai_panel_update_dock(App* app, double now)
{
	if (!app || !app.ai_panel) return;
	ai::AiPanel* panel = app.ai_panel;
	panel.consumed = false;
	if (!panel.visible) return;
	RLVector2 mouse = input::mouse_position();
	if (!ai_panel_contains_screen(app, mouse)) return;
	bool pressed = input::mouse_button_pressed(rl::RLMouseButton.LEFT);
	float wheel  = input::mouse_wheel_move();
	if (pressed)
	{
		panel.focused = true;
		panel.consumed = true;
		(void)ai_panel_handle_mouse(app, now);
	}
	else if (wheel != 0.0f)
	{
		AiPanelLayout layout = ai_panel_layout(app);
		if (ui::pointer_in(layout.panel, mouse))
		{
			panel.transcript_scroll = math::max(0.0f, panel.transcript_scroll - wheel * 3.0f);
			if (wheel > 0.0f) panel.transcript_pinned = false;
			panel.consumed = true;
		}
	}
}

fn void ai_panel_update_focused_keyboard(App* app, double now)
{
	if (!app || !app.ai_panel) return;
	ai::AiPanel* panel = app.ai_panel;
	panel.consumed = false;
	if (!panel.visible || !panel.focused) return;
	panel.consumed = ai_panel_handle_keyboard(app, now);
}

fn void ai_panel_update_focused(App* app, double now)
{
	if (!app || !app.ai_panel) return;
	ai::AiPanel* panel = app.ai_panel;
	panel.consumed = false;
	if (!panel.visible || !panel.focused) return;
	if (ai_panel_handle_mouse(app, now)) panel.consumed = true;
	if (!panel.visible || !panel.focused) return;
	if (ai_panel_handle_keyboard(app, now)) panel.consumed = true;
}