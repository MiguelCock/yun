module yun::ai;

import std::collections::object;

fn bool AcpClient.write_json(&self, Allocator allocator, String json)
{
	if (self.transport.write == null)
	{
		self.mark_transport_failure("ACP transport is not connected");
		return false;
	}
	String? frame_opt = acp_frame_encode(allocator, json, self.limits.max_message_bytes);
	if (catch err = frame_opt)
	{
		AiErrorKind kind = json.len > self.limits.max_message_bytes ? AiErrorKind.LIMIT : AiErrorKind.PROTOCOL;
		self.emit_error_event(-1, "", kind, 0, false, "outgoing ACP message rejected");
		return false;
	}
	String frame = frame_opt;
	if (!self.transport.write(self.transport.ctx, frame.ptr[0:frame.len]))
	{
		self.mark_transport_failure("failed to write to ACP agent");
		return false;
	}
	return true;
}

fn void AcpClient.mark_transport_failure(&self, String message)
{
	if (self.status == AcpStatus.ERROR || self.status == AcpStatus.STOPPED) return;
	self.status = AcpStatus.ERROR;
	self.set_last_error(message);
	self.fail_pending_with_error(AiErrorKind.TRANSPORT, 0, true, message);
	self.clear_pending_permissions();
	self.clear_tool_cache();
	self.clear_session_id();
	self.clear_caps();
	self.handshake_done = false;
	self.initialized = false;
	self.init_request_id = -1;
	self.emit_error_event(-1, "", AiErrorKind.TRANSPORT, 0, true, message);
}

fn long AcpClient.request_timeout_for_method(&self, String method)
{
	if (method.compare_to("session/prompt") == 0) return self.limits.acp_prompt_timeout_ms;
	return self.limits.request_timeout_ms;
}

fn long AcpClient.send_request_with_session(&self, String method, Object* params, String session_id)
{
	if (self.status == AcpStatus.STOPPED || self.status == AcpStatus.ERROR || self.transport.write == null)
	{
		self.emit_error_event(-1, method, AiErrorKind.TRANSPORT, 0, false, "ACP client is not connected");
		return -1;
	}
	if (self.pending.len() >= (sz)self.limits.max_pending_requests)
	{
		self.emit_error_event(-1, method, AiErrorKind.LIMIT, 0, false, "too many pending ACP requests");
		return -1;
	}
	int id = self.next_id;
	self.next_id++;
	bool ok = false;
	@pool()
	{
		String json = acp_jsonrpc_request(tmem, (long)id, method, params);
		ok = self.write_json(tmem, json);
	};
	if (!ok) return -1;
	long timeout_ms  = self.request_timeout_for_method(method);
	bool timeout_set = self.clock_valid && timeout_ms > 0;
	AcpPending pending = {
		.id = id,
		.generation = self.generation,
		.method = ai_str_copy(self.allocator, method),
		.session_id = ai_str_copy(self.allocator, session_id),
		.deadline_ms = timeout_set ? self.clock_ms + timeout_ms : 0,
		.timeout_ms = timeout_ms,
		.deadline_set = timeout_set,
	};
	self.pending.push(pending);
	return id;
}

fn long AcpClient.send_request_raw(&self, String method, Object* params)
{
	return self.send_request_with_session(method, params, "");
}

fn bool AcpClient.send_notification_raw(&self, String method, Object* params)
{
	if (self.status == AcpStatus.STOPPED || self.status == AcpStatus.ERROR || self.transport.write == null)
	{
		self.emit_error_event(-1, method, AiErrorKind.TRANSPORT, 0, false, "ACP client is not connected");
		return false;
	}
	bool ok = false;
	@pool()
	{
		String json = acp_jsonrpc_notification(tmem, method, params);
		ok = self.write_json(tmem, json);
	};
	return ok;
}

fn bool AcpClient.send_result_response(&self, AcpRpcId id, Object* result)
{
	bool ok = false;
	@pool()
	{
		String json = acp_jsonrpc_result(tmem, id, result);
		ok = self.write_json(tmem, json);
	};
	return ok;
}

fn bool AcpClient.send_error_response(&self, AcpRpcId id, int code, String message)
{
	bool ok = false;
	@pool()
	{
		String json = acp_jsonrpc_error(tmem, id, code, message);
		ok = self.write_json(tmem, json);
	};
	return ok;
}

fn bool AcpClient.send_permission_outcome(&self, AcpRpcId id, bool cancelled, String option_id)
{
	bool ok = false;
	@pool()
	{
		Object* result = acp_permission_outcome_object(tmem, cancelled, option_id);
		ok = self.send_result_response(id, result);
	};
	return ok;
}

fn AiRequestRef AcpClient.create_session(&self)
{
	if (self.status != AcpStatus.READY)
	{
		self.emit_error_event(-1, "session/new", AiErrorKind.CONFIG, 0, false, "ACP client is not initialized");
		return ai_request_none();
	}
	if (!ai_path_absolute(self.workspace_root))
	{
		self.emit_error_event(-1, "session/new", AiErrorKind.CONFIG, 0, false, "ACP workspace root must be absolute");
		return ai_request_none();
	}
	long id = -1;
	@pool()
	{
		Object* params = acp_new_session_params(tmem, self.workspace_root);
		id = self.send_request_raw("session/new", params);
	};
	if (id < 0) return ai_request_none();
	return { .id = id, .generation = self.generation };
}

fn AiRequestRef AcpClient.load_session(&self, String session_id)
{
	if (self.status != AcpStatus.READY)
	{
		self.emit_error_event(-1, "session/load", AiErrorKind.CONFIG, 0, false, "ACP client is not initialized");
		return ai_request_none();
	}
	if (!self.caps.load_session)
	{
		self.emit_error_event(
			-1,
			"session/load",
			AiErrorKind.UNSUPPORTED,
			0,
			false,
			"ACP agent does not support session/load"
		);
		return ai_request_none();
	}
	if (!ai_path_absolute(self.workspace_root))
	{
		self.emit_error_event(-1, "session/load", AiErrorKind.CONFIG, 0, false, "ACP workspace root must be absolute");
		return ai_request_none();
	}
	if (session_id.len == 0)
	{
		self.emit_error_event(-1, "session/load", AiErrorKind.CONFIG, 0, false, "ACP session id is empty");
		return ai_request_none();
	}
	long id = -1;
	@pool()
	{
		Object* params = acp_load_session_params(tmem, session_id, self.workspace_root);
		id = self.send_request_with_session("session/load", params, session_id);
	};
	if (id < 0) return ai_request_none();
	return { .id = id, .generation = self.generation };
}

fn AiRequestRef AcpClient.prompt(&self, String text)
{
	AiContextItem[] no_context = { };
	return self.prompt_with_context(text, no_context);
}

fn AiRequestRef AcpClient.prompt_with_context(&self, String text, AiContextItem[] context)
{
	return self.prompt_with_context_for_session(self.session_id, text, context);
}

fn AiRequestRef AcpClient.prompt_for_session(&self, String session_id, String text)
{
	AiContextItem[] no_context = { };
	return self.prompt_with_context_for_session(session_id, text, no_context);
}

fn AiRequestRef AcpClient.prompt_with_context_for_session(
	&self,
	String session_id,
	String text,
	AiContextItem[] context
)
{
	if (self.status != AcpStatus.READY)
	{
		self.emit_error_event(-1, "session/prompt", AiErrorKind.CONFIG, 0, false, "ACP client is not initialized");
		return ai_request_none();
	}
	if (session_id.len == 0)
	{
		self.emit_error_event(-1, "session/prompt", AiErrorKind.CONFIG, 0, false, "no active ACP session");
		return ai_request_none();
	}
	long id = -1;
	@pool()
	{
		Object* params = acp_prompt_params(tmem, session_id, text, context, &self.caps);
		id = self.send_request_with_session("session/prompt", params, session_id);
	};
	if (id < 0) return ai_request_none();
	return { .id = id, .generation = self.generation };
}

fn AiRequestRef AcpClient.set_config_option(&self, String session_id, String config_id, String value)
{
	if (self.status != AcpStatus.READY)
	{
		self.emit_error_event(
			-1,
			"session/set_config_option",
			AiErrorKind.CONFIG,
			0,
			false,
			"ACP client is not initialized"
		);
		return ai_request_none();
	}
	if (session_id.len == 0)
	{
		self.emit_error_event(-1, "session/set_config_option", AiErrorKind.CONFIG, 0, false, "ACP session id is empty");
		return ai_request_none();
	}
	if (config_id.len == 0)
	{
		self.emit_error_event(
			-1,
			"session/set_config_option",
			AiErrorKind.CONFIG,
			0,
			false,
			"ACP config option id is empty"
		);
		return ai_request_none();
	}
	if (value.len == 0)
	{
		self.emit_error_event(
			-1,
			"session/set_config_option",
			AiErrorKind.CONFIG,
			0,
			false,
			"ACP config option value is empty"
		);
		return ai_request_none();
	}
	long id = -1;
	@pool()
	{
		Object* params = acp_set_config_option_params(tmem, session_id, config_id, value);
		id = self.send_request_with_session("session/set_config_option", params, session_id);
	};
	if (id < 0) return ai_request_none();
	return { .id = id, .generation = self.generation };
}

fn void AcpClient.cancel(&self)
{
	self.cancel_generation++;
	if (self.status == AcpStatus.READY && self.session_id.len > 0)
	{
		@pool()
		{
			Object* params = acp_cancel_params(tmem, self.session_id);
			(void)self.send_notification_raw("session/cancel", params);
		};
	}
	self.cancel_all_pending_permissions();
}

fn void AcpClient.cancel_session(&self, String session_id)
{
	self.cancel_generation++;
	if (self.status == AcpStatus.READY && session_id.len > 0)
	{
		@pool()
		{
			Object* params = acp_cancel_params(tmem, session_id);
			(void)self.send_notification_raw("session/cancel", params);
		};
	}
	self.cancel_pending_permissions_for_session(session_id);
}