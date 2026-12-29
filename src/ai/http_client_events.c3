module yun::ai;

import std::collections::list;

fn void AiHttpClient.push_error_event(
	&self,
	long request_id,
	long generation,
	AiErrorKind kind,
	int rpc_code,
	bool retryable,
	String message
)
{
	AiEvent event = ai_event_make(AiEventKind.ERROR);
	event.request_id = request_id;
	event.generation = generation;
	event.error.set(self.allocator, kind, rpc_code, retryable, message);
	(void)self.events.push(event);
}

fn void AiHttpClient.emit_unattached_error(&self, AiErrorKind kind, int rpc_code, bool retryable, String message)
{
	AiEvent event = ai_event_make(AiEventKind.ERROR);
	event.request_id = -1;
	event.generation = self.cancellation.generation;
	event.error.set(self.allocator, kind, rpc_code, retryable, message);
	if (event.error.message.len > 0) ai_http_client_set_last_error(self, event.error.message);
	(void)self.events.push(event);
	self.status = AiHttpStatus.ERROR;
}

fn void AiHttpClient.mark_start_error_event(&self, long request_id, long generation)
{
	self.last_start_error_id = request_id;
	self.last_start_error_generation = generation;
	self.last_start_error_queued = true;
}

fn bool AiHttpClient.take_last_start_error_event(&self, AiEvent* out)
{
	if (!self.last_start_error_queued) return false;
	self.last_start_error_queued = false;
	return self.events.take_last_error(self.last_start_error_id, self.last_start_error_generation, out);
}

fn void AiHttpClient.consume_provider_events(&self, List{AiEvent}* list)
{
	bool overflow = false;
	for (sz i = 0; i < list.len(); i++)
	{
		AiEvent event = list.get(i);
		if (self.terminal_consumed)
		{
			event.destroy(self.allocator);
			continue;
		}
		self.redact_event(&event);
		bool is_error = event.kind == AiEventKind.ERROR;
		bool is_done  = event.kind == AiEventKind.PROMPT_DONE;
		if (is_done && self.events.len() >= (sz)self.events.capacity)
		{
			event.destroy(self.allocator);
			event = ai_event_make(AiEventKind.ERROR);
			event.request_id = self.active_request.id;
			event.generation = self.active_request.generation;
			event.error.set(self.allocator, AiErrorKind.LIMIT, 0, false, "AI event queue exceeded capacity");
			self.protocol_errors++;
			is_error = true;
			is_done = false;
		}
		if (is_error)
		{
			if (event.error.message.len > 0) ai_http_client_set_last_error(self, event.error.message);
			(void)self.retry_state.record_failure(self.clock_ms, event.error.retryable, self.retry_policy);
		}
		else if (is_done)
		{
			self.retry_state.record_success();
		}
		bool pushed = self.events.push(event);
		if (!pushed)
		{
			overflow = true;
			for (sz j = i + 1; j < list.len(); j++)
			{
				list.get(j).destroy(self.allocator);
			}
			break;
		}
		if (is_error || is_done)
		{
			self.terminal_consumed = true;
			self.status = is_error ? AiHttpStatus.ERROR : AiHttpStatus.DONE;
			self.cleanup_active(true);
		}
	}
	list.clear();
	if (overflow)
	{
		self.emit_stream_error(AiErrorKind.LIMIT, 0, false, "AI event queue exceeded capacity");
	}
}

fn void AiHttpClient.emit_stream_error(&self, AiErrorKind kind, int rpc_code, bool retryable, String message)
{
	if (kind == AiErrorKind.PROTOCOL || kind == AiErrorKind.LIMIT) self.protocol_errors++;
	List{AiEvent} list;
	list.init(self.allocator);
	AiEvent event = ai_event_make(AiEventKind.ERROR);
	event.request_id = self.active_request.id;
	event.generation = self.active_request.generation;
	event.error.set(self.allocator, kind, rpc_code, retryable, message);
	list.push(event);
	self.consume_provider_events(&list);
	list.free();
}

fn void AiHttpClient.emit_transport_error(&self)
{
	self.transport_errors++;
	AiErrorKind kind = AiErrorKind.TRANSPORT;
	String message   = "AI HTTP transport failed";
	if (self.transport.last_error_kind != null)
	{
		AiErrorKind reported = self.transport.last_error_kind(self.transport.ctx);
		if (reported != AiErrorKind.NONE) kind = reported;
	}
	if (self.transport.last_error != null)
	{
		String detail = self.transport.last_error(self.transport.ctx);
		if (detail.len > 0) message = detail;
	}
	bool retryable = kind == AiErrorKind.TRANSPORT || kind == AiErrorKind.TIMEOUT;
	self.emit_stream_error(kind, 0, retryable, message);
}

fn void ai_http_sse_events_destroy(List{AiSseEvent}* events, Allocator allocator)
{
	for (sz i = 0; i < events.len(); i++)
	{
		events.get(i).destroy(allocator);
	}
	events.clear();
	events.free();
}

fn void AiHttpClient.consume_sse_events(&self, List{AiSseEvent}* sse_events)
{
	for (sz i = 0; i < sse_events.len(); i++)
	{
		AiSseEvent item = sse_events.get(i);
		if (self.status != AiHttpStatus.ACTIVE || self.terminal_consumed)
		{
			item.destroy(self.allocator);
			continue;
		}
		List{AiEvent} events;
		events.init(self.allocator);
		ai_provider_stream_parse(&self.stream, item.event, item.data, &events);
		item.destroy(self.allocator);
		self.consume_provider_events(&events);
		events.free();
	}
	sse_events.clear();
}

fn bool AiHttpClient.sse_parse_failed(&self)
{
	return self.sse.malformed_lines > 0 || self.sse.oversized_lines > 0 || self.sse.oversized_events > 0;
}

fn void AiHttpClient.handle_sse_parse_failure(&self)
{
	bool limit = self.sse.oversized_lines > 0 || self.sse.oversized_events > 0;
	self.emit_stream_error(
		limit ? AiErrorKind.LIMIT : AiErrorKind.PROTOCOL,
		0,
		false,
		limit ? "oversized model stream line or event" : "malformed model stream line"
	);
}

fn void AiHttpClient.consume_bytes(&self, char[] bytes)
{
	usz offset = 0;
	if (!self.response_head_done)
	{
		while (offset < bytes.len && !self.response_head_done)
		{
			if (self.status != AiHttpStatus.ACTIVE) return;
			if ((usz)self.response_buf.len() >= AI_HTTP_DEFAULT_MAX_HEADER_BYTES)
			{
				self.emit_stream_error(AiErrorKind.LIMIT, 0, false, "HTTP response headers exceed size limit");
				return;
			}
			self.response_buf.append_char(bytes[offset]);
			offset++;
			String view   = self.response_buf.str_view();
			bool end_crlf = view.len >= 4 && view[view.len - 4] == '\r' && view[view.len - 3] == '\n'
				&& view[view.len - 2] == '\r'
				&& view[view.len - 1] == '\n';
			bool end_lf   = view.len >= 2 && view[view.len - 2] == '\n' && view[view.len - 1] == '\n';
			if (!end_crlf && !end_lf) continue;
			usz trim    = end_crlf ? 4 : 2;
			String raw  = view[0:view.len - trim];
			AiHttpResponseHead head;
			bool parsed = ai_http_parse_head(self.allocator, raw, &head);
			if (!parsed)
			{
				self.response_buf.clear();
				self.emit_stream_error(AiErrorKind.PROTOCOL, 0, false, "malformed HTTP response headers");
				return;
			}
			int status = head.status;
			head.destroy(self.allocator);
			self.response_buf.clear();
			if (status >= 100 && status <= 199 && status != 101) continue;
			self.response_status = status;
			self.response_head_done = true;
			if (status < 200 || status >= 300)
			{
				self.http_error_mode = true;
				self.error_body.clear();
			}
		}
	}
	if (self.status != AiHttpStatus.ACTIVE || offset >= bytes.len) return;
	if (!self.response_head_done) return;
	if (self.http_error_mode)
	{
		AiLimits limits = self.limits_snapshot();
		usz cap         = AI_HTTP_DEFAULT_MAX_ERROR_BODY_BYTES;
		if (limits.max_message_bytes > 0 && limits.max_message_bytes < cap)
		{
			cap = limits.max_message_bytes;
		}
		usz room = (usz)self.error_body.len() < cap ? cap - (usz)self.error_body.len() : 0;
		if (room > 0)
		{
			usz remaining = bytes.len - offset;
			usz take      = remaining < room ? remaining : room;
			self.error_body.append_bytes(bytes[offset:take]);
		}
		return;
	}
	List{AiSseEvent} sse_events;
	sse_events.init(self.allocator);
	self.sse.feed(self.allocator, bytes[offset:bytes.len - offset], &sse_events);
	if (self.sse_parse_failed())
	{
		ai_http_sse_events_destroy(&sse_events, self.allocator);
		self.handle_sse_parse_failure();
		return;
	}
	self.consume_sse_events(&sse_events);
	sse_events.free();
}

fn void AiHttpClient.consume_eof(&self)
{
	if (self.status != AiHttpStatus.ACTIVE || self.terminal_consumed) return;
	if (!self.response_head_done)
	{
		if (self.response_buf.len() == 0)
		{
			self.emit_stream_error(AiErrorKind.PROTOCOL, 0, false, "empty HTTP response");
		}
		else
		{
			self.emit_stream_error(AiErrorKind.PROTOCOL, 0, false, "incomplete HTTP response headers");
		}
		return;
	}
	if (self.http_error_mode)
	{
		AiError error = { };
		ai_provider_http_error(
			self.allocator,
			self.provider_kind,
			self.active_secret,
			self.response_status,
			self.error_body.str_view(),
			&error
		);
		List{AiEvent} events;
		events.init(self.allocator);
		AiEvent event = ai_event_make(AiEventKind.ERROR);
		event.request_id = self.active_request.id;
		event.generation = self.active_request.generation;
		event.error = error;
		events.push(event);
		self.consume_provider_events(&events);
		events.free();
		return;
	}
	List{AiSseEvent} sse_events;
	sse_events.init(self.allocator);
	self.sse.finish(self.allocator, &sse_events);
	if (self.sse_parse_failed())
	{
		ai_http_sse_events_destroy(&sse_events, self.allocator);
		self.handle_sse_parse_failure();
		return;
	}
	self.consume_sse_events(&sse_events);
	sse_events.free();
	if (self.status == AiHttpStatus.ACTIVE && !self.terminal_consumed)
	{
		List{AiEvent} events;
		events.init(self.allocator);
		ai_provider_stream_finish(&self.stream, &events);
		self.consume_provider_events(&events);
		events.free();
	}
	if (self.status == AiHttpStatus.ACTIVE && !self.terminal_consumed)
	{
		self.emit_stream_error(AiErrorKind.PROTOCOL, 0, false, "model response stream did not complete");
	}
}

fn bool AiHttpClient.take_event(&self, AiEvent* out)
{
	return self.events.pop(out);
}

fn bool AiHttpClient.take_error_for_request(&self, long request_id, AiEvent* out)
{
	for (sz i = 0; i < self.events.items.len(); i++)
	{
		AiEvent* item = &self.events.items[i];
		if (item.kind != AiEventKind.ERROR) continue;
		if (item.request_id >= 0 && item.request_id != request_id) continue;
		*out = self.events.items[i];
		self.events.items.remove_at(i);
		return true;
	}
	return false;
}

fn ulong AiHttpClient.dropped_events(&self)
{
	return self.events.dropped;
}

fn sz AiHttpClient.queued_events(&self)
{
	return self.events.len();
}

fn long AiHttpClient.request_id(&self)
{
	return self.active_request.id;
}

fn long AiHttpClient.generation(&self)
{
	return self.active_generation;
}