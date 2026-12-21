module yun::ai;

import std::collections::list;
import std::collections::object;
import std::core::dstring;
import std::encoding::json;
import std::os::env;

struct AiProviderRequestInput
{
	AiRegistry* registry;
	String provider_id;
	String model_id;
	String endpoint;
	String secret_env;
	AiMessage[] messages;
	AiContextItem[] context;
	AiCapability capability;
	uint max_output_tokens;
	long timeout_ms;
}

fn void ai_provider_error(Allocator allocator, AiError* out_error, AiErrorKind kind, bool retryable, String message)
{
	out_error.set(allocator, kind, 0, retryable, message);
}

fn String ai_provider_trim_trailing_slashes(String text)
{
	usz end = text.len;
	while (end > 0 && text[end - 1] == '/') end--;
	return text[0:end];
}

fn bool ai_provider_context_range(AiContextItem* item, uint* out_start, uint* out_end)
{
	if (item.start_line == 0 && item.end_line == 0) return false;
	*out_start = item.start_line;
	*out_end = item.end_line;
	return true;
}

fn void ai_provider_append_context_item(DString* out, AiContextItem* item)
{
	if (item.kind == AiContextKind.FILE)
	{
		out.append_string("File: ");
		out.append_string(item.path);
		uint start_line;
		uint end_line;
		if (ai_provider_context_range(item, &start_line, &end_line))
		{
			if (end_line > 0)
			{
				out.append_string(string::format(tmem, " (lines %d-%d)", (long)start_line, (long)end_line));
			}
			else
			{
				out.append_string(string::format(tmem, " (line %d)", (long)start_line));
			}
		}
	}
	else if (item.kind == AiContextKind.SELECTION)
	{
		out.append_string("Selection: ");
		out.append_string(item.path);
		uint start_line;
		uint end_line;
		if (ai_provider_context_range(item, &start_line, &end_line))
		{
			if (end_line > 0)
			{
				out.append_string(string::format(tmem, " (lines %d-%d)", (long)start_line, (long)end_line));
			}
			else
			{
				out.append_string(string::format(tmem, " (line %d)", (long)start_line));
			}
		}
	}
	else if (item.kind == AiContextKind.DIAGNOSTICS)
	{
		out.append_string("Diagnostics:");
	}
	else if (item.kind == AiContextKind.OPEN_FILE)
	{
		out.append_string("Open file: ");
		out.append_string(item.path);
	}
	else
	{
		out.append_string("Symbol: ");
		out.append_string(item.path);
		uint start_line;
		uint end_line;
		if (ai_provider_context_range(item, &start_line, &end_line))
		{
			if (end_line > 0)
			{
				out.append_string(string::format(tmem, " (lines %d-%d)", (long)start_line, (long)end_line));
			}
			else
			{
				out.append_string(string::format(tmem, " (line %d)", (long)start_line));
			}
		}
	}
	if (item.content.len > 0)
	{
		out.append_char('\n');
		out.append_string(item.content);
	}
}

fn String ai_provider_context_text(Allocator allocator, AiContextItem[] context)
{
	if (context.len == 0) return "";
	DString out;
	out.init(allocator);
	bool has_any = false;
	for (usz i = 0; i < context.len; i++)
	{
		AiContextItem* item = &context[i];
		if (item.path.len == 0 && item.content.len == 0) continue;
		if (has_any) out.append_string("\n\n");
		ai_provider_append_context_item(&out, item);
		has_any = true;
	}
	if (!has_any)
	{
		out.free();
		return "";
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn void ai_provider_append_prompt_section(DString* out, String text)
{
	if (text.len == 0) return;
	if (out.len() > 0) out.append_string("\n\n");
	out.append_string(text);
}

fn String ai_provider_system_text(Allocator allocator, AiMessage[] messages, AiContextItem[] context)
{
	DString out;
	out.init(allocator);
	bool has_any = false;
	for (usz i = 0; i < messages.len; i++)
	{
		if (messages[i].role != AiRole.SYSTEM) continue;
		if (messages[i].content.len == 0) continue;
		ai_provider_append_prompt_section(&out, messages[i].content);
		has_any = true;
	}
	if (context.len > 0)
	{
		String context_text = ai_provider_context_text(allocator, context);
		if (context_text.len > 0)
		{
			ai_provider_append_prompt_section(&out, context_text);
			has_any = true;
		}
		if (context_text.len > 0) context_text.free(allocator);
	}
	if (!has_any)
	{
		out.free();
		return "";
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn bool ai_provider_has_conversation_messages(AiMessage[] messages)
{
	for (usz i = 0; i < messages.len; i++)
	{
		if (messages[i].role != AiRole.SYSTEM) return true;
	}
	return false;
}

fn String ai_url_encode_segment(Allocator allocator, String text)
{
	DString out;
	out.init(allocator);
	const char[] HEX = "0123456789ABCDEF";
	for (usz i = 0; i < text.len; i++)
	{
		int c      = ((int)text[i]) & 0xFF;
		bool plain = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '-' || c == '_'
			|| c == '.'
			|| c == '~';
		if (plain)
		{
			out.append_char((char)c);
		}
		else
		{
			out.append_char('%');
			out.append_char(HEX[(c >> 4) & 0x0F]);
			out.append_char(HEX[c & 0x0F]);
		}
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn bool ai_provider_build_url(
	Allocator allocator,
	AiProviderInfo* provider,
	String model_id,
	String endpoint_override,
	String* out_url
)
{
	String base = endpoint_override.len > 0 ? endpoint_override : provider.default_endpoint;
	base = ai_provider_trim_trailing_slashes(base);
	if (!ai_http_valid_url(base))
	{
		return false;
	}
	if (provider.kind == AiProviderKind.ANTHROPIC)
	{
		if (base.ends_with("/v1/messages"))
		{
			*out_url = base.copy(allocator);
		}
		else if (base.ends_with("/v1"))
		{
			*out_url = string::format(allocator, "%s/messages", base);
		}
		else
		{
			*out_url = string::format(allocator, "%s/v1/messages", base);
		}
	}
	else if (provider.kind == AiProviderKind.OPENAI || provider.kind == AiProviderKind.OPENAI_COMPATIBLE)
	{
		if (base.ends_with("/chat/completions"))
		{
			*out_url = base.copy(allocator);
		}
		else if (base.ends_with("/v1"))
		{
			*out_url = string::format(allocator, "%s/chat/completions", base);
		}
		else
		{
			*out_url = string::format(allocator, "%s/v1/chat/completions", base);
		}
	}
	else
	{
		if (base.contains(":streamGenerateContent"))
		{
			if (base.ends_with(":streamGenerateContent"))
			{
				*out_url = string::format(allocator, "%s?alt=sse", base);
			}
			else if (base.contains("alt=sse"))
			{
				*out_url = base.copy(allocator);
			}
			else if (base.contains("?"))
			{
				*out_url = string::format(allocator, "%s&alt=sse", base);
			}
			else
			{
				*out_url = string::format(allocator, "%s?alt=sse", base);
			}
		}
		else
		{
			String model = model_id;
			if (model.starts_with("models/")) model = model[7:model.len - 7];
			String encoded = ai_url_encode_segment(allocator, model);
			if (base.ends_with("/v1beta") || base.ends_with("/v1"))
			{
				*out_url = string::format(allocator, "%s/models/%s:streamGenerateContent?alt=sse", base, encoded);
			}
			else if (base.ends_with("/models"))
			{
				*out_url = string::format(allocator, "%s/%s:streamGenerateContent?alt=sse", base, encoded);
			}
			else
			{
				*out_url = string::format(
					allocator,
					"%s/v1beta/models/%s:streamGenerateContent?alt=sse",
					base,
					encoded
				);
			}
			encoded.free(allocator);
		}
	}
	if (!ai_http_valid_url(*out_url))
	{
		(*out_url).free(allocator);
		*out_url = "";
		return false;
	}
	return true;
}

fn Object* ai_provider_parts_text_object(Allocator allocator, String text)
{
	Object* root  = object::new_obj(allocator);
	Object* parts = object::new_array(allocator);
	Object* part  = object::new_obj(allocator);
	part.set("text", text);
	parts.push(part);
	root.set("parts", parts);
	return root;
}

fn bool ai_provider_build_anthropic_body(
	Allocator allocator,
	String model_id,
	String system_text,
	AiMessage[] messages,
	uint max_tokens,
	String* out_body
)
{
	Object* root = object::new_obj(allocator);
	root.set("model", model_id);
	root.set("max_tokens", (long)max_tokens);
	root.set("stream", true);
	if (system_text.len > 0) root.set("system", system_text);
	Object* array = object::new_array(allocator);
	for (usz i = 0; i < messages.len; i++)
	{
		if (messages[i].role == AiRole.SYSTEM) continue;
		Object* item = object::new_obj(allocator);
		String role  = messages[i].role == AiRole.ASSISTANT ? "assistant" : "user";
		item.set("role", role);
		item.set("content", messages[i].content);
		array.push(item);
	}
	root.set("messages", array);
	*out_body = json::marshal(allocator, root, JsonIndent.NONE);
	return true;
}

fn bool ai_provider_build_openai_body(
	Allocator allocator,
	String model_id,
	String system_text,
	AiMessage[] messages,
	uint max_tokens,
	String* out_body
)
{
	Object* root = object::new_obj(allocator);
	root.set("model", model_id);
	root.set("stream", true);
	Object* stream_options = object::new_obj(allocator);
	stream_options.set("include_usage", true);
	root.set("stream_options", stream_options);
	if (max_tokens > 0) root.set("max_tokens", (long)max_tokens);
	Object* array = object::new_array(allocator);
	if (system_text.len > 0)
	{
		Object* system = object::new_obj(allocator);
		system.set("role", "system");
		system.set("content", system_text);
		array.push(system);
	}
	for (usz i = 0; i < messages.len; i++)
	{
		if (messages[i].role == AiRole.SYSTEM) continue;
		Object* item = object::new_obj(allocator);
		String role  = messages[i].role == AiRole.ASSISTANT ? "assistant" : "user";
		item.set("role", role);
		item.set("content", messages[i].content);
		if (messages[i].name.len > 0) item.set("name", messages[i].name);
		array.push(item);
	}
	root.set("messages", array);
	*out_body = json::marshal(allocator, root, JsonIndent.NONE);
	return true;
}

fn bool ai_provider_build_gemini_body(
	Allocator allocator,
	String system_text,
	AiMessage[] messages,
	uint max_tokens,
	String* out_body
)
{
	Object* root     = object::new_obj(allocator);
	Object* contents = object::new_array(allocator);
	for (usz i = 0; i < messages.len; i++)
	{
		if (messages[i].role == AiRole.SYSTEM) continue;
		Object* item = object::new_obj(allocator);
		String role  = messages[i].role == AiRole.ASSISTANT ? "model" : "user";
		item.set("role", role);
		Object* parts = object::new_array(allocator);
		Object* part  = object::new_obj(allocator);
		part.set("text", messages[i].content);
		parts.push(part);
		item.set("parts", parts);
		contents.push(item);
	}
	root.set("contents", contents);
	if (system_text.len > 0)
	{
		root.set("systemInstruction", ai_provider_parts_text_object(allocator, system_text));
	}
	if (max_tokens > 0)
	{
		Object* config = object::new_obj(allocator);
		config.set("maxOutputTokens", (long)max_tokens);
		root.set("generationConfig", config);
	}
	*out_body = json::marshal(allocator, root, JsonIndent.NONE);
	return true;
}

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