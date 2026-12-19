module yun::ai;

import std::collections::list;
import std::collections::object;
import std::core::dstring;
import std::core::mem::alloc;

enum AcpPermissionKind : int
{
	READ_FILE,
	WRITE_FILE,
	DELETE_FILE,
	MOVE_FILE,
	EXECUTE_COMMAND,
	SEARCH,
	FETCH,
	THINK,
	OTHER,
}

enum AcpPermissionOptionKind : int
{
	ALLOW_ONCE,
	ALLOW_ALWAYS,
	REJECT_ONCE,
	REJECT_ALWAYS,
	UNKNOWN,
}

struct AcpPermissionOption
{
	String option_id;
	String name;
	AcpPermissionOptionKind kind;
}

struct AcpPermissionLocation
{
	String path;
	long line;
}

struct AcpPermissionRequest
{
	Allocator allocator;
	AcpRpcId rpc_id;
	String rule_key;
	String session_id;
	String tool_call_id;
	String tool_name;
	String title;
	String kind;
	String path;
	String command;
	String diff_path;
	String diff_old_text;
	String diff_new_text;
	bool has_diff;
	AcpPermissionKind classification;
	List{AcpPermissionOption} options;
	List{AcpPermissionLocation} locations;
}

fn AcpPermissionRequest* acp_permission_new(Allocator allocator)
{
	AcpPermissionRequest* request = alloc::new(allocator, AcpPermissionRequest);
	*request = (AcpPermissionRequest) { };
	request.allocator = allocator;
	request.rpc_id = { .is_string = false, .number = 0, .text = "" };
	request.rule_key = "";
	request.classification = AcpPermissionKind.OTHER;
	request.options.init(allocator);
	request.locations.init(allocator);
	return request;
}

fn void AcpPermissionRequest.free_items(&self)
{
	Allocator allocator = self.allocator;
	ai_str_clear(&self.rpc_id.text, allocator);
	ai_str_clear(&self.rule_key, allocator);
	ai_str_clear(&self.session_id, allocator);
	ai_str_clear(&self.tool_call_id, allocator);
	ai_str_clear(&self.tool_name, allocator);
	ai_str_clear(&self.title, allocator);
	ai_str_clear(&self.kind, allocator);
	ai_str_clear(&self.path, allocator);
	ai_str_clear(&self.command, allocator);
	ai_str_clear(&self.diff_path, allocator);
	ai_str_clear(&self.diff_old_text, allocator);
	ai_str_clear(&self.diff_new_text, allocator);
	self.has_diff = false;
	for (sz i = 0; i < self.options.len(); i++)
	{
		ai_str_clear(&self.options[i].option_id, allocator);
		ai_str_clear(&self.options[i].name, allocator);
	}
	self.options.clear();
	for (sz i = 0; i < self.locations.len(); i++)
	{
		ai_str_clear(&self.locations[i].path, allocator);
	}
	self.locations.clear();
}

fn void acp_permission_destroy(AcpPermissionRequest* self)
{
	Allocator allocator = self.allocator;
	self.free_items();
	self.options.free();
	self.locations.free();
	alloc::free(allocator, self);
}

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

fn AcpPermissionKind acp_classify_permission_kind(AcpPermissionRequest* request)
{
	if (request.kind.len > 0)
	{
		if (request.kind.compare_to("read") == 0) return AcpPermissionKind.READ_FILE;
		if (request.kind.compare_to("edit") == 0) return AcpPermissionKind.WRITE_FILE;
		if (request.kind.compare_to("write") == 0) return AcpPermissionKind.WRITE_FILE;
		if (request.kind.compare_to("delete") == 0) return AcpPermissionKind.DELETE_FILE;
		if (request.kind.compare_to("move") == 0) return AcpPermissionKind.MOVE_FILE;
		if (request.kind.compare_to("execute") == 0) return AcpPermissionKind.EXECUTE_COMMAND;
		if (request.kind.compare_to("search") == 0) return AcpPermissionKind.SEARCH;
		if (request.kind.compare_to("fetch") == 0) return AcpPermissionKind.FETCH;
		if (request.kind.compare_to("think") == 0) return AcpPermissionKind.THINK;
	}
	if (request.title.len > 0)
	{
		if (ai_redact_ci_contains(request.title, "delete") || ai_redact_ci_contains(request.title, "remove"))
		{
			return AcpPermissionKind.DELETE_FILE;
		}
		if (ai_redact_ci_contains(request.title, "rename") || ai_redact_ci_contains(request.title, "move"))
		{
			return AcpPermissionKind.MOVE_FILE;
		}
		if (ai_redact_ci_contains(
			request.title,
			"write"
		) || ai_redact_ci_contains(
			request.title,
			"edit"
		) || ai_redact_ci_contains(
			request.title,
			"modify"
		) || ai_redact_ci_contains(request.title, "create") || ai_redact_ci_contains(request.title, "patch"))
		{
			return AcpPermissionKind.WRITE_FILE;
		}
		if (ai_redact_ci_contains(
			request.title,
			"execute"
		) || ai_redact_ci_contains(
			request.title,
			"command"
		) || ai_redact_ci_contains(
			request.title,
			"terminal"
		) || ai_redact_ci_contains(
			request.title,
			"shell"
		) || ai_redact_ci_contains(
			request.title,
			"bash"
		) || ai_redact_ci_contains(
			request.title,
			"run "
		) || ai_redact_ci_contains(request.title, "test") || ai_redact_ci_contains(request.title, "build"))
		{
			return AcpPermissionKind.EXECUTE_COMMAND;
		}
		if (ai_redact_ci_contains(
			request.title,
			"search"
		) || ai_redact_ci_contains(request.title, "grep") || ai_redact_ci_contains(request.title, "find"))
		{
			return AcpPermissionKind.SEARCH;
		}
		if (ai_redact_ci_contains(
			request.title,
			"fetch"
		) || ai_redact_ci_contains(request.title, "http") || ai_redact_ci_contains(request.title, "download"))
		{
			return AcpPermissionKind.FETCH;
		}
		if (ai_redact_ci_contains(
			request.title,
			"read"
		) || ai_redact_ci_contains(
			request.title,
			"open"
		) || ai_redact_ci_contains(request.title, "view") || ai_redact_ci_contains(request.title, "inspect"))
		{
			return AcpPermissionKind.READ_FILE;
		}
	}
	if (request.command.len > 0) return AcpPermissionKind.EXECUTE_COMMAND;
	if (request.has_diff) return AcpPermissionKind.WRITE_FILE;
	if (request.path.len > 0) return AcpPermissionKind.READ_FILE;
	return AcpPermissionKind.OTHER;
}

fn void acp_permission_refresh_classification(AcpPermissionRequest* request)
{
	request.classification = acp_classify_permission_kind(request);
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
fn sz AcpClient.find_pending_permission(&self, AcpRpcId rpc_id)
{
	for (sz i = 0; i < self.pending_permissions.len(); i++)
	{
		if (acp_rpc_id_equals(self.pending_permissions[i].rpc_id, rpc_id)) return i;
	}
	return -1;
}

fn void AcpClient.cancel_all_pending_permissions(&self)
{
	while (self.pending_permissions.len() > 0)
	{
		AcpPendingPermission entry = self.pending_permissions[0];
		self.pending_permissions.remove_at(0);
		(void)self.send_permission_outcome(entry.rpc_id, true, "");
		acp_pending_permission_clear(&entry, self.allocator);
	}
}

fn void AcpClient.cancel_pending_permissions_for_session(&self, String session_id)
{
	if (session_id.len == 0) return;
	while (true)
	{
		sz match = -1;
		for (sz i = self.pending_permissions.len(); i > 0; i--)
		{
			sz index = i - 1;
			if (self.pending_permissions[index].session_id.compare_to(session_id) == 0)
			{
				match = index;
				break;
			}
		}
		if (match < 0) break;
		AcpPendingPermission entry = self.pending_permissions[match];
		self.pending_permissions.remove_at(match);
		(void)self.send_permission_outcome(entry.rpc_id, true, "");
		acp_pending_permission_clear(&entry, self.allocator);
	}
}

fn bool AcpClient.add_pending_permission(&self, AcpRpcId rpc_id, AcpPermissionRequest* request)
{
	if (self.pending_permissions.len() >= (sz)self.limits.max_pending_permissions) return false;
	AcpPendingPermission entry = {
		.rpc_id = { .is_string = rpc_id.is_string, .number = rpc_id.number, .text = "" },
		.session_id = ai_str_copy(self.allocator, request.session_id),
		.generation = self.generation,
		.option_count = 0,
	};
	if (rpc_id.is_string)
	{
		entry.rpc_id.text = ai_str_copy(self.allocator, rpc_id.text);
	}
	sz count = request.options.len();
	if (count > 16) count = 16;
	for (sz i = 0; i < count; i++)
	{
		entry.option_ids[i] = ai_str_copy(self.allocator, request.options[i].option_id);
	}
	entry.option_count = count;
	self.pending_permissions.push(entry);
	return true;
}

fn bool acp_pending_permission_allows(AcpPendingPermission* entry, String option_id)
{
	for (sz i = 0; i < entry.option_count; i++)
	{
		if (entry.option_ids[i].compare_to(option_id) == 0) return true;
	}
	return false;
}

fn bool AcpClient.respond_permission(&self, AcpRpcId rpc_id, String option_id, bool cancelled)
{
	sz index = self.find_pending_permission(rpc_id);
	if (index < 0) return false;
	AcpPendingPermission entry = self.pending_permissions[index];
	self.pending_permissions.remove_at(index);
	bool effective_cancelled = cancelled || option_id.len == 0;
	if (!effective_cancelled && !acp_pending_permission_allows(&entry, option_id))
	{
		effective_cancelled = true;
	}
	bool ok = self.send_permission_outcome(rpc_id, effective_cancelled, effective_cancelled ? "" : option_id);
	acp_pending_permission_clear(&entry, self.allocator);
	return ok;
}

fn bool AcpClient.respond_permission_number(&self, long rpc_id, String option_id, bool cancelled)
{
	AcpRpcId id = acp_rpc_id_number(rpc_id);
	return self.respond_permission(id, option_id, cancelled);
}

fn void AcpClient.tool_cache_update(
	&self,
	String session_id,
	String tool_call_id,
	String title,
	String kind,
	String path,
	String command,
	String raw_title,
	String raw_kind,
	String raw_path,
	String raw_command
)
{
	if (tool_call_id.len == 0) return;
	for (sz i = 0; i < self.tool_cache.len(); i++)
	{
		AcpToolCacheEntry* entry = &self.tool_cache[i];
		if (entry.generation != self.generation) continue;
		if (entry.session_id.compare_to(session_id) != 0) continue;
		if (entry.tool_call_id.compare_to(tool_call_id) != 0) continue;
		if (title.len > 0) ai_str_set(&entry.title, self.allocator, title);
		if (kind.len > 0) ai_str_set(&entry.kind, self.allocator, kind);
		if (path.len > 0) ai_str_set(&entry.path, self.allocator, path);
		if (command.len > 0) ai_str_set(&entry.command, self.allocator, command);
		if (raw_title.len > 0) ai_str_set(&entry.raw_title, self.allocator, raw_title);
		if (raw_kind.len > 0) ai_str_set(&entry.raw_kind, self.allocator, raw_kind);
		if (raw_path.len > 0) ai_str_set(&entry.raw_path, self.allocator, raw_path);
		if (raw_command.len > 0) ai_str_set(&entry.raw_command, self.allocator, raw_command);
		return;
	}
	if (self.tool_cache.len() >= (sz)AI_TOOL_CACHE_CAPACITY)
	{
		acp_tool_cache_entry_clear(&self.tool_cache[0], self.allocator);
		self.tool_cache.remove_at(0);
	}
	AcpToolCacheEntry entry = {
		.session_id = ai_str_copy(self.allocator, session_id),
		.tool_call_id = ai_str_copy(self.allocator, tool_call_id),
		.title = ai_str_copy(self.allocator, title),
		.kind = ai_str_copy(self.allocator, kind),
		.path = ai_str_copy(self.allocator, path),
		.command = ai_str_copy(self.allocator, command),
		.raw_title = ai_str_copy(self.allocator, raw_title),
		.raw_kind = ai_str_copy(self.allocator, raw_kind),
		.raw_path = ai_str_copy(self.allocator, raw_path),
		.raw_command = ai_str_copy(self.allocator, raw_command),
		.generation = self.generation,
	};
	self.tool_cache.push(entry);
}

fn AcpToolCacheEntry* AcpClient.tool_cache_find(&self, String session_id, String tool_call_id)
{
	for (sz i = 0; i < self.tool_cache.len(); i++)
	{
		AcpToolCacheEntry* entry = &self.tool_cache[i];
		if (entry.generation != self.generation) continue;
		if (entry.session_id.compare_to(session_id) == 0 && entry.tool_call_id.compare_to(tool_call_id) == 0)
		{
			return entry;
		}
	}
	return null;
}

fn AcpToolCacheEntry* AcpClient.permission_cache_for_params(&self, Object* params)
{
	if (!params || !params.is_map() || params.is_null()) return null;
	String session_id = "";
	if (!acp_obj_string(params, "sessionId", &session_id) || session_id.len == 0) return null;
	Object* tool_call = acp_obj_map(params, "toolCall");
	if (!tool_call) return null;
	String tool_call_id = "";
	if (!acp_obj_string(tool_call, "toolCallId", &tool_call_id) || tool_call_id.len == 0) return null;
	return self.tool_cache_find(session_id, tool_call_id);
}