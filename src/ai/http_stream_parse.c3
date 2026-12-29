module yun::ai;

import std::collections::list;
import std::collections::object;
import std::encoding::json;

fn String ai_gemini_stop_reason(String reason)
{
	if (ai_ci_equals(reason, "stop")) return "stop";
	if (ai_ci_equals(reason, "max_tokens")) return "max_tokens";
	if (ai_ci_equals(reason, "safety")) return "safety";
	if (ai_ci_equals(reason, "recitation")) return "recitation";
	if (ai_ci_equals(reason, "blocklist")) return "blocklist";
	if (ai_ci_equals(reason, "prohibited_content")) return "prohibited_content";
	if (ai_ci_equals(reason, "spii")) return "spii";
	if (ai_ci_equals(reason, "other")) return "other";
	return reason;
}

fn bool ai_stream_handle_provider_error(AiProviderStreamState* state, Object* root, List{AiEvent}* out)
{
	AiError error = { };
	if (!ai_provider_stream_error(state.allocator, state.kind, "", root, &error))
	{
		return false;
	}
	ai_stream_push_error_event(state, out, &error);
	return true;
}

fn void ai_stream_parse_anthropic(AiProviderStreamState* state, String event_name, Object* root, List{AiEvent}* out)
{
	if (root.has_key("error") && !root.is_null())
	{
		if (ai_stream_handle_provider_error(state, root, out)) return;
	}
	String event_type = event_name;
	String value;
	if (acp_obj_string(root, "type", &value) && value.len > 0) event_type = value;
	if (event_type.compare_to("error") == 0)
	{
		if (!ai_stream_handle_provider_error(state, root, out))
		{
			ai_stream_push_error(state, out, AiErrorKind.RPC, 0, true, "Anthropic stream reported an error");
		}
		return;
	}
	if (event_type.compare_to("message_start") == 0)
	{
		Object* message = acp_obj_map(root, "message");
		Object* usage   = message ? acp_obj_map(message, "usage") : null;
		if (usage)
		{
			long parsed;
			if (acp_obj_long(usage, "input_tokens", &parsed)) state.input_tokens = (ulong)parsed;
			if (acp_obj_long(usage, "output_tokens", &parsed)) state.output_tokens = (ulong)parsed;
			if (usage.has_key("input_tokens") || usage.has_key("output_tokens"))
			{
				state.has_usage = true;
			}
			state.total_tokens = state.input_tokens + state.output_tokens;
			(void)ai_stream_parse_cost(state, usage);
		}
		if (ai_stream_parse_cost(state, root)) state.has_usage = true;
		return;
	}
	if (event_type.compare_to("content_block_delta") == 0)
	{
		Object* delta = acp_obj_map(root, "delta");
		if (!delta) return;
		String delta_type;
		if (!acp_obj_string(delta, "type", &delta_type)) return;
		String text;
		if (delta_type.compare_to("text_delta") == 0)
		{
			if (acp_obj_string(delta, "text", &text))
			{
				ai_stream_push_text(state, out, AiEventKind.TEXT_DELTA, text);
			}
		}
		else if (delta_type.compare_to("thinking_delta") == 0)
		{
			if (!acp_obj_string(delta, "thinking", &text))
			{
				(void)acp_obj_string(delta, "text", &text);
			}
			ai_stream_push_text(state, out, AiEventKind.THOUGHT_DELTA, text);
		}
		return;
	}
	if (event_type.compare_to("message_delta") == 0)
	{
		Object* delta = acp_obj_map(root, "delta");
		if (delta)
		{
			String reason;
			if (acp_obj_string(delta, "stop_reason", &reason) && reason.len > 0)
			{
				ai_stream_set_stop_reason(state, reason);
			}
		}
		Object* usage = acp_obj_map(root, "usage");
		if (usage)
		{
			long parsed;
			if (acp_obj_long(usage, "input_tokens", &parsed)) state.input_tokens = (ulong)parsed;
			if (acp_obj_long(usage, "output_tokens", &parsed)) state.output_tokens = (ulong)parsed;
			if (usage.has_key("input_tokens") || usage.has_key("output_tokens"))
			{
				state.has_usage = true;
			}
			state.total_tokens = state.input_tokens + state.output_tokens;
			(void)ai_stream_parse_cost(state, usage);
		}
		if (ai_stream_parse_cost(state, root)) state.has_usage = true;
		ai_stream_emit_usage(state, out);
		return;
	}
	if (event_type.compare_to("message_stop") == 0)
	{
		ai_stream_emit_done(state, "end_turn", out);
		return;
	}
}

fn void ai_stream_parse_openai(AiProviderStreamState* state, Object* root, List{AiEvent}* out)
{
	if (root.has_key("error") && !root.is_null())
	{
		if (ai_stream_handle_provider_error(state, root, out)) return;
	}
	Object* choices = acp_obj_array(root, "choices");
	if (choices)
	{
		for (sz i = 0; i < choices.get_len(); i++)
		{
			Object* choice = choices.get_at(i);
			if (!choice.is_map() || choice.is_null()) continue;
			Object* delta = acp_obj_map(choice, "delta");
			if (delta)
			{
				String content;
				if (acp_obj_string(delta, "content", &content) && content.len > 0)
				{
					ai_stream_push_text(state, out, AiEventKind.TEXT_DELTA, content);
				}
				String reasoning;
				if (acp_obj_string(delta, "reasoning_content", &reasoning) && reasoning.len > 0)
				{
					ai_stream_push_text(state, out, AiEventKind.THOUGHT_DELTA, reasoning);
				}
				else if (acp_obj_string(delta, "reasoning", &reasoning) && reasoning.len > 0)
				{
					ai_stream_push_text(state, out, AiEventKind.THOUGHT_DELTA, reasoning);
				}
			}
			String finish_reason;
			if (acp_obj_string(choice, "finish_reason", &finish_reason) && finish_reason.len > 0)
			{
				ai_stream_set_stop_reason(state, finish_reason);
			}
		}
	}
	Object* usage    = acp_obj_map(root, "usage");
	bool found_usage = false;
	bool found_cost  = false;
	if (usage && usage.len() > 0)
	{
		long parsed;
		if (acp_obj_long(usage, "prompt_tokens", &parsed))
		{
			state.input_tokens = (ulong)parsed;
			found_usage = true;
		}
		if (acp_obj_long(usage, "completion_tokens", &parsed))
		{
			state.output_tokens = (ulong)parsed;
			found_usage = true;
		}
		if (acp_obj_long(usage, "total_tokens", &parsed))
		{
			state.total_tokens = (ulong)parsed;
			found_usage = true;
		}
		if (found_usage)
		{
			state.has_usage = true;
			if (state.total_tokens == 0)
			{
				state.total_tokens = state.input_tokens + state.output_tokens;
			}
		}
		if (ai_stream_parse_cost(state, usage)) found_cost = true;
	}
	if (ai_stream_parse_cost(state, root)) found_cost = true;
	if (found_usage || found_cost) ai_stream_emit_usage(state, out);
}

fn void ai_stream_parse_gemini(AiProviderStreamState* state, Object* root, List{AiEvent}* out)
{
	if (root.has_key("error") && !root.is_null())
	{
		if (ai_stream_handle_provider_error(state, root, out)) return;
	}
	bool finished      = false;
	Object* candidates = acp_obj_array(root, "candidates");
	if (candidates)
	{
		for (sz i = 0; i < candidates.get_len(); i++)
		{
			Object* candidate = candidates.get_at(i);
			if (!candidate.is_map() || candidate.is_null()) continue;
			Object* content = acp_obj_map(candidate, "content");
			if (content)
			{
				Object* parts = acp_obj_array(content, "parts");
				if (parts)
				{
					for (sz p = 0; p < parts.get_len(); p++)
					{
						Object* part = parts.get_at(p);
						if (!part.is_map() || part.is_null()) continue;
						String text;
						if (!acp_obj_string(part, "text", &text) || text.len == 0) continue;
						bool thought = false;
						acp_obj_bool(part, "thought", &thought);
						ai_stream_push_text(
							state,
							out,
							thought ? AiEventKind.THOUGHT_DELTA : AiEventKind.TEXT_DELTA,
							text
						);
					}
				}
			}
			String finish_reason;
			if (acp_obj_string(candidate, "finishReason", &finish_reason) && finish_reason.len > 0)
			{
				ai_stream_set_stop_reason(state, ai_gemini_stop_reason(finish_reason));
				finished = true;
			}
		}
	}
	Object* usage    = acp_obj_map(root, "usageMetadata");
	bool found_usage = false;
	bool found_cost  = false;
	if (usage)
	{
		long parsed;
		if (acp_obj_long(usage, "promptTokenCount", &parsed))
		{
			state.input_tokens = (ulong)parsed;
			found_usage = true;
		}
		if (acp_obj_long(usage, "candidatesTokenCount", &parsed))
		{
			state.output_tokens = (ulong)parsed;
			found_usage = true;
		}
		if (acp_obj_long(usage, "totalTokenCount", &parsed))
		{
			state.total_tokens = (ulong)parsed;
			found_usage = true;
		}
		if (found_usage)
		{
			state.has_usage = true;
			if (state.total_tokens == 0)
			{
				state.total_tokens = state.input_tokens + state.output_tokens;
			}
		}
		if (ai_stream_parse_cost(state, usage)) found_cost = true;
	}
	if (ai_stream_parse_cost(state, root)) found_cost = true;
	if (found_usage || found_cost) ai_stream_emit_usage(state, out);
	if (finished)
	{
		ai_stream_emit_done(state, "stop", out);
	}
}

fn void ai_provider_stream_parse(AiProviderStreamState* state, String event_name, String data, List{AiEvent}* out)
{
	if (state.done || data.len == 0) return;
	if (state.kind == AiProviderKind.OPENAI || state.kind == AiProviderKind.OPENAI_COMPATIBLE)
	{
		String trimmed = data.trim();
		if (trimmed.compare_to("[DONE]") == 0)
		{
			state.saw_event = true;
			ai_stream_emit_done(state, "stop", out);
			return;
		}
	}
	if (!ai_http_valid_utf8(data))
	{
		state.saw_event = true;
		ai_stream_push_error(state, out, AiErrorKind.PROTOCOL, 0, false, "malformed model stream data (invalid UTF-8)");
		return;
	}
	state.saw_event = true;
	@pool()
	{
		Object*? parsed = json::parse(tmem, data, JsonFlavor.JSON);
		if (catch err = parsed)
		{
			ai_stream_push_error(state, out, AiErrorKind.PROTOCOL, 0, false, "malformed model stream JSON");
			return;
		}
		Object* root = parsed;
		if (!root.is_map() || root.is_null())
		{
			ai_stream_push_error(state, out, AiErrorKind.PROTOCOL, 0, false, "malformed model stream JSON object");
			return;
		}
		if (state.kind == AiProviderKind.ANTHROPIC)
		{
			ai_stream_parse_anthropic(state, event_name, root, out);
		}
		else if (state.kind == AiProviderKind.OPENAI || state.kind == AiProviderKind.OPENAI_COMPATIBLE)
		{
			ai_stream_parse_openai(state, root, out);
		}
		else
		{
			ai_stream_parse_gemini(state, root, out);
		}
	};
}

fn void ai_provider_stream_finish(AiProviderStreamState* state, List{AiEvent}* out)
{
	if (state.done) return;
	if (state.kind == AiProviderKind.ANTHROPIC || state.kind == AiProviderKind.GEMINI)
	{
		if (state.stop_reason.len > 0)
		{
			ai_stream_emit_done(state, state.kind == AiProviderKind.ANTHROPIC ? "end_turn" : "stop", out);
			return;
		}
	}
	else if (state.kind == AiProviderKind.OPENAI || state.kind == AiProviderKind.OPENAI_COMPATIBLE)
	{
		if (state.stop_reason.len > 0)
		{
			ai_stream_emit_done(state, "stop", out);
			return;
		}
	}
	if (!state.saw_event)
	{
		ai_stream_push_error(state, out, AiErrorKind.PROTOCOL, 0, false, "empty model response stream");
	}
	else
	{
		ai_stream_push_error(
			state,
			out,
			AiErrorKind.PROTOCOL,
			0,
			true,
			"model response stream ended before completion"
		);
	}
}