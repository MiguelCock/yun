module yun::ai;

import std::collections::list;
import std::core::dstring;
import std::encoding::hex;
import std::hash::sha256;

fn void ai_panel_owned_trim(Allocator allocator, String* text, usz max_bytes)
{
	if (text.len <= max_bytes) return;
	usz keep    = max_bytes > 3 ? max_bytes - 3 : max_bytes;
	usz cut     = ai_utf8_prefix_len_safe(*text, keep);
	String next = max_bytes > 3 ? string::format(allocator, "%s...", (*text)[0:cut]) : (*text)[0:cut].copy(allocator);
	if (text.len > 0) text.free(allocator);
	*text = next;
}

fn void AiPanel.add_history(&self, AiPanelSession* session, String prompt)
{
	if (!session || prompt.len == 0) return;
	if (session.history.len() >= (sz)AI_PANEL_MAX_HISTORY)
	{
		ai_str_clear(session.history.get_ref(0), self.allocator);
		session.history.remove_at(0);
	}
	session.history.push(prompt.copy(self.allocator));
	self.history_cursor = -1;
	if (self.history_draft.len > 0)
	{
		self.history_draft.free(self.allocator);
		self.history_draft = "";
	}
}

fn void ai_panel_session_append_raw(AiPanelSession* session, Allocator allocator, String chunk)
{
	if (chunk.len == 0) return;
	String clean = ai_sanitize_controls(allocator, chunk);
	if (session.raw_response.len + clean.len > AI_PANEL_MAX_RAW_RESPONSE)
	{
		usz room = AI_PANEL_MAX_RAW_RESPONSE - session.raw_response.len;
		if (room > 0)
		{
			String part = clean[0:ai_utf8_prefix_len_safe(clean, room)];
			String next = string::format(allocator, "%s%s", session.raw_response, part);
			if (session.raw_response.len > 0) session.raw_response.free(allocator);
			session.raw_response = next;
		}
		clean.free(allocator);
		return;
	}
	String next = string::format(allocator, "%s%s", session.raw_response, clean);
	clean.free(allocator);
	if (session.raw_response.len > 0) session.raw_response.free(allocator);
	session.raw_response = next;
}

fn void ai_panel_session_reset_response(AiPanelSession* session, Allocator allocator)
{
	ai_str_clear(&session.raw_response, allocator);
	session.proposal_ready = false;
	session.sanitizer.init();
	session.sanitizer_kind = AiPanelEntryKind.ASSISTANT;
}

fn void ai_panel_session_append_delta(AiPanelSession* session, Allocator allocator, AiPanelEntryKind kind, String chunk)
{
	if (chunk.len == 0) return;
	if (kind == AiPanelEntryKind.ASSISTANT)
	{
		ai_panel_session_append_raw(session, allocator, chunk);
	}
	if (session.sanitizer_kind != kind)
	{
		session.sanitizer.init();
		session.sanitizer_kind = kind;
	}
	String fed        = session.sanitizer.feed_text(allocator, chunk);
	String safe_chunk = ai_redact_text(allocator, fed);
	fed.free(allocator);
	if (safe_chunk.len == 0)
	{
		safe_chunk.free(allocator);
		return;
	}
	AiPanelEntry* target = null;
	if (session.entries.len() > 0)
	{
		AiPanelEntry* last = session.entries.get_ref(session.entries.len() - 1);
		if (last.kind == kind && last.streaming) target = last;
	}
	if (target == null)
	{
		ai_panel_owned_trim(allocator, &safe_chunk, AI_PANEL_MAX_ENTRY_BYTES);
		AiPanelEntry entry;
		entry.init(allocator, kind);
		entry.streaming = true;
		entry.text = safe_chunk;
		entry.counted_bytes = ai_panel_entry_byte_total(&entry);
		while (session.entries.len() >= (sz)AI_PANEL_MAX_ENTRIES
			|| session.transcript_bytes + entry.counted_bytes > AI_PANEL_MAX_TRANSCRIPT_BYTES)
		{
			if (session.entries.len() == 0) break;
			ai_panel_entry_clear_from_session(session, allocator, 0);
		}
		if (session.transcript_bytes + entry.counted_bytes > AI_PANEL_MAX_TRANSCRIPT_BYTES)
		{
			usz room = AI_PANEL_MAX_TRANSCRIPT_BYTES > session.transcript_bytes
				? AI_PANEL_MAX_TRANSCRIPT_BYTES - session.transcript_bytes
				: 0;
			ai_panel_owned_trim(allocator, &entry.text, room);
			entry.counted_bytes = ai_panel_entry_byte_total(&entry);
		}
		session.entries.push(entry);
		session.transcript_bytes += entry.counted_bytes;
		return;
	}
	usz entry_room      = AI_PANEL_MAX_ENTRY_BYTES > target.counted_bytes
		? AI_PANEL_MAX_ENTRY_BYTES - target.counted_bytes
		: 0;
	usz transcript_room = AI_PANEL_MAX_TRANSCRIPT_BYTES > session.transcript_bytes
		? AI_PANEL_MAX_TRANSCRIPT_BYTES - session.transcript_bytes
		: 0;
	usz room            = entry_room < transcript_room ? entry_room : transcript_room;
	if (room == 0)
	{
		safe_chunk.free(allocator);
		return;
	}
	if (safe_chunk.len > room) ai_panel_owned_trim(allocator, &safe_chunk, room);
	if (safe_chunk.len == 0)
	{
		safe_chunk.free(allocator);
		return;
	}
	String next = string::format(allocator, "%s%s", target.text, safe_chunk);
	safe_chunk.free(allocator);
	if (target.text.len > 0) target.text.free(allocator);
	target.text = next;
	ai_panel_entry_recount(session, target);
}

fn void ai_panel_session_finalize_streaming(AiPanelSession* session, Allocator allocator)
{
	for (sz i = 0; i < session.entries.len(); i++)
	{
		AiPanelEntry* entry = session.entries.get_ref(i);
		if (!entry.streaming) continue;
		entry.streaming = false;
		if (entry.kind == AiPanelEntryKind.ASSISTANT || entry.kind == AiPanelEntryKind.THOUGHT)
		{
			usz old_counted = entry.counted_bytes;
			if (session.transcript_bytes >= old_counted)
			{
				session.transcript_bytes -= old_counted;
			}
			else
			{
				session.transcript_bytes = 0;
			}
			entry.counted_bytes = 0;
			String safe     = ai_sanitize_rich_display(allocator, entry.text);
			String redacted = ai_redact_text(allocator, safe);
			safe.free(allocator);
			ai_panel_owned_trim(allocator, &redacted, AI_PANEL_MAX_ENTRY_BYTES);
			if (entry.text.len > 0) entry.text.free(allocator);
			entry.text = redacted;
			entry.counted_bytes = ai_panel_entry_byte_total(entry);
			while (session.transcript_bytes + entry.counted_bytes > AI_PANEL_MAX_TRANSCRIPT_BYTES
				&& session.entries.len() > 1)
			{
				sz victim = i == 0 ? 1 : 0;
				ai_panel_entry_clear_from_session(session, allocator, victim);
				if (victim < i) i--;
				entry = session.entries.get_ref(i);
			}
			if (session.transcript_bytes + entry.counted_bytes > AI_PANEL_MAX_TRANSCRIPT_BYTES)
			{
				usz other     = entry.counted_bytes > entry.text.len ? entry.counted_bytes - entry.text.len : 0;
				usz room      = AI_PANEL_MAX_TRANSCRIPT_BYTES > session.transcript_bytes
					? AI_PANEL_MAX_TRANSCRIPT_BYTES - session.transcript_bytes
					: 0;
				usz text_room = room > other ? room - other : 0;
				ai_panel_owned_trim(allocator, &entry.text, text_room);
				entry.counted_bytes = ai_panel_entry_byte_total(entry);
			}
			session.transcript_bytes += entry.counted_bytes;
		}
	}
}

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
	usz cap     = max_bytes < *remaining ? max_bytes : *remaining;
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

fn void ai_panel_session_set_usage(AiPanelSession* session, Allocator allocator, AiUsage* usage)
{
	if (!usage
		|| usage.context_size == 0 && usage.context_used == 0 && usage.input_tokens == 0 && usage.output_tokens == 0
			&& usage.total_tokens == 0
			&& usage.cost_amount == 0.0
			&& usage.cost_currency.len == 0)
	{
		return;
	}
	session.has_usage = true;
	if (usage.input_tokens > 0) session.usage.input_tokens = usage.input_tokens;
	if (usage.output_tokens > 0) session.usage.output_tokens = usage.output_tokens;
	if (usage.total_tokens > 0)
	{
		session.usage.total_tokens = usage.total_tokens;
	}
	else if (session.usage.input_tokens > 0 || session.usage.output_tokens > 0)
	{
		session.usage.total_tokens = session.usage.input_tokens + session.usage.output_tokens;
	}
	if (usage.context_size > 0 || usage.context_used > 0)
	{
		session.usage.context_used = usage.context_used;
		session.usage.context_size = usage.context_size;
	}
	if (usage.cost_amount != 0.0 || usage.cost_currency.len > 0)
	{
		session.usage.cost_amount = usage.cost_amount;
		String currency = ai_panel_bounded_safe_copy(allocator, usage.cost_currency, 32);
		ai_str_set(&session.usage.cost_currency, allocator, currency);
		currency.free(allocator);
	}
}

fn bool ai_panel_session_has_usage(AiPanelSession* session)
{
	if (!session || !session.has_usage) return false;
	return session.usage.input_tokens > 0 || session.usage.output_tokens > 0 || session.usage.context_size > 0
		|| session.usage.cost_currency.len > 0
		|| session.usage.cost_amount != 0.0
		|| session.has_duration;
}

fn String ai_panel_session_usage_text(Allocator allocator, AiPanelSession* session)
{
	if (!session || !session.has_usage) return "";
	DString out;
	out.init(allocator, 96);
	bool has_part = false;
	if (session.usage.input_tokens > 0 || session.usage.output_tokens > 0)
	{
		(void)out.appendf("tokens %d/%d", (long)session.usage.input_tokens, (long)session.usage.output_tokens);
		has_part = true;
	}
	if (session.usage.context_size > 0)
	{
		if (has_part) out.append_string(" | ");
		(void)out.appendf("context %d/%d", (long)session.usage.context_used, (long)session.usage.context_size);
		has_part = true;
	}
	if (session.usage.cost_currency.len > 0 || session.usage.cost_amount != 0.0)
	{
		if (has_part) out.append_string(" | ");
		if (session.usage.cost_currency.len > 0)
		{
			(void)out.appendf("cost %.4f %s", (double)session.usage.cost_amount, session.usage.cost_currency);
		}
		else
		{
			(void)out.appendf("cost %.4f", (double)session.usage.cost_amount);
		}
		has_part = true;
	}
	if (session.has_duration)
	{
		if (has_part) out.append_string(" | ");
		(void)out.appendf("%.1fs", (double)(session.elapsed_ms / 1000.0));
		has_part = true;
	}
	if (!has_part)
	{
		out.free();
		return "";
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn void AiPanel.add_chip(&self, AiPanelSession* session, String label, AiContextItem item)
{
	if (!session) return;
	for (sz i = 0; i < session.chips.len(); i++)
	{
		AiContextItem* existing = &session.chips.get_ref(i).item;
		if (existing.kind == item.kind && existing.path.compare_to(
			item.path
		) == 0 && existing.start_line == item.start_line && existing.end_line == item.end_line)
		{
			item.destroy(self.allocator);
			return;
		}
	}
	if (session.chips.len() >= (sz)AI_PANEL_MAX_CHIPS)
	{
		item.destroy(self.allocator);
		return;
	}
	AiPanelChip chip = { .label = ai_panel_safe_copy(self.allocator, label), .item = item };
	session.chips.push(chip);
}

fn void AiPanel.remove_chip(&self, AiPanelSession* session, int index)
{
	if (!session || index < 0 || index >= (int)session.chips.len()) return;
	session.chips.get_ref((sz)index).destroy(self.allocator);
	session.chips.remove_at((sz)index);
}

fn void ai_panel_free_proposal_list(List{AiProposal}* list, Allocator allocator)
{
	for (sz i = 0; i < list.len(); i++)
	{
		list.get_ref(i).destroy(allocator);
	}
	list.free();
}

fn int AiPanel.add_proposal(&self, int session_id, String title, AiProposal proposal)
{
	if (self.proposals.len() >= (sz)AI_PANEL_MAX_PROPOSALS)
	{
		self.proposals.get_ref(0).destroy(self.allocator);
		self.proposals.remove_at(0);
		if (self.selected_proposal > 0)
		{
			self.selected_proposal--;
		}
		else
		{
			self.selected_proposal = -1;
		}
	}
	proposal.id = self.next_session_id * 100 + (int)self.proposals.len();
	proposal.session_id = session_id;
	proposal.title = ai_panel_safe_copy(self.allocator, title);
	self.proposals.push(proposal);
	self.selected_proposal = (int)self.proposals.len() - 1;
	self.selected_file = 0;
	self.show_diff = true;
	return self.selected_proposal;
}

fn AiProposal* AiPanel.active_proposal(&self)
{
	if (self.selected_proposal < 0 || self.selected_proposal >= (int)self.proposals.len()) return null;
	return self.proposals.get_ref((sz)self.selected_proposal);
}

fn AiProposal* AiPanel.latest_proposal_for_session(&self, int session_id)
{
	for (sz i = self.proposals.len(); i > 0; i--)
	{
		AiProposal* proposal = self.proposals.get_ref(i - 1);
		if (proposal.session_id == session_id) return proposal;
	}
	return null;
}