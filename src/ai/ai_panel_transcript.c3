module yun::ai;

import std::collections::list;
import std::core::dstring;
import yun::input;

fn void AiPanel.clear_transcript_selection(&self)
{
	self.transcript_selecting = false;
	self.transcript_selection_dragging = false;
	self.transcript_has_selection = false;
	self.transcript_text_focused = false;
	self.transcript_sel_anchor = 0;
	self.transcript_sel_focus = 0;
	self.transcript_preferred_x = 0.0f;
	self.transcript_has_preferred_x = false;
	self.transcript_drag_x = 0.0f;
	self.transcript_drag_y = 0.0f;
	self.transcript_drag_moved = false;
	self.transcript_selection_hash = 0;
}

fn void AiPanel.clear_transcript_session(&self, int index)
{
	self.clear_transcript_selection();
	AiPanelSession* session = self.session_at(index);
	if (!session) return;
	for (sz i = 0; i < session.entries.len(); i++)
	{
		session.entries.get_ref(i).destroy(self.allocator);
	}
	session.entries.clear();
	session.transcript_bytes = 0;
	session.proposal_ready = false;
	ai_str_clear(&session.raw_response, self.allocator);
	session.sanitizer.init();
	session.sanitizer_kind = AiPanelEntryKind.ASSISTANT;
	self.transcript_scroll = 0.0f;
	self.transcript_pinned = true;
	self.persist_dirty = true;
}

fn String ai_panel_bounded_copy(Allocator allocator, String text, usz max_bytes)
{
	if (text.len == 0 || max_bytes == 0) return "";
	if (text.len <= max_bytes) return text.copy(allocator);
	usz cut = ai_utf8_prefix_len_safe(text, max_bytes);
	return text[0:cut].copy(allocator);
}

fn void AiPanel.clipboard_set(&self, String text)
{
	ai_str_clear(&self.clipboard, self.allocator);
	if (text.len > 0)
	{
		self.clipboard = ai_panel_bounded_copy(self.allocator, text, 256 * 1024);
		input::clipboard_set(self.clipboard);
	}
}

fn String AiPanel.transcript_copy_text(&self, Allocator allocator, bool last_message_only)
{
	AiPanelSession* session = self.active_session();
	if (!session || session.entries.len() == 0) return "";
	DString out;
	out.init(allocator, 256);
	sz start = 0;
	if (last_message_only)
	{
		start = -1;
		for (sz i = session.entries.len(); i > 0; i--)
		{
			AiPanelEntry* entry = session.entries.get_ref(i - 1);
			if (entry.kind == AiPanelEntryKind.USER || entry.kind == AiPanelEntryKind.ASSISTANT)
			{
				if (entry.text.len > 0)
				{
					start = (sz)(i - 1);
					break;
				}
			}
		}
		if (start < 0)
		{
			for (sz i = session.entries.len(); i > 0; i--)
			{
				AiPanelEntry* entry = session.entries.get_ref(i - 1);
				if (entry.text.len > 0)
				{
					start = (sz)(i - 1);
					break;
				}
			}
		}
		if (start < 0)
		{
			out.free();
			return "";
		}
	}
	usz max_bytes = 256 * 1024;
	for (sz i = start; i < session.entries.len(); i++)
	{
		AiPanelEntry* entry = session.entries.get_ref(i);
		if (entry.text.len == 0) continue;
		String label = "";
		if (!last_message_only)
		{
			switch (entry.kind)
			{
				case AiPanelEntryKind.USER:
					label = "You: ";
				case AiPanelEntryKind.ASSISTANT:
					label = "AI: ";
				case AiPanelEntryKind.THOUGHT:
					label = "Thinking: ";
				case AiPanelEntryKind.TOOL:
					label = "Tool: ";
				case AiPanelEntryKind.PLAN:
					label = "Plan: ";
				case AiPanelEntryKind.ERROR:
					label = "Error: ";
				case AiPanelEntryKind.STATUS:
					label = "";
			}
		}
		usz label_len = label.len;
		usz out_len   = (usz)out.len();
		usz room      = max_bytes > out_len ? max_bytes - out_len : 0;
		if (room == 0) break;
		if (out.len() > 0)
		{
			if (room < 2) break;
			out.append_string("\n\n");
			room -= 2;
		}
		if (label_len > room) label_len = room;
		out.append_bytes(label[0:label_len]);
		room -= label_len;
		String plain   = ai_sanitize_strip_ansi(allocator, entry.text);
		usz text_len   = plain.len < room ? plain.len : ai_utf8_prefix_len_safe(plain, room);
		bool truncated = text_len < plain.len;
		out.append_bytes(plain[0:text_len]);
		plain.free(allocator);
		if (truncated) break;
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn void ai_panel_entry_clear_from_session(AiPanelSession* session, Allocator allocator, sz index)
{
	if (index < 0 || index >= session.entries.len()) return;
	AiPanelEntry* entry = session.entries.get_ref(index);
	if (session.transcript_bytes >= entry.counted_bytes)
	{
		session.transcript_bytes -= entry.counted_bytes;
	}
	else
	{
		session.transcript_bytes = 0;
	}
	entry.destroy(allocator);
	session.entries.remove_at(index);
}

fn AiPanelEntry* ai_panel_session_add_entry(
	Allocator allocator,
	AiPanelSession* session,
	AiPanelEntryKind kind,
	String text
)
{
	AiPanelEntry entry;
	entry.init(allocator, kind);
	entry.text = ai_panel_bounded_rich_safe_copy(allocator, text, AI_PANEL_MAX_ENTRY_BYTES);
	entry.streaming = false;
	entry.counted_bytes = ai_panel_entry_byte_total(&entry);
	while (session.entries.len() >= (sz)AI_PANEL_MAX_ENTRIES
		|| session.transcript_bytes + entry.counted_bytes > AI_PANEL_MAX_TRANSCRIPT_BYTES)
	{
		if (session.entries.len() == 0) break;
		ai_panel_entry_clear_from_session(session, allocator, 0);
	}
	if (session.transcript_bytes + entry.counted_bytes > AI_PANEL_MAX_TRANSCRIPT_BYTES)
	{
		usz room       = AI_PANEL_MAX_TRANSCRIPT_BYTES > session.transcript_bytes
			? AI_PANEL_MAX_TRANSCRIPT_BYTES - session.transcript_bytes
			: 0;
		usz keep       = room > 3 ? room - 3 : room;
		usz cut        = ai_utf8_prefix_len_safe(entry.text, keep);
		String trimmed = room > 3
			? string::format(allocator, "%s...", entry.text[0:cut])
			: entry.text[0:cut].copy(allocator);
		entry.text.free(allocator);
		entry.text = trimmed;
		entry.counted_bytes = ai_panel_entry_byte_total(&entry);
	}
	session.entries.push(entry);
	session.transcript_bytes += entry.counted_bytes;
	return session.entries.get_ref(session.entries.len() - 1);
}

fn usz ai_utf8_prefix_len_safe(String text, usz max_bytes)
{
	if (max_bytes >= text.len) return text.len;
	usz end = max_bytes;
	while (end > 0 && (((int)text[end] & 0xC0) == 0x80)) end--;
	return end;
}

fn void AiPanel.add_status(&self, int session_index, String text)
{
	AiPanelSession* session = self.session_at(session_index);
	if (!session) return;
	(void)ai_panel_session_add_entry(self.allocator, session, AiPanelEntryKind.STATUS, text);
}

fn String ai_panel_agent_error_hint(AiPanelSession* session, String text)
{
	if (!session || session.mode != AiPanelMode.AGENT) return "";
	if (text.contains("Settings > Integrations > AI")) return "";
	if (text.contains(
		"not found"
	) || text.contains(
		"Not found"
	) || text.contains(
		"No such file"
	) || text.contains("failed to start ACP agent") || text.contains("command not found"))
	{
		if (session.agent_id.compare_to("opencode") == 0)
		{
			return "Install OpenCode or set the ACP agent command in Settings > Integrations > AI.";
		}
		return "Install the ACP agent or set the ACP agent command in Settings > Integrations > AI.";
	}
	if (text.contains(
		"auth"
	) || text.contains(
		"Auth"
	) || text.contains(
		"login"
	) || text.contains(
		"Login"
	) || text.contains(
		"credential"
	) || text.contains("Credential") || text.contains("Unauthorized") || text.contains("unauthorized"))
	{
		if (session.agent_id.compare_to("opencode") == 0)
		{
			return "If OpenCode needs login, run `opencode auth login` in the console, then Retry.";
		}
		return "Check the agent login in its native CLI, then Retry.";
	}
	if (text.contains("timed out") || text.contains("timeout") || text.contains("Timeout"))
	{
		return "The agent request timed out. Retry, or check the agent in the console if it is stuck.";
	}
	if (text.contains("does not support session/load"))
	{
		return "The ACP agent does not support session/load; start a new thread or choose an agent with loadSession support in Settings > Integrations > AI.";
	}
	if (text.contains("session/load"))
	{
		return "Check the ACP session id and that the agent still has that session for this project, then Retry or start a new thread.";
	}
	return "";
}

fn void AiPanel.add_error(&self, int session_index, String text)
{
	AiPanelSession* session = self.session_at(session_index);
	if (!session) return;
	String shown = text;
	String hint  = ai_panel_agent_error_hint(session, text);
	if (hint.len > 0)
	{
		shown = string::format(self.allocator, "%s\n%s", text, hint);
	}
	ai_panel_safe_set(&session.error, self.allocator, shown);
	self.set_session_status(session_index, "Error");
	(void)ai_panel_session_add_entry(self.allocator, session, AiPanelEntryKind.ERROR, shown);
	if (hint.len > 0) shown.free(self.allocator);
	self.persist_dirty = true;
}

fn void AiPanel.set_session_status(&self, int session_index, String text)
{
	AiPanelSession* session = self.session_at(session_index);
	if (!session) return;
	ai_panel_safe_set(&session.status, self.allocator, text);
	self.persist_dirty = true;
}

fn void AiPanel.clear_session_status(&self, int session_index)
{
	AiPanelSession* session = self.session_at(session_index);
	if (!session) return;
	ai_str_clear(&session.status, self.allocator);
	ai_str_clear(&session.error, self.allocator);
	self.persist_dirty = true;
}

fn bool ai_panel_session_any_collapsible_expanded(AiPanelSession* session)
{
	if (!session) return false;
	for (sz i = 0; i < session.entries.len(); i++)
	{
		AiPanelEntry* entry = session.entries.get_ref(i);
		if (ai_panel_entry_collapsible(entry.kind) && !entry.collapsed) return true;
	}
	return false;
}

fn void AiPanel.toggle_activity_expanded(&self, AiPanelSession* session)
{
	if (!session) return;
	bool expand  = !ai_panel_session_any_collapsible_expanded(session);
	bool changed = false;
	for (sz i = 0; i < session.entries.len(); i++)
	{
		AiPanelEntry* entry = session.entries.get_ref(i);
		if (!ai_panel_entry_collapsible(entry.kind)) continue;
		if (entry.collapsed != expand) changed = true;
		entry.collapsed = !expand;
	}
	if (changed) self.persist_dirty = true;
}

fn bool ai_panel_session_active_work(AiPanelSession* session)
{
	if (!session) return false;
	return session.streaming || session.awaiting_session || session.awaiting_acp_init || session.has_pending_prompt
		|| session.request.active()
		|| session.session_request.active()
		|| session.config_request.active();
}

fn bool AiPanel.has_active_work(&self)
{
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		if (ai_panel_session_active_work(self.sessions.get_ref(i))) return true;
	}
	return self.permissions.len() > 0;
}

fn bool AiPanel.has_model_work(&self)
{
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		AiPanelSession* session = self.sessions.get_ref(i);
		if (session.mode == AiPanelMode.MODEL && (session.streaming || session.request.active())) return true;
	}
	return false;
}

fn bool AiPanel.has_other_model_work(&self, int session_index)
{
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		if ((int)i == session_index) continue;
		AiPanelSession* session = self.sessions.get_ref(i);
		if (session.mode == AiPanelMode.MODEL && (session.streaming || session.request.active())) return true;
	}
	return false;
}

fn bool AiPanel.has_agent_work(&self)
{
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		AiPanelSession* session = self.sessions.get_ref(i);
		if (session.mode == AiPanelMode.AGENT && ai_panel_session_active_work(session)) return true;
	}
	return self.permissions.len() > 0;
}