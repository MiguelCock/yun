module yun::ai;

import std::collections::object;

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