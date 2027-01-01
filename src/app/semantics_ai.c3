module yun;

import std::math::geometry;
import yun::ai;
import yun::ui;

fn void semantics_collect_ai(App* app, SemanticSurface surface)
{
	if (!app || !app.ai_panel || !app.ai_panel.visible) return;
	ai::AiPanel* panel   = app.ai_panel;
	AiPanelLayout layout = ai_panel_layout(app);
	if (layout.panel.width <= 1.0f || layout.panel.height <= 1.0f) return;
	ai::AiPanelSession* session = panel.active_session();
	bool enabled = app.ai != null && app.ai.enabled();
	bool focused = panel.focused && surface == SemanticSurface.AI;
	bool show_diff = panel.show_diff && panel.active_proposal() != null;
	int slash_count = 0;
	bool slash_open = ai_panel_slash_visible(app, panel, session, panel.prompt, panel.caret, &slash_count, null, null);
	bool popup_open = panel.context_menu_open || panel.chooser_open || (slash_open && slash_count > 0);
	bool base_inert = focused && popup_open;
	ui::WidgetId panel_id = semantic_app_widget(SEMANTIC_APP_AI_PANEL_LOCAL);
	ui::SemanticOptions root = ui::semantic_node_options(panel_id, ui::SemanticRole.PANEL, "Agents", layout.panel);
	root.key = "ai.panel";
	root.parent = semantic_app_widget(SEMANTIC_APP_ROOT_LOCAL);
	root.order = 300;
	root.states = focused ? ui::SEMANTIC_STATE_FOCUSED | ui::SEMANTIC_STATE_ACTIVE : 0;
	if (base_inert) root.states |= ui::SEMANTIC_STATE_INERT;
	root.hint = "AI assistant panel";
	root.actions = 0;
	(void)ui::semantic_register(root);
	ui::WidgetId close_id = ai_panel_close_widget();
	ui::SemanticOptions close = ui::semantic_node_options(
		close_id,
		ui::SemanticRole.BUTTON,
		"Close AI panel",
		layout.close_button
	);
	close.key = "ai.close";
	close.parent = panel_id;
	close.order = 1;
	close.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_FOCUS;
	if (base_inert) close.states |= ui::SEMANTIC_STATE_INERT;
	(void)ui::semantic_register(close);
	bool has_proposals = panel.proposals.len() > 0;
	@pool()
	{
		ui::SemanticOptions diff = ui::semantic_node_options(
			semantic_app_widget(SEMANTIC_APP_AI_DIFF_LOCAL),
			ui::SemanticRole.BUTTON,
			has_proposals ? string::format(tmem, "Diff %d", (long)panel.proposals.len()) : "Diff",
			layout.diff_button
		);
		diff.key = "ai.diff";
		diff.parent = panel_id;
		diff.order = 2;
		diff.hint = "Show proposed file changes";
		if (show_diff) diff.states |= ui::SEMANTIC_STATE_SELECTED;
		if (!has_proposals || !enabled) diff.states |= ui::SEMANTIC_STATE_DISABLED;
		if (base_inert) diff.states |= ui::SEMANTIC_STATE_INERT;
		diff.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_FOCUS;
		(void)ui::semantic_register(diff);
	};
	int session_count = (int)panel.sessions.len();
	int visible_tabs  = ai_panel_tab_visible_count(layout.tabs, layout.tab_new, session_count);
	for (int i = panel.tabs_scroll; i < session_count && i < panel.tabs_scroll + visible_tabs && i < 16; i++)
	{
		Rect tab = ai_panel_tab_rect(layout.tabs, layout.tab_new, i, session_count, panel.tabs_scroll);
		if (tab.width <= 0.0f) break;
		ai::AiPanelSession* tab_session = panel.session_at(i);
		char[64] key_buffer             = { };
		@pool()
		{
			ui::SemanticOptions node = ui::semantic_node_options(
				semantic_app_widget(SEMANTIC_APP_AI_TAB_LOCAL + (uint)i),
				ui::SemanticRole.TAB,
				tab_session != null && tab_session.title.len > 0 ? tab_session.title : "New session",
				tab
			);
			char[64] key_buf = { };
			node.key = semantics_index_key("ai.tab.", i, &key_buf[0], 64);
			node.parent = panel_id;
			node.order = 20 + i;
			node.hint = "AI session";
			if (i == panel.selected_session) node.states |= ui::SEMANTIC_STATE_SELECTED | ui::SEMANTIC_STATE_FOCUSED;
			if (base_inert) node.states |= ui::SEMANTIC_STATE_INERT;
			node.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT
				| ui::SEMANTIC_ACTION_FOCUS;
			(void)ui::semantic_register(node);
		};
		(void)key_buffer;
	}
	semantics_ai_button(
		semantic_app_widget(SEMANTIC_APP_AI_NEW_TAB_LOCAL),
		"ai.new_tab",
		"New session",
		layout.tab_new,
		panel_id,
		60,
		enabled,
		false,
		ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_FOCUS,
		"Start a new AI session"
	);
	if (base_inert)
	{
		ui::semantic_set_state(semantic_app_widget(SEMANTIC_APP_AI_NEW_TAB_LOCAL), ui::SEMANTIC_STATE_INERT, true);
	}
	if (session != null)
	{
		for (int i = 0; i < (int)session.chips.len() && i < 16; i++)
		{
			ai::AiPanelChip chip = session.chips.get((usz)i);
			Rect chip_rect       = ai_panel_chip_rect(layout.chips, ui::font(), session, i);
			char[64] key_buffer  = { };
			@pool()
			{
				ui::SemanticOptions node = ui::semantic_node_options(
					semantic_app_widget(SEMANTIC_APP_AI_CHIP_LOCAL + (uint)i),
					ui::SemanticRole.TOGGLE,
					chip.label,
					chip_rect
				);
				char[64] key_buf = { };
				node.key = semantics_index_key("ai.chip.", i, &key_buf[0], 64);
				node.parent = panel_id;
				node.order = 80 + i;
				node.hint = "Context chip";
				node.states = ui::SEMANTIC_STATE_SELECTED | ui::SEMANTIC_STATE_TOGGLED;
				if (base_inert) node.states |= ui::SEMANTIC_STATE_INERT;
				node.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_TOGGLE;
				(void)ui::semantic_register(node);
			};
			(void)key_buffer;
		}
	}
	String[4] chip_labels = { "+ File", "+ Selection", "+ Diagnostics", "+ Open" };
	for (int i = 0; i < 4; i++)
	{
		char[64] key_buffer = { };
		@pool()
		{
			ui::SemanticOptions node = ui::semantic_node_options(
				semantic_app_widget(SEMANTIC_APP_AI_CHIP_ADD_LOCAL + (uint)i),
				ui::SemanticRole.BUTTON,
				chip_labels[i],
				ai_panel_chip_add_rect(layout.chips, i)
			);
			char[64] key_buf = { };
			node.key = semantics_index_key("ai.add_chip.", i, &key_buf[0], 64);
			node.parent = panel_id;
			node.order = 100 + i;
			node.hint = "Add context";
			if (session == null) node.states |= ui::SEMANTIC_STATE_DISABLED;
			if (base_inert) node.states |= ui::SEMANTIC_STATE_INERT;
			node.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_FOCUS;
			(void)ui::semantic_register(node);
		};
		(void)key_buffer;
	}
	ui::WidgetId transcript_id = ai_panel_transcript_widget();
	if (!show_diff)
	{
		char[192] excerpt = { };
		int excerpt_len   = 0;
		if (session != null && session.entries.len() > 0)
		{
			ai::AiPanelEntry entry = session.entries.get(session.entries.len() - 1);
			usz copy_len           = entry.text.len < 180 ? entry.text.len : 180;
			for (usz i = 0; i < copy_len; i++) excerpt[i] = entry.text[i];
			excerpt_len = (int)copy_len;
		}
		ui::SemanticOptions transcript = ui::semantic_node_options(
			transcript_id,
			ui::SemanticRole.DOCUMENT,
			"Transcript",
			ai_panel_transcript_inner(&layout)
		);
		transcript.key = "ai.transcript";
		transcript.parent = panel_id;
		transcript.order = 200;
		transcript.value = (String)excerpt[0:(usz)excerpt_len];
		transcript.hint = "Read-only AI conversation transcript";
		transcript.states = ui::SEMANTIC_STATE_READ_ONLY | ui::SEMANTIC_STATE_MULTILINE;
		if (panel.transcript_text_focused) transcript.states |= ui::SEMANTIC_STATE_FOCUSED;
		if (panel.transcript_has_selection) transcript.states |= ui::SEMANTIC_STATE_SELECTED;
		if (base_inert) transcript.states |= ui::SEMANTIC_STATE_INERT;
		transcript.actions = ui::SEMANTIC_ACTION_COPY | ui::SEMANTIC_ACTION_FOCUS;
		(void)ui::semantic_register(transcript);
	}
	else
	{
		ai::AiProposal* proposal = panel.active_proposal();
		ui::SemanticOptions diff_doc = ui::semantic_node_options(
			transcript_id,
			ui::SemanticRole.DOCUMENT,
			"Diff preview",
			layout.body
		);
		diff_doc.key = "ai.diff_document";
		diff_doc.parent = panel_id;
		diff_doc.order = 200;
		if (proposal != null) diff_doc.value = proposal.title;
		diff_doc.hint = "Proposed multi-file changes";
		diff_doc.states = ui::SEMANTIC_STATE_READ_ONLY | ui::SEMANTIC_STATE_MULTILINE;
		if (base_inert) diff_doc.states |= ui::SEMANTIC_STATE_INERT;
		diff_doc.actions = ui::SEMANTIC_ACTION_COPY;
		(void)ui::semantic_register(diff_doc);
	}
	if (!show_diff)
	{
		ui::SemanticOptions prompt = ui::semantic_node_options(
			semantic_app_widget(SEMANTIC_APP_AI_PROMPT_LOCAL),
			ui::SemanticRole.TEXT_FIELD,
			"Prompt",
			layout.input
		);
		prompt.key = "ai.prompt";
		prompt.parent = panel_id;
		prompt.order = 220;
		prompt.value = panel.prompt;
		prompt.hint = "Message the assistant (Enter to send, Shift+Enter for newline)";
		prompt.states = ui::SEMANTIC_STATE_EDITABLE | ui::SEMANTIC_STATE_MULTILINE;
		if (focused && !panel.transcript_text_focused) prompt.states |= ui::SEMANTIC_STATE_FOCUSED;
		if (!enabled) prompt.states |= ui::SEMANTIC_STATE_DISABLED;
		if (base_inert) prompt.states |= ui::SEMANTIC_STATE_INERT;
		prompt.actions = ui::SEMANTIC_ACTION_FOCUS | ui::SEMANTIC_ACTION_SET_VALUE | ui::SEMANTIC_ACTION_PRESS;
		(void)ui::semantic_register(prompt);
	}
	@pool()
	{
		String[4] selector_names = { "Agent", "Model", "Mode", "Effort" };
		Rect[4] selector_rects = {
			layout.selector_a,
			layout.selector_b,
			layout.selector_c,
			layout.selector_d,
		};
		String[4] selector_values = {
			ai_session_selector_a(session),
			ai_session_selector_b(session),
			ai_session_selector_c(session),
			ai_session_selector_d(session),
		};
		for (int i = 0; i < 4; i++)
		{
			if (selector_rects[i].width <= 0.0f || selector_rects[i].height <= 0.0f) continue;
			if (i >= 2 && (session == null || session.mode != ai::AiPanelMode.AGENT)) continue;
			ui::SemanticOptions node = ui::semantic_node_options(
				semantic_app_widget(SEMANTIC_APP_AI_SELECTOR_LOCAL + (uint)i),
				ui::SemanticRole.BUTTON,
				selector_names[i],
				selector_rects[i]
			);
			char[64] key_buf = { };
			node.key = semantics_index_key("ai.selector.", i, &key_buf[0], 64);
			node.parent = panel_id;
			node.order = 260 + i;
			node.value = selector_values[i];
			node.hint = "Change AI selector";
			if (session == null || !enabled) node.states |= ui::SEMANTIC_STATE_DISABLED;
			if (base_inert) node.states |= ui::SEMANTIC_STATE_INERT;
			node.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_FOCUS;
			(void)ui::semantic_register(node);
		}
	};
	bool busy = session != null && ai::ai_panel_session_active_work(session);
	if (!show_diff)
	{
		semantics_ai_button(
			semantic_app_widget(SEMANTIC_APP_AI_SEND_LOCAL),
			"ai.send",
			"Send",
			layout.send_button,
			panel_id,
			300,
			enabled && session != null && !busy,
			false,
			ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_FOCUS,
			"Send prompt"
		);
		semantics_ai_button(
			semantic_app_widget(SEMANTIC_APP_AI_STOP_LOCAL),
			"ai.stop",
			"Stop",
			layout.stop_button,
			panel_id,
			301,
			enabled && session != null,
			false,
			ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_FOCUS,
			"Stop active request"
		);
		semantics_ai_button(
			semantic_app_widget(SEMANTIC_APP_AI_RETRY_LOCAL),
			"ai.retry",
			"Retry",
			layout.retry_button,
			panel_id,
			302,
			enabled && session != null && session.last_prompt.len > 0 && !busy,
			false,
			ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_FOCUS,
			"Retry last prompt"
		);
	}
	if (enabled && panel.permissions.len() > 0)
	{
		int index = panel.selected_permission_index();
		if (index >= 0 && index < (int)panel.permissions.len())
		{
			ai::AiPendingPermission pending = panel.permissions.get((usz)index);
			if (pending.request != null)
			{
				ai::AcpPermissionRequest* request = pending.request;
				ui::SemanticOptions permission = ui::semantic_node_options(
					semantic_app_widget(SEMANTIC_APP_AI_PANEL_LOCAL + 5),
					ui::SemanticRole.DIALOG,
					"Permission required",
					layout.permission
				);
				permission.key = "ai.permission";
				permission.parent = panel_id;
				permission.order = 400;
				permission.value = request.title.len > 0
					? request.title
					: (request.tool_name.len > 0 ? request.tool_name : "Permission request");
				permission.hint = request.command.len > 0 ? request.command : request.path;
				permission.states = ui::SEMANTIC_STATE_READ_ONLY;
				if (base_inert) permission.states |= ui::SEMANTIC_STATE_INERT;
				permission.actions = ui::SEMANTIC_ACTION_COPY;
				(void)ui::semantic_register(permission);
			}
		}
		semantics_ai_button(
			semantic_app_widget(SEMANTIC_APP_AI_ALLOW_ONCE_LOCAL),
			"ai.allow_once",
			"Allow once",
			layout.perm_allow_once,
			panel_id,
			410,
			true,
			false,
			ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_FOCUS,
			"Allow this tool call once"
		);
		semantics_ai_button(
			semantic_app_widget(SEMANTIC_APP_AI_ALLOW_SESSION_LOCAL),
			"ai.allow_session",
			"Allow session",
			layout.perm_allow_session,
			panel_id,
			411,
			true,
			false,
			ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_FOCUS,
			"Allow this tool for the session"
		);
		semantics_ai_button(
			semantic_app_widget(SEMANTIC_APP_AI_DENY_LOCAL),
			"ai.deny",
			"Deny",
			layout.perm_deny,
			panel_id,
			412,
			true,
			false,
			ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_FOCUS,
			"Deny this tool call"
		);
	}
	if (show_diff)
	{
		ai::AiProposal* proposal = panel.active_proposal();
		bool pending             = proposal != null && proposal.status == ai::AiProposalStatus.PENDING;
		bool applied             = proposal != null && proposal.status == ai::AiProposalStatus.APPLIED;
		semantics_ai_button(
			semantic_app_widget(SEMANTIC_APP_AI_APPLY_LOCAL),
			"ai.diff_apply",
			"Apply",
			layout.diff_apply,
			panel_id,
			500,
			pending,
			false,
			ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_FOCUS,
			"Apply proposed changes"
		);
		semantics_ai_button(
			semantic_app_widget(SEMANTIC_APP_AI_REJECT_LOCAL),
			"ai.diff_reject",
			"Reject",
			layout.diff_reject,
			panel_id,
			501,
			pending,
			false,
			ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_FOCUS,
			"Reject proposed changes"
		);
		semantics_ai_button(
			semantic_app_widget(SEMANTIC_APP_AI_UNDO_LOCAL),
			"ai.diff_undo",
			"Undo",
			layout.diff_undo,
			panel_id,
			502,
			applied,
			false,
			ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_FOCUS,
			"Undo applied changes"
		);
		semantics_ai_button(
			semantic_app_widget(SEMANTIC_APP_AI_DIFF_CLOSE_LOCAL),
			"ai.diff_close",
			"Close",
			layout.diff_close,
			panel_id,
			503,
			true,
			false,
			ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_FOCUS,
			"Close diff preview"
		);
	}
	if (layout.status.height > 0.0f)
	{
		String status = !enabled ? "AI is disabled" : (session != null && session.status.len > 0 ? session.status : "");
		if (session != null && session.streaming && status.len == 0) status = "Streaming";
		ui::SemanticOptions node = ui::semantic_node_options(
			semantic_app_widget(SEMANTIC_APP_AI_PANEL_LOCAL + 6),
			ui::SemanticRole.STATUS,
			"Status",
			layout.status
		);
		node.key = "ai.status";
		node.parent = panel_id;
		node.order = 600;
		node.value = status;
		node.states = ui::SEMANTIC_STATE_READ_ONLY;
		if (busy) node.states |= ui::SEMANTIC_STATE_LOADING;
		if (base_inert) node.states |= ui::SEMANTIC_STATE_INERT;
		node.actions = 0;
		(void)ui::semantic_register(node);
	}
	if (base_inert) ui::semantic_set_subtree_state(panel_id, ui::SEMANTIC_STATE_INERT, true);
	if (popup_open && focused)
	{
		semantics_ai_emit_popups(app, &layout, panel, session, panel_id, panel.prompt, panel.caret);
	}
}