module yun::ai;

import std::encoding::hex;
import std::hash::sha256;
import std::math;

fn AiPanelEntry* ai_panel_session_find_tool(AiPanelSession* session, String tool_call_id)
{
	if (tool_call_id.len == 0) return null;
	for (sz i = session.entries.len(); i > 0; i--)
	{
		AiPanelEntry* entry = session.entries.get_ref(i - 1);
		if (entry.kind == AiPanelEntryKind.TOOL && entry.tool_call_key.compare_to(tool_call_id) == 0) return entry;
	}
	return null;
}

fn String ai_panel_tool_correlation_key(Allocator allocator, String tool_call_id)
{
	if (tool_call_id.len == 0) return "";
	if (tool_call_id.len <= AI_PANEL_TOOL_KEY_BYTES)
	{
		return string::format(allocator, "raw:%s", tool_call_id);
	}
	char[32] digest = sha256::hash(tool_call_id);
	String encoded  = hex::encode(allocator, digest[..]);
	String key      = string::format(allocator, "h:%s", encoded);
	encoded.free(allocator);
	return key;
}

fn void ai_panel_tool_candidate_set(Allocator allocator, String* field, String value, usz max_bytes, usz* remaining)
{
	if (*remaining == 0 || value.len == 0)
	{
		*field = "";
		return;
	}
	usz cap     = math::min(max_bytes, *remaining);
	String safe = ai_panel_bounded_safe_copy(allocator, value, cap);
	if (*remaining >= safe.len)
	{
		*remaining -= safe.len;
	}
	else
	{
		*remaining = 0;
	}
	*field = safe;
}

fn void ai_panel_session_tool_event(AiPanelSession* session, Allocator allocator, AiEvent* event)
{
	String raw_key    =  ai_panel_tool_correlation_key(allocator, event.tool_call_id);
	sz existing_index = -1;
	AiPanelEntry* old =  null;
	if (raw_key.len > 0)
	{
		for (sz i = session.entries.len(); i > 0; i--)
		{
			AiPanelEntry* entry = session.entries.get_ref(i - 1);
			if (entry.kind == AiPanelEntryKind.TOOL && entry.tool_call_key.compare_to(raw_key) == 0)
			{
				existing_index = (sz)(i - 1);
				old = entry;
				break;
			}
		}
	}
	String old_text      = old ? old.text : "";
	String old_diff_path = old ? old.diff_path : "";
	String old_diff_old  = old ? old.diff_old : "";
	String old_diff_new  = old ? old.diff_new : "";
	bool old_has_diff    = old ? old.has_diff : false;
	AiPanelEntry candidate;
	candidate.init(allocator, AiPanelEntryKind.TOOL);
	candidate.streaming = false;
	candidate.tool_call_key = raw_key;
	raw_key = "";
	usz remaining = AI_PANEL_MAX_ENTRY_BYTES > candidate.tool_call_key.len
		? AI_PANEL_MAX_ENTRY_BYTES - candidate.tool_call_key.len
		: 0;
	ai_panel_tool_candidate_set(
		allocator,
		&candidate.tool_call_id,
		event.tool_call_id,
		AI_PANEL_TOOL_ID_BYTES,
		&remaining
	);
	ai_panel_tool_candidate_set(
		allocator,
		&candidate.tool_title,
		event.tool_title,
		AI_PANEL_TOOL_TITLE_BYTES,
		&remaining
	);
	ai_panel_tool_candidate_set(allocator, &candidate.tool_kind, event.tool_kind, AI_PANEL_TOOL_KIND_BYTES, &remaining);
	ai_panel_tool_candidate_set(
		allocator,
		&candidate.tool_status,
		event.tool_status,
		AI_PANEL_TOOL_STATUS_BYTES,
		&remaining
	);
	ai_panel_tool_candidate_set(allocator, &candidate.path, event.path, AI_PANEL_TOOL_PATH_BYTES, &remaining);
	ai_panel_tool_candidate_set(allocator, &candidate.command, event.command, AI_PANEL_TOOL_COMMAND_BYTES, &remaining);
	String text_value = event.text.len > 0 ? event.text : old_text;
	ai_panel_tool_candidate_set(allocator, &candidate.text, text_value, AI_PANEL_TOOL_TEXT_BYTES, &remaining);
	bool has_diff = old_has_diff || event.has_diff;
	candidate.has_diff = has_diff;
	ai_panel_tool_candidate_set(
		allocator,
		&candidate.diff_path,
		event.has_diff ? event.diff_path : old_diff_path,
		AI_PANEL_TOOL_DIFF_PATH_BYTES,
		&remaining
	);
	ai_panel_tool_candidate_set(
		allocator,
		&candidate.diff_old,
		event.has_diff ? event.diff_old_text : old_diff_old,
		AI_PANEL_TOOL_DIFF_TEXT_BYTES,
		&remaining
	);
	ai_panel_tool_candidate_set(
		allocator,
		&candidate.diff_new,
		event.has_diff ? event.diff_new_text : old_diff_new,
		AI_PANEL_TOOL_DIFF_TEXT_BYTES,
		&remaining
	);
	candidate.counted_bytes = ai_panel_entry_byte_total(&candidate);
	if (existing_index >= 0)
	{
		usz old_counted = session.entries.get(existing_index).counted_bytes;
		if (session.transcript_bytes >= old_counted)
		{
			session.transcript_bytes -= old_counted;
		}
		else
		{
			session.transcript_bytes = 0;
		}
		session.entries.get_ref(existing_index).destroy(allocator);
		while (session.transcript_bytes + candidate.counted_bytes > AI_PANEL_MAX_TRANSCRIPT_BYTES)
		{
			sz victim = -1;
			for (sz i = 0; i < session.entries.len(); i++)
			{
				if (i == existing_index) continue;
				victim = i;
				break;
			}
			if (victim < 0) break;
			ai_panel_entry_clear_from_session(session, allocator, victim);
			if (victim < existing_index) existing_index--;
		}
		if (session.transcript_bytes + candidate.counted_bytes > AI_PANEL_MAX_TRANSCRIPT_BYTES)
		{
			usz room = AI_PANEL_MAX_TRANSCRIPT_BYTES > session.transcript_bytes
				? AI_PANEL_MAX_TRANSCRIPT_BYTES - session.transcript_bytes
				: 0;
			ai_panel_owned_trim(allocator, &candidate.text, room);
			candidate.counted_bytes = ai_panel_entry_byte_total(&candidate);
		}
		*session.entries.get_ref(existing_index) = candidate;
		session.transcript_bytes += candidate.counted_bytes;
		return;
	}
	while (session.entries.len() >= (sz)AI_PANEL_MAX_ENTRIES
		|| session.transcript_bytes + candidate.counted_bytes > AI_PANEL_MAX_TRANSCRIPT_BYTES)
	{
		if (session.entries.len() == 0) break;
		ai_panel_entry_clear_from_session(session, allocator, 0);
	}
	if (session.transcript_bytes + candidate.counted_bytes > AI_PANEL_MAX_TRANSCRIPT_BYTES)
	{
		usz room = AI_PANEL_MAX_TRANSCRIPT_BYTES > session.transcript_bytes
			? AI_PANEL_MAX_TRANSCRIPT_BYTES - session.transcript_bytes
			: 0;
		ai_panel_owned_trim(allocator, &candidate.text, room);
		candidate.counted_bytes = ai_panel_entry_byte_total(&candidate);
	}
	session.entries.push(candidate);
	session.transcript_bytes += candidate.counted_bytes;
}