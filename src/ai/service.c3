module yun::ai;

import yun::settings;

<*
 Lazy AI runtime service shared by inline completion (#547) and the agent/chat panel (#548). Disabled by default; init,
 disabled apply_settings, pump, and event draining allocate nothing and start no clients. HTTP curl transport and ACP
 clients are created only on explicit requests.
*>
struct AiService
{
	Allocator allocator;
	bool initialized;
	bool enabled_flag;
	bool registry_initialized;
	bool config_loaded;
	AiRegistry registry;
	AiRuntimeConfig config;
	bool http_initialized;
	bool http_custom_transport;
	bool curl_initialized;
	AiHttpClient http;
	AiCurlTransport curl;
	bool acp_initialized;
	AcpClient acp;
	String workspace_root;
	bool workspace_root_set;
	AiError error;
	bool error_set;
	ulong http_requests_started;
	ulong acp_start_attempts;
	ulong config_resolve_count;
	ulong runtime_epoch;
}

<* Initializes empty service state without allocating or starting threads, processes, or transports. *>
fn void AiService.init(&self, Allocator allocator)
{
	*self = { };
	self.allocator = allocator;
	self.initialized = true;
}

fn void AiService.clear_error(&self)
{
	if (self.error_set)
	{
		self.error.destroy(self.allocator);
		self.error_set = false;
	}
	self.error = { };
}

fn void AiService.set_error(&self, AiErrorKind kind, bool retryable, String message)
{
	self.clear_error();
	self.error = { };
	self.error.set(self.allocator, kind, 0, retryable, message);
	self.error_set = true;
}

fn void AiService.record_failure(&self, AiError* error, AiError* out_error)
{
	self.set_error(error.kind, error.retryable, error.message);
	if (out_error != null)
	{
		out_error.set(self.allocator, error.kind, error.rpc_code, error.retryable, error.message);
	}
}

fn bool ai_service_error(Allocator allocator, AiError* out_error, AiErrorKind kind, String message)
{
	if (out_error != null && out_error.kind == AiErrorKind.NONE)
	{
		out_error.set(allocator, kind, 0, false, message);
	}
	return false;
}

fn void AiService.release_http(&self)
{
	bool released = false;
	if (self.http_initialized)
	{
		self.http.destroy();
		self.http_initialized = false;
		released = true;
	}
	if (self.curl_initialized)
	{
		self.curl.destroy();
		self.curl_initialized = false;
		released = true;
	}
	self.http_custom_transport = false;
	if (released) self.runtime_epoch++;
}

fn void AiService.release_acp(&self)
{
	if (self.acp_initialized)
	{
		self.acp.destroy();
		self.acp_initialized = false;
		self.runtime_epoch++;
	}
}

fn void AiService.release_runtime(&self)
{
	bool had_state = self.enabled_flag || self.config_loaded || self.registry_initialized || self.http_initialized
		|| self.acp_initialized
		|| self.workspace_root_set;
	self.release_http();
	self.release_acp();
	if (had_state) self.runtime_epoch++;
	if (self.config_loaded)
	{
		self.config.destroy();
		self.config_loaded = false;
	}
	if (self.registry_initialized)
	{
		self.registry.destroy();
		self.registry_initialized = false;
	}
	if (self.workspace_root.len > 0)
	{
		self.workspace_root.free(self.allocator);
		self.workspace_root = "";
	}
	self.workspace_root_set = false;
	self.clear_error();
	self.enabled_flag = false;
}

<* Stops clients and releases all owned memory, clients, transports, and processes idempotently. *>
fn void AiService.destroy(&self)
{
	if (!self.initialized) return;
	self.release_runtime();
	self.initialized = false;
}

<* Applies effective AI settings lazily: disabled/idle is allocation-free; clients start only on explicit requests. *>
fn void AiService.apply_settings(&self, settings::Settings* settings, String workspace_root)
{
	if (!self.initialized || !settings) return;
	bool enabled = settings.get_bool(settings::SettingId.AI_ENABLED);
	if (!enabled)
	{
		(void)settings.consume_section_change("ai");
		if (self.enabled_flag || self.config_loaded || self.registry_initialized || self.http_initialized
			|| self.acp_initialized)
		{
			self.release_runtime();
		}
		return;
	}
	bool workspace_changed = !self.workspace_root_set || self.workspace_root.compare_to(workspace_root) != 0;
	bool settings_changed  = settings.consume_section_change("ai");
	if (self.enabled_flag && self.config_loaded && !settings_changed && !workspace_changed) return;

	if (self.http_initialized || self.acp_initialized)
	{
		self.release_http();
		self.release_acp();
	}
	if (self.config_loaded)
	{
		self.config.destroy();
		self.config_loaded = false;
	}
	self.clear_error();
	if (!self.registry_initialized)
	{
		self.registry.init(self.allocator);
		self.registry.register_defaults();
		self.registry_initialized = true;
	}
	if (workspace_changed || !self.workspace_root_set)
	{
		ai_str_set(&self.workspace_root, self.allocator, workspace_root);
		self.workspace_root_set = true;
	}
	self.config.init(self.allocator);
	self.config_loaded = true;
	AiError load_error = { };
	bool loaded        = self.config.load(settings, &self.registry, &load_error);
	if (!loaded)
	{
		self.set_error(load_error.kind, load_error.retryable, load_error.message);
	}
	load_error.destroy(self.allocator);
	self.enabled_flag = true;
	self.config_resolve_count++;
	self.runtime_epoch++;
}

<* Returns true while enabled with an active HTTP request or non-stopped ACP client to pump. *>
fn bool AiService.needs_pump(&self)
{
	if (!self.initialized || !self.enabled_flag) return false;
	if (self.http_initialized && self.http.status == AiHttpStatus.ACTIVE) return true;
	if (self.acp_initialized && self.acp.status != AcpStatus.STOPPED) return true;
	return false;
}

<* Pumps initialized transports only; returns 0 immediately when disabled or idle. *>
fn sz AiService.pump(&self, long now_ms)
{
	if (!self.initialized || !self.enabled_flag) return 0;
	sz handled = 0;
	if (self.http_initialized && self.http.status == AiHttpStatus.ACTIVE)
	{
		handled += self.http.pump(now_ms);
	}
	if (self.acp_initialized && self.acp.status != AcpStatus.STOPPED)
	{
		handled += self.acp.pump(now_ms);
	}
	return handled;
}

<* Drains one queued event from HTTP then ACP; the caller owns and must destroy the event. *>
fn bool AiService.take_event(&self, AiEvent* out)
{
	if (!self.initialized || !self.enabled_flag) return false;
	if (self.http_initialized && self.http.take_event(out)) return true;
	if (self.acp_initialized && self.acp.take_event(out)) return true;
	return false;
}

fn bool AiService.take_http_event(&self, AiEvent* out)
{
	if (!self.initialized || !self.enabled_flag || !self.http_initialized) return false;
	return self.http.take_event(out);
}

fn bool AiService.take_http_start_error(&self, AiEvent* out)
{
	if (!self.initialized || !self.http_initialized) return false;
	return self.http.take_last_start_error_event(out);
}

fn bool AiService.take_acp_event(&self, AiEvent* out)
{
	if (!self.initialized || !self.enabled_flag || !self.acp_initialized) return false;
	return self.acp.take_event(out);
}

<* Installs a caller-owned HTTP transport for deterministic tests or custom transports; returns false when disabled. *>
fn bool AiService.set_http_transport(&self, AiHttpTransport transport)
{
	if (!self.initialized || !self.enabled_flag || !self.config_loaded) return false;
	if (self.http_initialized || self.curl_initialized)
	{
		self.release_http();
	}
	self.http.init(self.allocator);
	self.http_initialized = true;
	self.http.set_transport(transport);
	self.http_custom_transport = true;
	return true;
}

fn bool AiService.ensure_http_client(&self)
{
	if (!self.http_initialized)
	{
		self.http.init(self.allocator);
		self.http_initialized = true;
	}
	if (!self.http_custom_transport && !self.curl_initialized)
	{
		self.curl.init(self.allocator);
		self.http.set_transport(ai_curl_http_transport(&self.curl));
		self.curl_initialized = true;
	}
	return true;
}

fn bool AiService.http_busy(&self)
{
	if (!self.http_initialized) return false;
	return self.http.active_request.active() || self.http.status == AiHttpStatus.ACTIVE || self.http.transport_engaged;
}

<*
 Starts a model request from the resolved settings. Validation failures fill out_error; client start/build failures
 arrive as events. Overlapping HTTP requests are rejected explicitly instead of silently aborting the active request.
*>
fn AiRequestRef AiService.start_http_request(
	&self,
	AiMessage[] messages,
	AiContextItem[] context,
	AiCapability capability,
	uint max_tokens,
	long now_ms,
	AiError* out_error
)
{
	AiError error = { };
	defer error.destroy(self.allocator);
	if (!self.initialized || !self.enabled_flag || !self.config_loaded)
	{
		error.set(self.allocator, AiErrorKind.CONFIG, 0, false, "AI is disabled");
		self.record_failure(&error, out_error);
		return ai_request_none();
	}
	if (!self.config.validate_provider(capability, &error))
	{
		self.record_failure(&error, out_error);
		return ai_request_none();
	}
	if (self.http_busy())
	{
		error.set(self.allocator, AiErrorKind.LIMIT, 0, true, "another AI HTTP request is already active");
		self.record_failure(&error, out_error);
		return ai_request_none();
	}
	if (capability == AiCapability.INLINE_COMPLETION && !self.config.inline_completion)
	{
		error.set(self.allocator, AiErrorKind.CONFIG, 0, false, "AI inline completion is disabled");
		self.record_failure(&error, out_error);
		return ai_request_none();
	}
	self.ensure_http_client();
	self.clear_error();
	AiProviderRequestInput input = { };
	input.registry = &self.registry;
	input.provider_id = self.config.provider_id;
	input.model_id = self.config.model_id;
	input.endpoint = self.config.endpoint;
	input.secret_env = self.config.secret_env;
	input.messages = messages;
	input.context = context;
	input.capability = capability;
	if (max_tokens == 0)
	{
		max_tokens = (uint)self.config.chat_max_tokens;
		if (capability == AiCapability.INLINE_COMPLETION)
		{
			max_tokens = (uint)self.config.inline_max_tokens;
		}
	}
	input.max_output_tokens = max_tokens;
	input.timeout_ms = 0;
	self.http_requests_started++;
	long attempt_id  = self.http.next_request_id;
	AiRequestRef ref = self.http.start_provider_request(&self.registry, &input, now_ms);
	if (!ref.active() && out_error != null && out_error.kind == AiErrorKind.NONE)
	{
		AiEvent event = { };
		if (self.http.take_error_for_request(attempt_id, &event))
		{
			out_error.set(
				self.allocator,
				event.error.kind,
				event.error.rpc_code,
				event.error.retryable,
				event.error.message
			);
			event.destroy(self.allocator);
		}
	}
	return ref;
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

fn void AiService.cancel_http(&self)
{
	if (!self.initialized || !self.http_initialized) return;
	self.http.cancel();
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

fn void AiService.cancel(&self)
{
	if (!self.initialized || !self.enabled_flag) return;
	self.cancel_http();
	self.cancel_acp();
}

<* Stops active HTTP requests and the ACP process/threads while keeping configuration for later requests. *>
fn void AiService.stop(&self)
{
	if (!self.initialized) return;
	if (self.http_initialized) self.http.stop();
	if (self.acp_initialized) self.acp.stop();
}

fn AiRuntimeConfig* AiService.runtime_config(&self)
{
	if (!self.config_loaded) return null;
	return &self.config;
}

fn AiHttpClient* AiService.http_client(&self)
{
	if (!self.http_initialized) return null;
	return &self.http;
}

fn AcpClient* AiService.acp_client(&self)
{
	if (!self.acp_initialized) return null;
	return &self.acp;
}

fn AiError* AiService.last_error(&self)
{
	if (!self.error_set) return null;
	return &self.error;
}

fn bool AiService.enabled(&self)
{
	return self.enabled_flag;
}

<* Reports whether the system curl executable needed for model HTTP transport is available. *>
fn bool AiService.curl_available(&self)
{
	return ai_curl_available();
}