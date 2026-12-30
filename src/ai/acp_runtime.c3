module yun::ai;

import std::collections::object;
import std::thread;

fn void AcpClient.handle_transport_lost(&self, String reason)
{
	if (self.status == AcpStatus.STOPPED || self.status == AcpStatus.ERROR) return;
	bool starting = self.status == AcpStatus.STARTING;
	self.status = AcpStatus.ERROR;
	if (starting) self.init_failures++;
	self.set_last_error(reason);
	self.fail_pending_with_error(AiErrorKind.TRANSPORT, 0, true, reason);
	self.clear_pending_permissions();
	self.clear_tool_cache();
	self.clear_session_id();
	self.clear_caps();
	self.handshake_done = false;
	self.initialized = false;
	self.init_request_id = -1;
	self.emit_error_event(-1, "", AiErrorKind.TRANSPORT, 0, true, reason);
}

fn void AcpClient.schedule_restart(&self, long now_ms)
{
	if (!self.auto_restart || !self.retry_allowed)
	{
		self.restart_scheduled = false;
		return;
	}
	if (self.init_failures >= self.limits.max_restart_failures)
	{
		self.restart_scheduled = false;
		self.restart_at_ms = 0;
		self.status = AcpStatus.STOPPED;
		self.teardown_io(true);
		return;
	}
	if (self.backoff_ms <= 0)
	{
		self.backoff_ms = AI_RESTART_BACKOFF_MIN_MS;
	}
	else
	{
		self.backoff_ms = self.backoff_ms * 2;
		if (self.backoff_ms > AI_RESTART_BACKOFF_MAX_MS) self.backoff_ms = AI_RESTART_BACKOFF_MAX_MS;
	}
	self.restart_at_ms = now_ms + self.backoff_ms;
	self.restart_scheduled = true;
	self.status = AcpStatus.ERROR;
}

fn void AcpClient.refresh_prompt_deadline(&self, String session_id)
{
	if (!self.clock_valid) return;
	for (sz i = 0; i < self.pending.len(); i++)
	{
		AcpPending* pending = &self.pending[i];
		if (pending.method.compare_to("session/prompt") != 0) continue;
		if (pending.timeout_ms <= 0) continue;
		if (session_id.len > 0 && pending.session_id.len > 0 && pending.session_id.compare_to(
			session_id
		) != 0) continue;
		pending.deadline_ms = self.clock_ms + pending.timeout_ms;
		pending.deadline_set = true;
	}
}

fn void AcpClient.check_timeouts(&self, long now_ms)
{
	for (sz i = 0; i < self.pending.len(); i++)
	{
		AcpPending* pending = &self.pending[i];
		if (pending.timeout_ms <= 0) continue;
		if (!pending.deadline_set)
		{
			pending.deadline_ms = now_ms + pending.timeout_ms;
			pending.deadline_set = true;
		}
	}
	while (true)
	{
		sz index = -1;
		for (sz i = self.pending.len(); i > 0; i--)
		{
			sz candidate            = i - 1;
			AcpPending* candidate_p = &self.pending[candidate];
			if (candidate_p.timeout_ms > 0 && candidate_p.deadline_set && now_ms >= candidate_p.deadline_ms)
			{
				index = candidate;
				break;
			}
		}
		if (index < 0) break;
		AcpPending entry = self.pending[index];
		self.pending.remove_at(index);
		if (entry.method.compare_to("initialize") == 0)
		{
			self.status = AcpStatus.ERROR;
			self.init_failures++;
		}
		else if (entry.method.compare_to("session/prompt") == 0 && entry.session_id.len > 0)
		{
			@pool()
			{
				Object* params = acp_cancel_params(tmem, entry.session_id);
				(void)self.send_notification_raw("session/cancel", params);
			};
			self.cancel_pending_permissions_for_session(entry.session_id);
		}
		@pool()
		{
			String message = string::format(
				tmem,
				"ACP request timed out: %s (%d ms without activity)",
				entry.method,
				entry.timeout_ms
			);
			self.emit_error_event(entry.id, entry.method, AiErrorKind.TIMEOUT, 0, true, message);
		};
		acp_pending_clear(&entry, self.allocator);
	}
}

fn sz AcpClient.pump(&self, long now_ms)
{
	self.clock_ms = now_ms;
	self.clock_valid = true;
	sz handled = 0;
	if (self.incoming)
	{
		while (true)
		{
			AcpInbound? maybe = self.incoming.try_pop();
			if (catch err = maybe)
			{
				if (err == thread::CHANNEL_CLOSED) self.inbound_closed = true;
				break;
			}
			AcpInbound item = maybe;
			if (item.kind == AcpInboundKind.LINE)
			{
				self.handle_line(item.payload);
				handled++;
			}
			else if (item.kind == AcpInboundKind.MALFORMED)
			{
				self.record_protocol_error("malformed ACP frame");
			}
			else if (item.kind == AcpInboundKind.OVERSIZED)
			{
				self.emit_error_event(-1, "", AiErrorKind.LIMIT, 0, false, "oversized ACP message");
			}
			if (item.payload.len > 0) item.payload.free(mem);
		}
	}
	if (self.stderr_lines)
	{
		while (true)
		{
			String? maybe = self.stderr_lines.try_pop();
			if (catch err = maybe) break;
			String line = maybe;
			if (line.len > 0)
			{
				self.set_last_error(line);
				line.free(mem);
			}
		}
	}
	if (self.status == AcpStatus.STARTING || self.status == AcpStatus.READY)
	{
		bool lost = false;
		if (self.incoming != null && self.inbound_closed)
		{
			lost = true;
		}
		else if (self.incoming == null && self.transport.is_alive != null && !self.transport.is_alive(
			self.transport.ctx
		))
		{
			lost = true;
		}
		if (lost) self.handle_transport_lost("ACP agent process exited");
	}
	if (self.status != AcpStatus.STOPPED)
	{
		self.check_timeouts(now_ms);
	}
	if (self.auto_restart && self.retry_allowed && self.status == AcpStatus.ERROR && !self.restart_scheduled)
	{
		self.schedule_restart(now_ms);
	}
	if (self.restart_scheduled && now_ms >= self.restart_at_ms)
	{
		self.restart_scheduled = false;
		self.restart_at_ms = 0;
		if (!self.restart())
		{
			self.init_failures++;
			String message = self.last_error.len > 0 ? self.last_error : "failed to restart ACP agent";
			self.emit_error_event(-1, "", AiErrorKind.TRANSPORT, 0, true, message);
			self.schedule_restart(now_ms);
		}
	}
	return handled;
}

fn bool AcpClient.take_event(&self, AiEvent* out)
{
	return self.events.pop(out);
}

fn ulong AcpClient.dropped_events(&self)
{
	return self.events.dropped;
}