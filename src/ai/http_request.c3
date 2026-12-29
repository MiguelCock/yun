module yun::ai;

import std::os::env;

fn bool ai_provider_build_request(
	Allocator allocator,
	AiRegistry* registry,
	AiProviderRequestInput* input,
	AiHttpRequest* out_request,
	String* out_secret,
	AiProviderKind* out_kind,
	AiError* out_error
)
{
	out_request.init(allocator);
	*out_secret = "";
	if (!registry)
	{
		ai_provider_error(allocator, out_error, AiErrorKind.CONFIG, false, "AI provider registry is missing");
		return false;
	}
	if (input.provider_id.len == 0)
	{
		ai_provider_error(allocator, out_error, AiErrorKind.CONFIG, false, "AI provider id is empty");
		return false;
	}
	AiProviderInfo* provider = registry.find_provider(input.provider_id);
	if (!provider)
	{
		ai_provider_error(
			allocator,
			out_error,
			AiErrorKind.CONFIG,
			false,
			string::format(tmem, "unknown AI provider: %s", input.provider_id)
		);
		return false;
	}
	if (input.model_id.len == 0)
	{
		ai_provider_error(allocator, out_error, AiErrorKind.CONFIG, false, "AI model id is empty");
		return false;
	}
	if (!provider.capabilities.has(input.capability) || !provider.capabilities.has(AiCapability.STREAMING))
	{
		ai_provider_error(
			allocator,
			out_error,
			AiErrorKind.UNSUPPORTED,
			false,
			"AI provider does not support the requested capability"
		);
		return false;
	}
	AiModelInfo* model = registry.find_model(input.provider_id, input.model_id);
	if (model)
	{
		if (!model.capabilities.has(input.capability) || !model.capabilities.has(AiCapability.STREAMING))
		{
			ai_provider_error(
				allocator,
				out_error,
				AiErrorKind.UNSUPPORTED,
				false,
				"AI model does not support the requested capability"
			);
			return false;
		}
	}
	if (!ai_provider_has_conversation_messages(input.messages))
	{
		ai_provider_error(
			allocator,
			out_error,
			AiErrorKind.CONFIG,
			false,
			"AI request needs at least one user or assistant message"
		);
		return false;
	}
	String url = "";
	if (!ai_provider_build_url(allocator, provider, input.model_id, input.endpoint, &url))
	{
		ai_provider_error(
			allocator,
			out_error,
			AiErrorKind.CONFIG,
			false,
			"invalid AI provider endpoint (expected http:// or https:// URL without control characters)"
		);
		return false;
	}

	String env_name = input.secret_env.len > 0 ? input.secret_env : provider.secret_env;
	String secret   = "";
	if (env_name.len > 0)
	{
		@pool()
		{
			String? value = env::get_var(tmem, env_name);
			if (try text = value)
			{
				if (text.len > 0) secret = text.copy(allocator);
			}
		};
	}
	if (provider.requires_secret && secret.len == 0)
	{
		url.free(allocator);
		if (secret.len > 0) secret.free(allocator);
		if (env_name.len == 0)
		{
			ai_provider_error(
				allocator,
				out_error,
				AiErrorKind.CONFIG,
				false,
				"AI provider requires a secret environment variable name"
			);
		}
		else
		{
			ai_provider_error(
				allocator,
				out_error,
				AiErrorKind.CONFIG,
				false,
				string::format(tmem, "missing AI credential environment variable: %s", env_name)
			);
		}
		return false;
	}

	uint max_tokens = input.max_output_tokens;
	if (max_tokens == 0 && model && model.max_output_tokens > 0) max_tokens = model.max_output_tokens;
	if (max_tokens == 0 && provider.kind == AiProviderKind.ANTHROPIC)
	{
		max_tokens = (uint)AI_HTTP_DEFAULT_MAX_OUTPUT_TOKENS;
	}

	String system_text = ai_provider_system_text(allocator, input.messages, input.context);
	String body        = "";
	@pool()
	{
		bool ok = false;
		if (provider.kind == AiProviderKind.ANTHROPIC)
		{
			ok = ai_provider_build_anthropic_body(tmem, input.model_id, system_text, input.messages, max_tokens, &body);
		}
		else if (provider.kind == AiProviderKind.OPENAI || provider.kind == AiProviderKind.OPENAI_COMPATIBLE)
		{
			ok = ai_provider_build_openai_body(tmem, input.model_id, system_text, input.messages, max_tokens, &body);
		}
		else
		{
			ok = ai_provider_build_gemini_body(tmem, system_text, input.messages, max_tokens, &body);
		}
		if (ok && body.len > 0)
		{
			out_request.body = body.copy(allocator);
		}
		else
		{
			ok = false;
		}
		if (ok) out_request.method = "POST".copy(allocator);
		if (ok) out_request.url = url.copy(allocator);
		if (!ok && out_request.body.len > 0)
		{
			out_request.body.free(allocator);
			out_request.body = "";
		}
	};
	url.free(allocator);
	if (system_text.len > 0) system_text.free(allocator);
	if (out_request.url.len == 0)
	{
		out_request.destroy(allocator);
		out_request.init(allocator);
		if (secret.len > 0) secret.free(allocator);
		ai_provider_error(allocator, out_error, AiErrorKind.INTERNAL, false, "failed to build AI request body");
		return false;
	}
	out_request.timeout_ms = input.timeout_ms > 0 ? input.timeout_ms : AI_DEFAULT_REQUEST_TIMEOUT_MS;
	out_request.add_header(allocator, "Content-Type", "application/json");
	out_request.add_header(allocator, "Accept", "text/event-stream");
	if (provider.kind == AiProviderKind.ANTHROPIC)
	{
		out_request.add_header(allocator, "anthropic-version", "2023-06-01");
		if (secret.len > 0) out_request.add_header(allocator, "x-api-key", secret);
	}
	else if (provider.kind == AiProviderKind.OPENAI || provider.kind == AiProviderKind.OPENAI_COMPATIBLE)
	{
		if (secret.len > 0)
		{
			String header_value = string::format(tmem, "Bearer %s", secret);
			out_request.add_header(allocator, "Authorization", header_value);
		}
	}
	else
	{
		if (secret.len > 0) out_request.add_header(allocator, "x-goog-api-key", secret);
	}
	*out_secret = secret;
	*out_kind = provider.kind;
	return true;
}