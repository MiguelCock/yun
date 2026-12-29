module yun::ai;

import libc;
import std::collections::list;
import std::core::dstring;
import std::os::posix;
import std::os::process;
import std::thread;
import std::thread::channel;

fn int ai_curl_stdout_reader_main(void* arg)
{
	AiCurlTransport* curl = (AiCurlTransport*)arg;
	char[4096] buffer;
	while (true)
	{
		sz? read = curl.process.read_stdout(&buffer[0], buffer.len);
		if (catch err = read) break;
		if (read <= 0) break;
		String chunk                    = ((String)buffer[0:(usz)read]).copy(mem);
		BufferedChannel{String}* chunks = curl.stdout_chunks;
		if (!chunks)
		{
			chunk.free(mem);
			break;
		}
		if (catch err = chunks.push(chunk))
		{
			chunk.free(mem);
			break;
		}
	}
	if (curl.stdout_chunks) curl.stdout_chunks.close();
	return 0;
}

fn int ai_curl_stderr_reader_main(void* arg)
{
	AiCurlTransport* curl = (AiCurlTransport*)arg;
	char[1024] buffer;
	DString line;
	line.init(mem);
	bool discarding = false;
	while (true)
	{
		sz? read = curl.process.read_stderr(&buffer[0], buffer.len);
		if (catch err = read) break;
		if (read <= 0) break;
		AiLimits limits = curl.limits_snapshot();
		usz max_line    = limits.max_stderr_line_bytes;
		if (max_line == 0) max_line = AI_DEFAULT_MAX_STDERR_LINE_BYTES;
		for (sz i = 0; i < read; i++)
		{
			char c = buffer[i];
			if (c == '\n')
			{
				if (!discarding && line.len() > 0) ai_curl_append_stderr_line(curl, line.str_view());
				line.clear();
				discarding = false;
			}
			else if (c != '\r')
			{
				if (discarding) continue;
				if ((usz)line.len() >= max_line)
				{
					line.clear();
					discarding = true;
				}
				else
				{
					line.append_char(c);
				}
			}
		}
	}
	if (!discarding && line.len() > 0) ai_curl_append_stderr_line(curl, line.str_view());
	line.free();
	return 0;
}

fn void ai_curl_drain_stdout_chunks(AiCurlTransport* curl)
{
	if (!curl.stdout_chunks) return;
	while (true)
	{
		String? maybe = curl.stdout_chunks.try_pop();
		if (catch err = maybe) break;
		String chunk = maybe;
		if (chunk.len > 0) chunk.free(mem);
	}
}

fn void ai_curl_cleanup(AiCurlTransport* curl, bool force_terminate, bool cancelled)
{
	if (curl.finalized && !curl.has_process && !curl.stdout_chunks && curl.temp_config_path.len == 0
		&& curl.temp_body_path.len == 0)
	{
		curl.active = false;
		ai_curl_clear_secrets(curl);
		return;
	}
	curl.active = false;
	if (curl.stdout_chunks) curl.stdout_chunks.close();
	if (curl.has_process)
	{
		int exit_code = 0;
		bool got_exit = false;
		$if env::WIN32:
			bool still_running = true;
			if (force_terminate || cancelled)
			{
				(void)curl.process.terminate();
			}
			else
			{
				for (int attempt = 0; attempt < 200; attempt++)
				{
					bool? running = curl.process.is_running();
					if (catch err = running)
					{
						still_running = false;
						break;
					}
					if (!running)
					{
						still_running = false;
						break;
					}
					thread::sleep_ms(1);
				}
				if (still_running) (void)curl.process.terminate();
			}
			int? joined = curl.process.join();
			if (try code = joined)
			{
				exit_code = (int)code;
				got_exit = true;
			}
		$else
			int child       = (int)curl.process.child;
			bool terminated = false;
			if ((force_terminate || cancelled) && child > 0)
			{
				(void)curl.process.terminate();
				terminated = true;
			}
			bool exited     = false;
			int wait_status = 0;
			int poll_limit  = (force_terminate || cancelled) ? 100 : 200;
			for (int attempt = 0; attempt < poll_limit; attempt++)
			{
				if (child <= 0)
				{
					exited = true;
					break;
				}
				int waited = (int)posix::waitpid((Pid_t)child, &wait_status, posix::WNOHANG);
				if (waited == child)
				{
					exited = true;
					break;
				}
				if (waited < 0)
				{
					exited = true;
					wait_status = 1 << 8;
					break;
				}
				if (attempt + 1 < poll_limit) thread::sleep_ms(1);
			}
			if (!exited && child > 0)
			{
				if (!terminated) (void)curl.process.terminate();
				int waited = (int)posix::waitpid((Pid_t)child, &wait_status, 0);
				exited = true;
				if (waited < 0) wait_status = 1 << 8;
			}
			if (exited && child > 0)
			{
				curl.process.child = 0;
				curl.process.is_alive = false;
				if (posix::wIFEXITED(wait_status))
				{
					exit_code = (int)posix::wEXITSTATUS(wait_status);
					got_exit = true;
				}
				else
				{
					exit_code = 1;
					got_exit = true;
				}
			}
		$endif
		if (got_exit)
		{
			curl.has_exit_code = true;
			curl.exit_code = exit_code;
		}
	}
	if (curl.stdout_started)
	{
		(void)curl.stdout_reader.join();
		curl.stdout_started = false;
	}
	if (curl.stderr_started)
	{
		(void)curl.stderr_reader.join();
		curl.stderr_started = false;
	}
	if (curl.has_process)
	{
		(void)curl.process.destroy();
		curl.has_process = false;
	}
	ai_curl_drain_stdout_chunks(curl);
	if (curl.stdout_chunks)
	{
		curl.stdout_chunks.destroy();
		curl.stdout_chunks = null;
	}
	if (curl.pending_chunk.len > 0)
	{
		curl.pending_chunk.free(mem);
		curl.pending_chunk = "";
	}
	curl.pending_offset = 0;
	(void)ai_curl_clear_temp(curl);
	if (cancelled)
	{
		curl.finish_status = AiHttpIoStatus.CANCELLED;
	}
	else if (!force_terminate && curl.has_exit_code && curl.exit_code != 0)
	{
		AiErrorKind kind = curl.exit_code == 28 ? AiErrorKind.TIMEOUT : AiErrorKind.TRANSPORT;
		String detail    = curl.stderr_capture.len() > 0 ? curl.stderr_capture.str_view() : "curl request failed";
		String formatted = string::format(curl.allocator, "%s (curl exit %d)", detail, curl.exit_code);
		ai_curl_set_error(curl, kind, formatted);
		formatted.free(curl.allocator);
		curl.finish_status = AiHttpIoStatus.ERROR;
	}
	else if (!force_terminate)
	{
		curl.finish_status = AiHttpIoStatus.EOF;
	}
	ai_curl_clear_secrets(curl);
	curl.finalized = true;
}

fn bool AiCurlTransport.start_request(&self, AiHttpRequest* request)
{
	if (self.active || self.has_process || self.stdout_chunks)
	{
		ai_curl_cleanup(self, true, false);
	}
	ai_curl_clear_error(self);
	if (!ai_curl_clear_temp(self))
	{
		ai_curl_set_error(self, AiErrorKind.CONFIG, "failed to remove stale temporary AI request file");
		self.finalized = true;
		return false;
	}
	ai_curl_clear_secrets(self);
	self.cancelled = false;
	self.stopped = false;
	self.finalized = false;
	self.finish_status = AiHttpIoStatus.EOF;
	self.has_exit_code = false;
	self.exit_code = 0;
	self.stderr_capture.clear();
	if (self.pending_chunk.len > 0)
	{
		self.pending_chunk.free(mem);
		self.pending_chunk = "";
	}
	self.pending_offset = 0;
	if (!ai_http_validate_request(request))
	{
		ai_curl_set_error(self, AiErrorKind.CONFIG, "invalid AI HTTP request (URL, method, or headers)");
		self.finalized = true;
		return false;
	}
	String curl_path = "";
	if (self.executable.len > 0)
	{
		if (!ai_find_executable(self.allocator, self.executable, &curl_path))
		{
			if (curl_path.len > 0) curl_path.free(self.allocator);
			ai_curl_set_error(
				self,
				AiErrorKind.CONFIG,
				"curl executable not found; install curl to enable AI model HTTP requests"
			);
			self.finalized = true;
			return false;
		}
	}
	else if (!ai_find_executable(self.allocator, "curl", &curl_path))
	{
		if (curl_path.len > 0) curl_path.free(self.allocator);
		ai_curl_set_error(
			self,
			AiErrorKind.CONFIG,
			"curl executable not found; install curl to enable AI model HTTP requests"
		);
		self.finalized = true;
		return false;
	}
	String temp_error = "";
	if (request.body.len > 0)
	{
		if (!ai_http_temp_write(self.allocator, "body", request.body, &self.temp_body_path, &temp_error))
		{
			curl_path.free(self.allocator);
			ai_curl_set_error(self, AiErrorKind.CONFIG, temp_error);
			(void)ai_curl_clear_temp(self);
			self.finalized = true;
			return false;
		}
	}
	String config = "";
	if (!ai_curl_build_config(self.allocator, request, self.temp_body_path, &config))
	{
		curl_path.free(self.allocator);
		(void)ai_curl_clear_temp(self);
		ai_curl_set_error(self, AiErrorKind.CONFIG, "failed to build curl request configuration");
		self.finalized = true;
		return false;
	}
	bool config_ok = ai_http_temp_write(self.allocator, "cfg", config, &self.temp_config_path, &temp_error);
	config.free(self.allocator);
	if (!config_ok)
	{
		curl_path.free(self.allocator);
		(void)ai_curl_clear_temp(self);
		ai_curl_set_error(self, AiErrorKind.CONFIG, temp_error);
		self.finalized = true;
		return false;
	}
	List{String} argv;
	argv.init(self.allocator);
	ai_curl_build_argv(curl_path, self.temp_config_path, &argv);
	process::SpawnOptions options = process::SpawnOptions.INHERIT_ENV;
	$if env::WIN32:
		options |= process::SpawnOptions.NO_WINDOW;
	$endif
	Process? spawned = process::spawn(
		argv.entries[0:argv.len()],
		options,
		{ },
		process::CAPTURE,
		process::CAPTURE,
		process::CAPTURE
	);
	argv.free();
	curl_path.free(self.allocator);
	if (catch err = spawned)
	{
		(void)ai_curl_clear_temp(self);
		ai_curl_set_error(self, AiErrorKind.TRANSPORT, "failed to start curl process");
		self.finalized = true;
		return false;
	}
	self.process = spawned;
	self.has_process = true;
	ai_curl_capture_secrets(self, request);
	AiLimits limits                  = self.limits_snapshot();
	sz capacity                      = limits.inbound_capacity > 0
		? (sz)limits.inbound_capacity
		: (sz)AI_DEFAULT_INBOUND_CAPACITY;
	BufferedChannel{String}*? chunks = channel::create_buffered{String}(mem, capacity);
	if (catch err = chunks)
	{
		ai_curl_cleanup(self, true, false);
		ai_curl_set_error(self, AiErrorKind.INTERNAL, "failed to create curl output queue");
		self.finalized = true;
		return false;
	}
	self.stdout_chunks = chunks;
	if (catch err = self.stdout_reader.create(&ai_curl_stdout_reader_main, self))
	{
		ai_curl_cleanup(self, true, false);
		ai_curl_set_error(self, AiErrorKind.INTERNAL, "failed to start curl stdout reader");
		self.finalized = true;
		return false;
	}
	self.stdout_started = true;
	if (catch err = self.stderr_reader.create(&ai_curl_stderr_reader_main, self))
	{
		ai_curl_cleanup(self, true, false);
		ai_curl_set_error(self, AiErrorKind.INTERNAL, "failed to start curl stderr reader");
		self.finalized = true;
		return false;
	}
	self.stderr_started = true;
	self.active = true;
	return true;
}