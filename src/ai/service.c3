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

fn void AiService.cancel_http(&self)
{
	if (!self.initialized || !self.http_initialized) return;
	self.http.cancel();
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