module yun::ai;

import std::os::env;
import yun::settings;

<* Resolved runtime AI configuration copied from effective settings and registry metadata. *>
struct AiRuntimeConfig
{
	Allocator allocator;
	bool enabled;
	String provider_id;
	String model_id;
	String endpoint;
	String secret_env;
	String agent_id;
	String agent_command;
	bool endpoint_overridden;
	bool secret_env_overridden;
	bool agent_command_overridden;
	bool has_provider;
	bool has_model;
	bool has_agent;
	AiProviderKind provider_kind;
	AiCapabilities provider_capabilities;
	bool provider_requires_secret;
	String provider_display_name;
	String provider_default_model;
	AiCapabilities model_capabilities;
	uint model_context_window;
	uint model_max_output_tokens;
	String agent_display_name;
	bool inline_completion;
	int inline_debounce_ms;
	int inline_max_tokens;
	int chat_max_tokens;
	bool context_open_files;
	bool context_diagnostics;
	bool context_imports;
	bool auto_approve_reads;
	bool auto_approve_writes;
	bool auto_approve_commands;
}

fn void AiRuntimeConfig.init(&self, Allocator allocator)
{
	*self = { };
	self.allocator = allocator;
}

fn void ai_runtime_clear_field(AiRuntimeConfig* self, String* field)
{
	if (field.len > 0) field.free(self.allocator);
	*field = "";
}

fn void AiRuntimeConfig.clear_values(&self)
{
	ai_runtime_clear_field(self, &self.provider_id);
	ai_runtime_clear_field(self, &self.model_id);
	ai_runtime_clear_field(self, &self.endpoint);
	ai_runtime_clear_field(self, &self.secret_env);
	ai_runtime_clear_field(self, &self.agent_id);
	ai_runtime_clear_field(self, &self.agent_command);
	ai_runtime_clear_field(self, &self.provider_display_name);
	ai_runtime_clear_field(self, &self.provider_default_model);
	ai_runtime_clear_field(self, &self.agent_display_name);
	self.enabled = false;
	self.endpoint_overridden = false;
	self.secret_env_overridden = false;
	self.agent_command_overridden = false;
	self.has_provider = false;
	self.has_model = false;
	self.has_agent = false;
	self.provider_kind = AiProviderKind.ANTHROPIC;
	self.provider_capabilities = { };
	self.provider_requires_secret = false;
	self.model_capabilities = { };
	self.model_context_window = 0;
	self.model_max_output_tokens = 0;
	self.inline_completion = false;
	self.inline_debounce_ms = 0;
	self.inline_max_tokens = 0;
	self.chat_max_tokens = 0;
	self.context_open_files = false;
	self.context_diagnostics = false;
	self.context_imports = false;
	self.auto_approve_reads = false;
	self.auto_approve_writes = false;
	self.auto_approve_commands = false;
}

fn void AiRuntimeConfig.destroy(&self)
{
	self.clear_values();
}

fn void ai_runtime_set_field(AiRuntimeConfig* self, String* field, String value)
{
	ai_str_set(field, self.allocator, value);
}

fn bool ai_runtime_config_error(Allocator allocator, AiError* out_error, AiErrorKind kind, String message)
{
	if (out_error != null && out_error.kind == AiErrorKind.NONE)
	{
		out_error.set(allocator, kind, 0, false, message);
	}
	return false;
}

<*
 Loads effective AI settings into owned runtime fields and resolves provider/model/agent metadata. Returns false and
 fills out_error when provider, agent, endpoint, or secret_env is invalid.
*>
fn bool AiRuntimeConfig.load(&self, settings::Settings* settings, AiRegistry* registry, AiError* out_error)
{
	self.clear_values();
	if (!settings || !registry)
	{
		return ai_runtime_config_error(
			self.allocator,
			out_error,
			AiErrorKind.CONFIG,
			"AI settings or registry is unavailable"
		);
	}
	self.enabled = settings.get_bool(settings::SettingId.AI_ENABLED);
	String raw_model         = settings.get_string(settings::SettingId.AI_MODEL);
	String endpoint_override = settings.get_string(settings::SettingId.AI_ENDPOINT);
	String secret_override   = settings.get_string(settings::SettingId.AI_SECRET_ENV);
	String command_override  = settings.get_string(settings::SettingId.AI_AGENT_COMMAND);
	ai_runtime_set_field(self, &self.provider_id, settings.get_string(settings::SettingId.AI_PROVIDER));
	ai_runtime_set_field(self, &self.model_id, raw_model);
	ai_runtime_set_field(self, &self.agent_id, settings.get_string(settings::SettingId.AI_AGENT));
	self.endpoint_overridden = endpoint_override.len > 0;
	self.secret_env_overridden = secret_override.len > 0;
	self.agent_command_overridden = command_override.len > 0;
	self.inline_completion = settings.get_bool(settings::SettingId.AI_INLINE_COMPLETION);
	self.inline_debounce_ms = (int)settings.get_int(settings::SettingId.AI_INLINE_DEBOUNCE_MS);
	self.inline_max_tokens = (int)settings.get_int(settings::SettingId.AI_INLINE_MAX_TOKENS);
	self.chat_max_tokens = (int)settings.get_int(settings::SettingId.AI_CHAT_MAX_TOKENS);
	self.context_open_files = settings.get_bool(settings::SettingId.AI_CONTEXT_OPEN_FILES);
	self.context_diagnostics = settings.get_bool(settings::SettingId.AI_CONTEXT_DIAGNOSTICS);
	self.context_imports = settings.get_bool(settings::SettingId.AI_CONTEXT_IMPORTS);
	self.auto_approve_reads = settings.get_bool(settings::SettingId.AI_AUTO_APPROVE_READS);
	self.auto_approve_writes = settings.get_bool(settings::SettingId.AI_AUTO_APPROVE_WRITES);
	self.auto_approve_commands = settings.get_bool(settings::SettingId.AI_AUTO_APPROVE_COMMANDS);

	bool ok                  = true;
	AiProviderInfo* provider = registry.find_provider(self.provider_id);
	if (!provider)
	{
		ok = false;
		if (self.provider_id.len == 0)
		{
			ai_runtime_config_error(self.allocator, out_error, AiErrorKind.CONFIG, "AI provider is not configured");
		}
		else
		{
			@pool()
			{
				ai_runtime_config_error(
					self.allocator,
					out_error,
					AiErrorKind.CONFIG,
					string::format(tmem, "unknown AI provider: %s", self.provider_id)
				);
			};
		}
		ai_runtime_set_field(self, &self.endpoint, endpoint_override);
		ai_runtime_set_field(self, &self.secret_env, secret_override);
	}
	else
	{
		self.has_provider = true;
		self.provider_kind = provider.kind;
		self.provider_capabilities = provider.capabilities;
		self.provider_requires_secret = provider.requires_secret;
		ai_runtime_set_field(self, &self.provider_display_name, provider.display_name);
		ai_runtime_set_field(self, &self.provider_default_model, provider.default_model);
		String endpoint    = endpoint_override.len > 0 ? endpoint_override : provider.default_endpoint;
		String secret_name = secret_override.len > 0 ? secret_override : provider.secret_env;
		ai_runtime_set_field(self, &self.endpoint, endpoint);
		ai_runtime_set_field(self, &self.secret_env, secret_name);
		if (self.model_id.len == 0 && provider.default_model.len > 0)
		{
			ai_runtime_set_field(self, &self.model_id, provider.default_model);
		}
		if (!ai_http_valid_url(self.endpoint))
		{
			ok = false;
			ai_runtime_config_error(
				self.allocator,
				out_error,
				AiErrorKind.CONFIG,
				"invalid AI provider endpoint (expected http:// or https:// URL without control characters)"
			);
		}
		if (self.model_id.len > 0)
		{
			AiModelInfo* model = registry.find_model(self.provider_id, self.model_id);
			if (model)
			{
				self.has_model = true;
				self.model_capabilities = model.capabilities;
				self.model_context_window = model.context_window;
				self.model_max_output_tokens = model.max_output_tokens;
			}
		}
	}
	if (self.secret_env.len > 0 && !settings::env_var_name_valid(self.secret_env))
	{
		ok = false;
		ai_runtime_config_error(
			self.allocator,
			out_error,
			AiErrorKind.CONFIG,
			"AI secret_env must be an environment variable name, not a secret value"
		);
	}
	AiAgentProfile* agent = registry.find_agent(self.agent_id);
	if (!agent)
	{
		ok = false;
		if (self.agent_id.len == 0)
		{
			ai_runtime_config_error(self.allocator, out_error, AiErrorKind.CONFIG, "AI agent is not configured");
		}
		else
		{
			@pool()
			{
				ai_runtime_config_error(
					self.allocator,
					out_error,
					AiErrorKind.CONFIG,
					string::format(tmem, "unknown AI agent: %s", self.agent_id)
				);
			};
		}
	}
	else
	{
		self.has_agent = true;
		ai_runtime_set_field(self, &self.agent_display_name, agent.display_name);
		if (!registry.resolve_agent_command(self.agent_id, command_override, self.allocator, &self.agent_command))
		{
			self.agent_command = "";
		}
	}
	return ok;
}

<*
 Validates that the resolved provider/model/endpoint/secret_env can serve the requested capability. Does not read the
 secret value; use resolve_secret or the request builder for call-time lookup.
*>
fn bool AiRuntimeConfig.validate_provider(&self, AiCapability capability, AiError* out_error)
{
	if (!self.enabled)
	{
		return ai_runtime_config_error(self.allocator, out_error, AiErrorKind.CONFIG, "AI is disabled");
	}
	if (!self.has_provider)
	{
		if (self.provider_id.len == 0)
		{
			return ai_runtime_config_error(
				self.allocator,
				out_error,
				AiErrorKind.CONFIG,
				"AI provider is not configured"
			);
		}
		bool failed = false;
		@pool()
		{
			failed = ai_runtime_config_error(
				self.allocator,
				out_error,
				AiErrorKind.CONFIG,
				string::format(tmem, "unknown AI provider: %s", self.provider_id)
			);
		};
		return failed;
	}
	if (self.model_id.len == 0)
	{
		return ai_runtime_config_error(self.allocator, out_error, AiErrorKind.CONFIG, "AI model is not configured");
	}
	if (!self.provider_capabilities.has(capability) || !self.provider_capabilities.has(AiCapability.STREAMING))
	{
		return ai_runtime_config_error(
			self.allocator,
			out_error,
			AiErrorKind.UNSUPPORTED,
			"AI provider does not support the requested capability"
		);
	}
	if (self.has_model && (!self.model_capabilities.has(
		capability
	) || !self.model_capabilities.has(AiCapability.STREAMING)))
	{
		return ai_runtime_config_error(
			self.allocator,
			out_error,
			AiErrorKind.UNSUPPORTED,
			"AI model does not support the requested capability"
		);
	}
	if (self.endpoint.len == 0 || !ai_http_valid_url(self.endpoint))
	{
		return ai_runtime_config_error(
			self.allocator,
			out_error,
			AiErrorKind.CONFIG,
			"invalid AI provider endpoint (expected http:// or https:// URL without control characters)"
		);
	}
	if (self.secret_env.len == 0)
	{
		if (self.provider_requires_secret)
		{
			return ai_runtime_config_error(
				self.allocator,
				out_error,
				AiErrorKind.CONFIG,
				"AI provider requires a secret environment variable name"
			);
		}
	}
	else if (!settings::env_var_name_valid(self.secret_env))
	{
		return ai_runtime_config_error(
			self.allocator,
			out_error,
			AiErrorKind.CONFIG,
			"AI secret_env must be an environment variable name, not a secret value"
		);
	}
	return true;
}

<* Returns true when the resolved ACP agent command exists on PATH. *>
fn bool AiRuntimeConfig.agent_available(&self)
{
	if (!self.has_agent || self.agent_command.len == 0) return false;
	return ai_command_available(self.agent_command);
}

<* Validates the resolved ACP agent id and command; require_available also checks PATH presence. *>
fn bool AiRuntimeConfig.validate_agent(&self, bool require_available, AiError* out_error)
{
	if (!self.enabled)
	{
		return ai_runtime_config_error(self.allocator, out_error, AiErrorKind.CONFIG, "AI is disabled");
	}
	if (!self.has_agent)
	{
		if (self.agent_id.len == 0)
		{
			return ai_runtime_config_error(self.allocator, out_error, AiErrorKind.CONFIG, "AI agent is not configured");
		}
		bool failed = false;
		@pool()
		{
			failed = ai_runtime_config_error(
				self.allocator,
				out_error,
				AiErrorKind.CONFIG,
				string::format(tmem, "unknown AI agent: %s", self.agent_id)
			);
		};
		return failed;
	}
	if (self.agent_command.len == 0)
	{
		return ai_runtime_config_error(
			self.allocator,
			out_error,
			AiErrorKind.CONFIG,
			"ACP agent command is not configured"
		);
	}
	if (require_available && !ai_command_available(self.agent_command))
	{
		bool failed = false;
		@pool()
		{
			failed = ai_runtime_config_error(
				self.allocator,
				out_error,
				AiErrorKind.CONFIG,
				string::format(tmem, "ACP agent command not found: %s", self.agent_command)
			);
		};
		return failed;
	}
	return true;
}

<*
 Looks up an environment variable at call time and copies its value into allocator. Only valid environment variable
 names are accepted; missing or empty values return false.
*>
fn bool ai_secret_lookup(Allocator allocator, String env_name, String* out_secret)
{
	*out_secret = "";
	if (!settings::env_var_name_valid(env_name)) return false;
	bool found = false;
	@pool()
	{
		String? value = env::get_var(tmem, env_name);
		if (try text = value)
		{
			if (text.len > 0)
			{
				*out_secret = text.copy(allocator);
				found = true;
			}
		}
	};
	return found;
}

<* Resolves the runtime secret at call time into an owned string; never logs or stores the value. *>
fn bool AiRuntimeConfig.resolve_secret(&self, Allocator allocator, String* out_secret, AiError* out_error)
{
	*out_secret = "";
	if (self.secret_env.len == 0)
	{
		if (self.provider_requires_secret)
		{
			return ai_runtime_config_error(
				self.allocator,
				out_error,
				AiErrorKind.CONFIG,
				"AI provider requires a secret environment variable name"
			);
		}
		return true;
	}
	if (!settings::env_var_name_valid(self.secret_env))
	{
		return ai_runtime_config_error(
			self.allocator,
			out_error,
			AiErrorKind.CONFIG,
			"AI secret_env must be an environment variable name, not a secret value"
		);
	}
	if (ai_secret_lookup(allocator, self.secret_env, out_secret)) return true;
	if (self.provider_requires_secret)
	{
		bool failed = false;
		@pool()
		{
			failed = ai_runtime_config_error(
				self.allocator,
				out_error,
				AiErrorKind.CONFIG,
				string::format(tmem, "missing AI credential environment variable: %s", self.secret_env)
			);
		};
		return failed;
	}
	return true;
}

<* Returns true when a curl executable is available on PATH for model HTTP transport. *>
fn bool ai_curl_available()
{
	bool found = false;
	@pool()
	{
		String resolved = "";
		found = ai_find_executable(tmem, "curl", &resolved);
		if (resolved.len > 0) resolved.free(tmem);
	};
	return found;
}