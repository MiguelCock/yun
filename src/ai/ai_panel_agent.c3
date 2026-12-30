module yun::ai;

import std::collections::list;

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
		if (session.resume_only)
		{
			@pool()
			{
				String message = string::format(
					tmem,
					"ACP agent does not support session/load; cannot resume session %s",
					session.remote_session_id
				);
				ai_service_error(panel.allocator, out_error, AiErrorKind.UNSUPPORTED, message);
			};
			return false;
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

fn bool AiPanel.begin_resume_session(
	&self,
	AiService* service,
	int session_index,
	String remote_id,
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
		self.add_error(session_index, "AI is disabled; enable it in Settings > Integrations");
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
						: "Could not start ACP agent for session resume"));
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
	session.resume_only = true;
	ai_str_set(&session.remote_session_id, self.allocator, remote_id);
	ai_str_clear(&session.error, self.allocator);
	if (!ai_panel_begin_acp_session(self, service, session_index, "", null, now_ms, out_error))
	{
		String message = "";
		if (out_error != null && out_error.message.len > 0)
		{
			message = out_error.message.copy(self.allocator);
		}
		else
		{
			message = "Could not resume ACP session".copy(self.allocator);
		}
		session = self.session_at(session_index);
		if (session != null) ai_panel_session_stop_state(self, session, now_ms);
		self.add_error(session_index, message);
		message.free(self.allocator);
		return false;
	}
	session = self.session_at(session_index);
	if (session != null)
	{
		session.service_epoch = service.runtime_epoch;
		if (session.awaiting_acp_init)
		{
			ai_panel_safe_set(&session.status, self.allocator, "Starting agent to resume session");
		}
		else if (!session.awaiting_session)
		{
			session.resume_only = false;
			ai_panel_safe_set(&session.status, self.allocator, "Session resumed");
		}
	}
	return true;
}