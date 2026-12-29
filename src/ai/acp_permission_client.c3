module yun::ai;

import std::collections::list;
import std::collections::object;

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