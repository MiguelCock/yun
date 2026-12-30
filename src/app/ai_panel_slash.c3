module yun;

import raylib6::rl;
import std::math::geometry;
import std::core::dstring;
import yun::ai;
import yun::input;
import yun::ui;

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
		case AiSlashBuiltin.RESUME:
			ai_panel_open_resume_chooser(app);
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
	ai_panel_slash_sync_scroll(panel, count);
	Rect popup = ai_panel_slash_popup_rect(layout, count);
	if (!ui::pointer_in(popup, mouse)) return false;
	float wheel = input::mouse_wheel_move();
	if (wheel != 0.0f)
	{
		ai_panel_slash_scroll_by(panel, count, wheel > 0.0f ? -1 : 1);
		return true;
	}
	int visible = count < AI_PANEL_SLASH_MAX_VISIBLE ? count : AI_PANEL_SLASH_MAX_VISIBLE;
	int first   = panel.slash_scroll;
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