module yun::ai;

fn bool AiService.take_acp_event(&self, AiEvent* out)
{
	if (!self.initialized || !self.enabled_flag || !self.acp_initialized) return false;
	return self.acp.take_event(out);
}

fn bool AiService.ensure_acp_client(&self, AiError* out_error)
{
	if (!self.initialized || !self.enabled_flag || !self.config_loaded)
	{
		return ai_service_error(self.allocator, out_error, AiErrorKind.CONFIG, "AI is disabled");
	}
	if (!self.config.has_agent)
	{
		return ai_service_error(self.allocator, out_error, AiErrorKind.CONFIG, "unknown AI agent");
	}
	if (self.workspace_root.len == 0 || !ai_path_absolute(self.workspace_root))
	{
		return ai_service_error(
			self.allocator,
			out_error,
			AiErrorKind.CONFIG,
			"AI agent requires an open project with an absolute workspace root"
		);
	}
	if (!self.acp_initialized)
	{
		self.acp.init(self.allocator, self.config.agent_command, self.workspace_root);
		self.acp_initialized = true;
	}
	return true;
}

<* Attaches a caller-owned ACP transport without spawning a process; useful for tests and custom agents. *>
fn bool AiService.attach_acp(&self, AiTransport transport)
{
	AiError error = { };
	defer error.destroy(self.allocator);
	if (!self.ensure_acp_client(&error))
	{
		self.record_failure(&error, null);
		return false;
	}
	self.clear_error();
	if (!self.acp.attach(transport))
	{
		String message = self.acp.last_error.len > 0 ? self.acp.last_error : "failed to attach ACP transport";
		self.set_error(AiErrorKind.CONFIG, false, message);
		return false;
	}
	return true;
}

<* Explicitly resolves and starts the configured ACP agent process; never called at startup. *>
fn bool AiService.start_acp(&self, AiError* out_error)
{
	AiError error = { };
	defer error.destroy(self.allocator);
	if (!self.initialized || !self.enabled_flag || !self.config_loaded)
	{
		error.set(self.allocator, AiErrorKind.CONFIG, 0, false, "AI is disabled");
		self.record_failure(&error, out_error);
		return false;
	}
	if (!self.config.validate_agent(true, &error))
	{
		self.record_failure(&error, out_error);
		return false;
	}
	if (!self.ensure_acp_client(&error))
	{
		self.record_failure(&error, out_error);
		return false;
	}
	self.clear_error();
	self.acp_start_attempts++;
	if (!self.acp.start())
	{
		String message = self.acp.last_error.len > 0 ? self.acp.last_error : "failed to start ACP agent";
		self.set_error(AiErrorKind.CONFIG, false, message);
		if (out_error != null) out_error.set(self.allocator, AiErrorKind.CONFIG, 0, false, message);
		return false;
	}
	return true;
}

<* Restarts the configured ACP agent, or starts it when no client exists yet. *>
fn bool AiService.restart_acp(&self, AiError* out_error)
{
	if (!self.initialized || !self.enabled_flag || !self.config_loaded || !self.acp_initialized)
	{
		return self.start_acp(out_error);
	}
	AiError error = { };
	defer error.destroy(self.allocator);
	if (!self.acp.attached && !self.config.validate_agent(true, &error))
	{
		self.record_failure(&error, out_error);
		return false;
	}
	if (!self.ensure_acp_client(&error))
	{
		self.record_failure(&error, out_error);
		return false;
	}
	self.clear_error();
	self.acp_start_attempts++;
	if (!self.acp.restart())
	{
		String message = self.acp.last_error.len > 0 ? self.acp.last_error : "failed to restart ACP agent";
		self.set_error(AiErrorKind.CONFIG, false, message);
		if (out_error != null) out_error.set(self.allocator, AiErrorKind.CONFIG, 0, false, message);
		return false;
	}
	return true;
}

fn AiRequestRef AiService.acp_create_session(&self)
{
	if (!self.initialized || !self.enabled_flag || !self.acp_initialized) return ai_request_none();
	return self.acp.create_session();
}

fn AiRequestRef AiService.acp_load_session(&self, String session_id)
{
	if (!self.initialized || !self.enabled_flag || !self.acp_initialized) return ai_request_none();
	return self.acp.load_session(session_id);
}

fn AiRequestRef AiService.acp_set_config_option(&self, String session_id, String config_id, String value)
{
	if (!self.initialized || !self.enabled_flag || !self.acp_initialized) return ai_request_none();
	return self.acp.set_config_option(session_id, config_id, value);
}

fn AiRequestRef AiService.acp_prompt(&self, String text)
{
	if (!self.initialized || !self.enabled_flag || !self.acp_initialized) return ai_request_none();
	return self.acp.prompt(text);
}

fn AiRequestRef AiService.acp_prompt_with_context(&self, String text, AiContextItem[] context)
{
	if (!self.initialized || !self.enabled_flag || !self.acp_initialized) return ai_request_none();
	return self.acp.prompt_with_context(text, context);
}

fn AiRequestRef AiService.acp_prompt_for_session(&self, String session_id, String text)
{
	if (!self.initialized || !self.enabled_flag || !self.acp_initialized) return ai_request_none();
	return self.acp.prompt_for_session(session_id, text);
}

fn AiRequestRef AiService.acp_prompt_with_context_for_session(
	&self,
	String session_id,
	String text,
	AiContextItem[] context
)
{
	if (!self.initialized || !self.enabled_flag || !self.acp_initialized) return ai_request_none();
	return self.acp.prompt_with_context_for_session(session_id, text, context);
}

<* Responds to a pending ACP permission request by full JSON-RPC id (integer or string). *>
fn bool AiService.respond_permission(&self, AcpRpcId rpc_id, String option_id, bool cancelled)
{
	if (!self.initialized || !self.enabled_flag || !self.acp_initialized) return false;
	return self.acp.respond_permission(rpc_id, option_id, cancelled);
}

<* Numeric convenience wrapper for pending ACP permission requests with integer JSON-RPC ids. *>
fn bool AiService.respond_permission_number(&self, long rpc_id, String option_id, bool cancelled)
{
	if (!self.initialized || !self.enabled_flag || !self.acp_initialized) return false;
	return self.acp.respond_permission_number(rpc_id, option_id, cancelled);
}

fn void AiService.cancel_acp(&self)
{
	if (!self.initialized || !self.acp_initialized) return;
	self.acp.cancel();
}

fn void AiService.cancel_acp_session(&self, String session_id)
{
	if (!self.initialized || !self.acp_initialized) return;
	self.acp.cancel_session(session_id);
}

fn AcpClient* AiService.acp_client(&self)
{
	if (!self.acp_initialized) return null;
	return &self.acp;
}