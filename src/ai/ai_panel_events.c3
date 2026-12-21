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

fn void ai_panel_session_stop_state(AiPanel* panel, AiPanelSession* session, long now_ms)
{
	if (!panel || !session) return;
	session.streaming = false;
	session.awaiting_session = false;
	session.awaiting_acp_init = false;
	session.init_request_id = -1;
	session.request = ai_request_none();
	session.session_request = ai_request_none();
	session.config_request = ai_request_none();
	session.clear_pending_prompt(panel.allocator);
	ai_panel_session_finalize_streaming(session, panel.allocator);
	if (session.prompt_start_ms > 0.0 && (double)now_ms >= session.prompt_start_ms)
	{
		session.elapsed_ms = (double)now_ms - session.prompt_start_ms;
		session.has_duration = true;
	}
}


fn bool ai_panel_send_agent_prompt_now(
	AiPanel* panel,
	AiService* service,
	int session_index,
	String prompt_text,
	List{AiContextItem}* context,
	long now_ms
)
{
	AiPanelSession* session = panel.session_at(session_index);
	if (!session || !service) return false;
	AiRequestRef ref = ai_request_none();
	bool has_context = context != null && context.len() > 0;
	if (session.remote_session_id.len == 0)
	{
		ai_service_error(panel.allocator, null, AiErrorKind.CONFIG, "ACP session id is empty");
		return false;
	}
	if (has_context)
	{
		AiContextItem[] items = context.entries[0:context.len()];
		ref = service.acp_prompt_with_context_for_session(session.remote_session_id, prompt_text, items);
	}
	else
	{
		ref = service.acp_prompt_for_session(session.remote_session_id, prompt_text);
	}
	session.request = ref.active() ? ref : ai_request_none();
	session.session_request = ai_request_none();
	session.streaming = ref.active();
	session.awaiting_session = false;
	session.awaiting_acp_init = false;
	session.clear_pending_prompt(panel.allocator);
	session.service_epoch = service.runtime_epoch;
	session.prompt_start_ms = (double)now_ms;
	session.has_duration = false;
	session.elapsed_ms = 0.0;
	if (ref.active())
	{
		session.acp_generation = ref.generation;
		session.init_request_id = -1;
		ai_str_clear(&session.status, panel.allocator);
		ai_str_set(&session.status, panel.allocator, "Waiting for agent");
		return true;
	}
	AiError* last  = service.last_error();
	AcpClient* acp = service.acp_client();
	String message = last != null && last.message.len > 0
		? last.message
		: (acp != null && acp.last_error.len > 0 ? acp.last_error : "Could not send ACP prompt");
	panel.add_error(session_index, message);
	return false;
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
	if (!session || !service) return false;
	bool has_prompt = prompt_text.len > 0 || (context != null && context.len() > 0);
	if (session.awaiting_acp_init || session.awaiting_session)
	{
		if (has_prompt)
		{
			if (session.has_pending_prompt)
			{
				ai_service_error(panel.allocator, out_error, AiErrorKind.LIMIT, "AI request already queued");
				return false;
			}
			session.has_pending_prompt = true;
			ai_str_set(&session.pending_prompt, panel.allocator, prompt_text);
			ai_panel_clone_context(session, panel.allocator, context);
		}
		return true;
	}
	session.clear_pending_prompt(panel.allocator);
	session.awaiting_session = false;
	session.awaiting_acp_init = false;
	session.init_request_id = -1;
	session.service_epoch = service.runtime_epoch;
	AcpClient* client = service.acp_client();
	if (!client)
	{
		ai_service_error(panel.allocator, out_error, AiErrorKind.CONFIG, "ACP client is unavailable");
		return false;
	}
	if (client.status == AcpStatus.STARTING || client.status != AcpStatus.READY)
	{
		session.acp_generation = client.generation;
		session.init_request_id = client.init_request_id;
		session.awaiting_acp_init = true;
		if (has_prompt)
		{
			session.has_pending_prompt = true;
			ai_str_set(&session.pending_prompt, panel.allocator, prompt_text);
			ai_panel_clone_context(session, panel.allocator, context);
		}
		ai_str_clear(&session.status, panel.allocator);
		String label = session.agent_name.len > 0 ? session.agent_name : session.agent_id;
		if (label.len > 0)
		{
			ai_str_set(&session.status, panel.allocator, string::format(tmem, "Starting %s", label));
		}
		else
		{
			ai_str_set(&session.status, panel.allocator, "Starting agent");
		}
		(void)now_ms;
		return true;
	}
	AiRequestRef session_ref = ai_request_none();
	if (session.remote_session_id.len > 0)
	{
		if (client.session_id.len > 0 && client.session_id.compare_to(session.remote_session_id) == 0)
		{
			if (has_prompt)
			{
				return ai_panel_send_agent_prompt_now(panel, service, session_index, prompt_text, context, now_ms);
			}
			ai_str_clear(&session.status, panel.allocator);
			return true;
		}
		if (client.caps.load_session)
		{
			session_ref = service.acp_load_session(session.remote_session_id);
			if (!session_ref.active())
			{
				AiError* last  = service.last_error();
				String message = last != null && last.message.len > 0
					? last.message
					: (client.last_error.len > 0 ? client.last_error : "Could not load ACP session");
				ai_service_error(panel.allocator, out_error, AiErrorKind.CONFIG, message);
				return false;
			}
			session.session_request = session_ref;
			session.awaiting_session = true;
			session.has_pending_prompt = has_prompt;
			session.acp_generation = session_ref.generation;
			if (has_prompt)
			{
				ai_str_set(&session.pending_prompt, panel.allocator, prompt_text);
				ai_panel_clone_context(session, panel.allocator, context);
			}
			ai_str_clear(&session.status, panel.allocator);
			ai_str_set(&session.status, panel.allocator, "Loading session");
			return true;
		}
	}
	session_ref = service.acp_create_session();
	if (!session_ref.active())
	{
		AiError* last  = service.last_error();
		String message = last != null && last.message.len > 0
			? last.message
			: (client.last_error.len > 0 ? client.last_error : "Could not create ACP session");
		ai_service_error(panel.allocator, out_error, AiErrorKind.CONFIG, message);
		return false;
	}
	session.session_request = session_ref;
	session.awaiting_session = true;
	session.has_pending_prompt = has_prompt;
	session.acp_generation = session_ref.generation;
	if (has_prompt)
	{
		ai_str_set(&session.pending_prompt, panel.allocator, prompt_text);
		ai_panel_clone_context(session, panel.allocator, context);
	}
	ai_str_clear(&session.status, panel.allocator);
	ai_str_set(&session.status, panel.allocator, "Creating session");
	return true;
}

fn void ai_panel_advance_agent_init(
	AiPanel* panel,
	AiService* service,
	long now_ms,
	long event_request_id,
	long event_generation
)
{
	if (!panel || event_request_id < 0 || event_generation == 0) return;
	for (sz i = 0; i < panel.sessions.len(); i++)
	{
		AiPanelSession* session = panel.sessions.get_ref(i);
		if (!session.awaiting_acp_init || session.awaiting_session) continue;
		if (session.acp_generation != event_generation) continue;
		if (session.init_request_id >= 0 && session.init_request_id != event_request_id) continue;
		bool had_prompt = session.has_pending_prompt;
		String prompt   = had_prompt && session.pending_prompt.len > 0
			? session.pending_prompt.copy(panel.allocator)
			: "";
		List{AiContextItem} context;
		context.init(panel.allocator);
		if (had_prompt)
		{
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
		}
		session.awaiting_acp_init = false;
		session.init_request_id = -1;
		session.clear_pending_prompt(panel.allocator);
		AiError error = { };
		bool ok = ai_panel_begin_acp_session(
			panel,
			service,
			(int)i,
			had_prompt ? prompt : "",
			had_prompt ? &context : null,
			now_ms,
			&error
		);
		String message = error.message.len > 0 ? error.message.copy(panel.allocator) : "";
		error.destroy(panel.allocator);
		for (sz c = 0; c < context.len(); c++)
		{
			context.get_ref(c).destroy(panel.allocator);
		}
		context.free();
		if (!ok)
		{
			session = panel.session_at((int)i);
			if (session != null)
			{
				ai_panel_session_stop_state(panel, session, now_ms);
			}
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
		if (prompt.len > 0) prompt.free(panel.allocator);
	}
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
			for (sz i = 0; i < self.sessions.len(); i++)
			{
				AiPanelSession* session = self.sessions.get_ref(i);
				if (!session.awaiting_acp_init) continue;
				if (event.generation != 0 && session.acp_generation != event.generation) continue;
				ai_panel_session_stop_state(self, session, now_ms);
				self.clear_permissions_for_session(service, session.id, true);
				self.add_error((int)i, message);
				if (event.error.kind == AiErrorKind.CANCELLED)
				{
					ai_panel_safe_set(&session.status, self.allocator, "Stopped");
				}
			}
			return;
		}
		int matched = self.session_index_for_event(event);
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
			ai_str_clear(&session.status, self.allocator);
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

fn void AiPanel.reconcile_service(&self, AiService* service, long now_ms)
{
	if (!service) return;
	bool enabled = service.enabled();
	ulong epoch  = service.runtime_epoch;
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		AiPanelSession* session = self.sessions.get_ref(i);
		bool has_perm           = false;
		for (sz p = 0; p < self.permissions.len(); p++)
		{
			if (self.permissions.get(p).session_id == session.id)
			{
				has_perm = true;
				break;
			}
		}
		bool active = ai_panel_session_active_work(session);
		bool stale  = session.service_epoch != epoch;
		if (!has_perm && !active) continue;
		if (enabled && !stale) continue;
		if (has_perm) self.clear_permissions_for_session(service, session.id, false);
		if (!active) continue;
		ai_panel_session_stop_state(self, session, now_ms);
		if (!enabled)
		{
			ai_panel_safe_set(&session.status, self.allocator, "AI disabled");
		}
		else
		{
			self.add_error((int)i, "AI settings changed; request cancelled");
		}
	}
	if (!enabled)
	{
		self.show_diff = false;
		if (self.permissions.len() > 0) self.clear_all_permissions(service, false);
	}
}

fn void AiPanel.check_http_drops(&self, AiService* service, long now_ms)
{
	if (!service || !service.enabled()) return;
	AiHttpClient* client = service.http_client();
	if (!client) return;
	ulong dropped    = client.dropped_events();
	bool need_cancel = false;
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		AiPanelSession* session = self.sessions.get_ref(i);
		if (session.mode != AiPanelMode.MODEL) continue;
		if (!session.streaming && !session.request.active()) continue;
		if (dropped <= session.request_dropped_base) continue;
		if (session.request.active()) need_cancel = true;
		ai_panel_session_stop_state(self, session, now_ms);
		self.clear_permissions_for_session(service, session.id, true);
		self.add_error((int)i, "AI model event queue exceeded capacity");
	}
	if (need_cancel && service.http_client() != null) service.cancel_http();
}

fn void AiPanel.pump_idle_agent(&self, AiService* service, long now_ms)
{
	if (!service || !service.enabled()) return;
	if (self.focused && service.needs_pump()) (void)service.pump(now_ms);
	if (!service.enabled()) return;
	AiEvent event = { };
	while (service.take_acp_event(&event))
	{
		self.handle_event(service, &event, now_ms);
		event.destroy(service.allocator);
	}
}

fn void AiPanel.pump_and_consume(&self, AiService* service, long now_ms)
{
	if (!service) return;
	self.reconcile_service(service, now_ms);
	self.check_http_drops(service, now_ms);
	if (!service.enabled()) return;
	if (!self.has_active_work()) return;
	if (service.needs_pump()) (void)service.pump(now_ms);
	self.check_http_drops(service, now_ms);
	if (!service.enabled()) return;
	if (!self.has_active_work()) return;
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
		ai_panel_session_stop_state(self, session, now_ms);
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
			AiError* last       = service.last_error();
			AcpClient* existing = service.acp_client();
			String message      = start_error.message.len > 0
				? start_error.message
				: (last != null && last.message.len > 0
					? last.message
					: (existing != null && existing.last_error.len > 0
						? existing.last_error
						: "Could not start ACP agent"));
			if (out_error != null) out_error.set(self.allocator, AiErrorKind.CONFIG, 0, false, message);
			ai_panel_session_stop_state(self, session, now_ms);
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
		session = self.session_at(session_index);
		if (session != null) ai_panel_session_stop_state(self, session, now_ms);
		self.add_error(session_index, message);
		message.free(self.allocator);
		return false;
	}
	return true;
}

fn void AiPanel.remove_proposals_for_session(&self, int session_id)
{
	for (sz i = self.proposals.len(); i > 0; i--)
	{
		sz index             = i - 1;
		AiProposal* proposal = self.proposals.get_ref(index);
		if (proposal.session_id != session_id) continue;
		proposal.destroy(self.allocator);
		self.proposals.remove_at(index);
		if (self.selected_proposal == (int)index)
		{
			self.selected_proposal = -1;
			self.show_diff = false;
		}
		else if (self.selected_proposal > (int)index)
		{
			self.selected_proposal--;
		}
	}
	if (self.selected_proposal >= (int)self.proposals.len())
	{
		self.selected_proposal = (int)self.proposals.len() - 1;
		if (self.selected_proposal < 0) self.show_diff = false;
	}
	if (self.selected_proposal < 0)
	{
		self.selected_file = 0;
		self.show_diff = false;
	}
}

fn bool AiPanel.delete_session(&self, int index, AiService* service, long now_ms)
{
	AiPanelSession* session = self.session_at(index);
	if (!session) return false;
	int session_id = session.id;
	bool enabled   = service != null && service.enabled();
	if (session.mode == AiPanelMode.MODEL)
	{
		if (session.request.active() && service != null && service.http_client() != null)
		{
			service.cancel_http();
		}
	}
	else if (ai_panel_session_active_work(
		session
	) && session.remote_session_id.len > 0 && service != null && service.acp_client() != null)
	{
		service.cancel_acp_session(session.remote_session_id);
	}
	self.clear_permissions_for_session(service, session_id, enabled);
	ai_panel_session_stop_state(self, session, now_ms);
	self.remove_proposals_for_session(session_id);
	self.remove_session(index);
	return true;
}

fn bool AiPanel.cancel_active(&self, AiService* service, long now_ms)
{
	AiPanelSession* session = self.active_session();
	if (!session) return false;
	if (!ai_panel_session_active_work(session)) return false;
	if (service != null)
	{
		if (session.mode == AiPanelMode.MODEL)
		{
			if (session.request.active() && service.http_client() != null) service.cancel_http();
		}
		else
		{
			if (service.acp_client() != null && session.streaming && session.remote_session_id.len > 0)
			{
				service.cancel_acp_session(session.remote_session_id);
			}
			self.clear_permissions_for_session(service, session.id, true);
		}
	}
	ai_panel_session_stop_state(self, session, now_ms);
	ai_panel_safe_set(&session.status, self.allocator, "Stopped");
	(void)ai_panel_session_add_entry(self.allocator, session, AiPanelEntryKind.STATUS, "Stopped");
	return true;
}

fn bool AiPanel.mark_all_stopped(&self, AiService* service, long now_ms)
{
	bool stopped_any = false;
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		AiPanelSession* session = self.sessions.get_ref(i);
		if (!ai_panel_session_active_work(session)) continue;
		stopped_any = true;
		ai_panel_session_stop_state(self, session, now_ms);
		ai_panel_safe_set(&session.status, self.allocator, "Stopped");
	}
	if (self.permissions.len() > 0)
	{
		stopped_any = true;
		self.clear_all_permissions(service, service != null && service.enabled());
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