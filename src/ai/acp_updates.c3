module yun::ai;

import std::collections::object;
import std::core::dstring;

enum AcpUpdateStatus : int
{
	OK,
	IGNORED,
	MALFORMED,
}

struct AcpToolRawMetadata
{
	String title;
	String kind;
	String path;
	String command;
}

fn void acp_tool_raw_clear(AcpToolRawMetadata* raw, Allocator allocator)
{
	ai_str_clear(&raw.title, allocator);
	ai_str_clear(&raw.kind, allocator);
	ai_str_clear(&raw.path, allocator);
	ai_str_clear(&raw.command, allocator);
}

fn String acp_tool_raw_take(Allocator allocator, String value, usz* remaining)
{
	if (value.len == 0 || *remaining == 0) return "";
	usz keep = value.len;
	if (keep > *remaining) keep = ai_utf8_prefix_len_safe(value, *remaining);
	if (keep == 0) return "";
	*remaining -= keep;
	return ai_str_copy(allocator, value[0:keep]);
}

fn void acp_parse_tool_raw_metadata(Allocator allocator, Object* params, AcpToolRawMetadata* out)
{
	*out = (AcpToolRawMetadata) { };
	if (!params || !params.is_map() || params.is_null()) return;
	Object* update = acp_obj_map(params, "update");
	if (!update) return;
	String variant = "";
	if (!acp_obj_string(update, "sessionUpdate", &variant)) return;
	if (variant.compare_to("tool_call") != 0 && variant.compare_to("tool_call_update") != 0) return;
	usz remaining = AI_TOOL_CACHE_RAW_BYTES;
	String value  = "";
	if (acp_obj_string(update, "title", &value) && value.len > 0)
	{
		out.title = acp_tool_raw_take(allocator, value, &remaining);
	}
	if (acp_obj_string(update, "kind", &value) && value.len > 0)
	{
		out.kind = acp_tool_raw_take(allocator, value, &remaining);
	}
	Object* locations = acp_obj_array(update, "locations");
	if (locations && locations.get_len() > 0)
	{
		Object* location = locations.get_at(0);
		if (location.is_map() && !location.is_null() && acp_obj_string(location, "path", &value) && value.len > 0)
		{
			out.path = acp_tool_raw_take(allocator, value, &remaining);
		}
	}
	Object*? raw_opt = update.get("rawInput");
	if (try raw = raw_opt)
	{
		if (out.path.len == 0)
		{
			String path = acp_raw_input_path(allocator, raw);
			if (path.len > 0) out.path = acp_tool_raw_take(allocator, path, &remaining);
			ai_str_clear(&path, allocator);
		}
		String command = acp_raw_input_command(allocator, raw);
		if (command.len > 0) out.command = acp_tool_raw_take(allocator, command, &remaining);
		ai_str_clear(&command, allocator);
	}
	if (out.path.len == 0)
	{
		Object* content = acp_obj_array(update, "content");
		if (content)
		{
			sz count = content.get_len();
			if (count > 64) count = 64;
			for (sz i = 0; i < count; i++)
			{
				Object* item = content.get_at(i);
				if (!item.is_map() || item.is_null()) continue;
				String type = "";
				if (!acp_obj_string(item, "type", &type) || type.compare_to("diff") != 0) continue;
				if (acp_obj_string(item, "path", &value) && value.len > 0)
				{
					out.path = acp_tool_raw_take(allocator, value, &remaining);
					if (out.path.len > 0) break;
				}
			}
		}
	}
}

fn AcpUpdateStatus acp_parse_text_chunk(Allocator allocator, Object* update, AiEvent* event)
{
	Object* content = acp_obj_map(update, "content");
	if (!content) return AcpUpdateStatus.MALFORMED;
	String type = "";
	if (!acp_obj_string(content, "type", &type) || type.len == 0) return AcpUpdateStatus.MALFORMED;
	if (type.compare_to("text") != 0) return AcpUpdateStatus.IGNORED;
	String text = "";
	if (!acp_obj_string(content, "text", &text)) return AcpUpdateStatus.MALFORMED;
	ai_redact_set(&event.text, allocator, text);
	return AcpUpdateStatus.OK;
}

fn AcpUpdateStatus acp_parse_tool_call_update(Allocator allocator, Object* update, AiEvent* event)
{
	String value = "";
	if (!acp_obj_string(update, "toolCallId", &value) || value.len == 0) return AcpUpdateStatus.MALFORMED;
	ai_str_set(&event.tool_call_id, allocator, value);
	if (acp_obj_string(update, "title", &value)) ai_redact_set(&event.tool_title, allocator, value);
	if (acp_obj_string(update, "kind", &value)) ai_redact_set(&event.tool_kind, allocator, value);
	if (acp_obj_string(update, "status", &value)) ai_redact_set(&event.tool_status, allocator, value);

	Object* locations = acp_obj_array(update, "locations");
	if (locations && locations.get_len() > 0)
	{
		Object* location = locations.get_at(0);
		if (location.is_map() && !location.is_null())
		{
			if (acp_obj_string(location, "path", &value) && value.len > 0)
			{
				ai_redact_set(&event.path, allocator, value);
			}
		}
	}

	Object*? raw_opt = update.get("rawInput");
	if (try raw = raw_opt)
	{
		String command = acp_raw_input_command(allocator, raw);
		if (command.len > 0)
		{
			ai_redact_set(&event.command, allocator, command);
			command.free(allocator);
		}
		if (event.path.len == 0)
		{
			String path = acp_raw_input_path(allocator, raw);
			if (path.len > 0)
			{
				ai_redact_set(&event.path, allocator, path);
				path.free(allocator);
			}
		}
	}

	Object* content = acp_obj_array(update, "content");
	if (content)
	{
		sz count = content.get_len();
		if (count > 64) count = 64;
		DString text_out;
		text_out.init(allocator, 64);
		for (sz i = 0; i < count; i++)
		{
			Object* item = content.get_at(i);
			if (!item.is_map() || item.is_null()) continue;
			String type = "";
			if (!acp_obj_string(item, "type", &type)) continue;
			if (type.compare_to("diff") == 0)
			{
				String diff_path = "";
				bool has_path    = acp_obj_string(item, "path", &diff_path) && diff_path.len > 0;
				if (has_path && event.path.len == 0) ai_redact_set(&event.path, allocator, diff_path);
				if (!event.has_diff)
				{
					event.has_diff = true;
					if (has_path) ai_redact_set(&event.diff_path, allocator, diff_path);
					if (acp_obj_string(item, "oldText", &value)) ai_redact_set(&event.diff_old_text, allocator, value);
					if (acp_obj_string(item, "newText", &value)) ai_redact_set(&event.diff_new_text, allocator, value);
				}
				continue;
			}
			if (type.compare_to("content") != 0) continue;
			Object* nested = acp_obj_map(item, "content");
			if (!nested) continue;
			String nested_type = "";
			if (!acp_obj_string(nested, "type", &nested_type) || nested_type.compare_to("text") != 0) continue;
			String text = "";
			if (!acp_obj_string(nested, "text", &text)) continue;
			if (text_out.len() > 0) text_out.append_char('\n');
			text_out.append_string(text);
		}
		if (text_out.len() > 0)
		{
			ai_redact_set(&event.text, allocator, text_out.str_view());
		}
		text_out.free();
	}
	return AcpUpdateStatus.OK;
}

fn AcpUpdateStatus acp_parse_plan(Allocator allocator, Object* update, AiEvent* event)
{
	Object* entries = acp_obj_array(update, "entries");
	if (!entries) return AcpUpdateStatus.MALFORMED;
	DString out;
	out.init(allocator, 64);
	for (sz i = 0; i < entries.get_len(); i++)
	{
		Object* entry = entries.get_at(i);
		if (!entry.is_map() || entry.is_null()) continue;
		String content = "";
		if (!acp_obj_string(entry, "content", &content)) continue;
		String status = "";
		acp_obj_string(entry, "status", &status);
		if (out.len() > 0) out.append_char('\n');
		if (status.len > 0)
		{
			out.append_char('[');
			out.append_string(status);
			out.append_string("] ");
		}
		out.append_string(content);
	}
	if (out.len() > 0)
	{
		ai_redact_set(&event.text, allocator, out.str_view());
	}
	out.free();
	return AcpUpdateStatus.OK;
}

fn AcpUpdateStatus acp_parse_usage_update(Allocator allocator, Object* update, AiEvent* event)
{
	long used = 0;
	long size = 0;
	if (!acp_obj_long(update, "used", &used) || used < 0) return AcpUpdateStatus.MALFORMED;
	if (!acp_obj_long(update, "size", &size) || size < 0) return AcpUpdateStatus.MALFORMED;
	event.has_usage = true;
	event.usage.context_used = (ulong)used;
	event.usage.context_size = (ulong)size;
	Object* cost = acp_obj_map(update, "cost");
	if (cost)
	{
		double amount = 0.0;
		if (acp_obj_double(cost, "amount", &amount)) event.usage.cost_amount = amount;
		String currency = "";
		if (acp_obj_string(cost, "currency", &currency)) ai_str_set(&event.usage.cost_currency, allocator, currency);
	}
	return AcpUpdateStatus.OK;
}

fn AcpUpdateStatus acp_parse_session_update(Allocator allocator, Object* params, AiEvent* out)
{
	if (!params || !params.is_map() || params.is_null()) return AcpUpdateStatus.MALFORMED;
	String session_id = "";
	if (!acp_obj_string(params, "sessionId", &session_id) || session_id.len == 0)
	{
		return AcpUpdateStatus.MALFORMED;
	}
	Object* update = acp_obj_map(params, "update");
	if (!update) return AcpUpdateStatus.MALFORMED;
	String variant = "";
	if (!acp_obj_string(update, "sessionUpdate", &variant) || variant.len == 0)
	{
		return AcpUpdateStatus.MALFORMED;
	}

	AiEvent event = ai_event_make(AiEventKind.NONE);
	ai_str_set(&event.session_id, allocator, session_id);
	AcpUpdateStatus status = AcpUpdateStatus.MALFORMED;
	if (variant.compare_to("agent_message_chunk") == 0)
	{
		event.kind = AiEventKind.TEXT_DELTA;
		status = acp_parse_text_chunk(allocator, update, &event);
	}
	else if (variant.compare_to("agent_thought_chunk") == 0)
	{
		event.kind = AiEventKind.THOUGHT_DELTA;
		status = acp_parse_text_chunk(allocator, update, &event);
	}
	else if (variant.compare_to("user_message_chunk") == 0)
	{
		event.kind = AiEventKind.USER_DELTA;
		status = acp_parse_text_chunk(allocator, update, &event);
	}
	else if (variant.compare_to("tool_call") == 0)
	{
		event.kind = AiEventKind.TOOL_CALL;
		status = acp_parse_tool_call_update(allocator, update, &event);
	}
	else if (variant.compare_to("tool_call_update") == 0)
	{
		event.kind = AiEventKind.TOOL_CALL_UPDATE;
		status = acp_parse_tool_call_update(allocator, update, &event);
	}
	else if (variant.compare_to("plan") == 0)
	{
		event.kind = AiEventKind.PLAN;
		status = acp_parse_plan(allocator, update, &event);
	}
	else if (variant.compare_to("usage_update") == 0)
	{
		event.kind = AiEventKind.USAGE;
		status = acp_parse_usage_update(allocator, update, &event);
	}
	else if (variant.compare_to("config_option_update") == 0)
	{
		Object* configs = acp_obj_array(update, "configOptions");
		if (!configs) return AcpUpdateStatus.MALFORMED;
		event.kind = AiEventKind.CONFIG_OPTIONS;
		event.config_options = acp_config_options_new(allocator);
		acp_parse_config_option_list(event.config_options, configs);
		status = AcpUpdateStatus.OK;
	}
	else if (variant.compare_to("available_commands_update") == 0)
	{
		Object* available = acp_obj_array(update, "availableCommands");
		if (!available) return AcpUpdateStatus.MALFORMED;
		event.kind = AiEventKind.AVAILABLE_COMMANDS;
		event.available_commands = acp_available_commands_new(allocator);
		acp_parse_available_command_list(event.available_commands, available);
		status = AcpUpdateStatus.OK;
	}
	else
	{
		event.destroy(allocator);
		return AcpUpdateStatus.IGNORED;
	}

	if (status != AcpUpdateStatus.OK)
	{
		event.destroy(allocator);
		return status;
	}
	*out = event;
	return AcpUpdateStatus.OK;
}