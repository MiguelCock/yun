module yun::ai::http_fake;

import std::collections::list;
import std::core::mem;
import std::math;
import yun::ai;

struct FakeHttpTransport
{
	Allocator allocator;
	AiHttpRequest last_request;
	bool has_request;
	List{String} chunks;
	sz chunk_index;
	usz chunk_offset;
	AiHttpIoStatus terminal;
	String terminal_error;
	AiErrorKind terminal_error_kind;
	bool stall;
	bool alive;
	bool cancelled;
	bool closed;
	bool fail_start;
	String start_error;
	AiErrorKind start_error_kind;
	String last_error;
	AiErrorKind last_error_kind;
	int start_count;
	int cancel_count;
	int close_count;
	ulong chunks_served;
}

fn void fake_http_init(FakeHttpTransport* fake, Allocator allocator)
{
	fake.allocator = allocator;
	fake.last_request.init(allocator);
	fake.has_request = false;
	fake.chunks.init(allocator);
	fake.chunk_index = 0;
	fake.chunk_offset = 0;
	fake.terminal = AiHttpIoStatus.EOF;
	fake.terminal_error = "";
	fake.terminal_error_kind = AiErrorKind.TRANSPORT;
	fake.stall = false;
	fake.alive = true;
	fake.cancelled = false;
	fake.closed = false;
	fake.fail_start = false;
	fake.start_error = "";
	fake.start_error_kind = AiErrorKind.TRANSPORT;
	fake.last_error = "";
	fake.last_error_kind = AiErrorKind.NONE;
	fake.start_count = 0;
	fake.cancel_count = 0;
	fake.close_count = 0;
	fake.chunks_served = 0;
}

fn void fake_http_free(FakeHttpTransport* fake)
{
	fake.last_request.destroy(fake.allocator);
	for (sz i = 0; i < fake.chunks.len(); i++)
	{
		String chunk = fake.chunks.get(i);
		if (chunk.len > 0) chunk.free(fake.allocator);
	}
	fake.chunks.free();
	ai::ai_str_clear(&fake.terminal_error, fake.allocator);
	ai::ai_str_clear(&fake.start_error, fake.allocator);
	ai::ai_str_clear(&fake.last_error, fake.allocator);
}

fn void fake_http_push_chunk(FakeHttpTransport* fake, String chunk)
{
	if (chunk.len == 0) return;
	fake.chunks.push(chunk.copy(fake.allocator));
}

fn void fake_http_set_terminal(FakeHttpTransport* fake, AiHttpIoStatus status, String error, AiErrorKind kind)
{
	fake.terminal = status;
	ai::ai_str_set(&fake.terminal_error, fake.allocator, error);
	fake.terminal_error_kind = kind;
}

fn void fake_http_set_stall(FakeHttpTransport* fake, bool stall)
{
	fake.stall = stall;
}

fn void fake_http_set_alive(FakeHttpTransport* fake, bool alive)
{
	fake.alive = alive;
}

fn void fake_http_fail_start(FakeHttpTransport* fake, String error, AiErrorKind kind)
{
	fake.fail_start = true;
	ai::ai_str_set(&fake.start_error, fake.allocator, error);
	fake.start_error_kind = kind;
}

fn void fake_http_copy_request(FakeHttpTransport* fake, AiHttpRequest* request)
{
	fake.last_request.destroy(fake.allocator);
	fake.last_request.init(fake.allocator);
	fake.last_request.set_method(fake.allocator, request.method);
	fake.last_request.set_url(fake.allocator, request.url);
	fake.last_request.set_body(fake.allocator, request.body);
	fake.last_request.timeout_ms = request.timeout_ms;
	for (sz i = 0; i < request.headers.len(); i++)
	{
		fake.last_request.add_header(fake.allocator, request.headers.get(i).name, request.headers.get(i).value);
	}
	fake.has_request = true;
}

fn bool fake_http_start(void* ctx, AiHttpRequest* request)
{
	FakeHttpTransport* fake = (FakeHttpTransport*)ctx;
	fake.start_count++;
	fake.chunk_index = 0;
	fake.chunk_offset = 0;
	fake.cancelled = false;
	fake.closed = false;
	fake.chunks_served = 0;
	fake_http_copy_request(fake, request);
	if (fake.fail_start)
	{
		fake.alive = false;
		ai::ai_str_set(&fake.last_error, fake.allocator, fake.start_error);
		fake.last_error_kind = fake.start_error_kind;
		return false;
	}
	ai::ai_str_clear(&fake.last_error, fake.allocator);
	fake.last_error_kind = AiErrorKind.NONE;
	fake.alive = true;
	return true;
}

fn AiHttpIoStatus fake_http_read(void* ctx, char* buffer, sz size, sz* out_len)
{
	FakeHttpTransport* fake = (FakeHttpTransport*)ctx;
	*out_len = 0;
	if (fake.cancelled) return AiHttpIoStatus.CANCELLED;
	if (fake.closed) return AiHttpIoStatus.EOF;
	if (size <= 0) return AiHttpIoStatus.WOULD_BLOCK;
	while (fake.chunk_index < fake.chunks.len())
	{
		String chunk  = fake.chunks.get(fake.chunk_index);
		usz remaining = chunk.len - fake.chunk_offset;
		if (remaining == 0)
		{
			fake.chunk_index++;
			fake.chunk_offset = 0;
			continue;
		}
		usz take = math::min((usz)size, remaining);
		mem::copy(buffer, chunk.ptr + fake.chunk_offset, (sz)take);
		*out_len = (sz)take;
		fake.chunk_offset += take;
		fake.chunks_served++;
		if (fake.chunk_offset >= chunk.len)
		{
			fake.chunk_index++;
			fake.chunk_offset = 0;
		}
		return AiHttpIoStatus.DATA;
	}
	if (fake.stall) return AiHttpIoStatus.WOULD_BLOCK;
	if (fake.terminal == AiHttpIoStatus.ERROR)
	{
		ai::ai_str_set(&fake.last_error, fake.allocator, fake.terminal_error);
		fake.last_error_kind = fake.terminal_error_kind;
		return AiHttpIoStatus.ERROR;
	}
	if (fake.terminal == AiHttpIoStatus.CANCELLED) return AiHttpIoStatus.CANCELLED;
	if (fake.terminal == AiHttpIoStatus.WOULD_BLOCK && fake.alive)
	{
		return AiHttpIoStatus.WOULD_BLOCK;
	}
	return AiHttpIoStatus.EOF;
}

fn bool fake_http_alive(void* ctx)
{
	FakeHttpTransport* fake = (FakeHttpTransport*)ctx;
	return fake.alive && !fake.closed && !fake.cancelled;
}

fn void fake_http_cancel(void* ctx)
{
	FakeHttpTransport* fake = (FakeHttpTransport*)ctx;
	fake.cancel_count++;
	fake.cancelled = true;
	fake.alive = false;
}

fn void fake_http_close(void* ctx)
{
	FakeHttpTransport* fake = (FakeHttpTransport*)ctx;
	fake.close_count++;
	fake.closed = true;
	fake.alive = false;
}

fn String fake_http_last_error(void* ctx)
{
	FakeHttpTransport* fake = (FakeHttpTransport*)ctx;
	return fake.last_error;
}

fn AiErrorKind fake_http_last_error_kind(void* ctx)
{
	FakeHttpTransport* fake = (FakeHttpTransport*)ctx;
	return fake.last_error_kind;
}

fn AiHttpTransport fake_http_transport(FakeHttpTransport* fake)
{
	return {
		.ctx = fake,
		.start = &fake_http_start,
		.read = &fake_http_read,
		.is_alive = &fake_http_alive,
		.cancel = &fake_http_cancel,
		.close = &fake_http_close,
		.last_error = &fake_http_last_error,
		.last_error_kind = &fake_http_last_error_kind,
	};
}

fn void fake_http_clear_chunks(FakeHttpTransport* fake)
{
	for (sz i = 0; i < fake.chunks.len(); i++)
	{
		String chunk = fake.chunks.get(i);
		if (chunk.len > 0) chunk.free(fake.allocator);
	}
	fake.chunks.clear();
	fake.chunk_index = 0;
	fake.chunk_offset = 0;
}

fn String request_header(AiHttpRequest* request, String name)
{
	for (sz i = 0; i < request.headers.len(); i++)
	{
		if (ai::ai_http_header_name_equal(request.headers.get(i).name, name))
		{
			return request.headers.get(i).value;
		}
	}
	return "";
}

fn String fake_http_header(FakeHttpTransport* fake, String name)
{
	if (!fake.has_request) return "";
	return request_header(&fake.last_request, name);
}