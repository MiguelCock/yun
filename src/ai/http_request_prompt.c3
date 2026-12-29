module yun::ai;

import std::core::dstring;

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