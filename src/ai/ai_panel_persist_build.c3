module yun::ai;

import std::collections::list;
import std::core::mem::alloc;

fn String ai_persist_safe(Allocator allocator, String text, usz max_bytes)
{
	return ai_panel_bounded_safe_copy(allocator, text, max_bytes);
}

fn String ai_persist_budget_copy(Allocator allocator, String text, usz cap, usz* budget)
{
	if (*budget == 0 || cap == 0 || text.len == 0) return "";
	usz max  = cap < *budget ? cap : *budget;
	String s = ai_panel_bounded_safe_copy(allocator, text, max);
	if (s.len <= *budget)
	{
		*budget -= s.len;
	}
	else
	{
		*budget = 0;
	}
	return s;
}

fn String ai_persist_entry_field(
	Allocator allocator,
	String text,
	usz cap,
	usz* entry_room,
	usz* transcript_room,
	bool rich
)
{
	usz room = *entry_room < *transcript_room ? *entry_room : *transcript_room;
	if (room == 0 || cap == 0 || text.len == 0) return "";
	usz max  = cap < room ? cap : room;
	String s = rich
		? ai_panel_bounded_rich_safe_copy(allocator, text, max)
		: ai_panel_bounded_safe_copy(allocator, text, max);
	if (s.len <= *entry_room)
	{
		*entry_room -= s.len;
	}
	else
	{
		*entry_room = 0;
	}
	if (s.len <= *transcript_room)
	{
		*transcript_room -= s.len;
	}
	else
	{
		*transcript_room = 0;
	}
	return s;
}

fn bool ai_persist_session_active(AiPanelSession* session)
{
	return session.streaming || session.awaiting_session || session.awaiting_acp_init || session.has_pending_prompt
		|| session.request.active()
		|| session.session_request.active()
		|| session.config_request.active();
}

fn AiPersistedUsage ai_persist_build_usage(Allocator allocator, AiUsage* usage)
{
	return {
		.input_tokens = usage.input_tokens,
		.output_tokens = usage.output_tokens,
		.total_tokens = usage.total_tokens,
		.context_used = usage.context_used,
		.context_size = usage.context_size,
		.cost_amount = usage.cost_amount,
		.cost_currency = ai_persist_safe(allocator, usage.cost_currency, 64),
	};
}

fn String[] ai_persist_build_history(Allocator allocator, AiPanelSession* session)
{
	List{String} reverse;
	reverse.init(allocator);
	usz budget = AI_PERSIST_HISTORY_TOTAL_BYTES;
	for (sz i = session.history.len(); i > 0 && reverse.len() < (sz)AI_PANEL_MAX_HISTORY; i--)
	{
		if (budget == 0) break;
		usz cap     = AI_PERSIST_HISTORY_ENTRY_BYTES < budget ? AI_PERSIST_HISTORY_ENTRY_BYTES : budget;
		String safe = ai_persist_budget_copy(allocator, session.history.get(i - 1), cap, &budget);
		if (safe.len == 0) continue;
		reverse.push(safe);
	}
	String[] result = alloc::new_array(allocator, String, reverse.len());
	for (sz i = 0; i < reverse.len(); i++)
	{
		result[i] = reverse.get(reverse.len() - 1 - i);
	}
	return result;
}

fn AiPersistedChip[] ai_persist_build_chips(Allocator allocator, AiPanelSession* session)
{
	sz count                 = session.chips.len() < (sz)AI_PANEL_MAX_CHIPS
		? session.chips.len()
		: (sz)AI_PANEL_MAX_CHIPS;
	AiPersistedChip[] result = alloc::new_array(allocator, AiPersistedChip, count);
	for (sz i = 0; i < count; i++)
	{
		AiPanelChip* chip = session.chips.get_ref(i);
		result[i] = {
			.label = ai_persist_safe(allocator, chip.label, AI_PERSIST_CHIP_LABEL_BYTES),
			.kind = chip.item.kind,
			.path = ai_persist_safe(allocator, chip.item.path, AI_PERSIST_CHIP_PATH_BYTES),
			.start_line = chip.item.start_line,
			.end_line = chip.item.end_line,
		};
	}
	return result;
}

fn AiPersistedEntry ai_persist_build_entry(Allocator allocator, AiPanelEntry* entry, usz* transcript_room)
{
	usz entry_room = AI_PANEL_MAX_ENTRY_BYTES;
	AiPersistedEntry out = {
		.kind = entry.kind,
		.expanded = !entry.collapsed,
		.has_diff = entry.has_diff,
		.text = ai_persist_entry_field(
			allocator,
			entry.text,
			AI_PANEL_MAX_ENTRY_BYTES,
			&entry_room,
			transcript_room,
			true
		),
	};
	out.tool_call_id = ai_persist_entry_field(
		allocator,
		entry.tool_call_id,
		AI_PANEL_TOOL_ID_BYTES,
		&entry_room,
		transcript_room,
		false
	);
	out.tool_call_key = ai_persist_entry_field(
		allocator,
		entry.tool_call_key,
		AI_PANEL_TOOL_KEY_BYTES,
		&entry_room,
		transcript_room,
		false
	);
	out.tool_title = ai_persist_entry_field(
		allocator,
		entry.tool_title,
		AI_PANEL_TOOL_TITLE_BYTES,
		&entry_room,
		transcript_room,
		false
	);
	out.tool_kind = ai_persist_entry_field(
		allocator,
		entry.tool_kind,
		AI_PANEL_TOOL_KIND_BYTES,
		&entry_room,
		transcript_room,
		false
	);
	out.tool_status = ai_persist_entry_field(
		allocator,
		entry.tool_status,
		AI_PANEL_TOOL_STATUS_BYTES,
		&entry_room,
		transcript_room,
		false
	);
	out.path = ai_persist_entry_field(
		allocator,
		entry.path,
		AI_PANEL_TOOL_PATH_BYTES,
		&entry_room,
		transcript_room,
		false
	);
	out.command = ai_persist_entry_field(
		allocator,
		entry.command,
		AI_PANEL_TOOL_COMMAND_BYTES,
		&entry_room,
		transcript_room,
		false
	);
	out.diff_path = ai_persist_entry_field(
		allocator,
		entry.diff_path,
		AI_PANEL_TOOL_DIFF_PATH_BYTES,
		&entry_room,
		transcript_room,
		false
	);
	out.diff_old = ai_persist_entry_field(
		allocator,
		entry.diff_old,
		AI_PANEL_TOOL_DIFF_TEXT_BYTES,
		&entry_room,
		transcript_room,
		false
	);
	out.diff_new = ai_persist_entry_field(
		allocator,
		entry.diff_new,
		AI_PANEL_TOOL_DIFF_TEXT_BYTES,
		&entry_room,
		transcript_room,
		false
	);
	return out;
}

fn AiPersistedEntry[] ai_persist_build_entries(Allocator allocator, AiPanelSession* session)
{
	List{AiPersistedEntry} reverse;
	reverse.init(allocator);
	usz transcript_room = AI_PANEL_MAX_TRANSCRIPT_BYTES;
	for (sz i = session.entries.len(); i > 0 && reverse.len() < (sz)AI_PANEL_MAX_ENTRIES; i--)
	{
		if (transcript_room == 0) break;
		AiPersistedEntry entry = ai_persist_build_entry(allocator, session.entries.get_ref(i - 1), &transcript_room);
		reverse.push(entry);
	}
	AiPersistedEntry[] result = alloc::new_array(allocator, AiPersistedEntry, reverse.len());
	for (sz i = 0; i < reverse.len(); i++)
	{
		result[i] = reverse.get(reverse.len() - 1 - i);
	}
	return result;
}

fn AiPersistedConfigOption[] ai_persist_build_config_options(Allocator allocator, AiPanelSession* session)
{
	List{AiPersistedConfigOption} list;
	list.init(allocator);
	usz budget = AI_PERSIST_CONFIG_TOTAL_BYTES;
	for (sz i = 0; i < session.config_options.options.len() && list.len() < (sz)ACP_MAX_CONFIG_OPTIONS; i++)
	{
		if (budget < 32) break;
		AcpConfigOption* source = session.config_options.options.get_ref(i);
		AiPersistedConfigOption option = {
			.id = ai_persist_budget_copy(allocator, source.id, ACP_CONFIG_OPTION_ID_BYTES, &budget),
			.name = ai_persist_budget_copy(allocator, source.name, ACP_CONFIG_OPTION_NAME_BYTES, &budget),
			.description = ai_persist_budget_copy(
				allocator,
				source.description,
				ACP_CONFIG_OPTION_DESC_BYTES,
				&budget
			),
			.category = ai_persist_budget_copy(allocator, source.category, ACP_CONFIG_OPTION_CATEGORY_BYTES, &budget),
			.type = ai_persist_budget_copy(allocator, source.type, ACP_CONFIG_OPTION_TYPE_BYTES, &budget),
			.current_value = ai_persist_budget_copy(
				allocator,
				source.current_value,
				ACP_CONFIG_OPTION_VALUE_BYTES,
				&budget
			),
		};
		if (option.id.len == 0) continue;
		List{AiPersistedConfigValue} values;
		values.init(allocator);
		for (sz v = 0; v < source.values.len() && values.len() < (sz)AI_PERSIST_MAX_CONFIG_VALUES_PER_OPTION; v++)
		{
			if (budget < 16) break;
			AcpConfigOptionValue item = source.values.get(v);
			AiPersistedConfigValue value = {
				.value = ai_persist_budget_copy(allocator, item.value, ACP_CONFIG_OPTION_VALUE_BYTES, &budget),
				.name = ai_persist_budget_copy(allocator, item.name, ACP_CONFIG_OPTION_NAME_BYTES, &budget),
				.description = ai_persist_budget_copy(
					allocator,
					item.description,
					ACP_CONFIG_OPTION_DESC_BYTES,
					&budget
				),
			};
			if (value.value.len == 0) continue;
			values.push(value);
		}
		option.values = alloc::new_array(allocator, AiPersistedConfigValue, values.len());
		for (sz v = 0; v < values.len(); v++) option.values[v] = values.get(v);
		list.push(option);
	}
	AiPersistedConfigOption[] result = alloc::new_array(allocator, AiPersistedConfigOption, list.len());
	for (sz i = 0; i < list.len(); i++) result[i] = list.get(i);
	return result;
}

fn AiPersistedProposal[] ai_persist_build_proposals(Allocator allocator, AiPanel* panel, int session_id)
{
	List{AiPersistedProposal} list;
	list.init(allocator);
	for (sz i = 0; i < panel.proposals.len() && list.len() < (sz)AI_PANEL_MAX_PROPOSALS; i++)
	{
		AiProposal* proposal = panel.proposals.get_ref(i);
		if (proposal.session_id != session_id) continue;
		sz path_count  = proposal.files.len() < (sz)AI_PERSIST_MAX_PROPOSAL_PATHS
			? proposal.files.len()
			: (sz)AI_PERSIST_MAX_PROPOSAL_PATHS;
		String[] paths = alloc::new_array(allocator, String, path_count);
		for (sz p = 0; p < path_count; p++)
		{
			paths[p] = ai_persist_safe(allocator, proposal.files.get(p).path, AI_PERSIST_PROPOSAL_PATH_BYTES);
		}
		list.push(
			{
				.title = ai_persist_safe(allocator, proposal.title, AI_PERSIST_PROPOSAL_TITLE_BYTES),
				.status = proposal.status,
				.paths = paths,
			}
		);
	}
	AiPersistedProposal[] result = alloc::new_array(allocator, AiPersistedProposal, list.len());
	for (sz i = 0; i < list.len(); i++) result[i] = list.get(i);
	return result;
}

fn AiPersistedSession ai_persist_build_session(Allocator allocator, AiPanel* panel, AiPanelSession* session)
{
	AiPersistedSession out = {
		.id = session.id,
		.title = ai_persist_safe(allocator, session.title, AI_PERSIST_TITLE_BYTES),
		.mode = session.mode,
		.agent_id = ai_persist_safe(allocator, session.agent_id, AI_PERSIST_ID_BYTES),
		.agent_name = ai_persist_safe(allocator, session.agent_name, AI_PERSIST_ID_BYTES),
		.provider_id = ai_persist_safe(allocator, session.provider_id, AI_PERSIST_ID_BYTES),
		.provider_name = ai_persist_safe(allocator, session.provider_name, AI_PERSIST_ID_BYTES),
		.model_id = ai_persist_safe(allocator, session.model_id, AI_PERSIST_ID_BYTES),
		.remote_session_id = ai_persist_safe(allocator, session.remote_session_id, AI_PERSIST_ID_BYTES),
		.active = ai_persist_session_active(session),
		.last_prompt = ai_persist_safe(allocator, session.last_prompt, AI_PERSIST_PROMPT_BYTES),
		.quick_expect_edit = session.quick_expect_edit,
		.quick_action_id = session.quick_action_id,
		.quick_title = ai_persist_safe(allocator, session.quick_title, AI_PERSIST_TITLE_BYTES),
		.status = ai_persist_safe(allocator, session.status, AI_PERSIST_STATUS_BYTES),
		.error = ai_persist_safe(allocator, session.error, AI_PERSIST_ERROR_BYTES),
		.has_usage = session.has_usage,
		.has_duration = session.has_duration,
		.elapsed_ms = session.elapsed_ms,
	};
	if (session.has_usage) out.usage = ai_persist_build_usage(allocator, &session.usage);
	if (!session.has_usage) out.usage = { .cost_currency = "" };
	out.history = ai_persist_build_history(allocator, session);
	out.chips = ai_persist_build_chips(allocator, session);
	out.entries = ai_persist_build_entries(allocator, session);
	out.config_options = ai_persist_build_config_options(allocator, session);
	out.proposals = ai_persist_build_proposals(allocator, panel, session.id);
	return out;
}

fn AiPersistedState ai_panel_persist_build_state(AiPanel* panel, Allocator allocator)
{
	AiPersistedState state = {
		.version = AI_SESSIONS_VERSION,
		.selected_session = panel.selected_session,
		.transcript_scroll = (double)panel.transcript_scroll,
		.transcript_pinned = panel.transcript_pinned,
	};
	sz count = panel.sessions.len() < (sz)AI_PANEL_MAX_SESSIONS ? panel.sessions.len() : (sz)AI_PANEL_MAX_SESSIONS;
	state.sessions = alloc::new_array(allocator, AiPersistedSession, count);
	for (sz i = 0; i < count; i++)
	{
		state.sessions[i] = ai_persist_build_session(allocator, panel, panel.sessions.get_ref(i));
	}
	return state;
}