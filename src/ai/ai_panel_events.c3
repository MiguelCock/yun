module yun::ai;

import std::collections::list;

fn int AiPanel.session_index_for_event(&self, AiEvent* event)
{
	if (event.session_id.len > 0)
	{
		int remote = self.find_session_remote(event.session_id);
		if (remote >= 0) return remote;
	}
	if (event.request_id >= 0)
	{
		for (sz i = 0; i < self.sessions.len(); i++)
		{
			AiPanelSession* session = self.sessions.get_ref(i);
			if (session.request.id == event.request_id || session.session_request.id == event.request_id) return (int)i;
		}
	}
	AiPanelSession* active = self.active_session();
	if (active != null) return self.selected_session;
	if (self.sessions.len() > 0) return (int)self.sessions.len() - 1;
	return -1;
}

fn int AiPanel.session_index_waiting_init(&self)
{
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		if (self.sessions.get(i).awaiting_acp_init) return (int)i;
	}
	return -1;
}

fn bool ai_panel_send_agent_prompt_now(
	AiPanel* panel,
	AiService* service,
	AiPanelSession* session,
	String prompt_text,
	List{AiContextItem}* context,
	long now_ms
)
{
	(void)panel;
	AiRequestRef ref = ai_request_none();
	bool has_context = context != null && context.len() > 0;
	if (has_context)
	{
		AiContextItem[] items = context.entries[0:context.len()];
		ref = service.acp_prompt_with_context(prompt_text, items);
	}
	else
	{
		ref = service.acp_prompt(prompt_text);
	}
	session.request = ref;
	session.session_request = ai_request_none();
	session.streaming = ref.active();
	session.awaiting_session = false;
	session.awaiting_acp_init = false;
	session.has_pending_prompt = false;
	session.prompt_start_ms = (double)now_ms;
	session.has_duration = false;
	session.elapsed_ms = 0.0;
	if (ref.active())
	{
		ai_str_clear(&session.status, panel.allocator);
		ai_str_set(&session.status, panel.allocator, "Waiting for agent");
	}
	return ref.active();
}

fn bool ai_panel_begin_acp_session(
	AiPanel* panel,
	AiService* service,
	int session_index,
	String prompt_text,
	List{AiContextItem}* context,
	long now_ms,
	AiError* out_error
)
{
	AiPanelSession* session = panel.session_at(session_index);
	if (!session) return false;
	AcpClient* client = service.acp_client();
	if (!client)
	{
		ai_service_error(panel.allocator, out_error, AiErrorKind.CONFIG, "ACP client is unavailable");
		return false;
	}
	if (client.status == AcpStatus.STARTING)
	{
		session.awaiting_acp_init = true;
		session.has_pending_prompt = true;
		ai_str_set(&session.pending_prompt, panel.allocator, prompt_text);
		ai_panel_clone_context(session, panel.allocator, context);
		ai_str_clear(&session.status, panel.allocator);
		ai_str_set(&session.status, panel.allocator, "Starting agent");
		(void)now_ms;
		return true;
	}
	if (client.status != AcpStatus.READY)
	{
		session.awaiting_acp_init = true;
		session.has_pending_prompt = true;
		ai_str_set(&session.pending_prompt, panel.allocator, prompt_text);
		ai_panel_clone_context(session, panel.allocator, context);
		ai_str_clear(&session.status, panel.allocator);
		ai_str_set(&session.status, panel.allocator, "Starting agent");
		return true;
	}
	AiRequestRef session_ref = ai_request_none();
	if (session.remote_session_id.len > 0)
	{
		if (client.session_id.compare_to(session.remote_session_id) == 0)
		{
			return ai_panel_send_agent_prompt_now(panel, service, session, prompt_text, context, now_ms);
		}
		if (client.caps.load_session)
		{
			session_ref = service.acp_load_session(session.remote_session_id);
			if (!session_ref.active())
			{
				ai_service_error(panel.allocator, out_error, AiErrorKind.CONFIG, "Could not load ACP session");
				return false;
			}
			session.session_request = session_ref;
			session.awaiting_session = true;
			session.has_pending_prompt = true;
			ai_str_set(&session.pending_prompt, panel.allocator, prompt_text);
			ai_panel_clone_context(session, panel.allocator, context);
			ai_str_clear(&session.status, panel.allocator);
			ai_str_set(&session.status, panel.allocator, "Loading session");
			return true;
		}
	}
	session_ref = service.acp_create_session();
	if (!session_ref.active())
	{
		ai_service_error(panel.allocator, out_error, AiErrorKind.CONFIG, "Could not create ACP session");
		return false;
	}
	session.session_request = session_ref;
	session.awaiting_session = true;
	session.has_pending_prompt = true;
	ai_str_set(&session.pending_prompt, panel.allocator, prompt_text);
	ai_panel_clone_context(session, panel.allocator, context);
	ai_str_clear(&session.status, panel.allocator);
	ai_str_set(&session.status, panel.allocator, "Creating session");
	return true;
}

fn void ai_panel_advance_agent_init(AiPanel* panel, AiService* service, long now_ms)
{
	for (sz i = 0; i < panel.sessions.len(); i++)
	{
		AiPanelSession* session = panel.sessions.get_ref(i);
		if (!session.awaiting_acp_init || session.awaiting_session) continue;
		if (!session.has_pending_prompt)
		{
			session.awaiting_acp_init = false;
			continue;
		}
		String prompt = session.pending_prompt.len > 0 ? session.pending_prompt.copy(panel.allocator) : "";
		List{AiContextItem} context;
		context.init(panel.allocator);
		for (sz c = 0; c < session.pending_context.len(); c++)
		{
			AiContextItem item = { };
			item.kind = session.pending_context.get(c).kind;
			item.path = ai_str_copy(panel.allocator, session.pending_context.get(c).path);
			item.content = ai_str_copy(panel.allocator, session.pending_context.get(c).content);
			item.start_line = session.pending_context.get(c).start_line;
			item.end_line = session.pending_context.get(c).end_line;
			context.push(item);
		}
		session.awaiting_acp_init = false;
		AiError error  = { };
		bool ok        = ai_panel_begin_acp_session(panel, service, (int)i, prompt, &context, now_ms, &error);
		String message = error.message.len > 0 ? error.message.copy(panel.allocator) : "";
		error.destroy(service.allocator);
		for (sz c = 0; c < context.len(); c++)
		{
			context.get_ref(c).destroy(panel.allocator);
		}
		context.free();
		if (!ok)
		{
			if (message.len > 0)
			{
				panel.add_error((int)i, message);
				message.free(panel.allocator);
			}
			else
			{
				panel.add_error((int)i, "Could not start ACP agent");
			}
		}
		prompt.free(panel.allocator);
	}
}

fn void AiPanel.handle_event(&self, AiService* service, AiEvent* event, long now_ms)
{
	if (!event) return;
	if (event.kind == AiEventKind.INITIALIZED)
	{
		ai_panel_advance_agent_init(self, service, now_ms);
		return;
	}
	if (event.kind == AiEventKind.PERMISSION_REQUEST)
	{
		ai_panel_handle_permission_event(self, service, event, now_ms);
		return;
	}
	int session_index = self.session_index_for_event(event);
	if (event.kind == AiEventKind.ERROR)
	{
		int matched = -1;
		if (event.request_id >= 0)
		{
			for (sz i = 0; i < self.sessions.len(); i++)
			{
				AiPanelSession* candidate = self.sessions.get_ref(i);
				if (candidate.request.id == event.request_id || candidate.session_request.id == event.request_id)
				{
					matched = (int)i;
					break;
				}
			}
			if (matched < 0) matched = self.session_index_waiting_init();
			if (matched < 0)
			{
				AiPanelSession* idle_active = self.active_session();
				if (idle_active != null && idle_active.mode == AiPanelMode.MODEL && !idle_active.streaming
					&& !idle_active.request.active()
					&& !idle_active.awaiting_session)
				{
					matched = self.selected_session;
				}
			}
			if (matched < 0) return;
		}
		else
		{
			matched = self.session_index_for_event(event);
		}
		if (matched < 0) return;
		AiPanelSession* error_session = self.sessions.get_ref((sz)matched);
		error_session.streaming = false;
		error_session.request = ai_request_none();
		error_session.session_request = ai_request_none();
		error_session.awaiting_session = false;
		error_session.awaiting_acp_init = false;
		error_session.has_pending_prompt = false;
		ai_panel_session_finalize_streaming(error_session, self.allocator);
		if (error_session.prompt_start_ms > 0.0 && (double)now_ms >= error_session.prompt_start_ms)
		{
			error_session.elapsed_ms = (double)now_ms - error_session.prompt_start_ms;
			error_session.has_duration = true;
		}
		self.clear_permissions_for_session(service, error_session.id, true);
		String message = event.error.message.len > 0 ? event.error.message : "AI request failed";
		self.add_error(matched, message);
		if (event.error.kind == AiErrorKind.CANCELLED)
		{
			ai_str_clear(&error_session.status, self.allocator);
			ai_str_set(&error_session.status, self.allocator, "Stopped");
		}
		return;
	}
	if (event.kind == AiEventKind.SESSION_READY)
	{
		int waiting = -1;
		for (sz i = 0; i < self.sessions.len(); i++)
		{
			AiPanelSession* candidate = self.sessions.get_ref(i);
			if (candidate.session_request.id == event.request_id && event.request_id >= 0)
			{
				waiting = (int)i;
				break;
			}
		}
		if (waiting < 0)
		{
			for (sz i = 0; i < self.sessions.len(); i++)
			{
				if (self.sessions.get(i).awaiting_session)
				{
					waiting = (int)i;
					break;
				}
			}
		}
		if (waiting >= 0)
		{
			AiPanelSession* session = self.sessions.get_ref((sz)waiting);
			ai_str_set(&session.remote_session_id, self.allocator, event.session_id);
			session.awaiting_session = false;
			session.session_request = ai_request_none();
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
				(void)ai_panel_send_agent_prompt_now(self, service, session, prompt, &context, now_ms);
				prompt.free(self.allocator);
				for (sz c = 0; c < context.len(); c++)
				{
					context.get_ref(c).destroy(self.allocator);
				}
				context.free();
			}
			else
			{
				ai_str_clear(&session.status, self.allocator);
			}
		}
		return;
	}
	if (session_index < 0) return;
	AiPanelSession* session = self.sessions.get_ref((sz)session_index);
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
	if (event.kind == AiEventKind.PROMPT_DONE)
	{
		if (event.request_id >= 0)
		{
			int matched = -1;
			for (sz i = 0; i < self.sessions.len(); i++)
			{
				if (self.sessions.get(i).request.id == event.request_id)
				{
					matched = (int)i;
					break;
				}
			}
			if (matched >= 0)
			{
				session = self.sessions.get_ref((sz)matched);
			}
			else if (session.request.id >= 0 || !session.streaming)
			{
				return;
			}
		}
		session.streaming = false;
		session.request = ai_request_none();
		session.session_request = ai_request_none();
		session.awaiting_session = false;
		session.awaiting_acp_init = false;
		session.has_pending_prompt = false;
		ai_panel_session_finalize_streaming(session, self.allocator);
		if (session.prompt_start_ms > 0.0 && (double)now_ms >= session.prompt_start_ms)
		{
			session.elapsed_ms = (double)now_ms - session.prompt_start_ms;
			session.has_duration = true;
		}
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
}

fn void ai_panel_discard_stale_events(AiService* service)
{
	if (!service) return;
	AiEvent event = { };
	while (service.take_http_event(&event))
	{
		event.destroy(service.allocator);
	}
	while (service.take_acp_event(&event))
	{
		event.destroy(service.allocator);
	}
}

fn void AiPanel.pump_and_consume(&self, AiService* service, long now_ms)
{
	if (!service) return;
	if (!service.enabled()) return;
	if (!self.has_active_work()) return;
	if (service.needs_pump()) (void)service.pump(now_ms);
	if (self.has_agent_work())
	{
		AiEvent event = { };
		while (service.take_acp_event(&event))
		{
			self.handle_event(service, &event, now_ms);
			event.destroy(service.allocator);
		}
	}
	if (self.has_model_work())
	{
		AiEvent event = { };
		while (service.take_http_event(&event))
		{
			self.handle_event(service, &event, now_ms);
			event.destroy(service.allocator);
		}
	}
}

fn bool AiPanel.begin_agent_prompt(
	&self,
	AiService* service,
	int session_index,
	String prompt_text,
	List{AiContextItem}* context,
	long now_ms,
	AiError* out_error
)
{
	AiPanelSession* session = self.session_at(session_index);
	if (!session) return false;
	if (!service || !service.enabled() || service.runtime_config() == null)
	{
		ai_service_error(
			self.allocator,
			out_error,
			AiErrorKind.CONFIG,
			"AI is disabled; enable it in Settings > Integrations"
		);
		return false;
	}
	AiError validate_error = { };
	defer validate_error.destroy(service.allocator);
	if (!service.runtime_config().validate_agent(false, &validate_error))
	{
		String message = validate_error.message;
		if (out_error != null) out_error.set(self.allocator, validate_error.kind, 0, false, message);
		self.add_error(session_index, message);
		return false;
	}
	AcpClient* client = service.acp_client();
	if (!client || client.status == AcpStatus.STOPPED || client.status == AcpStatus.ERROR)
	{
		AiError start_error = { };
		bool started        = false;
		if (client != null && client.attached)
		{
			started = service.restart_acp(&start_error);
		}
		else
		{
			started = service.start_acp(&start_error);
		}
		if (!started)
		{
			AiError* last  = service.last_error();
			String message = start_error.message.len > 0
				? start_error.message
				: (last != null && last.message.len > 0 ? last.message : "Could not start ACP agent");
			if (out_error != null) out_error.set(self.allocator, AiErrorKind.CONFIG, 0, false, message);
			self.add_error(session_index, message);
			start_error.destroy(service.allocator);
			return false;
		}
		start_error.destroy(service.allocator);
	}
	session = self.session_at(session_index);
	if (!session) return false;
	if (!ai_panel_begin_acp_session(self, service, session_index, prompt_text, context, now_ms, out_error))
	{
		String message = "";
		if (out_error != null && out_error.message.len > 0)
		{
			message = out_error.message.copy(self.allocator);
		}
		else
		{
			message = "Could not start ACP session".copy(self.allocator);
		}
		self.add_error(session_index, message);
		message.free(self.allocator);
		return false;
	}
	return true;
}

fn bool AiPanel.cancel_active(&self, AiService* service, long now_ms)
{
	AiPanelSession* session = self.active_session();
	if (!session) return false;
	if (!session.streaming && !session.awaiting_session && !session.awaiting_acp_init && !session.has_pending_prompt)
	{
		return false;
	}
	if (session.mode == AiPanelMode.MODEL)
	{
		if (service != null)
		{
			service.cancel_http();
			ai_panel_discard_stale_events(service);
		}
	}
	else
	{
		if (service != null)
		{
			service.cancel_acp();
			ai_panel_discard_stale_events(service);
		}
		self.clear_permissions_for_session(service, session.id, false);
	}
	session.streaming = false;
	session.awaiting_session = false;
	session.awaiting_acp_init = false;
	session.has_pending_prompt = false;
	session.request = ai_request_none();
	session.session_request = ai_request_none();
	ai_panel_session_finalize_streaming(session, self.allocator);
	if (session.prompt_start_ms > 0.0 && (double)now_ms >= session.prompt_start_ms)
	{
		session.elapsed_ms = (double)now_ms - session.prompt_start_ms;
		session.has_duration = true;
	}
	ai_str_clear(&session.status, self.allocator);
	ai_str_set(&session.status, self.allocator, "Stopped");
	(void)ai_panel_session_add_entry(self.allocator, session, AiPanelEntryKind.STATUS, "Stopped");
	return true;
}

fn bool AiPanel.mark_all_stopped(&self, AiService* service, long now_ms)
{
	bool stopped_any = false;
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		AiPanelSession* session = self.sessions.get_ref(i);
		if (!session.streaming && !session.awaiting_session && !session.awaiting_acp_init
			&& !session.has_pending_prompt)
		{
			continue;
		}
		stopped_any = true;
		session.streaming = false;
		session.awaiting_session = false;
		session.awaiting_acp_init = false;
		session.has_pending_prompt = false;
		session.request = ai_request_none();
		session.session_request = ai_request_none();
		ai_panel_session_finalize_streaming(session, self.allocator);
		if (session.prompt_start_ms > 0.0 && (double)now_ms >= session.prompt_start_ms)
		{
			session.elapsed_ms = (double)now_ms - session.prompt_start_ms;
			session.has_duration = true;
		}
		ai_str_clear(&session.status, self.allocator);
		ai_str_set(&session.status, self.allocator, "Stopped");
	}
	if (self.permissions.len() > 0)
	{
		stopped_any = true;
		self.clear_all_permissions(service, false);
	}
	return stopped_any;
}

fn bool AiPanel.response_has_proposal_ready(&self, int session_index)
{
	AiPanelSession* session = self.session_at(session_index);
	if (!session) return false;
	return session.proposal_ready && session.raw_response.len > 0;
}

fn void AiPanel.clear_proposal_ready(&self, int session_index)
{
	AiPanelSession* session = self.session_at(session_index);
	if (session) session.proposal_ready = false;
}