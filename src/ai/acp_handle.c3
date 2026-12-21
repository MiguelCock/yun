module yun::ai;

import std::collections::object;
import std::encoding::json;

fn AiErrorKind ai_error_kind_from_rpc(int code)
{
	switch (code)
	{
		case -32800:
			return AiErrorKind.CANCELLED;
		case -32000:
			return AiErrorKind.AUTH;
		case -32601:
			return AiErrorKind.UNSUPPORTED;
		case -32700:
			return AiErrorKind.PROTOCOL;
		case -32600:
			return AiErrorKind.PROTOCOL;
		case -32602:
			return AiErrorKind.PROTOCOL;
		case -32603:
			return AiErrorKind.INTERNAL;
		case -32002:
			return AiErrorKind.RPC;
		default:
			return AiErrorKind.RPC;
	}
}

fn sz AcpClient.pending_index(&self, int id)
{
	for (sz i = 0; i < self.pending.len(); i++)
	{
		if (self.pending[i].id == id) return i;
	}
	return -1;
}

fn void AcpClient.handle_line(&self, String line)
{
	@pool()
	{
		Object*? parsed = json::parse(tmem, line, JsonFlavor.JSON);
		if (catch err = parsed)
		{
			self.record_protocol_error("malformed JSON from ACP agent");
			return;
		}
		Object* message = parsed;
		if (!message.is_map() || message.is_null())
		{
			self.record_protocol_error("ACP message root must be an object");
			return;
		}
		String jsonrpc = "";
		if (!acp_obj_string(message, "jsonrpc", &jsonrpc) || jsonrpc.compare_to("2.0") != 0)
		{
			self.record_protocol_error("ACP message missing jsonrpc 2.0");
			return;
		}
		String method   = "";
		bool has_method = acp_obj_string(message, "method", &method);
		if (message.has_key("method") && !has_method)
		{
			self.record_protocol_error("ACP message method must be a string");
			return;
		}
		Object*? id_opt = message.get("id");
		bool has_id     = false;
		Object* id_obj  = null;
		if (try value = id_opt)
		{
			has_id = true;
			id_obj = value;
		}
		if (has_method)
		{
			if (method.len == 0)
			{
				self.record_protocol_error("ACP message has empty method");
				return;
			}
			if (has_id)
			{
				AcpRpcId rpc_id = acp_rpc_id_number(0);
				if (!acp_rpc_id_parse(self.allocator, id_obj, &rpc_id))
				{
					self.record_protocol_error("ACP request has invalid id");
					return;
				}
				self.handle_agent_request(rpc_id, method, message);
				rpc_id.clear(self.allocator);
				return;
			}
			self.handle_agent_notification(method, message);
			return;
		}
		if (has_id)
		{
			if (!id_obj.is_int())
			{
				self.ignored_messages++;
				return;
			}
			long? parsed_id = id_obj.to_value(long);
			if (catch err = parsed_id)
			{
				self.ignored_messages++;
				return;
			}
			long id_value = parsed_id;
			if (id_value < int::min || id_value > int::max)
			{
				self.ignored_messages++;
				return;
			}
			self.handle_response((int)id_value, message);
			return;
		}
		self.record_protocol_error("ACP message has no method or id");
	};
}

fn void AcpClient.handle_agent_notification(&self, String method, Object* message)
{
	if (method.compare_to("session/update") == 0)
	{
		Object* params = acp_obj_map(message, "params");
		if (!params)
		{
			self.record_protocol_error("ACP session/update missing params");
			return;
		}
		AiEvent event          = ai_event_make(AiEventKind.NONE);
		AcpUpdateStatus status = acp_parse_session_update(self.allocator, params, &event);
		if (status == AcpUpdateStatus.MALFORMED)
		{
			self.record_protocol_error("malformed ACP session/update");
			return;
		}
		if (status == AcpUpdateStatus.IGNORED)
		{
			self.unknown_updates++;
			return;
		}
		event.generation = self.generation;
		event.request_id = -1;
		if (event.kind == AiEventKind.CONFIG_OPTIONS)
		{
			acp_config_options_copy(&self.config_options, event.config_options);
		}
		else if (event.kind == AiEventKind.AVAILABLE_COMMANDS)
		{
			acp_available_commands_copy(&self.available_commands, event.available_commands);
			ai_str_set(&self.available_commands_session, self.allocator, event.session_id);
		}
		if (event.kind == AiEventKind.TOOL_CALL || event.kind == AiEventKind.TOOL_CALL_UPDATE)
		{
			AcpToolRawMetadata raw_meta = { };
			acp_parse_tool_raw_metadata(self.allocator, params, &raw_meta);
			AcpToolCacheEntry* cached = self.tool_cache_find(event.session_id, event.tool_call_id);
			if (cached)
			{
				if (event.tool_title.len == 0 && cached.title.len > 0)
				{
					ai_str_set(&event.tool_title, self.allocator, cached.title);
				}
				if (event.tool_kind.len == 0 && cached.kind.len > 0)
				{
					ai_str_set(&event.tool_kind, self.allocator, cached.kind);
				}
				if (event.path.len == 0 && cached.path.len > 0)
				{
					ai_str_set(&event.path, self.allocator, cached.path);
				}
				if (event.command.len == 0 && cached.command.len > 0)
				{
					ai_str_set(&event.command, self.allocator, cached.command);
				}
			}
			self.tool_cache_update(
				event.session_id,
				event.tool_call_id,
				event.tool_title,
				event.tool_kind,
				event.path,
				event.command,
				raw_meta.title,
				raw_meta.kind,
				raw_meta.path,
				raw_meta.command
			);
			acp_tool_raw_clear(&raw_meta, self.allocator);
		}
		self.push_event(event);
		return;
	}
	self.unknown_updates++;
}

fn void AcpClient.handle_agent_request(&self, AcpRpcId rpc_id, String method, Object* message)
{
	if (method.compare_to("session/request_permission") == 0)
	{
		Object* params = acp_obj_map(message, "params");
		if (!params)
		{
			self.record_protocol_error("ACP permission request missing params");
			(void)self.send_error_response(rpc_id, -32602, "Invalid params");
			return;
		}
		AcpToolCacheEntry* cached     = self.permission_cache_for_params(params);
		AcpPermissionRequest*? parsed = acp_permission_parse_with_cache(self.allocator, rpc_id, params, cached);
		if (catch err = parsed)
		{
			self.record_protocol_error("malformed ACP permission request");
			(void)self.send_error_response(rpc_id, -32602, "Invalid params");
			return;
		}
		AcpPermissionRequest* request = parsed;

		if (self.permission_handler != null)
		{
			AcpPermissionDecision decision = self.permission_handler(self.permission_handler_ctx, request);
			bool cancelled                 = decision.kind != AcpPermissionDecisionKind.SELECTED;
			String option_id               = decision.option_id;
			if (!cancelled)
			{
				bool valid = false;
				for (sz i = 0; i < request.options.len(); i++)
				{
					if (request.options[i].option_id.compare_to(option_id) == 0)
					{
						valid = true;
						break;
					}
				}
				if (!valid) cancelled = true;
			}
			(void)self.send_permission_outcome(rpc_id, cancelled, cancelled ? "" : option_id);
			acp_permission_destroy(request);
			return;
		}

		if (self.pending_permissions.len() >= (sz)self.limits.max_pending_permissions || !self.add_pending_permission(
			rpc_id,
			request
		))
		{
			(void)self.send_permission_outcome(rpc_id, true, "");
			self.emit_error_event(
				-1,
				"session/request_permission",
				AiErrorKind.LIMIT,
				0,
				false,
				"too many pending ACP permission requests"
			);
			acp_permission_destroy(request);
			return;
		}
		AiEvent event = ai_event_make(AiEventKind.PERMISSION_REQUEST);
		event.generation = self.generation;
		event.session_id = ai_str_copy(self.allocator, request.session_id);
		event.permission = request;
		self.push_event(event);
		return;
	}
	(void)self.send_error_response(rpc_id, -32601, "Method not found");
}

fn void AcpClient.handle_response(&self, int id, Object* message)
{
	sz index = self.pending_index(id);
	if (index < 0)
	{
		self.ignored_messages++;
		return;
	}
	AcpPending pending = self.pending[index];
	if (pending.generation != self.generation)
	{
		self.pending.remove_at(index);
		self.ignored_messages++;
		acp_pending_clear(&pending, self.allocator);
		return;
	}
	bool has_error  = message.has_key("error");
	bool has_result = message.has_key("result");
	if (has_error == has_result)
	{
		self.pending.remove_at(index);
		if (pending.method.compare_to("session/prompt") == 0)
		{
			self.cancel_pending_permissions_for_session(pending.session_id);
		}
		self.emit_error_event(
			pending.id,
			pending.method,
			AiErrorKind.PROTOCOL,
			0,
			false,
			"malformed ACP response envelope"
		);
		acp_pending_clear(&pending, self.allocator);
		return;
	}

	if (has_error)
	{
		int code           = 0;
		String detail      = "";
		Object*? error_opt = message.get("error");
		if (try error_obj = error_opt)
		{
			if (error_obj.is_map())
			{
				long parsed_code = 0;
				if (acp_obj_long(error_obj, "code", &parsed_code)) code = (int)parsed_code;
				acp_obj_string(error_obj, "message", &detail);
			}
		}
		AiErrorKind kind = ai_error_kind_from_rpc(code);
		bool retryable   = kind == AiErrorKind.TRANSPORT || kind == AiErrorKind.INTERNAL || code == -32603;
		self.pending.remove_at(index);
		@pool()
		{
			String text = detail.len > 0
				? string::format(tmem, "%s failed: %s (code %d)", pending.method, detail, code)
				: string::format(tmem, "%s failed (code %d)", pending.method, code);
			self.emit_error_event(pending.id, pending.method, kind, code, retryable, text);
		};
		if (pending.method.compare_to("initialize") == 0)
		{
			self.status = AcpStatus.ERROR;
			self.init_failures++;
			self.handshake_done = false;
			self.initialized = false;
			if (kind == AiErrorKind.AUTH || kind == AiErrorKind.UNSUPPORTED || kind == AiErrorKind.CONFIG)
			{
				self.retry_allowed = false;
			}
		}
		else if (pending.method.compare_to("session/prompt") == 0)
		{
			self.cancel_pending_permissions_for_session(pending.session_id);
		}
		acp_pending_clear(&pending, self.allocator);
		return;
	}

	Object* result      = null;
	Object*? result_opt = message.get("result");
	if (try value = result_opt) result = value;
	self.pending.remove_at(index);

	if (pending.method.compare_to("initialize") == 0)
	{
		if (!result || !acp_parse_initialize_result(self.allocator, result, &self.caps))
		{
			self.status = AcpStatus.ERROR;
			self.init_failures++;
			self.handshake_done = false;
			self.initialized = false;
			self.emit_error_event(
				pending.id,
				pending.method,
				AiErrorKind.PROTOCOL,
				0,
				false,
				"malformed ACP initialize result"
			);
		}
		else if (self.caps.protocol_version != ACP_PROTOCOL_VERSION)
		{
			self.status = AcpStatus.ERROR;
			self.init_failures++;
			self.handshake_done = false;
			self.initialized = false;
			self.retry_allowed = false;
			self.clear_caps();
			self.emit_error_event(
				pending.id,
				pending.method,
				AiErrorKind.UNSUPPORTED,
				0,
				false,
				"unsupported ACP protocol version"
			);
		}
		else
		{
			self.status = AcpStatus.READY;
			self.handshake_done = true;
			self.initialized = true;
			self.init_failures = 0;
			self.backoff_ms = 0;
			self.restart_scheduled = false;
			self.restart_at_ms = 0;
			self.retry_allowed = true;
			AiEvent event = ai_event_make(AiEventKind.INITIALIZED);
			event.request_id = pending.id;
			event.generation = self.generation;
			self.push_event(event);
		}
	}
	else if (pending.method.compare_to("session/new") == 0)
	{
		String? session_opt = acp_result_session_id(self.allocator, result);
		if (catch err = session_opt)
		{
			self.emit_error_event(
				pending.id,
				pending.method,
				AiErrorKind.PROTOCOL,
				0,
				false,
				"malformed ACP session/new result"
			);
		}
		else
		{
			String new_session = session_opt;
			ai_str_set(&self.session_id, self.allocator, new_session);
			if (new_session.len > 0) new_session.free(self.allocator);
			AcpConfigOptions* options = acp_parse_result_config_options(self.allocator, result);
			if (options != null)
			{
				acp_config_options_copy(&self.config_options, options);
			}
			else
			{
				acp_config_options_clear(&self.config_options);
			}
			ai_str_clear(&self.available_commands_session, self.allocator);
			acp_available_commands_clear(&self.available_commands);
			AiEvent event = ai_event_make(AiEventKind.SESSION_READY);
			event.request_id = pending.id;
			event.generation = self.generation;
			ai_str_set(&event.session_id, self.allocator, self.session_id);
			event.config_options = options;
			self.push_event(event);
		}
	}
	else if (pending.method.compare_to("session/load") == 0)
	{
		if (!result || !result.is_map() || result.is_null())
		{
			self.emit_error_event(
				pending.id,
				pending.method,
				AiErrorKind.PROTOCOL,
				0,
				false,
				"malformed ACP session/load result"
			);
		}
		else
		{
			ai_str_set(&self.session_id, self.allocator, pending.session_id);
			AcpConfigOptions* options = acp_parse_result_config_options(self.allocator, result);
			if (options != null)
			{
				acp_config_options_copy(&self.config_options, options);
			}
			else
			{
				acp_config_options_clear(&self.config_options);
			}
			ai_str_clear(&self.available_commands_session, self.allocator);
			acp_available_commands_clear(&self.available_commands);
			AiEvent event = ai_event_make(AiEventKind.SESSION_READY);
			event.request_id = pending.id;
			event.generation = self.generation;
			ai_str_set(&event.session_id, self.allocator, self.session_id);
			event.config_options = options;
			self.push_event(event);
		}
	}
	else if (pending.method.compare_to("session/set_config_option") == 0)
	{
		if (!result || !result.is_map() || result.is_null())
		{
			self.emit_error_event(
				pending.id,
				pending.method,
				AiErrorKind.PROTOCOL,
				0,
				false,
				"malformed ACP session/set_config_option result"
			);
		}
		else
		{
			AcpConfigOptions* options = acp_parse_result_config_options(self.allocator, result);
			if (options != null)
			{
				acp_config_options_copy(&self.config_options, options);
			}
			AiEvent event = ai_event_make(AiEventKind.CONFIG_OPTIONS);
			event.request_id = pending.id;
			event.generation = self.generation;
			ai_str_set(&event.session_id, self.allocator, pending.session_id);
			event.config_options = options;
			self.push_event(event);
		}
	}
	else if (pending.method.compare_to("session/prompt") == 0)
	{
		String? reason_opt = acp_result_stop_reason(self.allocator, result);
		if (catch err = reason_opt)
		{
			self.cancel_pending_permissions_for_session(pending.session_id);
			self.emit_error_event(
				pending.id,
				pending.method,
				AiErrorKind.PROTOCOL,
				0,
				false,
				"malformed ACP session/prompt result"
			);
		}
		else
		{
			String reason = reason_opt;
			AiEvent event = ai_event_make(AiEventKind.PROMPT_DONE);
			event.request_id = pending.id;
			event.generation = self.generation;
			ai_str_set(&event.session_id, self.allocator, pending.session_id);
			event.stop_reason = reason;
			self.push_event(event);
			self.cancel_pending_permissions_for_session(pending.session_id);
		}
	}
	acp_pending_clear(&pending, self.allocator);
}