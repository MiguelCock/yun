module yun::ai;

import std::collections::object;
import std::core::dstring;

fn AcpPermissionOptionKind acp_permission_option_kind(String kind)
{
	if (kind.compare_to("allow_once") == 0) return AcpPermissionOptionKind.ALLOW_ONCE;
	if (kind.compare_to("allow_always") == 0) return AcpPermissionOptionKind.ALLOW_ALWAYS;
	if (kind.compare_to("reject_once") == 0) return AcpPermissionOptionKind.REJECT_ONCE;
	if (kind.compare_to("reject_always") == 0) return AcpPermissionOptionKind.REJECT_ALWAYS;
	return AcpPermissionOptionKind.UNKNOWN;
}

fn String acp_join_string_array(Allocator allocator, Object* array)
{
	if (!array || !array.is_array() || array.is_null()) return "";
	DString out;
	out.init(allocator, 32);
	for (sz i = 0; i < array.get_len(); i++)
	{
		Object* item = array.get_at(i);
		if (!item.is_string()) continue;
		if (out.len() > 0) out.append_char(' ');
		out.append_string(item.s);
	}
	if (out.len() == 0)
	{
		out.free();
		return "";
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn String acp_raw_input_command(Allocator allocator, Object* raw)
{
	if (!raw || raw.is_null()) return "";
	if (raw.is_string()) return ai_str_copy(allocator, raw.s);
	if (!raw.is_map()) return "";
	String value = "";
	if (acp_obj_string(raw, "command", &value) && value.len > 0) return ai_str_copy(allocator, value);
	if (acp_obj_string(raw, "cmd", &value) && value.len > 0) return ai_str_copy(allocator, value);
	Object* argv = acp_obj_array(raw, "argv");
	if (argv)
	{
		String joined = acp_join_string_array(tmem, argv);
		if (joined.len > 0) return ai_str_copy(allocator, joined);
	}
	Object* args = acp_obj_array(raw, "args");
	if (args)
	{
		String joined = acp_join_string_array(tmem, args);
		if (joined.len > 0) return ai_str_copy(allocator, joined);
	}
	return "";
}

fn String acp_raw_input_path(Allocator allocator, Object* raw)
{
	if (!raw || !raw.is_map() || raw.is_null()) return "";
	String value = "";
	if (acp_obj_string(raw, "path", &value) && value.len > 0) return ai_str_copy(allocator, value);
	if (acp_obj_string(raw, "file_path", &value) && value.len > 0) return ai_str_copy(allocator, value);
	if (acp_obj_string(raw, "filePath", &value) && value.len > 0) return ai_str_copy(allocator, value);
	if (acp_obj_string(raw, "uri", &value) && value.len > 0) return ai_str_copy(allocator, value);
	return "";
}

fn AcpPermissionRequest*? acp_permission_parse(Allocator allocator, AcpRpcId rpc_id, Object* params)
{
	return acp_permission_parse_with_cache(allocator, rpc_id, params, null);
}

fn AcpPermissionRequest*? acp_permission_parse_with_cache(
	Allocator allocator,
	AcpRpcId rpc_id,
	Object* params,
	AcpToolCacheEntry* cached
)
{
	if (!params || !params.is_map() || params.is_null()) return ACP_MALFORMED~;
	AcpPermissionRequest* request = acp_permission_new(allocator);
	String value                  = "";
	if (!acp_obj_string(params, "sessionId", &value) || value.len == 0)
	{
		acp_permission_destroy(request);
		return ACP_MALFORMED~;
	}
	ai_str_set(&request.session_id, allocator, value);
	Object* tool_call = acp_obj_map(params, "toolCall");
	Object* options   = acp_obj_array(params, "options");
	if (!tool_call || !options)
	{
		acp_permission_destroy(request);
		return ACP_MALFORMED~;
	}
	if (!acp_obj_string(tool_call, "toolCallId", &value) || value.len == 0)
	{
		acp_permission_destroy(request);
		return ACP_MALFORMED~;
	}
	ai_str_set(&request.tool_call_id, allocator, value);
	request.rpc_id.is_string = rpc_id.is_string;
	request.rpc_id.number = rpc_id.number;
	request.rpc_id.text = rpc_id.is_string ? ai_str_copy(allocator, rpc_id.text) : "";

	if (acp_obj_string(tool_call, "title", &value)) ai_str_set(&request.title, allocator, value);
	if (acp_obj_string(tool_call, "kind", &value)) ai_str_set(&request.kind, allocator, value);
	if (acp_obj_string(tool_call, "name", &value)) ai_str_set(&request.tool_name, allocator, value);

	Object* locations = acp_obj_array(tool_call, "locations");
	if (locations)
	{
		sz count = locations.get_len();
		if (count > 32) count = 32;
		for (sz i = 0; i < count; i++)
		{
			Object* location = locations.get_at(i);
			if (!location.is_map() || location.is_null()) continue;
			if (!acp_obj_string(location, "path", &value) || value.len == 0) continue;
			AcpPermissionLocation entry = { .path = ai_str_copy(allocator, value), .line = -1 };
			long line                   = 0;
			if (acp_obj_long(location, "line", &line) && line >= 0) entry.line = line;
			request.locations.push(entry);
			if (request.path.len == 0) ai_str_set(&request.path, allocator, entry.path);
		}
	}

	Object*? raw_opt = tool_call.get("rawInput");
	if (try raw = raw_opt)
	{
		String command = acp_raw_input_command(allocator, raw);
		if (command.len > 0)
		{
			ai_str_set(&request.command, allocator, command);
			command.free(allocator);
		}
		if (request.path.len == 0)
		{
			String path = acp_raw_input_path(allocator, raw);
			if (path.len > 0)
			{
				ai_str_set(&request.path, allocator, path);
				path.free(allocator);
			}
		}
	}

	Object* content = acp_obj_array(tool_call, "content");
	if (content)
	{
		sz count = content.get_len();
		if (count > 64) count = 64;
		for (sz i = 0; i < count; i++)
		{
			Object* item = content.get_at(i);
			if (!item.is_map() || item.is_null()) continue;
			String type = "";
			if (!acp_obj_string(item, "type", &type)) continue;
			if (type.compare_to("diff") != 0) continue;
			request.has_diff = true;
			if (acp_obj_string(item, "path", &value) && value.len > 0)
			{
				ai_str_set(&request.diff_path, allocator, value);
				if (request.path.len == 0) ai_str_set(&request.path, allocator, value);
			}
			if (acp_obj_string(item, "oldText", &value)) ai_str_set(&request.diff_old_text, allocator, value);
			if (acp_obj_string(item, "newText", &value)) ai_str_set(&request.diff_new_text, allocator, value);
			break;
		}
	}

	sz option_count = options.get_len();
	if (option_count > 16) option_count = 16;
	for (sz i = 0; i < option_count; i++)
	{
		Object* item = options.get_at(i);
		if (!item.is_map() || item.is_null()) continue;
		String option_id = "";
		if (!acp_obj_string(item, "optionId", &option_id) || option_id.len == 0) continue;
		String name = "";
		if (!acp_obj_string(item, "name", &name) || name.len == 0) name = option_id;
		String kind = "";
		acp_obj_string(item, "kind", &kind);
		AcpPermissionOption option = {
			.option_id = ai_str_copy(allocator, option_id),
			.name = ai_str_copy(allocator, name),
			.kind = acp_permission_option_kind(kind),
		};
		request.options.push(option);
	}

	bool missing_title   = request.title.len == 0;
	bool missing_kind    = request.kind.len == 0;
	bool missing_path    = request.path.len == 0;
	bool missing_command = request.command.len == 0;
	if (cached)
	{
		if (missing_title && cached.raw_title.len > 0)
		{
			ai_str_set(&request.title, allocator, cached.raw_title);
		}
		if (missing_kind && cached.raw_kind.len > 0)
		{
			ai_str_set(&request.kind, allocator, cached.raw_kind);
		}
		if (missing_path && cached.raw_path.len > 0)
		{
			ai_str_set(&request.path, allocator, cached.raw_path);
		}
		if (missing_command && cached.raw_command.len > 0)
		{
			ai_str_set(&request.command, allocator, cached.raw_command);
		}
	}
	acp_permission_refresh_classification(request);
	ai_permission_freeze_rule_key(request);
	ai_redact_set(&request.title, allocator, request.title);
	ai_redact_set(&request.kind, allocator, request.kind);
	ai_redact_set(&request.tool_name, allocator, request.tool_name);
	ai_redact_set(&request.path, allocator, request.path);
	ai_redact_set(&request.command, allocator, request.command);
	ai_redact_set(&request.diff_path, allocator, request.diff_path);
	ai_redact_set(&request.diff_old_text, allocator, request.diff_old_text);
	ai_redact_set(&request.diff_new_text, allocator, request.diff_new_text);
	for (sz i = 0; i < request.locations.len(); i++)
	{
		String* location_path = &request.locations.get_ref(i).path;
		ai_redact_set(location_path, allocator, *location_path);
	}
	for (sz i = 0; i < request.options.len(); i++)
	{
		String* option_name = &request.options.get_ref(i).name;
		ai_redact_set(option_name, allocator, *option_name);
	}
	if (cached)
	{
		if (missing_title && request.title.len == 0 && cached.title.len > 0)
		{
			ai_str_set(&request.title, allocator, cached.title);
		}
		if (missing_kind && request.kind.len == 0 && cached.kind.len > 0)
		{
			ai_str_set(&request.kind, allocator, cached.kind);
		}
		if (missing_path && request.path.len == 0 && cached.path.len > 0)
		{
			ai_str_set(&request.path, allocator, cached.path);
		}
		if (missing_command && request.command.len == 0 && cached.command.len > 0)
		{
			ai_str_set(&request.command, allocator, cached.command);
		}
	}
	acp_permission_refresh_classification(request);
	return request;
}

fn Object* acp_permission_outcome_object(Allocator allocator, bool cancelled, String option_id)
{
	Object* result  = object::new_obj(allocator);
	Object* outcome = object::new_obj(allocator);
	result.set("outcome", outcome);
	if (cancelled || option_id.len == 0)
	{
		outcome.set("outcome", "cancelled");
	}
	else
	{
		outcome.set("outcome", "selected");
		outcome.set("optionId", option_id);
	}
	return result;
}