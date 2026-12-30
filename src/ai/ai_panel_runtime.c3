module yun::ai;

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
	session.resume_only = false;
	session.clear_pending_prompt(panel.allocator);
	ai_panel_session_finalize_streaming(session, panel.allocator);
	if (session.prompt_start_ms > 0.0 && (double)now_ms >= session.prompt_start_ms)
	{
		session.elapsed_ms = (double)now_ms - session.prompt_start_ms;
		session.has_duration = true;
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

fn void AiPanel.remove_proposals_for_session(&self, int session_id)
{
	for (sz i = self.proposals.len(); i > 0; i--)
	{
		sz index             = i - 1;
		AiProposal* proposal = self.proposals.get_ref(index);
		if (proposal.session_id != session_id) continue;
		proposal.destroy(self.allocator);
		self.proposals.remove_at(index);
		self.persist_dirty = true;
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
	self.persist_dirty = true;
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
	self.persist_dirty = true;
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
	if (stopped_any) self.persist_dirty = true;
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