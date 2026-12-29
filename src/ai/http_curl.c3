module yun::ai;

import std::collections::list;
import std::core::dstring;
import std::core::mem;
import std::os::process;
import std::thread;
import std::thread::channel;

struct AiCurlTransport
{
	Allocator allocator;
	AiLimits limits;
	Mutex limits_mutex;
	String executable;
	String last_error;
	AiErrorKind error_kind;
	Process process;
	bool has_process;
	Thread stdout_reader;
	bool stdout_started;
	Thread stderr_reader;
	bool stderr_started;
	BufferedChannel{String}* stdout_chunks;
	String pending_chunk;
	usz pending_offset;
	String temp_config_path;
	String temp_body_path;
	List{String} secrets;
	DString stderr_capture;
	bool active;
	bool cancelled;
	bool stopped;
	bool finalized;
	AiHttpIoStatus finish_status;
	bool has_exit_code;
	int exit_code;
	ulong cancel_count;
	ulong stop_count;
	ulong restart_count;
	ulong temp_cleanup_failures;
}

fn void AiCurlTransport.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.limits = ai_default_limits();
	(void)self.limits_mutex.init();
	self.executable = "";
	self.last_error = "";
	self.error_kind = AiErrorKind.NONE;
	self.has_process = false;
	self.stdout_started = false;
	self.stderr_started = false;
	self.stdout_chunks = null;
	self.pending_chunk = "";
	self.pending_offset = 0;
	self.temp_config_path = "";
	self.temp_body_path = "";
	self.secrets.init(mem, 0);
	self.stderr_capture.init(mem);
	self.active = false;
	self.cancelled = false;
	self.stopped = false;
	self.finalized = true;
	self.finish_status = AiHttpIoStatus.EOF;
	self.has_exit_code = false;
	self.exit_code = 0;
	self.cancel_count = 0;
	self.stop_count = 0;
	self.restart_count = 0;
	self.temp_cleanup_failures = 0;
}

fn void AiCurlTransport.set_limits(&self, AiLimits limits)
{
	AiLimits normalized = ai_normalize_limits(limits);
	self.limits_mutex.lock();
	self.limits = normalized;
	self.limits_mutex.unlock();
}

fn AiLimits AiCurlTransport.limits_snapshot(&self)
{
	self.limits_mutex.lock();
	AiLimits limits = self.limits;
	self.limits_mutex.unlock();
	return limits;
}

fn void AiCurlTransport.set_executable(&self, String path)
{
	ai_str_set(&self.executable, self.allocator, path);
}

fn AiHttpIoStatus AiCurlTransport.read(&self, char* buffer, sz size, sz* out_len)
{
	*out_len = 0;
	if (size <= 0) return AiHttpIoStatus.WOULD_BLOCK;
	if (self.cancelled) return AiHttpIoStatus.CANCELLED;
	if (self.stopped) return AiHttpIoStatus.EOF;
	if (self.pending_chunk.len > 0)
	{
		usz remaining = self.pending_chunk.len - self.pending_offset;
		usz take      = (usz)size < remaining ? (usz)size : remaining;
		mem::copy(buffer, self.pending_chunk.ptr + self.pending_offset, (sz)take);
		*out_len = (sz)take;
		self.pending_offset += take;
		if (self.pending_offset >= self.pending_chunk.len)
		{
			self.pending_chunk.free(mem);
			self.pending_chunk = "";
			self.pending_offset = 0;
		}
		return AiHttpIoStatus.DATA;
	}
	if (!self.stdout_chunks)
	{
		return self.finish_status;
	}
	while (true)
	{
		String? maybe = self.stdout_chunks.try_pop();
		if (catch err = maybe)
		{
			if (err == thread::CHANNEL_EMPTY)
			{
				return AiHttpIoStatus.WOULD_BLOCK;
			}
			if (err == thread::CHANNEL_CLOSED)
			{
				ai_curl_cleanup(self, false, false);
				return self.finish_status;
			}
			ai_curl_cleanup(self, true, false);
			ai_curl_set_error(self, AiErrorKind.TRANSPORT, "failed to read curl output");
			self.finish_status = AiHttpIoStatus.ERROR;
			return AiHttpIoStatus.ERROR;
		}
		String chunk = maybe;
		if (chunk.len == 0)
		{
			chunk.free(mem);
			continue;
		}
		self.pending_chunk = chunk;
		self.pending_offset = 0;
		break;
	}
	usz remaining = self.pending_chunk.len - self.pending_offset;
	usz take      = (usz)size < remaining ? (usz)size : remaining;
	mem::copy(buffer, self.pending_chunk.ptr + self.pending_offset, (sz)take);
	*out_len = (sz)take;
	self.pending_offset += take;
	if (self.pending_offset >= self.pending_chunk.len)
	{
		self.pending_chunk.free(mem);
		self.pending_chunk = "";
		self.pending_offset = 0;
	}
	return AiHttpIoStatus.DATA;
}

fn bool AiCurlTransport.is_alive(&self)
{
	return self.active && !self.finalized && !self.cancelled && !self.stopped;
}

fn void AiCurlTransport.cancel(&self)
{
	self.cancel_count++;
	self.cancelled = true;
	self.stopped = false;
	ai_curl_cleanup(self, true, true);
	self.active = false;
	ai_curl_set_error(self, AiErrorKind.CANCELLED, "AI HTTP request cancelled");
}

fn void AiCurlTransport.stop(&self)
{
	self.stop_count++;
	ai_curl_cleanup(self, true, false);
	self.active = false;
	self.cancelled = false;
	self.stopped = true;
	self.finish_status = AiHttpIoStatus.EOF;
}

fn bool AiCurlTransport.restart(&self, AiHttpRequest* request)
{
	self.stop();
	bool ok = self.start_request(request);
	if (ok) self.restart_count++;
	return ok;
}

fn String AiCurlTransport.last_error_view(&self)
{
	return self.last_error;
}

fn void AiCurlTransport.destroy(&self)
{
	ai_curl_cleanup(self, true, false);
	self.active = false;
	ai_curl_clear_secrets(self);
	self.secrets.free();
	ai_str_clear(&self.executable, self.allocator);
	ai_str_clear(&self.last_error, self.allocator);
	self.stderr_capture.free();
	(void)ai_curl_clear_temp(self);
	if (self.temp_config_path.len > 0)
	{
		self.temp_config_path.free(self.allocator);
		self.temp_config_path = "";
	}
	if (self.temp_body_path.len > 0)
	{
		self.temp_body_path.free(self.allocator);
		self.temp_body_path = "";
	}
	if (self.pending_chunk.len > 0)
	{
		self.pending_chunk.free(mem);
		self.pending_chunk = "";
	}
	self.limits_mutex.destroy();
}

fn bool ai_curl_transport_start(void* ctx, AiHttpRequest* request)
{
	AiCurlTransport* curl = (AiCurlTransport*)ctx;
	return curl.start_request(request);
}

fn AiHttpIoStatus ai_curl_transport_read(void* ctx, char* buffer, sz size, sz* out_len)
{
	AiCurlTransport* curl = (AiCurlTransport*)ctx;
	return curl.read(buffer, size, out_len);
}

fn bool ai_curl_transport_alive(void* ctx)
{
	AiCurlTransport* curl = (AiCurlTransport*)ctx;
	return curl.is_alive();
}

fn void ai_curl_transport_cancel(void* ctx)
{
	AiCurlTransport* curl = (AiCurlTransport*)ctx;
	curl.cancel();
}

fn void ai_curl_transport_close(void* ctx)
{
	AiCurlTransport* curl = (AiCurlTransport*)ctx;
	curl.stop();
}

fn String ai_curl_transport_error(void* ctx)
{
	AiCurlTransport* curl = (AiCurlTransport*)ctx;
	return curl.last_error_view();
}

fn AiErrorKind ai_curl_transport_error_kind(void* ctx)
{
	AiCurlTransport* curl = (AiCurlTransport*)ctx;
	return curl.error_kind;
}

fn AiHttpTransport ai_curl_http_transport(AiCurlTransport* curl)
{
	return {
		.ctx = curl,
		.start = &ai_curl_transport_start,
		.read = &ai_curl_transport_read,
		.is_alive = &ai_curl_transport_alive,
		.cancel = &ai_curl_transport_cancel,
		.close = &ai_curl_transport_close,
		.last_error = &ai_curl_transport_error,
		.last_error_kind = &ai_curl_transport_error_kind,
	};
}