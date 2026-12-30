module yun;

import yun::ai;

const int AI_PANEL_MENU_MAX_ITEMS      = 9;
const int AI_PANEL_CHOOSER_MAX_VISIBLE = 6;
const int AI_PANEL_SLASH_MAX_MATCHES   = 96;
const int AI_PANEL_SLASH_MAX_VISIBLE   = 6;
const int AI_SLASH_BUILTIN_COUNT       = 12;

enum AiSlashBuiltin : int
{
	NEW,
	CLEAR,
	MODEL,
	MODE,
	VARIANT,
	AGENT,
	RETRY,
	STOP,
	DIFF,
	CONTEXT,
	HELP,
	RESUME,
}

struct AiPanelMenuSpec
{
	String[AI_PANEL_MENU_MAX_ITEMS] labels;
	bool[AI_PANEL_MENU_MAX_ITEMS] enabled;
	int count;
}

struct AiSlashMatch
{
	bool builtin;
	int builtin_id;
	int acp_index;
	String name;
	String input_hint;
	String description;
}

fn String ai_slash_builtin_name(int id)
{
	switch ((AiSlashBuiltin)id)
	{
		case AiSlashBuiltin.NEW:
			return "new";
		case AiSlashBuiltin.CLEAR:
			return "clear";
		case AiSlashBuiltin.MODEL:
			return "model";
		case AiSlashBuiltin.MODE:
			return "mode";
		case AiSlashBuiltin.VARIANT:
			return "variant";
		case AiSlashBuiltin.AGENT:
			return "agent";
		case AiSlashBuiltin.RETRY:
			return "retry";
		case AiSlashBuiltin.STOP:
			return "stop";
		case AiSlashBuiltin.DIFF:
			return "diff";
		case AiSlashBuiltin.CONTEXT:
			return "context";
		case AiSlashBuiltin.HELP:
			return "help";
		case AiSlashBuiltin.RESUME:
			return "resume";
	}
}

fn String ai_slash_builtin_args(int id)
{
	switch ((AiSlashBuiltin)id)
	{
		case AiSlashBuiltin.MODEL:
			return "[model]";
		case AiSlashBuiltin.MODE:
			return "[mode]";
		case AiSlashBuiltin.VARIANT:
			return "[effort]";
		case AiSlashBuiltin.AGENT:
			return "[agent]";
		case AiSlashBuiltin.CONTEXT:
			return "[item]";
		case AiSlashBuiltin.RESUME:
			return "[session-id]";
		default:
			return "";
	}
}

fn String ai_slash_builtin_description(int id)
{
	switch ((AiSlashBuiltin)id)
	{
		case AiSlashBuiltin.NEW:
			return "Start a new session";
		case AiSlashBuiltin.CLEAR:
			return "Clear the transcript";
		case AiSlashBuiltin.MODEL:
			return "Choose or change the model";
		case AiSlashBuiltin.MODE:
			return "Choose the session mode";
		case AiSlashBuiltin.VARIANT:
			return "Choose effort or variant";
		case AiSlashBuiltin.AGENT:
			return "Choose the ACP agent";
		case AiSlashBuiltin.RETRY:
			return "Retry the last prompt";
		case AiSlashBuiltin.STOP:
			return "Stop the active request";
		case AiSlashBuiltin.DIFF:
			return "Open the latest diff preview";
		case AiSlashBuiltin.CONTEXT:
			return "Add context items";
		case AiSlashBuiltin.HELP:
			return "Show slash commands";
		case AiSlashBuiltin.RESUME:
			return "Resume an ACP session by id";
	}
}

fn bool ai_slash_token_bounds(String prompt, usz caret, usz* start_out, usz* end_out)
{
	if (caret > prompt.len) caret = prompt.len;
	if (prompt.len == 0) return false;
	usz start = caret;
	while (start > 0 && !ai::ai_char_is_space(prompt[start - 1])) start--;
	usz end = caret;
	while (end < prompt.len && !ai::ai_char_is_space(prompt[end])) end++;
	if (start >= end) return false;
	if (prompt[start] != '/') return false;
	*start_out = start;
	*end_out = end;
	return true;
}

fn int ai_panel_slash_matches(
	App* app,
	ai::AiPanel* panel,
	ai::AiPanelSession* session,
	String prompt,
	usz caret,
	AiSlashMatch* out,
	int max_out
)
{
	if (!panel || max_out <= 0) return 0;
	usz token_start = 0;
	usz token_end   = 0;
	if (!ai_slash_token_bounds(prompt, caret, &token_start, &token_end)) return 0;
	usz query_start = token_start + 1;
	usz query_len   = caret > query_start ? caret - query_start : 0;
	String query    = prompt[query_start:query_len];
	int count       = 0;
	for (int id = 0; id < AI_SLASH_BUILTIN_COUNT && count < max_out; id++)
	{
		String name = ai_slash_builtin_name(id);
		if (!ai::acp_str_starts_with_ci(name, query)) continue;
		out[count] = {
			.builtin = true,
			.builtin_id = id,
			.acp_index = -1,
			.name = name,
			.input_hint = ai_slash_builtin_args(id),
			.description = ai_slash_builtin_description(id),
		};
		count++;
	}
	if (session != null)
	{
		for (sz i = 0; i < session.available_commands.commands.len() && count < max_out; i++)
		{
			ai::AcpAvailableCommand cmd = session.available_commands.commands.get(i);
			if (!ai::acp_str_starts_with_ci(cmd.name, query)) continue;
			bool duplicate = false;
			for (int j = 0; j < count; j++)
			{
				if (ai::acp_str_equals_ci(out[j].name, cmd.name))
				{
					duplicate = true;
					break;
				}
			}
			if (duplicate) continue;
			out[count] = {
				.builtin = false,
				.builtin_id = -1,
				.acp_index = (int)i,
				.name = cmd.name,
				.input_hint = cmd.input_hint,
				.description = cmd.description,
			};
			count++;
		}
	}
	(void)app;
	return count;
}

fn AiPanelMenuSpec ai_panel_context_menu_spec(App* app, ai::AiPanel* panel)
{
	AiPanelMenuSpec spec = { };
	if (!panel) return spec;
	bool enabled      = app != null && app.ai != null && app.ai.enabled();
	int session_index = panel.context_menu_session_index;
	if (session_index < 0 || session_index >= (int)panel.sessions.len())
	{
		session_index = panel.selected_session;
	}
	ai::AiPanelSession* session = panel.session_at(session_index);
	switch (panel.context_menu_target)
	{
		case ai::AiPanelMenuTarget.SESSION:
			spec.labels[0] = "New session";
			spec.labels[1] = "Rename session";
			spec.labels[2] = "Delete session";
			spec.labels[3] = "Clear transcript";
			spec.labels[4] = "Close panel";
			spec.count = 5;
			spec.enabled[0] = enabled;
			spec.enabled[1] = session != null;
			spec.enabled[2] = session != null;
			spec.enabled[3] = session != null && session.entries.len() > 0;
			spec.enabled[4] = true;
		case ai::AiPanelMenuTarget.TRANSCRIPT:
			spec.labels[0] = "Copy selection";
			spec.labels[1] = "Copy transcript";
			spec.labels[2] = "Copy last message";
			spec.labels[3] = "Retry";
			spec.labels[4] = "Stop";
			spec.labels[5] = "Clear transcript";
			spec.labels[6] = "Scroll to top";
			spec.labels[7] = "Scroll to bottom";
			spec.labels[8] = "Toggle activity details";
			spec.count = 9;
			bool busy = session != null && (session.streaming || session.has_pending_prompt);
			spec.enabled[0] = panel.transcript_has_selection;
			spec.enabled[1] = session != null && session.entries.len() > 0;
			spec.enabled[2] = session != null && session.entries.len() > 0;
			spec.enabled[3] = session != null && session.last_prompt.len > 0 && !busy && enabled;
			spec.enabled[4] = session != null && enabled;
			spec.enabled[5] = session != null && session.entries.len() > 0;
			spec.enabled[6] = session != null;
			spec.enabled[7] = session != null;
			spec.enabled[8] = ai_panel_session_has_collapsible(session);
		case ai::AiPanelMenuTarget.PROMPT:
			spec.labels[0] = "Cut";
			spec.labels[1] = "Copy";
			spec.labels[2] = "Paste";
			spec.labels[3] = "Select all";
			spec.labels[4] = "Clear prompt";
			spec.labels[5] = "Add context items";
			spec.count = 6;
			spec.enabled[0] = panel.prompt.len > 0;
			spec.enabled[1] = panel.prompt.len > 0;
			spec.enabled[2] = enabled;
			spec.enabled[3] = panel.prompt.len > 0;
			spec.enabled[4] = panel.prompt.len > 0;
			spec.enabled[5] = enabled;
		case ai::AiPanelMenuTarget.NONE:
			break;
	}
	return spec;
}

fn int ai_panel_menu_first_enabled(AiPanelMenuSpec* spec, int from)
{
	if (!spec) return 0;
	for (int i = from; i < spec.count; i++)
	{
		if (spec.enabled[i]) return i;
	}
	return 0;
}

fn void ai_panel_menu_move(ai::AiPanel* panel, AiPanelMenuSpec* spec, int delta)
{
	if (!panel || !spec || spec.count <= 0) return;
	int step    = delta > 0 ? 1 : -1;
	int count   = delta > 0 ? delta : -delta;
	int current = panel.context_menu_selected;
	for (int i = 0; i < count; i++)
	{
		int next = current;
		for (int j = 0; j < spec.count; j++)
		{
			next += step;
			if (next < 0) next = spec.count - 1;
			if (next >= spec.count) next = 0;
			if (spec.enabled[next]) break;
		}
		current = next;
	}
	panel.context_menu_selected = current;
}

fn bool ai_panel_slash_visible(
	App* app,
	ai::AiPanel* panel,
	ai::AiPanelSession* session,
	String prompt,
	usz caret,
	int* count_out,
	usz* start_out,
	usz* end_out
)
{
	if (count_out != null) *count_out = 0;
	if (!app || !panel || !app.ai || !app.ai.enabled()) return false;
	if (!panel.focused) return false;
	if (panel.show_diff && panel.active_proposal() != null) return false;
	usz start = 0;
	usz end   = 0;
	if (!ai_slash_token_bounds(prompt, caret, &start, &end)) return false;
	if (panel.slash_dismissed)
	{
		if (panel.slash_dismissed_start == start) return false;
		panel.slash_dismissed = false;
	}
	AiSlashMatch[AI_PANEL_SLASH_MAX_MATCHES] matches;
	int count = ai_panel_slash_matches(app, panel, session, prompt, caret, &matches[0], AI_PANEL_SLASH_MAX_MATCHES);
	if (count <= 0) return false;
	if (count_out != null) *count_out = count;
	if (start_out != null) *start_out = start;
	if (end_out != null) *end_out = end;
	return true;
}