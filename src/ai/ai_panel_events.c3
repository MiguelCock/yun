module yun::ai;

import std::collections::list;

fn bool ai_panel_request_matches(AiRequestRef ref, AiEvent* event)
{
	return ref.active() && event.request_id >= 0 && ref.id == event.request_id && ref.generation != 0
		&& event.generation == ref.generation;
}

fn int AiPanel.session_index_for_event(&self, AiEvent* event)
{
	if (!event) return -1;
	int by_session = -1;
	if (event.session_id.len > 0)
	{
		for (sz i = 0; i < self.sessions.len(); i++)
		{
			AiPanelSession* session = self.sessions.get_ref(i);
			if (session.remote_session_id.len == 0 || session.remote_session_id.compare_to(
				event.session_id
			) != 0) continue;
			if (session.acp_generation == 0 || event.generation != session.acp_generation) continue;
			if (!session.streaming && !session.request.active() && !session.session_request.active()) continue;
			by_session = (int)i;
			break;
		}
		if (by_session < 0) return -1;
	}
	if (event.request_id >= 0)
	{
		for (sz i = 0; i < self.sessions.len(); i++)
		{
			AiPanelSession* session = self.sessions.get_ref(i);
			if (ai_panel_request_matches(
				session.request,
				event
			) || ai_panel_request_matches(session.session_request, event))
			{
				if (by_session >= 0 && by_session != (int)i) return -1;
				return (int)i;
			}
		}
		return -1;
	}
	return by_session;
}

fn int AiPanel.session_index_for_config_request(&self, AiEvent* event)
{
	if (!event) return -1;
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		AiPanelSession* session = self.sessions.get_ref(i);
		if (ai_panel_request_matches(session.config_request, event)) return (int)i;
	}
	return -1;
}

fn int AiPanel.session_index_for_remote_event(&self, AiEvent* event)
{
	if (!event || event.session_id.len == 0) return -1;
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		AiPanelSession* session = self.sessions.get_ref(i);
		if (session.remote_session_id.len == 0 || session.remote_session_id.compare_to(event.session_id) != 0) continue;
		if (event.generation != 0 && session.acp_generation != event.generation) continue;
		return (int)i;
	}
	return -1;
}

fn void ai_panel_handle_config_options_event(AiPanel* panel, AiEvent* event)
{
	int index = panel.session_index_for_config_request(event);
	if (index >= 0)
	{
		AiPanelSession* session = panel.session_at(index);
		if (session != null) session.config_request = ai_request_none();
	}
	else if (event.request_id >= 0)
	{
		return;
	}
	else
	{
		index = panel.session_index_for_remote_event(event);
	}
	if (index < 0) return;
	AiPanelSession* session = panel.session_at(index);
	if (!session || event.config_options == null) return;
	session.set_config_options(event.config_options);
}

fn void ai_panel_handle_available_commands_event(AiPanel* panel, AiEvent* event)
{
	int index = panel.session_index_for_remote_event(event);
	if (index < 0) return;
	AiPanelSession* session = panel.session_at(index);
	if (!session) return;
	session.set_available_commands(event.available_commands);
}

fn void AiPanel.handle_event(&self, AiService* service, AiEvent* event, long now_ms)
{
	if (!event) return;
	self.persist_dirty = true;
	if (event.kind == AiEventKind.INITIALIZED)
	{
		ai_panel_advance_agent_init(self, service, now_ms, event.request_id, event.generation);
		return;
	}
	if (event.kind == AiEventKind.CONFIG_OPTIONS)
	{
		ai_panel_handle_config_options_event(self, event);
		return;
	}
	if (event.kind == AiEventKind.AVAILABLE_COMMANDS)
	{
		ai_panel_handle_available_commands_event(self, event);
		return;
	}
	if (event.kind == AiEventKind.PERMISSION_REQUEST)
	{
		ai_panel_handle_permission_event(self, service, event, now_ms);
		return;
	}
	if (event.kind == AiEventKind.ERROR)
	{
		String message = event.error.message.len > 0 ? event.error.message : "AI request failed";
		if (event.method.len > 0 && event.method.compare_to("session/set_config_option") == 0)
		{
			int config_index = self.session_index_for_config_request(event);
			if (config_index < 0) config_index = self.session_index_for_remote_event(event);
			if (config_index < 0) config_index = self.session_index_for_event(event);
			if (config_index < 0 && event.request_id < 0 && event.session_id.len == 0)
			{
				config_index = self.selected_session;
			}
			if (config_index >= 0)
			{
				AiPanelSession* config_session = self.session_at(config_index);
				if (config_session != null) config_session.config_request = ai_request_none();
				self.add_error(config_index, message);
			}
			return;
		}
		if (event.method.len > 0 && event.method.compare_to("initialize") == 0)
		{
			bool init_handled = false;
			for (sz i = 0; i < self.sessions.len(); i++)
			{
				AiPanelSession* session = self.sessions.get_ref(i);
				if (!session.awaiting_acp_init) continue;
				if (event.generation != 0 && session.acp_generation != event.generation) continue;
				init_handled = true;
				ai_panel_session_stop_state(self, session, now_ms);
				self.clear_permissions_for_session(service, session.id, true);
				self.add_error((int)i, message);
				if (event.error.kind == AiErrorKind.CANCELLED)
				{
					ai_panel_safe_set(&session.status, self.allocator, "Stopped");
				}
			}
			if (init_handled) return;
		}
		int matched = self.session_index_for_event(event);
		if (matched < 0) matched = self.session_index_for_remote_event(event);
		if (matched < 0 && event.request_id < 0 && event.session_id.len == 0 && self.selected_session >= 0)
		{
			AiPanelSession* selected = self.session_at(self.selected_session);
			if (selected && (selected.streaming || selected.awaiting_session || selected.awaiting_acp_init)
				&& (event.generation == 0 || selected.acp_generation == 0
					|| selected.acp_generation == event.generation))
			{
				matched = self.selected_session;
			}
		}
		if (matched < 0) return;
		AiPanelSession* error_session = self.sessions.get_ref((sz)matched);
		ai_panel_session_stop_state(self, error_session, now_ms);
		self.clear_permissions_for_session(service, error_session.id, true);
		self.add_error(matched, message);
		if (event.error.kind == AiErrorKind.CANCELLED)
		{
			ai_panel_safe_set(&error_session.status, self.allocator, "Stopped");
		}
		return;
	}
	if (event.kind == AiEventKind.SESSION_READY)
	{
		if (event.request_id < 0) return;
		int waiting = -1;
		for (sz i = 0; i < self.sessions.len(); i++)
		{
			AiPanelSession* candidate = self.sessions.get_ref(i);
			if (candidate.awaiting_session && ai_panel_request_matches(candidate.session_request, event))
			{
				waiting = (int)i;
				break;
			}
		}
		if (waiting < 0) return;
		AiPanelSession* session = self.sessions.get_ref((sz)waiting);
		if (event.session_id.len == 0)
		{
			ai_panel_session_stop_state(self, session, now_ms);
			self.add_error(waiting, "ACP session id missing");
			return;
		}
		ai_str_set(&session.remote_session_id, self.allocator, event.session_id);
		session.awaiting_session = false;
		session.init_request_id = -1;
		session.session_request = ai_request_none();
		session.acp_generation = event.generation;
		if (service != null) session.service_epoch = service.runtime_epoch;
		session.set_config_options(event.config_options);
		acp_available_commands_clear(&session.available_commands);
		session.config_request = ai_request_none();
		if (session.has_pending_prompt)
		{
			String prompt = session.pending_prompt.len > 0 ? session.pending_prompt.copy(self.allocator) : "";
			List{AiContextItem} context;
			context.init(self.allocator);
			for (sz c = 0; c < session.pending_context.len(); c++)
			{
				AiContextItem item = { };
				item.kind = session.pending_context.get(c).kind;
				item.path = ai_str_copy(self.allocator, session.pending_context.get(c).path);
				item.content = ai_str_copy(self.allocator, session.pending_context.get(c).content);
				item.start_line = session.pending_context.get(c).start_line;
				item.end_line = session.pending_context.get(c).end_line;
				context.push(item);
			}
			session.awaiting_acp_init = false;
			(void)ai_panel_send_agent_prompt_now(self, service, waiting, prompt, &context, now_ms);
			prompt.free(self.allocator);
			for (sz c = 0; c < context.len(); c++)
			{
				context.get_ref(c).destroy(self.allocator);
			}
			context.free();
		}
		else
		{
			session.clear_pending_prompt(self.allocator);
			if (session.resume_only)
			{
				session.resume_only = false;
				ai_panel_safe_set(&session.status, self.allocator, "Session resumed");
			}
			else
			{
				ai_str_clear(&session.status, self.allocator);
			}
		}
		return;
	}
	int session_index = self.session_index_for_event(event);
	if (session_index < 0) return;
	AiPanelSession* session = self.sessions.get_ref((sz)session_index);
	if (event.kind == AiEventKind.PROMPT_DONE)
	{
		if (!session.streaming || !ai_panel_request_matches(session.request, event)) return;
		if (event.session_id.len > 0 && session.remote_session_id.compare_to(event.session_id) != 0) return;
		ai_panel_session_stop_state(self, session, now_ms);
		ai_str_clear(&session.status, self.allocator);
		if (event.stop_reason.len > 0 && event.stop_reason.compare_to("end_turn") != 0)
		{
			String reason = ai_panel_safe_copy(self.allocator, event.stop_reason);
			session.status = string::format(self.allocator, "Finished: %s", reason);
			reason.free(self.allocator);
		}
		session.proposal_ready = session.quick_expect_edit;
		self.clear_permissions_for_session(service, session.id, true);
		return;
	}
	if (!session.streaming) return;
	if (event.kind == AiEventKind.TEXT_DELTA)
	{
		ai_panel_session_append_delta(session, self.allocator, AiPanelEntryKind.ASSISTANT, event.text);
		return;
	}
	if (event.kind == AiEventKind.THOUGHT_DELTA)
	{
		ai_panel_session_append_delta(session, self.allocator, AiPanelEntryKind.THOUGHT, event.text);
		return;
	}
	if (event.kind == AiEventKind.USER_DELTA)
	{
		ai_panel_session_append_delta(session, self.allocator, AiPanelEntryKind.USER, event.text);
		return;
	}
	if (event.kind == AiEventKind.TOOL_CALL || event.kind == AiEventKind.TOOL_CALL_UPDATE)
	{
		ai_panel_session_tool_event(session, self.allocator, event);
		return;
	}
	if (event.kind == AiEventKind.PLAN)
	{
		(void)ai_panel_session_add_entry(self.allocator, session, AiPanelEntryKind.PLAN, event.text);
		return;
	}
	if (event.kind == AiEventKind.USAGE)
	{
		if (event.has_usage) ai_panel_session_set_usage(session, self.allocator, &event.usage);
		return;
	}
}