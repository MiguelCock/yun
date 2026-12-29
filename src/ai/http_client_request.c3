module yun::ai;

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