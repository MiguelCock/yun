module yun::ai;

import std::collections::list;
import std::core::dstring;

fn void AiPanel.init(&self, Allocator allocator)
{
	*self = { };
	self.allocator = allocator;
	self.visible = false;
	self.focused = false;
	self.consumed = false;
	self.selected_session = -1;
	self.next_session_id = 1;
	self.selected_proposal = -1;
	self.selected_file = 0;
	self.show_diff = false;
	self.sessions.init(allocator);
	self.proposals.init(allocator);
	self.permissions.init(allocator);
	self.allowed_rules.init(allocator);
	self.prompt = "";
	self.caret = 0;
	self.anchor = 0;
	self.transcript_scroll = 0.0f;
	self.transcript_pinned = true;
	self.transcript_selecting = false;
	self.transcript_selection_dragging = false;
	self.transcript_has_selection = false;
	self.transcript_text_focused = false;
	self.transcript_sel_anchor = 0;
	self.transcript_sel_focus = 0;
	self.transcript_selection_hash = 0;
	self.prompt_scroll = 0.0f;
	self.history_cursor = -1;
	self.history_draft = "";
	self.prompt_drag = false;
	self.permission_selected = -1;
	self.tabs_scroll = 0;
	self.clipboard = "";
	self.renaming = false;
	self.rename_session_index = -1;
	self.rename_text = "";
	self.rename_caret = 0;
	self.context_menu_target = AiPanelMenuTarget.NONE;
	self.context_menu_session_index = -1;
	self.context_menu_open = false;
	self.context_menu_selected = 0;
	self.context_menu_x = 0.0f;
	self.context_menu_y = 0.0f;
	self.chooser_kind = AiPanelChooserKind.NONE;
	self.chooser_open = false;
	self.chooser_session_index = -1;
	self.chooser_selected = 0;
	self.chooser_scroll = 0;
	self.chooser_x = 0.0f;
	self.chooser_y = 0.0f;
	self.chooser_filter = "";
	self.slash_selected = 0;
	self.slash_scroll = 0;
	self.slash_dismissed = false;
	self.slash_dismissed_start = 0;
	self.persist_dirty = false;
	self.persist_last_ms = -1;
	ai_session_catalog_init(&self.session_catalog, allocator);
	self.pending_resume_project_switch = false;
	self.pending_resume_id = "";
	self.pending_resume_project = "";
	self.pending_resume_agent = "";
	self.pending_resume_title = "";
}

fn void AiPanel.close_popups(&self)
{
	self.context_menu_open = false;
	self.context_menu_target = AiPanelMenuTarget.NONE;
	self.context_menu_selected = 0;
	self.context_menu_session_index = -1;
	self.chooser_open = false;
	self.chooser_kind = AiPanelChooserKind.NONE;
	self.chooser_session_index = -1;
	self.chooser_selected = 0;
	self.chooser_scroll = 0;
	self.chooser_wheel_accum = 0.0f;
	self.slash_wheel_accum = 0.0f;
	ai_str_clear(&self.chooser_filter, self.allocator);
	self.cancel_rename();
}

fn void AiPanel.clear_pending_resume(&self)
{
	ai_str_clear(&self.pending_resume_id, self.allocator);
	ai_str_clear(&self.pending_resume_project, self.allocator);
	ai_str_clear(&self.pending_resume_agent, self.allocator);
	ai_str_clear(&self.pending_resume_title, self.allocator);
	self.pending_resume_project_switch = false;
}

fn void AiPanel.set_pending_resume(&self, String session_id, String project_root, String agent_id, String title)
{
	self.clear_pending_resume();
	self.pending_resume_id = ai_panel_bounded_safe_copy(self.allocator, session_id, AI_SESSION_CATALOG_ID_BYTES);
	self.pending_resume_project = ai_panel_bounded_safe_copy(
		self.allocator,
		project_root,
		AI_SESSION_CATALOG_ROOT_BYTES
	);
	self.pending_resume_agent = ai_panel_bounded_safe_copy(self.allocator, agent_id, AI_SESSION_CATALOG_AGENT_BYTES);
	self.pending_resume_title = ai_panel_bounded_safe_copy(self.allocator, title, AI_SESSION_CATALOG_TITLE_BYTES);
	self.pending_resume_project_switch = true;
}

fn void AiPanel.cancel_rename(&self)
{
	self.renaming = false;
	self.rename_session_index = -1;
	self.rename_caret = 0;
	ai_str_clear(&self.rename_text, self.allocator);
}

fn void AiPanel.begin_rename_session(&self, int index)
{
	AiPanelSession* session = self.session_at(index);
	if (!session) return;
	self.close_popups();
	ai_str_clear(&self.rename_text, self.allocator);
	self.rename_text = session.title.copy(self.allocator);
	self.rename_caret = self.rename_text.len;
	self.rename_session_index = index;
	self.renaming = true;
}

fn bool AiPanel.commit_rename_session(&self)
{
	if (!self.renaming) return false;
	AiPanelSession* session = self.session_at(self.rename_session_index);
	String trimmed          = self.rename_text.trim();
	bool ok                 = trimmed.len > 0 && session != null;
	if (ok)
	{
		String safe = ai_panel_bounded_safe_copy(self.allocator, trimmed, 128);
		if (session.title.len > 0) session.title.free(self.allocator);
		session.title = safe;
		self.persist_dirty = true;
	}
	self.cancel_rename();
	return ok;
}

fn void AiPanel.destroy(&self)
{
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		self.sessions.get_ref(i).destroy(self.allocator);
	}
	self.sessions.free();
	for (sz i = 0; i < self.proposals.len(); i++)
	{
		self.proposals.get_ref(i).destroy(self.allocator);
	}
	self.proposals.free();
	for (sz i = 0; i < self.permissions.len(); i++)
	{
		acp_permission_destroy(self.permissions.get(i).request);
	}
	self.permissions.free();
	for (sz i = 0; i < self.allowed_rules.len(); i++)
	{
		ai_str_clear(self.allowed_rules.get_ref(i), self.allocator);
	}
	self.allowed_rules.free();
	ai_str_clear(&self.prompt, self.allocator);
	ai_str_clear(&self.history_draft, self.allocator);
	ai_str_clear(&self.clipboard, self.allocator);
	self.renaming = false;
	ai_str_clear(&self.rename_text, self.allocator);
	ai_str_clear(&self.chooser_filter, self.allocator);
	self.clear_pending_resume();
	self.session_catalog.destroy();
	self.visible = false;
	self.focused = false;
}

fn void AiPanel.open(&self)
{
	self.visible = true;
	self.focused = true;
	self.consumed = false;
}

fn void AiPanel.close(&self)
{
	self.visible = false;
	self.focused = false;
	self.show_diff = false;
	self.prompt_drag = false;
	self.clear_transcript_selection();
	self.close_popups();
}

fn void AiPanel.toggle(&self)
{
	if (self.visible)
	{
		self.close();
	}
	else
	{
		self.open();
	}
}

fn void AiPanel.leave_focus(&self)
{
	self.focused = false;
	self.prompt_drag = false;
	self.clear_transcript_selection();
	self.close_popups();
}

fn AiPanelSession* AiPanel.session_at(&self, int index)
{
	if (index < 0 || index >= (int)self.sessions.len()) return null;
	return self.sessions.get_ref((sz)index);
}

fn AiPanelSession* AiPanel.active_session(&self)
{
	return self.session_at(self.selected_session);
}

fn int AiPanel.find_session_id(&self, int id)
{
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		if (self.sessions.get(i).id == id) return (int)i;
	}
	return -1;
}

fn int AiPanel.find_session_remote(&self, String remote_id)
{
	if (remote_id.len == 0) return -1;
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		String remote = self.sessions.get(i).remote_session_id;
		if (remote.len > 0 && remote.compare_to(remote_id) == 0) return (int)i;
	}
	return -1;
}

fn void ai_panel_session_set_metadata(AiPanelSession* session, Allocator allocator, AiRuntimeConfig* config)
{
	if (!config) return;
	if (session.agent_id.compare_to(config.agent_id) != 0) ai_str_set(&session.agent_id, allocator, config.agent_id);
	if (session.agent_name.compare_to(config.agent_display_name) != 0)
	{
		ai_str_set(&session.agent_name, allocator, config.agent_display_name);
	}
	if (session.provider_id.compare_to(config.provider_id) != 0)
	{
		ai_str_set(&session.provider_id, allocator, config.provider_id);
	}
	if (session.provider_name.compare_to(config.provider_display_name) != 0)
	{
		ai_str_set(&session.provider_name, allocator, config.provider_display_name);
	}
	if (session.model_id.compare_to(config.model_id) != 0) ai_str_set(&session.model_id, allocator, config.model_id);
}

fn void AiPanel.sync_config(&self, AiRuntimeConfig* config)
{
	if (!config) return;
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		ai_panel_session_set_metadata(self.sessions.get_ref(i), self.allocator, config);
	}
}

fn int AiPanel.new_session(&self, AiRuntimeConfig* config, AiPanelMode mode, String title)
{
	if (self.sessions.len() >= (sz)AI_PANEL_MAX_SESSIONS) return -1;
	int id = self.next_session_id;
	self.next_session_id++;
	AiPanelSession session;
	session.init(self.allocator, id);
	session.mode = mode;
	bool explicit_title = title.len > 0;
	if (explicit_title)
	{
		session.title = ai_panel_safe_copy(self.allocator, title);
	}
	else
	{
		session.title = string::format(self.allocator, "Session %d", (long)id);
	}
	ai_panel_session_set_metadata(&session, self.allocator, config);
	if (!explicit_title && config != null && config.has_agent)
	{
		if (mode == AiPanelMode.AGENT)
		{
			String label = config.agent_display_name.len > 0 ? config.agent_display_name : config.agent_id;
			if (label.len > 0)
			{
				if (session.title.len > 0) session.title.free(self.allocator);
				session.title = string::format(self.allocator, "Agent: %s", label);
			}
		}
		else
		{
			String provider = config.provider_display_name.len > 0 ? config.provider_display_name : config.provider_id;
			if (provider.len > 0)
			{
				if (session.title.len > 0) session.title.free(self.allocator);
				session.title = string::format(self.allocator, "Chat: %s", provider);
			}
		}
	}
	self.sessions.push(session);
	self.selected_session = (int)self.sessions.len() - 1;
	self.history_cursor = -1;
	self.show_diff = false;
	self.selected_proposal = -1;
	self.selected_file = 0;
	self.transcript_scroll = 0.0f;
	self.transcript_pinned = true;
	self.clear_transcript_selection();
	self.slash_selected = 0;
	self.slash_scroll = 0;
	self.slash_wheel_accum = 0.0f;
	self.slash_dismissed = false;
	self.persist_dirty = true;
	return self.selected_session;
}

fn void AiPanel.select_session(&self, int index)
{
	if (index < 0 || index >= (int)self.sessions.len()) return;
	if (self.selected_session != index)
	{
		self.selected_session = index;
		self.transcript_scroll = 0.0f;
		self.transcript_pinned = true;
		self.clear_transcript_selection();
		self.history_cursor = -1;
		self.show_diff = false;
		self.selected_file = 0;
		self.permission_selected = -1;
		self.close_popups();
		self.slash_selected = 0;
		self.slash_scroll = 0;
		self.slash_dismissed = false;
		self.persist_dirty = true;
	}
}

fn void AiPanel.cycle_session(&self, int delta)
{
	int count = (int)self.sessions.len();
	if (count == 0) return;
	int next = (self.selected_session + delta) % count;
	if (next < 0) next += count;
	self.select_session(next);
}

fn void AiPanel.remove_session(&self, int index)
{
	if (index < 0 || index >= (int)self.sessions.len()) return;
	int selected        = self.selected_session;
	bool active_removed = index == selected;
	self.sessions.get_ref((sz)index).destroy(self.allocator);
	self.sessions.remove_at((sz)index);
	int remaining = (int)self.sessions.len();
	if (remaining == 0)
	{
		self.selected_session = -1;
	}
	else if (active_removed)
	{
		if (selected >= remaining) selected = remaining - 1;
		self.selected_session = selected;
	}
	else if (selected > index)
	{
		self.selected_session = selected - 1;
	}
	else if (selected >= remaining)
	{
		self.selected_session = remaining - 1;
	}
	if (active_removed || remaining == 0)
	{
		self.transcript_scroll = 0.0f;
		self.transcript_pinned = true;
		self.clear_transcript_selection();
		self.history_cursor = -1;
		self.show_diff = false;
		self.selected_file = 0;
		self.permission_selected = -1;
		self.slash_selected = 0;
		self.slash_scroll = 0;
		self.slash_dismissed = false;
	}
	self.persist_dirty = true;
	self.close_popups();
}

fn void ai_panel_chooser_filter_clear(AiPanel* panel, Allocator allocator)
{
	if (!panel) return;
	ai_str_clear(&panel.chooser_filter, allocator);
}

fn void ai_panel_chooser_filter_insert_text(AiPanel* panel, Allocator allocator, String text)
{
	if (!panel || text.len == 0) return;
	DString out;
	out.init(allocator, (sz)(panel.chooser_filter.len + text.len));
	out.append_bytes(panel.chooser_filter[0:panel.chooser_filter.len]);
	out.append_string(text);
	String next = ai_panel_bounded_copy(allocator, out.str_view(), 64);
	out.free();
	ai_str_clear(&panel.chooser_filter, allocator);
	panel.chooser_filter = next;
}

fn void ai_panel_chooser_filter_backspace(AiPanel* panel, Allocator allocator)
{
	if (!panel || panel.chooser_filter.len == 0) return;
	usz next = ai_utf8_prev_safe(panel.chooser_filter, panel.chooser_filter.len);
	DString out;
	out.init(allocator, (sz)next);
	out.append_bytes(panel.chooser_filter[0:next]);
	String result = out.str_view().copy(allocator);
	out.free();
	ai_str_clear(&panel.chooser_filter, allocator);
	panel.chooser_filter = result;
}

fn void ai_panel_rename_insert_text(AiPanel* panel, Allocator allocator, String text)
{
	if (!panel || !panel.renaming || text.len == 0) return;
	usz start = panel.rename_caret <= panel.rename_text.len ? panel.rename_caret : panel.rename_text.len;
	DString out;
	out.init(allocator, (sz)(panel.rename_text.len + text.len));
	out.append_bytes(panel.rename_text[0:start]);
	out.append_string(text);
	out.append_bytes(panel.rename_text[start:panel.rename_text.len - start]);
	String next = ai_panel_bounded_copy(allocator, out.str_view(), 128);
	out.free();
	ai_str_clear(&panel.rename_text, allocator);
	panel.rename_text = next;
	panel.rename_caret = start + text.len;
	if (panel.rename_caret > panel.rename_text.len) panel.rename_caret = panel.rename_text.len;
}

fn void ai_panel_rename_backspace(AiPanel* panel, Allocator allocator)
{
	if (!panel || !panel.renaming || panel.rename_caret == 0) return;
	usz start = panel.rename_caret;
	if (start > panel.rename_text.len) start = panel.rename_text.len;
	usz prev = ai_utf8_prev_safe(panel.rename_text, start);
	DString out;
	out.init(allocator, (sz)panel.rename_text.len);
	out.append_bytes(panel.rename_text[0:prev]);
	out.append_bytes(panel.rename_text[start:panel.rename_text.len - start]);
	String next = out.str_view().copy(allocator);
	out.free();
	ai_str_clear(&panel.rename_text, allocator);
	panel.rename_text = next;
	panel.rename_caret = prev;
}

fn void ai_panel_rename_delete(AiPanel* panel, Allocator allocator)
{
	if (!panel || !panel.renaming || panel.rename_caret >= panel.rename_text.len) return;
	usz start = panel.rename_caret;
	usz next  = ai_utf8_next_safe(panel.rename_text, start);
	DString out;
	out.init(allocator, (sz)panel.rename_text.len);
	out.append_bytes(panel.rename_text[0:start]);
	out.append_bytes(panel.rename_text[next:panel.rename_text.len - next]);
	String result = out.str_view().copy(allocator);
	out.free();
	ai_str_clear(&panel.rename_text, allocator);
	panel.rename_text = result;
}

fn void ai_panel_rename_move(AiPanel* panel, int delta)
{
	if (!panel || !panel.renaming) return;
	if (delta < 0)
	{
		panel.rename_caret = ai_utf8_prev_safe(panel.rename_text, panel.rename_caret);
	}
	else if (delta > 0)
	{
		panel.rename_caret = ai_utf8_next_safe(panel.rename_text, panel.rename_caret);
	}
}