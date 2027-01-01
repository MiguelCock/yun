module yun::ai;

import std::collections::list;
import std::math;

fn void AiPanel.clear_all_sessions(&self)
{
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		self.sessions.get_ref(i).destroy(self.allocator);
	}
	self.sessions.clear();
	for (sz i = 0; i < self.proposals.len(); i++)
	{
		self.proposals.get_ref(i).destroy(self.allocator);
	}
	self.proposals.clear();
	for (sz i = 0; i < self.permissions.len(); i++)
	{
		acp_permission_destroy(self.permissions.get(i).request);
	}
	self.permissions.clear();
	for (sz i = 0; i < self.allowed_rules.len(); i++)
	{
		ai_str_clear(self.allowed_rules.get_ref(i), self.allocator);
	}
	self.allowed_rules.clear();
	self.selected_session = -1;
	self.next_session_id = 1;
	self.selected_proposal = -1;
	self.selected_file = 0;
	self.show_diff = false;
	self.transcript_scroll = 0.0f;
	self.transcript_pinned = true;
	self.prompt_scroll = 0.0f;
	self.history_cursor = -1;
	self.permission_selected = -1;
	self.tabs_scroll = 0;
	self.prompt_drag = false;
	ai_str_clear(&self.prompt, self.allocator);
	self.caret = 0;
	self.anchor = 0;
	ai_str_clear(&self.history_draft, self.allocator);
	ai_str_clear(&self.clipboard, self.allocator);
	self.close_popups();
	self.cancel_rename();
	self.slash_selected = 0;
	self.slash_scroll = 0;
	self.slash_wheel_accum = 0.0f;
	self.slash_dismissed = false;
	self.slash_dismissed_start = 0;
	self.persist_dirty = false;
	self.persist_last_ms = -1;
}

fn void ai_persist_restore_set(Allocator allocator, String* field, String raw, usz max_bytes)
{
	String safe = ai_panel_bounded_safe_copy(allocator, raw, max_bytes);
	ai_str_clear(field, allocator);
	*field = safe;
}

fn String ai_persist_restore_field(Allocator allocator, String raw, usz cap, usz* room, bool rich)
{
	usz max = cap < *room ? cap : *room;
	if (max == 0 || raw.len == 0) return "";
	String safe = rich
		? ai_panel_bounded_rich_safe_copy(allocator, raw, max)
		: ai_panel_bounded_safe_copy(allocator, raw, max);
	if (safe.len <= *room)
	{
		*room -= safe.len;
	}
	else
	{
		*room = 0;
	}
	return safe;
}

fn void ai_persist_restore_entry(Allocator allocator, AiPanelSession* session, AiPersistedEntry* source)
{
	AiPanelEntry entry;
	entry.init(allocator, source.kind);
	entry.streaming = false;
	entry.collapsed = ai_panel_entry_collapsible(source.kind) ? !source.expanded : false;
	usz room = AI_PANEL_MAX_ENTRY_BYTES;
	entry.text = ai_persist_restore_field(allocator, source.text, AI_PANEL_MAX_ENTRY_BYTES, &room, true);
	entry.tool_call_id = ai_persist_restore_field(allocator, source.tool_call_id, AI_PANEL_TOOL_ID_BYTES, &room, false);
	entry.tool_call_key = ai_persist_restore_field(
		allocator,
		source.tool_call_key,
		AI_PANEL_TOOL_KEY_BYTES,
		&room,
		false
	);
	entry.tool_title = ai_persist_restore_field(allocator, source.tool_title, AI_PANEL_TOOL_TITLE_BYTES, &room, false);
	entry.tool_kind = ai_persist_restore_field(allocator, source.tool_kind, AI_PANEL_TOOL_KIND_BYTES, &room, false);
	entry.tool_status = ai_persist_restore_field(
		allocator,
		source.tool_status,
		AI_PANEL_TOOL_STATUS_BYTES,
		&room,
		false
	);
	entry.path = ai_persist_restore_field(allocator, source.path, AI_PANEL_TOOL_PATH_BYTES, &room, false);
	entry.command = ai_persist_restore_field(allocator, source.command, AI_PANEL_TOOL_COMMAND_BYTES, &room, false);
	entry.has_diff = source.has_diff;
	entry.diff_path = ai_persist_restore_field(
		allocator,
		source.diff_path,
		AI_PANEL_TOOL_DIFF_PATH_BYTES,
		&room,
		false
	);
	entry.diff_old = ai_persist_restore_field(allocator, source.diff_old, AI_PANEL_TOOL_DIFF_TEXT_BYTES, &room, false);
	entry.diff_new = ai_persist_restore_field(allocator, source.diff_new, AI_PANEL_TOOL_DIFF_TEXT_BYTES, &room, false);
	entry.counted_bytes = ai_panel_entry_byte_total(&entry);
	if (entry.counted_bytes == 0)
	{
		entry.destroy(allocator);
		return;
	}
	while (session.entries.len() >= (sz)AI_PANEL_MAX_ENTRIES
		|| session.transcript_bytes + entry.counted_bytes > AI_PANEL_MAX_TRANSCRIPT_BYTES)
	{
		if (session.entries.len() == 0) break;
		ai_panel_entry_clear_from_session(session, allocator, 0);
	}
	if (session.transcript_bytes + entry.counted_bytes > AI_PANEL_MAX_TRANSCRIPT_BYTES)
	{
		usz cell    = session.transcript_bytes + entry.counted_bytes - AI_PANEL_MAX_TRANSCRIPT_BYTES;
		usz old_len = entry.text.len;
		if (cell > 0 && old_len > 0)
		{
			usz keep = old_len > cell ? old_len - cell : 0;
			if (keep > 3)
			{
				usz cut     = ai_utf8_prefix_len_safe(entry.text, keep - 3);
				String next = string::format(allocator, "%s...", entry.text[0:cut]);
				entry.text.free(allocator);
				entry.text = next;
			}
			else
			{
				entry.text.free(allocator);
				entry.text = "";
			}
			entry.counted_bytes = ai_panel_entry_byte_total(&entry);
		}
		if (session.transcript_bytes + entry.counted_bytes > AI_PANEL_MAX_TRANSCRIPT_BYTES)
		{
			entry.destroy(allocator);
			return;
		}
	}
	session.entries.push(entry);
	session.transcript_bytes += entry.counted_bytes;
}

fn void ai_persist_restore_history(Allocator allocator, AiPanelSession* session, String[] history)
{
	usz total = 0;
	for (usz i = 0; i < history.len && session.history.len() < (sz)AI_PANEL_MAX_HISTORY; i++)
	{
		if (total >= AI_PERSIST_HISTORY_TOTAL_BYTES) break;
		usz cap = AI_PERSIST_HISTORY_TOTAL_BYTES - total;
		if (cap > AI_PERSIST_HISTORY_ENTRY_BYTES) cap = AI_PERSIST_HISTORY_ENTRY_BYTES;
		String safe = ai_panel_bounded_safe_copy(allocator, history[i], cap);
		if (safe.len == 0) continue;
		session.history.push(safe);
		total += safe.len;
	}
}

fn void ai_persist_restore_chips(AiPanel* panel, AiPanelSession* session, AiPersistedChip[] chips)
{
	for (usz i = 0; i < chips.len && session.chips.len() < (sz)AI_PANEL_MAX_CHIPS; i++)
	{
		AiPersistedChip* source = &chips[i];
		AiContextItem item = {
			.kind = source.kind,
			.path = ai_panel_bounded_safe_copy(panel.allocator, source.path, AI_PERSIST_CHIP_PATH_BYTES),
			.content = "",
			.start_line = source.start_line,
			.end_line = source.end_line,
		};
		panel.add_chip(session, source.label, item);
	}
}

fn void ai_persist_restore_config_options(AiPanel* panel, AiPanelSession* session, AiPersistedConfigOption[] options)
{
	for (usz i = 0; i < options.len && session.config_options.options.len() < (sz)ACP_MAX_CONFIG_OPTIONS; i++)
	{
		AiPersistedConfigOption* source = &options[i];
		String id                       = ai_panel_bounded_safe_copy(tmem, source.id, ACP_CONFIG_OPTION_ID_BYTES);
		if (id.len == 0) continue;
		String name        = ai_panel_bounded_safe_copy(tmem, source.name, ACP_CONFIG_OPTION_NAME_BYTES);
		String description = ai_panel_bounded_safe_copy(tmem, source.description, ACP_CONFIG_OPTION_DESC_BYTES);
		String category    = ai_panel_bounded_safe_copy(tmem, source.category, ACP_CONFIG_OPTION_CATEGORY_BYTES);
		String type        = ai_panel_bounded_safe_copy(tmem, source.type, ACP_CONFIG_OPTION_TYPE_BYTES);
		String current     = ai_panel_bounded_safe_copy(tmem, source.current_value, ACP_CONFIG_OPTION_VALUE_BYTES);
		AcpConfigOption* option = acp_config_options_add(
			&session.config_options,
			id,
			name,
			description,
			category,
			type,
			current
		);
		if (!option) continue;
		for (usz v = 0; v < source.values.len && option.values.len() < (sz)AI_PERSIST_MAX_CONFIG_VALUES_PER_OPTION; v++)
		{
			AiPersistedConfigValue* value = &source.values[v];
			String value_id = ai_panel_bounded_safe_copy(tmem, value.value, ACP_CONFIG_OPTION_VALUE_BYTES);
			if (value_id.len == 0) continue;
			String value_name = ai_panel_bounded_safe_copy(tmem, value.name, ACP_CONFIG_OPTION_NAME_BYTES);
			String value_desc = ai_panel_bounded_safe_copy(tmem, value.description, ACP_CONFIG_OPTION_DESC_BYTES);
			acp_config_option_add_value(option, panel.allocator, value_id, value_name, value_desc);
		}
		if (option.current_value.len == 0 && option.values.len() > 0)
		{
			ai_str_set(&option.current_value, panel.allocator, option.values.get_ref(0).value);
		}
	}
}

fn void ai_persist_restore_proposal_note(AiPanel* panel, AiPanelSession* session, AiPersistedProposal[] proposals)
{
	if (proposals.len == 0) return;
	String title   = proposals[0].title.len > 0
		? ai_panel_bounded_safe_copy(tmem, proposals[0].title, AI_PERSIST_PROPOSAL_TITLE_BYTES)
		: "Proposal".copy(tmem);
	String message = proposals.len == 1
		? string::format(
			tmem,
			"Previous edit proposal \"%s\" was not restored after reopening; re-run the prompt to regenerate it.",
			title
		)
		: string::format(
			tmem,
			"Previous edit proposals (%d) were not restored after reopening; re-run the prompt to regenerate them.",
			(long)proposals.len
		);
	(void)ai_panel_session_add_entry(panel.allocator, session, AiPanelEntryKind.STATUS, message);
}

fn AiPanelSession* ai_persist_restore_session(AiPanel* panel, AiPersistedSession* source, int session_id)
{
	AiPanelSession session;
	session.init(panel.allocator, session_id);
	session.mode = source.mode;
	ai_persist_restore_set(panel.allocator, &session.title, source.title, AI_PERSIST_TITLE_BYTES);
	ai_persist_restore_set(panel.allocator, &session.agent_id, source.agent_id, AI_PERSIST_ID_BYTES);
	ai_persist_restore_set(panel.allocator, &session.agent_name, source.agent_name, AI_PERSIST_ID_BYTES);
	ai_persist_restore_set(panel.allocator, &session.provider_id, source.provider_id, AI_PERSIST_ID_BYTES);
	ai_persist_restore_set(panel.allocator, &session.provider_name, source.provider_name, AI_PERSIST_ID_BYTES);
	ai_persist_restore_set(panel.allocator, &session.model_id, source.model_id, AI_PERSIST_ID_BYTES);
	ai_persist_restore_set(panel.allocator, &session.remote_session_id, source.remote_session_id, AI_PERSIST_ID_BYTES);
	ai_persist_restore_set(panel.allocator, &session.last_prompt, source.last_prompt, AI_PERSIST_PROMPT_BYTES);
	session.quick_expect_edit = source.quick_expect_edit;
	session.quick_action_id = source.quick_action_id;
	ai_persist_restore_set(panel.allocator, &session.quick_title, source.quick_title, AI_PERSIST_TITLE_BYTES);
	ai_persist_restore_set(panel.allocator, &session.status, source.status, AI_PERSIST_STATUS_BYTES);
	ai_persist_restore_set(panel.allocator, &session.error, source.error, AI_PERSIST_ERROR_BYTES);
	if (source.has_usage)
	{
		session.usage.input_tokens = source.usage.input_tokens;
		session.usage.output_tokens = source.usage.output_tokens;
		session.usage.total_tokens = source.usage.total_tokens;
		session.usage.context_used = source.usage.context_used;
		session.usage.context_size = source.usage.context_size;
		session.usage.cost_amount = math::is_finite(source.usage.cost_amount) ? source.usage.cost_amount : 0.0;
		ai_persist_restore_set(panel.allocator, &session.usage.cost_currency, source.usage.cost_currency, 64);
		session.has_usage = true;
	}
	session.has_duration = source.has_duration;
	if (source.has_duration && math::is_finite(source.elapsed_ms) && source.elapsed_ms >= 0.0)
	{
		session.elapsed_ms = source.elapsed_ms;
	}
	else
	{
		session.has_duration = false;
		session.elapsed_ms = 0.0;
	}
	ai_persist_restore_history(panel.allocator, &session, source.history);
	ai_persist_restore_chips(panel, &session, source.chips);
	usz entry_start = source.entries.len > (usz)AI_PANEL_MAX_ENTRIES
		? source.entries.len - (usz)AI_PANEL_MAX_ENTRIES
		: 0;
	for (usz i = entry_start; i < source.entries.len; i++)
	{
		ai_persist_restore_entry(panel.allocator, &session, &source.entries[i]);
	}
	ai_persist_restore_config_options(panel, &session, source.config_options);
	ai_persist_restore_proposal_note(panel, &session, source.proposals);
	if (source.active)
	{
		ai_panel_safe_set(&session.status, panel.allocator, "Interrupted");
		(void)ai_panel_session_add_entry(
			panel.allocator,
			&session,
			AiPanelEntryKind.STATUS,
			"Session was interrupted when the project closed."
		);
	}
	else if (source.mode == AiPanelMode.AGENT && source.remote_session_id.len > 0 && source.agent_id.len == 0)
	{
		ai_panel_safe_set(&session.status, panel.allocator, "Error");
		ai_panel_safe_set(
			&session.error,
			panel.allocator,
			"Restored session is missing its agent id; delete this session or start a new session."
		);
		(void)ai_panel_session_add_entry(panel.allocator, &session, AiPanelEntryKind.ERROR, session.error);
	}
	panel.sessions.push(session);
	return panel.sessions.get_ref(panel.sessions.len() - 1);
}

fn void ai_panel_persist_restore_state(AiPanel* panel, AiPersistedState* state)
{
	usz count = state.sessions.len < (usz)AI_PANEL_MAX_SESSIONS ? state.sessions.len : (usz)AI_PANEL_MAX_SESSIONS;
	for (usz i = 0; i < count; i++)
	{
		AiPersistedSession* source = &state.sessions[i];
		int id                     = source.id;
		if (id <= 0 || panel.find_session_id(id) >= 0)
		{
			id = panel.next_session_id;
		}
		if (id >= panel.next_session_id) panel.next_session_id = id + 1;
		(void)ai_persist_restore_session(panel, source, id);
	}
	int selected = state.selected_session;
	if (selected < 0 || selected >= (int)panel.sessions.len())
	{
		selected = panel.sessions.len() > 0 ? 0 : -1;
	}
	panel.selected_session = selected;
	panel.transcript_pinned = state.transcript_pinned;
	double scroll = state.transcript_scroll;
	if (!math::is_finite(scroll) || scroll < 0.0)
	{
		scroll = 0.0;
	}
	if (scroll > 100000000.0) scroll = 100000000.0;
	panel.transcript_scroll = (float)scroll;
	panel.history_cursor = -1;
	panel.persist_dirty = false;
	panel.persist_last_ms = -1;
}