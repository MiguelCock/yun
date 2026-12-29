module yun::ai;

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