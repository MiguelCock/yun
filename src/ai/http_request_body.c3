module yun::ai;

import std::collections::object;
import std::core::dstring;
import std::encoding::json;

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