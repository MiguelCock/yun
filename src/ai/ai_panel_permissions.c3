module yun::ai;

import std::collections::list;
import std::encoding::hex;
import std::hash::sha256;

enum AiPermissionChoice : int
{
	ALLOW_ONCE,
	ALLOW_SESSION,
	DENY,
}

fn void ai_panel_clone_context(AiPanelSession* session, Allocator allocator, List{AiContextItem}* source)
{
	session.clear_pending_context(allocator);
	if (!source) return;
	for (sz i = 0; i < source.len(); i++)
	{
		AiContextItem item = { };
		item.kind = source.get(i).kind;
		item.path = ai_str_copy(allocator, source.get(i).path);
		item.content = ai_str_copy(allocator, source.get(i).content);
		item.start_line = source.get(i).start_line;
		item.end_line = source.get(i).end_line;
		session.pending_context.push(item);
	}
}

fn void ai_permission_hash_append_bytes(Sha256* sha, char[] value)
{
	char[32] prefix;
	usz n   = value.len;
	usz pos = 32;
	if (n == 0)
	{
		pos--;
		prefix[pos] = '0';
	}
	else
	{
		while (n > 0)
		{
			pos--;
			prefix[pos] = (char)('0' + (int)(n % 10));
			n /= 10;
		}
	}
	sha.update(prefix[pos:32 - pos]);
	char[1] colon = { ':' };
	sha.update(colon[0:1]);
	sha.update(value);
}

fn void ai_permission_hash_append_long(Sha256* sha, long value)
{
	char[32] digits;
	sz pos    = 32;
	bool neg  = value < 0;
	ulong mag = neg ? (ulong)(-(value + 1)) + 1 : (ulong)value;
	if (mag == 0)
	{
		pos--;
		digits[pos] = '0';
	}
	else
	{
		while (mag > 0)
		{
			pos--;
			digits[pos] = (char)('0' + (int)(mag % 10));
			mag /= 10;
		}
	}
	if (neg)
	{
		pos--;
		digits[pos] = '-';
	}
	ai_permission_hash_append_bytes(sha, digits[pos:32 - pos]);
}

fn String ai_permission_rule_key_compute(Allocator allocator, AcpPermissionRequest* request)
{
	Sha256 sha;
	sha.init();
	ai_permission_hash_append_bytes(&sha, request.session_id);
	ai_permission_hash_append_long(&sha, (long)request.classification);
	ai_permission_hash_append_bytes(&sha, request.tool_name);
	ai_permission_hash_append_bytes(&sha, request.title);
	ai_permission_hash_append_bytes(&sha, request.kind);
	ai_permission_hash_append_bytes(&sha, request.path);
	ai_permission_hash_append_bytes(&sha, request.command);
	ai_permission_hash_append_bytes(&sha, request.diff_path);
	for (sz i = 0; i < request.locations.len(); i++)
	{
		ai_permission_hash_append_bytes(&sha, request.locations.get(i).path);
		ai_permission_hash_append_long(&sha, request.locations.get(i).line);
	}
	char[32] digest = sha.final();
	return hex::encode(allocator, digest[..]);
}

fn void ai_permission_freeze_rule_key(AcpPermissionRequest* request)
{
	if (!request || request.rule_key.len > 0) return;
	request.rule_key = ai_permission_rule_key_compute(request.allocator, request);
}

fn String ai_permission_rule_key(Allocator allocator, AcpPermissionRequest* request)
{
	if (!request) return "";
	if (request.rule_key.len > 0) return request.rule_key.copy(allocator);
	return ai_permission_rule_key_compute(allocator, request);
}

fn String ai_permission_option_for(AcpPermissionRequest* request, AiPermissionChoice choice)
{
	if (!request) return "";
	AcpPermissionOptionKind primary  = AcpPermissionOptionKind.ALLOW_ONCE;
	AcpPermissionOptionKind fallback = AcpPermissionOptionKind.UNKNOWN;
	if (choice == AiPermissionChoice.ALLOW_ONCE)
	{
		primary = AcpPermissionOptionKind.ALLOW_ONCE;
	}
	else if (choice == AiPermissionChoice.ALLOW_SESSION)
	{
		primary = AcpPermissionOptionKind.ALLOW_ALWAYS;
	}
	else
	{
		primary = AcpPermissionOptionKind.REJECT_ONCE;
		fallback = AcpPermissionOptionKind.REJECT_ALWAYS;
	}
	for (sz i = 0; i < request.options.len(); i++)
	{
		AcpPermissionOption option = request.options.get(i);
		if (option.kind == primary) return option.option_id;
	}
	if (fallback != AcpPermissionOptionKind.UNKNOWN)
	{
		for (sz i = 0; i < request.options.len(); i++)
		{
			AcpPermissionOption option = request.options.get(i);
			if (option.kind == fallback) return option.option_id;
		}
	}
	return "";
}

fn bool AiPanel.rule_allowed(&self, String key)
{
	if (key.len == 0) return false;
	for (sz i = 0; i < self.allowed_rules.len(); i++)
	{
		if (self.allowed_rules.get(i).compare_to(key) == 0) return true;
	}
	return false;
}

fn void AiPanel.remember_rule(&self, String key)
{
	if (key.len == 0 || self.rule_allowed(key)) return;
	if (self.allowed_rules.len() >= (sz)AI_PANEL_MAX_ALLOW_RULES)
	{
		ai_str_clear(self.allowed_rules.get_ref(0), self.allocator);
		self.allowed_rules.remove_at(0);
	}
	self.allowed_rules.push(key.copy(self.allocator));
}

fn void AiPanel.remove_permission(&self, int index)
{
	if (index < 0 || index >= (int)self.permissions.len()) return;
	AcpPermissionRequest* request = self.permissions.get((sz)index).request;
	if (request != null) acp_permission_destroy(request);
	self.permissions.remove_at((sz)index);
	if (self.permission_selected >= (int)self.permissions.len())
	{
		self.permission_selected = (int)self.permissions.len() - 1;
	}
}

fn void AiPanel.clear_permissions_for_session(&self, AiService* service, int session_id, bool send_cancel)
{
	for (sz i = self.permissions.len(); i > 0; i--)
	{
		sz index                    = i - 1;
		AiPendingPermission pending = self.permissions.get(index);
		if (pending.session_id != session_id) continue;
		if (send_cancel && service != null && pending.request != null)
		{
			(void)service.respond_permission(pending.request.rpc_id, "", true);
		}
		self.remove_permission((int)index);
	}
}

fn void AiPanel.clear_all_permissions(&self, AiService* service, bool send_cancel)
{
	for (sz i = self.permissions.len(); i > 0; i--)
	{
		sz index                    = i - 1;
		AiPendingPermission pending = self.permissions.get(index);
		if (send_cancel && service != null && pending.request != null)
		{
			(void)service.respond_permission(pending.request.rpc_id, "", true);
		}
		self.remove_permission((int)index);
	}
}

fn bool AiPanel.respond_permission(
	&self,
	AiService* service,
	int permission_index,
	AiPermissionChoice choice,
	long now_ms
)
{
	(void)now_ms;
	if (!service || !service.enabled() || permission_index < 0 || permission_index >= (int)self.permissions.len())
	{
		return false;
	}
	AiPendingPermission pending   = self.permissions.get((sz)permission_index);
	AcpPermissionRequest* request = pending.request;
	if (!request)
	{
		self.remove_permission(permission_index);
		return false;
	}
	String option_id = ai_permission_option_for(request, choice);
	bool absent      = option_id.len == 0;
	bool cancelled   = absent;
	bool ok          = service.respond_permission(request.rpc_id, option_id, cancelled);
	String title     = ai_panel_safe_copy(self.allocator, request.title.len > 0 ? request.title : request.kind);
	if (ok && !absent)
	{
		if (choice == AiPermissionChoice.ALLOW_SESSION)
		{
			String key = ai_permission_rule_key(self.allocator, request);
			self.remember_rule(key);
			key.free(self.allocator);
		}
	}
	int local_session = pending.session_id;
	if (local_session < 0) local_session = self.selected_session;
	AiPanelSession* session = self.session_at(local_session);
	if (session != null)
	{
		if (!ok)
		{
			(void)ai_panel_session_add_entry(
				self.allocator,
				session,
				AiPanelEntryKind.ERROR,
				"Could not answer permission request"
			);
		}
		else if (absent)
		{
			String message = string::format(
				self.allocator,
				"Permission cancelled (offered option unavailable): %s",
				title
			);
			(void)ai_panel_session_add_entry(self.allocator, session, AiPanelEntryKind.STATUS, message);
			message.free(self.allocator);
		}
		else if (choice == AiPermissionChoice.ALLOW_ONCE)
		{
			String message = string::format(self.allocator, "Allowed once: %s", title);
			(void)ai_panel_session_add_entry(self.allocator, session, AiPanelEntryKind.STATUS, message);
			message.free(self.allocator);
		}
		else if (choice == AiPermissionChoice.ALLOW_SESSION)
		{
			String message = string::format(self.allocator, "Allowed for this session: %s", title);
			(void)ai_panel_session_add_entry(self.allocator, session, AiPanelEntryKind.STATUS, message);
			message.free(self.allocator);
		}
		else
		{
			String message = string::format(self.allocator, "Denied: %s", title);
			(void)ai_panel_session_add_entry(self.allocator, session, AiPanelEntryKind.STATUS, message);
			message.free(self.allocator);
		}
		self.permission_selected = -1;
	}
	title.free(self.allocator);
	self.remove_permission(permission_index);
	return ok;
}

fn int AiPanel.selected_permission_index(&self)
{
	if (self.permissions.len() == 0) return -1;
	AiPanelSession* active = self.active_session();
	if (active != null)
	{
		for (sz i = 0; i < self.permissions.len(); i++)
		{
			if (self.permissions.get(i).session_id == active.id) return (int)i;
		}
	}
	if (self.permission_selected >= 0 && self.permission_selected < (int)self.permissions.len())
	{
		return self.permission_selected;
	}
	return 0;
}

fn bool AiPanel.respond_selected_permission(&self, AiService* service, AiPermissionChoice choice, long now_ms)
{
	int index = self.selected_permission_index();
	if (index < 0) return false;
	return self.respond_permission(service, index, choice, now_ms);
}

fn void ai_panel_permission_sanitize_field(Allocator allocator, String* field, usz max_bytes)
{
	if (field.len == 0) return;
	String safe = ai_panel_bounded_safe_copy(allocator, *field, max_bytes);
	ai_str_clear(field, allocator);
	*field = safe;
}

fn void ai_panel_permission_sanitize_request(Allocator allocator, AcpPermissionRequest* request)
{
	if (!request) return;
	ai_permission_freeze_rule_key(request);
	ai_panel_permission_sanitize_field(allocator, &request.title, 512);
	ai_panel_permission_sanitize_field(allocator, &request.kind, 128);
	ai_panel_permission_sanitize_field(allocator, &request.tool_name, 256);
	ai_panel_permission_sanitize_field(allocator, &request.path, 512);
	ai_panel_permission_sanitize_field(allocator, &request.command, 4096);
	ai_panel_permission_sanitize_field(allocator, &request.diff_path, 512);
	ai_panel_permission_sanitize_field(allocator, &request.diff_old_text, 4096);
	ai_panel_permission_sanitize_field(allocator, &request.diff_new_text, 4096);
	for (sz i = 0; i < request.locations.len(); i++)
	{
		ai_panel_permission_sanitize_field(allocator, &request.locations.get_ref(i).path, 512);
	}
	for (sz i = 0; i < request.options.len(); i++)
	{
		ai_panel_permission_sanitize_field(allocator, &request.options.get_ref(i).name, 256);
	}
}

fn void ai_panel_handle_permission_event(AiPanel* panel, AiService* service, AiEvent* event, long now_ms)
{
	AcpPermissionRequest* request = event.permission;
	event.permission = null;
	if (!request) return;
	int local_session = -1;
	int local_id      = -1;
	int by_remote     =  request.session_id.len > 0 ? panel.find_session_remote(request.session_id) : -1;
	if (by_remote >= 0)
	{
		AiPanelSession* found = panel.session_at(by_remote);
		if (found != null && found.remote_session_id.compare_to(
			request.session_id
		) == 0 && found.acp_generation != 0 && event.generation == found.acp_generation)
		{
			local_session = by_remote;
			local_id = found.id;
		}
	}
	if (local_session < 0)
	{
		if (service != null) (void)service.respond_permission(request.rpc_id, "", true);
		acp_permission_destroy(request);
		return;
	}
	ai_panel_permission_sanitize_request(request.allocator, request);
	String key = ai_permission_rule_key(panel.allocator, request);
	if (panel.rule_allowed(key))
	{
		key.free(panel.allocator);
		String option = ai_permission_option_for(request, AiPermissionChoice.ALLOW_SESSION);
		if (option.len == 0) option = ai_permission_option_for(request, AiPermissionChoice.ALLOW_ONCE);
		bool ok = false;
		if (service != null)
		{
			if (option.len > 0)
			{
				ok = service.respond_permission(request.rpc_id, option, false);
			}
			else
			{
				ok = service.respond_permission(request.rpc_id, "", true);
			}
		}
		AiPanelSession* session = panel.session_at(local_session);
		if (session != null)
		{
			String message = string::format(panel.allocator, "Session permission applied: %s", request.title);
			(void)ai_panel_session_add_entry(panel.allocator, session, AiPanelEntryKind.STATUS, message);
			message.free(panel.allocator);
			if (!ok)
			{
				(void)ai_panel_session_add_entry(
					panel.allocator,
					session,
					AiPanelEntryKind.ERROR,
					"Could not auto-answer remembered session permission"
				);
			}
		}
		acp_permission_destroy(request);
		(void)now_ms;
		return;
	}
	key.free(panel.allocator);
	if (panel.permissions.len() >= (sz)AI_PANEL_MAX_PENDING_PERMISSIONS)
	{
		if (service != null) (void)service.respond_permission(request.rpc_id, "", true);
		AiPanelSession* session = panel.session_at(local_session);
		if (session != null)
		{
			(void)ai_panel_session_add_entry(
				panel.allocator,
				session,
				AiPanelEntryKind.ERROR,
				"Too many pending permission requests; newest request was cancelled"
			);
		}
		acp_permission_destroy(request);
		return;
	}
	AiPendingPermission pending = {
		.id = request.rpc_id.is_string ? (int)request.rpc_id.number : (int)request.rpc_id.number,
		.request = request,
		.session_id = local_id,
	};
	panel.permissions.push(pending);
	panel.permission_selected = (int)panel.permissions.len() - 1;
	(void)now_ms;
}