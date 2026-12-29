module yun;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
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

fn void ai_panel_clipboard_store(ai::AiPanel* panel, String text)
{
	if (!panel || text.len == 0) return;
	panel.clipboard_set(text);
	if (rl::is_window_ready())
	{
		@pool()
		{
			rl::set_clipboard_text(panel.clipboard.zstr_tcopy());
		};
	}
}

fn String ai_panel_clipboard_read(Allocator allocator, ai::AiPanel* panel)
{
	if (panel && rl::is_window_ready())
	{
		ZString clip = rl::get_clipboard_text();
		if (clip)
		{
			String view = clip.str_view();
			if (view.len > 0) return view.copy(allocator);
		}
	}
	if (panel && panel.clipboard.len > 0) return panel.clipboard.copy(allocator);
	return "";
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
		ai_panel_clipboard_store(panel, text);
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
	String text        = ai_panel_clipboard_read(tmem, panel);
	if (text.len > 0) panel.prompt_insert_text(text);
}

fn void ai_panel_open_context_menu(App* app, ai::AiPanelMenuTarget target, int session_index, float x, float y)
{
	if (!app || !app.ai_panel) return;
	ai::AiPanel* panel = app.ai_panel;
	if (panel.renaming) (void)panel.commit_rename_session();
	panel.chooser_open = false;
	panel.chooser_kind = ai::AiPanelChooserKind.NONE;
	panel.context_menu_target = target;
	panel.context_menu_session_index = session_index;
	panel.context_menu_x = x;
	panel.context_menu_y = y;
	panel.context_menu_open = true;
	AiPanelMenuSpec spec = ai_panel_context_menu_spec(app, panel);
	panel.context_menu_selected = ai_panel_menu_first_enabled(&spec, 0);
}

fn bool ai_panel_context_menu_activate(App* app, int index, double now)
{
	if (!app || !app.ai_panel) return false;
	ai::AiPanel* panel   = app.ai_panel;
	AiPanelMenuSpec spec = ai_panel_context_menu_spec(app, panel);
	if (index < 0 || index >= spec.count || !spec.enabled[index]) return false;
	ai::AiPanelMenuTarget target = panel.context_menu_target;
	int session_index            = panel.context_menu_session_index;
	if (session_index < 0 || session_index >= (int)panel.sessions.len())
	{
		session_index = panel.selected_session;
	}
	panel.context_menu_open = false;
	panel.context_menu_target = ai::AiPanelMenuTarget.NONE;
	panel.context_menu_selected = 0;
	switch (target)
	{
		case ai::AiPanelMenuTarget.SESSION:
			switch (index)
			{
				case 0:
					ai_panel_command_new_session(app, now);
					return true;
				case 1:
					if (panel.session_at(session_index) != null) panel.begin_rename_session(session_index);
					return true;
				case 2:
					return panel.delete_session(session_index, app.ai, (long)(now * 1000.0));
				case 3:
					panel.clear_transcript_session(session_index);
					return true;
				case 4:
					panel.close();
					focus_layout_sync(app);
					return true;
				default:
					return false;
			}
		case ai::AiPanelMenuTarget.TRANSCRIPT:
			ai::AiPanelSession* session = panel.session_at(session_index);
			switch (index)
			{
				case 0:
					{
						String text = panel.transcript_copy_text(tmem, false);
						if (text.len > 0) ai_panel_clipboard_store(panel, text);
						return true;
					}
				case 1:
					{
						String text = panel.transcript_copy_text(tmem, true);
						if (text.len > 0) ai_panel_clipboard_store(panel, text);
						return true;
					}
				case 2:
					return ai_panel_retry_last(app, now);
				case 3:
					if (session != null) return panel.cancel_active(app.ai, (long)(now * 1000.0));
					return false;
				case 4:
					panel.clear_transcript_session(session_index);
					return true;
				case 5:
					panel.transcript_scroll = 0.0f;
					panel.transcript_pinned = false;
					return true;
				case 6:
					panel.transcript_scroll = 0.0f;
					panel.transcript_pinned = true;
					return true;
				default:
					return false;
			}
		case ai::AiPanelMenuTarget.PROMPT:
			switch (index)
			{
				case 0:
					ai_panel_copy_prompt(app, true);
					return true;
				case 1:
					ai_panel_copy_prompt(app, false);
					return true;
				case 2:
					ai_panel_paste_binding(app);
					return true;
				case 3:
					panel.prompt_select_all();
					return true;
				case 4:
					panel.prompt_clear();
					return true;
				case 5:
					ai_panel_open_chooser(app, ai::AiPanelChooserKind.CONTEXT);
					return true;
				default:
					return false;
			}
		case ai::AiPanelMenuTarget.NONE:
			return false;
	}
}

fn bool ai_panel_handle_context_menu_key(App* app, double now)
{
	ai::AiPanel* panel = app.ai_panel;
	if (!panel.context_menu_open) return false;
	AiPanelMenuSpec spec = ai_panel_context_menu_spec(app, panel);
	if (input::key_pressed_repeat(rl::RLKeyboardKey.UP))
	{
		ai_panel_menu_move(panel, &spec, -1);
	}
	else if (input::key_pressed_repeat(rl::RLKeyboardKey.DOWN))
	{
		ai_panel_menu_move(panel, &spec, 1);
	}
	else if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		panel.context_menu_open = false;
		panel.context_menu_target = ai::AiPanelMenuTarget.NONE;
		panel.context_menu_selected = 0;
	}
	else if (input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
	{
		int chosen = panel.context_menu_selected;
		if (chosen >= 0 && chosen < spec.count && spec.enabled[chosen])
		{
			(void)ai_panel_context_menu_activate(app, chosen, now);
		}
	}
	ai_panel_drain_chars();
	return true;
}

fn void ai_panel_chooser_move(App* app, int delta)
{
	ai::AiPanel* panel          = app.ai_panel;
	ai::AiPanelSession* session = panel.session_at(panel.chooser_session_index);
	int count                   = ai_panel_chooser_count(app, panel, session, panel.chooser_kind);
	if (count <= 0) return;
	int next = panel.chooser_selected + delta;
	if (next < 0) next = count - 1;
	if (next >= count) next = 0;
	panel.chooser_selected = next;
	ai_panel_chooser_sync_scroll(panel, count);
}

fn bool ai_panel_handle_chooser_key(App* app, double now)
{
	ai::AiPanel* panel = app.ai_panel;
	if (!panel.chooser_open) return false;
	bool filterable = ai_panel_chooser_filterable(panel.chooser_kind);
	if (filterable)
	{
		bool changed = false;
		if (input::key_pressed(rl::RLKeyboardKey.BACKSPACE) || input::key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
		{
			if (panel.chooser_filter.len > 0)
			{
				ai::ai_panel_chooser_filter_backspace(panel, panel.allocator);
				changed = true;
			}
		}
		bool ctrl  = ai_panel_ctrl_down();
		bool alt   = ai_panel_alt_down();
		bool super = ai_panel_super_down();
		if (!ctrl && !alt && !super)
		{
			int codepoint = input::char_pressed();
			while (codepoint != 0)
			{
				if (codepoint >= 32 && codepoint != 127)
				{
					char[4] encoded;
					int count = ui::encode_utf8(codepoint, &encoded[0]);
					if (count > 0)
					{
						ai::ai_panel_chooser_filter_insert_text(panel, panel.allocator, (String)encoded[0:count]);
						changed = true;
					}
				}
				codepoint = input::char_pressed();
			}
		}
		if (changed)
		{
			panel.chooser_selected = 0;
			panel.chooser_scroll = 0;
			ai_panel_drain_chars();
			return true;
		}
	}
	if (input::key_pressed_repeat(rl::RLKeyboardKey.UP))
	{
		ai_panel_chooser_move(app, -1);
	}
	else if (input::key_pressed_repeat(rl::RLKeyboardKey.DOWN))
	{
		ai_panel_chooser_move(app, 1);
	}
	else if (input::key_pressed(rl::RLKeyboardKey.PAGE_UP))
	{
		int count = ai_panel_chooser_count(
			app,
			panel,
			panel.session_at(panel.chooser_session_index),
			panel.chooser_kind
		);
		ai_panel_chooser_move(app, -ai_panel_chooser_visible_rows(count));
	}
	else if (input::key_pressed(rl::RLKeyboardKey.PAGE_DOWN))
	{
		int count = ai_panel_chooser_count(
			app,
			panel,
			panel.session_at(panel.chooser_session_index),
			panel.chooser_kind
		);
		ai_panel_chooser_move(app, ai_panel_chooser_visible_rows(count));
	}
	else if (input::key_pressed(rl::RLKeyboardKey.HOME))
	{
		int count = ai_panel_chooser_count(
			app,
			panel,
			panel.session_at(panel.chooser_session_index),
			panel.chooser_kind
		);
		if (count > 0)
		{
			panel.chooser_selected = 0;
			ai_panel_chooser_sync_scroll(panel, count);
		}
	}
	else if (input::key_pressed(rl::RLKeyboardKey.END))
	{
		int count = ai_panel_chooser_count(
			app,
			panel,
			panel.session_at(panel.chooser_session_index),
			panel.chooser_kind
		);
		if (count > 0)
		{
			panel.chooser_selected = count - 1;
			ai_panel_chooser_sync_scroll(panel, count);
		}
	}
	else if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		panel.chooser_open = false;
		panel.chooser_kind = ai::AiPanelChooserKind.NONE;
		ai::ai_panel_chooser_filter_clear(panel, panel.allocator);
	}
	else if (input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
	{
		int chosen = panel.chooser_selected;
		(void)ai_panel_chooser_apply(app, chosen, now);
	}
	ai_panel_drain_chars();
	return true;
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

fn void ai_panel_help_command(App* app)
{
	if (!app || !app.ai_panel) return;
	ai::AiPanel* panel          = app.ai_panel;
	ai::AiPanelSession* session = ai_panel_ensure_session(app);
	if (!session)
	{
		if (app.notifier) app.notifier.push("AI is disabled; enable it in Settings > Integrations");
		return;
	}
	DString text;
	text.init(panel.allocator, 256);
	text.append_string("Slash commands:");
	for (int id = 0; id < AI_SLASH_BUILTIN_COUNT; id++)
	{
		(void)text.appendf(" /%s", ai_slash_builtin_name(id));
	}
	if (session.available_commands.commands.len() > 0)
	{
		text.append_string(" | ACP:");
		for (sz i = 0; i < session.available_commands.commands.len() && i < 32; i++)
		{
			String name = ai_panel_sanitize_line(tmem, session.available_commands.commands.get(i).name);
			(void)text.appendf(" /%s", name);
		}
	}
	String result = text.str_view().copy(panel.allocator);
	text.free();
	panel.add_status(panel.selected_session, result);
	result.free(panel.allocator);
}

fn void ai_panel_execute_builtin(App* app, int builtin_id, double now)
{
	if (!app || !app.ai_panel) return;
	ai::AiPanel* panel = app.ai_panel;
	switch ((AiSlashBuiltin)builtin_id)
	{
		case AiSlashBuiltin.NEW:
			ai_panel_command_new_session(app, now);
		case AiSlashBuiltin.CLEAR:
			panel.clear_transcript_session(panel.selected_session);
		case AiSlashBuiltin.MODEL:
			{
				ai::AiPanelSession* session = panel.active_session();
				if (session == null) session = ai_panel_ensure_session(app);
				if (session == null) return;
				ai_panel_open_chooser(
					app,
					session.mode == ai::AiPanelMode.AGENT
						? ai::AiPanelChooserKind.ACP_MODEL
						: ai::AiPanelChooserKind.MODEL
				);
			}
		case AiSlashBuiltin.MODE:
			{
				ai::AiPanelSession* session = panel.active_session();
				if (session == null) session = ai_panel_ensure_session(app);
				if (session == null) return;
				if (session.mode != ai::AiPanelMode.AGENT)
				{
					ai_panel_notify(app, "Session mode is only available in agent threads");
					return;
				}
				ai_panel_open_chooser(app, ai::AiPanelChooserKind.ACP_MODE);
			}
		case AiSlashBuiltin.VARIANT:
			{
				ai::AiPanelSession* session = panel.active_session();
				if (session == null) session = ai_panel_ensure_session(app);
				if (session == null) return;
				if (session.mode != ai::AiPanelMode.AGENT)
				{
					ai_panel_notify(app, "Effort/variant is only available in agent threads");
					return;
				}
				ai_panel_open_chooser(app, ai::AiPanelChooserKind.ACP_VARIANT);
			}
		case AiSlashBuiltin.AGENT:
			{
				ai::AiPanelSession* session = panel.active_session();
				if (session == null) session = ai_panel_ensure_session(app);
				if (session == null) return;
				if (session.mode != ai::AiPanelMode.AGENT)
				{
					ai_panel_notify(app, "Agent selector is only available in agent threads");
					return;
				}
				ai_panel_open_chooser(app, ai::AiPanelChooserKind.AGENT);
			}
		case AiSlashBuiltin.RETRY:
			(void)ai_panel_retry_last(app, now);
		case AiSlashBuiltin.STOP:
			{
				ai::AiPanelSession* session = panel.active_session();
				if (session != null) (void)panel.cancel_active(app.ai, (long)(now * 1000.0));
			}
		case AiSlashBuiltin.DIFF:
			if (panel.proposals.len() > 0)
			{
				ai_panel_open_latest_proposal(panel);
			}
			else
			{
				ai_panel_notify(app, "No diff preview available");
			}
		case AiSlashBuiltin.CONTEXT:
			ai_panel_open_chooser(app, ai::AiPanelChooserKind.CONTEXT);
		case AiSlashBuiltin.HELP:
			ai_panel_help_command(app);
	}
}

fn bool ai_panel_slash_activate(App* app, bool accept_only, double now)
{
	if (!app || !app.ai_panel) return false;
	ai::AiPanel* panel          = app.ai_panel;
	ai::AiPanelSession* session = panel.active_session();
	usz token_start             = 0;
	usz token_end               = 0;
	if (!ai_slash_token_bounds(panel.prompt, panel.caret, &token_start, &token_end)) return false;
	AiSlashMatch[AI_PANEL_SLASH_MAX_MATCHES] matches;
	int count = ai_panel_slash_matches(
		app,
		panel,
		session,
		panel.prompt,
		panel.caret,
		&matches[0],
		AI_PANEL_SLASH_MAX_MATCHES
	);
	if (count <= 0) return false;
	if (panel.slash_selected < 0) panel.slash_selected = 0;
	if (panel.slash_selected >= count) panel.slash_selected = count - 1;
	AiSlashMatch match = matches[panel.slash_selected];
	if (match.builtin)
	{
		if (accept_only)
		{
			String replacement = string::format(tmem, "/%s", match.name);
			panel.prompt_replace_range(token_start, token_end, replacement);
			panel.slash_dismissed = true;
			panel.slash_dismissed_start = token_start;
			return true;
		}
		panel.prompt_replace_range(token_start, token_end, "");
		panel.slash_dismissed = false;
		panel.slash_selected = 0;
		ai_panel_execute_builtin(app, match.builtin_id, now);
		return true;
	}
	String name   = ai_panel_sanitize_line(tmem, match.name);
	bool has_args = false;
	for (usz i = token_end; i < panel.prompt.len; i++)
	{
		if (!ai::ai_char_is_space(panel.prompt[i]))
		{
			has_args = true;
			break;
		}
	}
	bool needs_input = match.input_hint.len > 0;
	if (accept_only || (needs_input && !has_args))
	{
		String replacement = accept_only
			? (needs_input ? string::format(tmem, "/%s ", name) : string::format(tmem, "/%s", name))
			: string::format(tmem, "/%s ", name);
		panel.prompt_replace_range(token_start, token_end, replacement);
		panel.slash_dismissed = true;
		panel.slash_dismissed_start = token_start;
		return true;
	}
	String replacement = string::format(tmem, "/%s", name);
	panel.prompt_replace_range(token_start, token_end, replacement);
	panel.slash_dismissed = false;
	panel.slash_selected = 0;
	(void)ai_panel_send_input(app, now);
	return true;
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
		panel.transcript_scroll = math::max(0.0f, panel.transcript_scroll - ai_panel_scroll_step());
		handled = true;
	}
	else if (input::key_pressed(rl::RLKeyboardKey.DOWN) || input::key_pressed_repeat(rl::RLKeyboardKey.DOWN))
	{
		panel.transcript_scroll += ai_panel_scroll_step();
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
			ai_panel_drain_chars();
			return true;
		}
		panel.leave_focus();
		ai_panel_drain_chars();
		return true;
	}
	if (!enabled)
	{
		ai_panel_drain_chars();
		return false;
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
		panel.slash_selected--;
		if (panel.slash_selected < 0) panel.slash_selected = slash_count - 1;
		ai_panel_drain_chars();
		return true;
	}
	if (slash_open && !ctrl && input::key_pressed(rl::RLKeyboardKey.DOWN))
	{
		panel.slash_selected++;
		if (panel.slash_selected >= slash_count) panel.slash_selected = 0;
		ai_panel_drain_chars();
		return true;
	}
	if (slash_open && (input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER)))
	{
		(void)ai_panel_slash_activate(app, false, now);
		ai_panel_drain_chars();
		return true;
	}
	if (slash_open && !ctrl && input::key_pressed(rl::RLKeyboardKey.TAB))
	{
		(void)ai_panel_slash_activate(app, true, now);
		ai_panel_drain_chars();
		return true;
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
	if (panel.renaming) return ai_panel_handle_rename_key(app, now);
	if (panel.chooser_open) return ai_panel_handle_chooser_key(app, now);
	if (panel.context_menu_open) return ai_panel_handle_context_menu_key(app, now);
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

fn bool ai_panel_handle_chooser_mouse(App* app, AiPanelLayout* layout, RLVector2 mouse, double now)
{
	ai::AiPanel* panel          = app.ai_panel;
	ai::AiPanelSession* session = panel.session_at(panel.chooser_session_index);
	ai::AiPanelChooserKind kind = panel.chooser_kind;
	int count                   = ai_panel_chooser_count(app, panel, session, kind);
	bool filterable             = ai_panel_chooser_filterable(kind);
	if (count <= 0 && !filterable)
	{
		panel.chooser_open = false;
		panel.chooser_kind = ai::AiPanelChooserKind.NONE;
		ai::ai_panel_chooser_filter_clear(panel, panel.allocator);
		return true;
	}
	ai_panel_chooser_sync_scroll(panel, count);
	Rect popup  = ai_panel_chooser_rect(app, layout, count);
	float wheel = input::mouse_wheel_move();
	if (wheel != 0.0f && ui::pointer_in(popup, mouse) && count > 0)
	{
		ai_panel_chooser_move(app, wheel > 0.0f ? -1 : 1);
		return true;
	}
	if (ui::pointer_in(popup, mouse))
	{
		if (count <= 0)
		{
			if (input::mouse_button_pressed(rl::RLMouseButton.LEFT)) return true;
			return false;
		}
		int visible = ai_panel_chooser_visible_rows(count);
		for (int i = 0; i < visible; i++)
		{
			int index = panel.chooser_scroll + i;
			if (index >= count) break;
			Rect row = ai_panel_chooser_row_rect(popup, i, kind);
			if (!ui::pointer_in(row, mouse)) continue;
			panel.chooser_selected = index;
			if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
			{
				(void)ai_panel_chooser_apply(app, index, now);
				return true;
			}
			return false;
		}
		if (input::mouse_button_pressed(rl::RLMouseButton.LEFT)) return true;
		return false;
	}
	if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
	{
		panel.chooser_open = false;
		panel.chooser_kind = ai::AiPanelChooserKind.NONE;
		ai::ai_panel_chooser_filter_clear(panel, panel.allocator);
		return true;
	}
	return false;
}

fn bool ai_panel_handle_context_menu_mouse(App* app, AiPanelLayout* layout, RLVector2 mouse, double now)
{
	ai::AiPanel* panel = app.ai_panel;
	AiPanelMenuSpec spec;
	Rect menu          = ai_panel_context_menu_rect(app, panel, layout, &spec);
	if (spec.count <= 0)
	{
		panel.context_menu_open = false;
		return true;
	}
	if (!ui::pointer_in(menu, mouse))
	{
		if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
		{
			panel.context_menu_open = false;
			panel.context_menu_target = ai::AiPanelMenuTarget.NONE;
			panel.context_menu_selected = 0;
			return true;
		}
		return false;
	}
	for (int i = 0; i < spec.count; i++)
	{
		Rect row = ai_panel_menu_row_rect(menu, i);
		if (!ui::pointer_in(row, mouse)) continue;
		if (spec.enabled[i]) panel.context_menu_selected = i;
		if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
		{
			if (spec.enabled[i]) (void)ai_panel_context_menu_activate(app, i, now);
			return true;
		}
		return false;
	}
	if (input::mouse_button_pressed(rl::RLMouseButton.LEFT)) return true;
	return false;
}

fn bool ai_panel_handle_slash_mouse(App* app, AiPanelLayout* layout, RLVector2 mouse, double now)
{
	ai::AiPanel* panel = app.ai_panel;
	if (!panel.focused) return false;
	ai::AiPanelSession* session = panel.active_session();
	int count                   = 0;
	usz start                   = 0;
	usz end                     = 0;
	if (!ai_panel_slash_visible(app, panel, session, panel.prompt, panel.caret, &count, &start, &end))
	{
		return false;
	}
	if (panel.slash_selected < 0) panel.slash_selected = 0;
	if (panel.slash_selected >= count) panel.slash_selected = count - 1;
	Rect popup = ai_panel_slash_popup_rect(layout, count);
	if (!ui::pointer_in(popup, mouse)) return false;
	int visible = count < AI_PANEL_SLASH_MAX_VISIBLE ? count : AI_PANEL_SLASH_MAX_VISIBLE;
	int first   = ai_panel_slash_first(panel.slash_selected, visible);
	for (int i = 0; i < visible; i++)
	{
		int index = first + i;
		if (index >= count) break;
		Rect row = ai_panel_slash_row_rect(popup, i);
		if (!ui::pointer_in(row, mouse)) continue;
		panel.slash_selected = index;
		if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
		{
			(void)ai_panel_slash_activate(app, false, now);
			return true;
		}
		return false;
	}
	if (input::mouse_button_pressed(rl::RLMouseButton.LEFT)) return true;
	return false;
}

fn bool ai_panel_open_selector_chooser_at(App* app, AiPanelLayout* layout, RLVector2 mouse)
{
	ai::AiPanel* panel          = app.ai_panel;
	ai::AiPanelSession* session = panel.active_session();
	if (!session) return false;
	if (ui::pointer_in(layout.selector_a, mouse) && layout.selector_a.width > 0.0f)
	{
		ai_panel_open_chooser(
			app,
			session.mode == ai::AiPanelMode.AGENT ? ai::AiPanelChooserKind.AGENT : ai::AiPanelChooserKind.PROVIDER
		);
		return true;
	}
	if (ui::pointer_in(layout.selector_b, mouse) && layout.selector_b.width > 0.0f)
	{
		ai_panel_open_chooser(
			app,
			session.mode == ai::AiPanelMode.AGENT ? ai::AiPanelChooserKind.ACP_MODEL : ai::AiPanelChooserKind.MODEL
		);
		return true;
	}
	if (session.mode == ai::AiPanelMode.AGENT && layout.selector_c.width > 0.0f && ui::pointer_in(
		layout.selector_c,
		mouse
	))
	{
		ai_panel_open_chooser(app, ai::AiPanelChooserKind.ACP_MODE);
		return true;
	}
	if (session.mode == ai::AiPanelMode.AGENT && layout.selector_d.width > 0.0f && ui::pointer_in(
		layout.selector_d,
		mouse
	))
	{
		ai_panel_open_chooser(app, ai::AiPanelChooserKind.ACP_VARIANT);
		return true;
	}
	return false;
}

fn bool ai_panel_handle_right_click(App* app, AiPanelLayout* layout, RLVector2 mouse)
{
	ai::AiPanel* panel = app.ai_panel;
	if (ai_panel_open_selector_chooser_at(app, layout, mouse)) return true;
	if (ui::pointer_in(layout.tabs, mouse))
	{
		int count = (int)panel.sessions.len();
		ai_panel_tabs_update_scroll(panel, layout);
		int visible = ai_panel_tab_visible_count(layout.tabs, layout.tab_new, count);
		for (int i = panel.tabs_scroll; i < count && i < panel.tabs_scroll + visible; i++)
		{
			Rect tab = ai_panel_tab_rect(layout.tabs, layout.tab_new, i, count, panel.tabs_scroll);
			if (tab.width <= 0.0f) break;
			if (ui::pointer_in(tab, mouse))
			{
				panel.select_session(i);
				ai_panel_open_context_menu(app, ai::AiPanelMenuTarget.SESSION, i, mouse[0], mouse[1]);
				return true;
			}
		}
		return true;
	}
	bool show_diff = panel.show_diff && panel.active_proposal() != null;
	if (!show_diff && ui::pointer_in(layout.input, mouse))
	{
		ai_panel_open_context_menu(app, ai::AiPanelMenuTarget.PROMPT, panel.selected_session, mouse[0], mouse[1]);
		return true;
	}
	if (ui::pointer_in(layout.body, mouse) || (show_diff && ui::pointer_in(layout.diff, mouse)))
	{
		ai_panel_open_context_menu(app, ai::AiPanelMenuTarget.TRANSCRIPT, panel.selected_session, mouse[0], mouse[1]);
		return true;
	}
	return false;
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
		if (panel.context_menu_open && (input::mouse_button_pressed(
			rl::RLMouseButton.LEFT
		) || input::mouse_button_pressed(rl::RLMouseButton.RIGHT)))
		{
			panel.context_menu_open = false;
			panel.context_menu_target = ai::AiPanelMenuTarget.NONE;
			panel.context_menu_selected = 0;
			return true;
		}
		if (panel.chooser_open && (input::mouse_button_pressed(
			rl::RLMouseButton.LEFT
		) || input::mouse_button_pressed(rl::RLMouseButton.RIGHT)))
		{
			panel.chooser_open = false;
			panel.chooser_kind = ai::AiPanelChooserKind.NONE;
			return true;
		}
		if (input::mouse_button_pressed(rl::RLMouseButton.LEFT) && panel.focused)
		{
			panel.leave_focus();
			return false;
		}
		return false;
	}
	bool enabled = app.ai != null && app.ai.enabled();
	if (input::mouse_button_pressed(rl::RLMouseButton.RIGHT))
	{
		if (panel.context_menu_open)
		{
			panel.context_menu_open = false;
			panel.context_menu_target = ai::AiPanelMenuTarget.NONE;
			panel.context_menu_selected = 0;
		}
		if (ai_panel_handle_right_click(app, &layout, mouse)) return true;
		if (panel.chooser_open)
		{
			panel.chooser_open = false;
			panel.chooser_kind = ai::AiPanelChooserKind.NONE;
		}
		return true;
	}
	if (panel.chooser_open)
	{
		if (ai_panel_handle_chooser_mouse(app, &layout, mouse, now)) return true;
	}
	if (panel.context_menu_open)
	{
		if (ai_panel_handle_context_menu_mouse(app, &layout, mouse, now)) return true;
		if (input::mouse_button_pressed(rl::RLMouseButton.LEFT)) return true;
	}
	if (panel.renaming && input::mouse_button_pressed(rl::RLMouseButton.LEFT))
	{
		(void)panel.commit_rename_session();
		return true;
	}
	if (ai_panel_handle_slash_mouse(app, &layout, mouse, now)) return true;
	float wheel = input::mouse_wheel_move();
	if (wheel != 0.0f)
	{
		if (ui::pointer_in(layout.tabs, mouse))
		{
			panel.cycle_session(wheel > 0.0f ? -1 : 1);
		}
		else
		{
			panel.transcript_scroll = math::max(0.0f, panel.transcript_scroll - wheel * 3.0f * ai_panel_scroll_step());
			if (wheel > 0.0f) panel.transcript_pinned = false;
		}
		handled = true;
	}
	if (!input::mouse_button_pressed(rl::RLMouseButton.LEFT)) return handled;
	ai::AiPanelSession* session = panel.active_session();
	if (ui::pointer_in(layout.close_button, mouse))
	{
		panel.close();
		focus_layout_sync(app);
		return true;
	}
	if (ui::pointer_in(layout.diff_button, mouse))
	{
		if (enabled && panel.proposals.len() > 0) ai_panel_open_latest_proposal(panel);
		return true;
	}
	if (session != null && enabled)
	{
		if (ai_panel_open_selector_chooser_at(app, &layout, mouse))
		{
			ai_panel_drain_chars();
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
		if (enabled)
		{
			ai_panel_open_chooser(app, ai::AiPanelChooserKind.NEW_THREAD);
			if (!panel.chooser_open) ai_panel_command_new_session(app, now);
		}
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
	if (enabled && panel.permissions.len() > 0 && layout.permission.height > 0.0f)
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
	bool pressed = input::mouse_button_pressed(
		rl::RLMouseButton.LEFT
	) || input::mouse_button_pressed(rl::RLMouseButton.RIGHT);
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
			panel.transcript_scroll = math::max(0.0f, panel.transcript_scroll - wheel * 3.0f * ai_panel_scroll_step());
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