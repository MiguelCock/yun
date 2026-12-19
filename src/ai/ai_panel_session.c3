module yun::ai;

import std::collections::list;
import std::core::dstring;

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
	String safe_chunk = "";
	if (session.sanitizer_kind != kind)
	{
		session.sanitizer.init();
		session.sanitizer_kind = kind;
	}
	String fed      = session.sanitizer.feed_text(allocator, chunk);
	String redacted = ai_redact_text(allocator, fed);
	fed.free(allocator);
	safe_chunk = redacted;
	AiPanelEntry* target = null;
	if (session.entries.len() > 0)
	{
		AiPanelEntry* last = session.entries.get_ref(session.entries.len() - 1);
		if (last.kind == kind && last.streaming) target = last;
	}
	if (target == null)
	{
		AiPanelEntry entry;
		entry.init(allocator, kind);
		entry.streaming = true;
		if (session.entries.len() >= (sz)AI_PANEL_MAX_ENTRIES)
		{
			ai_panel_entry_clear_from_session(session, allocator, 0);
		}
		entry.text = safe_chunk;
		if (entry.text.len > AI_PANEL_MAX_ENTRY_BYTES)
		{
			usz cut          = ai_utf8_prefix_len_safe(entry.text, AI_PANEL_MAX_ENTRY_BYTES - 3);
			String truncated = string::format(allocator, "%s...", entry.text[0:cut]);
			entry.text.free(allocator);
			entry.text = truncated;
		}
		session.entries.push(entry);
		session.transcript_bytes += entry.text.len;
		return;
	}
	if (target.text.len + safe_chunk.len > AI_PANEL_MAX_ENTRY_BYTES
		|| session.transcript_bytes + safe_chunk.len > AI_PANEL_MAX_TRANSCRIPT_BYTES)
	{
		safe_chunk.free(allocator);
		return;
	}
	String next = string::format(allocator, "%s%s", target.text, safe_chunk);
	safe_chunk.free(allocator);
	usz old_len = target.text.len;
	if (old_len > 0) target.text.free(allocator);
	session.transcript_bytes -= old_len;
	target.text = next;
	session.transcript_bytes += target.text.len;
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
			String safe     = ai_sanitize_display(allocator, entry.text);
			String redacted = ai_redact_text(allocator, safe);
			safe.free(allocator);
			session.transcript_bytes -= entry.text.len;
			if (entry.text.len > 0) entry.text.free(allocator);
			entry.text = redacted;
			session.transcript_bytes += entry.text.len;
		}
	}
}

fn AiPanelEntry* ai_panel_session_find_tool(AiPanelSession* session, String tool_call_id)
{
	if (tool_call_id.len == 0) return null;
	for (sz i = session.entries.len(); i > 0; i--)
	{
		AiPanelEntry* entry = session.entries.get_ref(i - 1);
		if (entry.kind == AiPanelEntryKind.TOOL && entry.tool_call_id.compare_to(tool_call_id) == 0) return entry;
	}
	return null;
}

fn void ai_panel_session_tool_event(AiPanelSession* session, Allocator allocator, AiEvent* event)
{
	AiPanelEntry* entry = ai_panel_session_find_tool(session, event.tool_call_id);
	if (entry == null)
	{
		AiPanelEntry created;
		created.init(allocator, AiPanelEntryKind.TOOL);
		created.streaming = false;
		created.tool_call_id = event.tool_call_id.copy(allocator);
		if (session.entries.len() >= (sz)AI_PANEL_MAX_ENTRIES)
		{
			ai_panel_entry_clear_from_session(session, allocator, 0);
		}
		session.entries.push(created);
		entry = session.entries.get_ref(session.entries.len() - 1);
	}
	ai_panel_safe_set(&entry.tool_title, allocator, event.tool_title);
	ai_panel_safe_set(&entry.tool_kind, allocator, event.tool_kind);
	ai_panel_safe_set(&entry.tool_status, allocator, event.tool_status);
	ai_panel_safe_set(&entry.path, allocator, event.path);
	ai_panel_safe_set(&entry.command, allocator, event.command);
	if (event.text.len > 0)
	{
		ai_panel_safe_set(&entry.text, allocator, event.text);
	}
	if (event.has_diff)
	{
		entry.has_diff = true;
		ai_panel_safe_set(&entry.diff_path, allocator, event.diff_path);
		ai_panel_safe_set(&entry.diff_old, allocator, event.diff_old_text);
		ai_panel_safe_set(&entry.diff_new, allocator, event.diff_new_text);
	}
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
		ai_str_set(&session.usage.cost_currency, allocator, usage.cost_currency);
		String redacted = ai_redact_text(allocator, session.usage.cost_currency);
		ai_str_set(&session.usage.cost_currency, allocator, redacted);
		redacted.free(allocator);
	}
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