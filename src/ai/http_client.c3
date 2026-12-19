module yun::ai;

import std::collections::list;
import std::core::dstring;
import std::thread;

const sz AI_HTTP_PUMP_MAX_CHUNKS = 256;
const usz AI_HTTP_PUMP_MAX_BYTES = 1024 * 1024;

enum AiHttpStatus : int
{
	IDLE,
	ACTIVE,
	DONE,
	ERROR,
	CANCELLED,
}

struct AiHttpClient
{
	Allocator allocator;
	AiHttpTransport transport;
	bool transport_engaged;
	AiLimits limits;
	Mutex limits_mutex;
	AiCancellation cancellation;
	long next_request_id;
	AiRequestRef active_request;
	long active_generation;
	AiHttpStatus status;
	AiEventQueue events;
	String last_error;
	String active_secret;
	AiProviderKind provider_kind;
	bool has_provider_kind;
	AiProviderStreamState stream;
	bool stream_initialized;
	AiSseParser sse;
	bool sse_initialized;
	DString response_buf;
	DString error_body;
	bool response_head_done;
	int response_status;
	bool http_error_mode;
	bool deadline_set;
	long deadline_ms;
	long clock_ms;
	bool clock_valid;
	AiHttpRetryPolicy retry_policy;
	AiHttpRetryState retry_state;
	bool terminal_consumed;
	ulong transport_errors;
	ulong protocol_errors;
	bool last_start_error_queued;
	long last_start_error_id;
	long last_start_error_generation;
}

fn void AiHttpClient.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.transport = { };
	self.transport_engaged = false;
	self.limits = ai_default_limits();
	(void)self.limits_mutex.init();
	self.cancellation.init();
	self.next_request_id = 1;
	self.active_request = ai_request_none();
	self.active_generation = 0;
	self.status = AiHttpStatus.IDLE;
	self.events.init(allocator, self.limits.event_capacity);
	self.last_error = "";
	self.active_secret = "";
	self.provider_kind = AiProviderKind.ANTHROPIC;
	self.has_provider_kind = false;
	self.stream = { };
	self.stream_initialized = false;
	self.sse = { };
	self.sse_initialized = false;
	self.response_buf.init(allocator);
	self.error_body.init(allocator);
	self.response_head_done = false;
	self.response_status = 0;
	self.http_error_mode = false;
	self.deadline_set = false;
	self.deadline_ms = 0;
	self.clock_ms = 0;
	self.clock_valid = false;
	self.retry_policy = ai_http_default_retry_policy();
	self.retry_state.init();
	self.terminal_consumed = false;
	self.transport_errors = 0;
	self.protocol_errors = 0;
	self.last_start_error_queued = false;
	self.last_start_error_id = -1;
	self.last_start_error_generation = 0;
}

fn void AiHttpClient.set_transport(&self, AiHttpTransport transport)
{
	if (self.active_request.active() || self.status == AiHttpStatus.ACTIVE || self.transport_engaged)
	{
		self.stop();
	}
	self.transport = transport;
}

fn void AiHttpClient.set_limits(&self, AiLimits limits)
{
	AiLimits normalized = ai_normalize_limits(limits);
	self.limits_mutex.lock();
	self.limits = normalized;
	self.limits_mutex.unlock();
	self.events.capacity = normalized.event_capacity;
}

fn AiLimits AiHttpClient.limits_snapshot(&self)
{
	self.limits_mutex.lock();
	AiLimits snapshot = self.limits;
	self.limits_mutex.unlock();
	return snapshot;
}

fn void AiHttpClient.set_retry_policy(&self, AiHttpRetryPolicy policy)
{
	self.retry_policy = policy;
}

fn void AiHttpClient.reset_retry(&self)
{
	self.retry_state.reset();
}

fn bool AiHttpClient.retry_allowed(&self)
{
	return !self.retry_state.exhausted;
}

fn long AiHttpClient.retry_at_ms(&self)
{
	return self.retry_state.next_retry_at_ms;
}

fn void ai_http_client_set_last_error(AiHttpClient* client, String text)
{
	String redacted = ai_http_redact_with_secret(client.allocator, text, client.active_secret);
	if (client.last_error.len > 0) client.last_error.free(client.allocator);
	client.last_error = redacted;
}

fn void ai_http_client_redact_field(Allocator allocator, String* field, String secret)
{
	if (field.len == 0) return;
	String redacted = ai_http_redact_with_secret(allocator, *field, secret);
	field.free(allocator);
	*field = redacted;
}

fn void AiHttpClient.redact_event(&self, AiEvent* event)
{
	ai_http_client_redact_field(self.allocator, &event.text, self.active_secret);
	ai_http_client_redact_field(self.allocator, &event.stop_reason, self.active_secret);
	ai_http_client_redact_field(self.allocator, &event.usage.cost_currency, self.active_secret);
	if (event.error.message.len > 0)
	{
		ai_http_client_redact_field(self.allocator, &event.error.message, self.active_secret);
	}
}

fn void AiHttpClient.cleanup_active(&self, bool close_transport)
{
	if (self.stream_initialized)
	{
		self.stream.destroy();
		self.stream_initialized = false;
	}
	if (self.sse_initialized)
	{
		self.sse.destroy();
		self.sse_initialized = false;
	}
	if (self.active_secret.len > 0)
	{
		self.active_secret.free(self.allocator);
		self.active_secret = "";
	}
	self.active_request = ai_request_none();
	self.active_generation = 0;
	self.deadline_set = false;
	self.deadline_ms = 0;
	self.response_buf.clear();
	self.error_body.clear();
	self.response_head_done = false;
	self.response_status = 0;
	self.http_error_mode = false;
	if (close_transport && self.transport_engaged && self.transport.close != null)
	{
		self.transport.close(self.transport.ctx);
		self.transport_engaged = false;
	}
}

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

fn AiRequestRef AiHttpClient.start_provider_request(
	&self,
	AiRegistry* registry,
	AiProviderRequestInput* input,
	long now_ms
)
{
	self.clock_ms = now_ms;
	self.clock_valid = true;
	self.last_start_error_queued = false;
	if (self.active_request.active() || self.status == AiHttpStatus.ACTIVE || self.transport_engaged)
	{
		AiEvent overlap = ai_event_make(AiEventKind.ERROR);
		overlap.request_id = -1;
		overlap.generation = self.cancellation.generation;
		overlap.error.set(self.allocator, AiErrorKind.LIMIT, 0, true, "another AI HTTP request is already active");
		(void)self.events.push(overlap);
		self.mark_start_error_event(-1, self.cancellation.generation);
		return ai_request_none();
	}
	AiError build_error;
	build_error.init();
	defer build_error.destroy(self.allocator);
	AiHttpRequest request;
	String secret = "";
	AiProviderKind kind = AiProviderKind.ANTHROPIC;
	bool built = ai_provider_build_request(self.allocator, registry, input, &request, &secret, &kind, &build_error);
	if (!built)
	{
		request.destroy(self.allocator);
		AiErrorKind kind_err = build_error.kind != AiErrorKind.NONE ? build_error.kind : AiErrorKind.CONFIG;
		String message       = build_error.message.len > 0 ? build_error.message : "failed to build AI request";
		self.emit_unattached_error(kind_err, build_error.rpc_code, build_error.retryable, message);
		self.mark_start_error_event(-1, self.cancellation.generation);
		return ai_request_none();
	}
	if (!ai_http_validate_request(&request))
	{
		request.destroy(self.allocator);
		if (secret.len > 0) secret.free(self.allocator);
		self.emit_unattached_error(AiErrorKind.CONFIG, 0, false, "invalid AI HTTP request (URL, method, or headers)");
		self.mark_start_error_event(-1, self.cancellation.generation);
		return ai_request_none();
	}
	AiLimits limits = self.limits_snapshot();
	if (request.body.len > limits.max_message_bytes)
	{
		request.destroy(self.allocator);
		if (secret.len > 0) secret.free(self.allocator);
		self.emit_unattached_error(AiErrorKind.LIMIT, 0, false, "AI request body exceeds size limit");
		self.mark_start_error_event(-1, self.cancellation.generation);
		return ai_request_none();
	}
	long timeout = input.timeout_ms > 0 ? input.timeout_ms : limits.request_timeout_ms;
	if (input.timeout_ms <= 0 && limits.request_timeout_ms <= 0) timeout = 0;
	if (input.timeout_ms > 0 && limits.request_timeout_ms > 0 && timeout > limits.request_timeout_ms)
	{
		timeout = limits.request_timeout_ms;
	}
	request.timeout_ms = timeout;
	if (self.transport.start == null)
	{
		request.destroy(self.allocator);
		if (secret.len > 0) secret.free(self.allocator);
		self.emit_unattached_error(AiErrorKind.CONFIG, 0, false, "AI HTTP transport is not configured");
		self.mark_start_error_event(-1, self.cancellation.generation);
		return ai_request_none();
	}
	long id = self.next_request_id;
	self.next_request_id++;
	long generation = self.cancellation.begin();
	self.active_request = { .id = id, .generation = generation };
	self.active_generation = generation;
	self.active_secret = secret;
	secret = "";
	self.provider_kind = kind;
	self.has_provider_kind = true;
	self.stream.init(self.allocator, kind, id, generation);
	self.stream_initialized = true;
	if (self.sse_initialized) self.sse.destroy();
	self.sse.init(self.allocator, limits.max_message_bytes);
	self.sse_initialized = true;
	self.response_buf.clear();
	self.error_body.clear();
	self.response_head_done = false;
	self.response_status = 0;
	self.http_error_mode = false;
	self.terminal_consumed = false;
	self.deadline_set = timeout > 0;
	self.deadline_ms = self.deadline_set ? now_ms + timeout : 0;
	self.transport_errors = 0;
	self.protocol_errors = 0;
	bool started = self.transport.start(self.transport.ctx, &request);
	request.destroy(self.allocator);
	if (!started)
	{
		AiErrorKind kind_err = AiErrorKind.TRANSPORT;
		String message       = "failed to start AI HTTP request";
		if (self.transport.last_error_kind != null)
		{
			AiErrorKind reported = self.transport.last_error_kind(self.transport.ctx);
			if (reported != AiErrorKind.NONE) kind_err = reported;
		}
		if (self.transport.last_error != null)
		{
			String detail = self.transport.last_error(self.transport.ctx);
			if (detail.len > 0) message = detail;
		}
		bool retryable = kind_err == AiErrorKind.TRANSPORT || kind_err == AiErrorKind.TIMEOUT;
		self.emit_stream_error(kind_err, 0, retryable, message);
		self.mark_start_error_event(id, generation);
		return ai_request_none();
	}
	self.transport_engaged = true;
	self.status = AiHttpStatus.ACTIVE;
	return { .id = id, .generation = generation };
}

fn void AiHttpClient.handle_timeout(&self)
{
	if (self.transport_engaged && self.transport.cancel != null)
	{
		self.transport.cancel(self.transport.ctx);
	}
	self.emit_stream_error(AiErrorKind.TIMEOUT, 0, true, "AI model request timed out");
}

fn sz AiHttpClient.pump(&self, long now_ms)
{
	self.clock_ms = now_ms;
	self.clock_valid = true;
	if (self.status != AiHttpStatus.ACTIVE || !self.active_request.active()) return 0;
	if (!self.cancellation.is_current(self.active_generation))
	{
		if (self.transport_engaged && self.transport.cancel != null)
		{
			self.transport.cancel(self.transport.ctx);
		}
		self.cleanup_active(true);
		self.status = AiHttpStatus.CANCELLED;
		return 0;
	}
	sz handled     = 0;
	usz bytes_read = 0;
	char[4096] buffer;
	while (self.status == AiHttpStatus.ACTIVE && self.active_request.active() && self.cancellation.is_current(
		self.active_generation
	))
	{
		if (self.deadline_set && now_ms >= self.deadline_ms)
		{
			self.handle_timeout();
			break;
		}
		if (handled >= AI_HTTP_PUMP_MAX_CHUNKS || bytes_read >= AI_HTTP_PUMP_MAX_BYTES)
		{
			break;
		}
		if (!self.transport_engaged || self.transport.read == null)
		{
			self.emit_stream_error(AiErrorKind.TRANSPORT, 0, true, "AI HTTP transport is not connected");
			break;
		}
		sz got            = 0;
		AiHttpIoStatus io = self.transport.read(self.transport.ctx, &buffer[0], buffer.len, &got);
		if (!self.cancellation.is_current(self.active_generation))
		{
			if (self.transport_engaged && self.transport.cancel != null)
			{
				self.transport.cancel(self.transport.ctx);
			}
			self.cleanup_active(true);
			self.status = AiHttpStatus.CANCELLED;
			break;
		}
		if (io == AiHttpIoStatus.DATA)
		{
			if (got <= 0) break;
			handled++;
			bytes_read += (usz)got;
			self.consume_bytes(buffer[0:(usz)got]);
			if (self.status != AiHttpStatus.ACTIVE) break;
			continue;
		}
		if (io == AiHttpIoStatus.WOULD_BLOCK)
		{
			break;
		}
		if (io == AiHttpIoStatus.EOF)
		{
			handled++;
			self.consume_eof();
			break;
		}
		if (io == AiHttpIoStatus.ERROR)
		{
			handled++;
			self.emit_transport_error();
			break;
		}
		if (io == AiHttpIoStatus.CANCELLED)
		{
			handled++;
			self.emit_stream_error(AiErrorKind.CANCELLED, 0, false, "AI HTTP request cancelled");
			if (self.status == AiHttpStatus.ERROR)
			{
				self.status = AiHttpStatus.CANCELLED;
			}
			break;
		}
	}
	if (self.status == AiHttpStatus.ACTIVE && self.active_request.active() && self.cancellation.is_current(
		self.active_generation
	))
	{
		if (self.deadline_set && now_ms >= self.deadline_ms)
		{
			self.handle_timeout();
			return handled;
		}
		if (self.transport_engaged && self.transport.is_alive != null && !self.transport.is_alive(self.transport.ctx))
		{
			self.emit_stream_error(AiErrorKind.TRANSPORT, 0, true, "AI HTTP transport stopped unexpectedly");
		}
	}
	return handled;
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

fn void AiHttpClient.cancel(&self)
{
	long generation = self.cancellation.cancel();
	if (self.active_request.active() || self.status == AiHttpStatus.ACTIVE || self.transport_engaged)
	{
		long request_id = self.active_request.id;
		if (self.transport_engaged && self.transport.cancel != null)
		{
			self.transport.cancel(self.transport.ctx);
		}
		AiEvent event = ai_event_make(AiEventKind.ERROR);
		event.request_id = request_id;
		event.generation = generation;
		event.error.set(self.allocator, AiErrorKind.CANCELLED, 0, false, "AI request cancelled");
		if (event.error.message.len > 0) ai_http_client_set_last_error(self, event.error.message);
		(void)self.events.push(event);
		self.terminal_consumed = true;
		self.cleanup_active(true);
		self.status = AiHttpStatus.CANCELLED;
	}
}

fn void AiHttpClient.stop(&self)
{
	if (self.active_request.active() || self.status == AiHttpStatus.ACTIVE || self.transport_engaged)
	{
		(void)self.cancellation.cancel();
		if (self.status == AiHttpStatus.ACTIVE) self.status = AiHttpStatus.IDLE;
		self.terminal_consumed = false;
		self.cleanup_active(true);
	}
	else
	{
		self.cleanup_active(false);
		self.status = AiHttpStatus.IDLE;
	}
}

fn void AiHttpClient.shutdown(&self)
{
	self.stop();
}

fn void AiHttpClient.destroy(&self)
{
	self.stop();
	if (self.stream_initialized)
	{
		self.stream.destroy();
		self.stream_initialized = false;
	}
	if (self.sse_initialized)
	{
		self.sse.destroy();
		self.sse_initialized = false;
	}
	ai_str_clear(&self.last_error, self.allocator);
	ai_str_clear(&self.active_secret, self.allocator);
	self.response_buf.free();
	self.error_body.free();
	self.events.destroy();
	self.limits_mutex.destroy();
}