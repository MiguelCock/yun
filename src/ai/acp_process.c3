module yun::ai;

import std::core::dstring;
import std::core::mem::alloc;
import std::os::process;
import std::thread;
import std::thread::channel;

enum AcpInboundKind : int
{
	LINE,
	MALFORMED,
	OVERSIZED,
}

struct AcpInbound
{
	AcpInboundKind kind;
	String payload;
	usz bytes;
}

fn bool acp_process_write(void* ctx, char[] bytes)
{
	Process* proc = (Process*)ctx;
	sz? written   = proc.write_stdin(bytes);
	if (catch err = written) return false;
	return written == bytes.len;
}

fn sz? acp_process_read(void* ctx, char* buffer, sz size)
{
	Process* proc = (Process*)ctx;
	return proc.read_stdout(buffer, size);
}

fn bool acp_process_alive(void* ctx)
{
	Process* proc = (Process*)ctx;
	bool? running = proc.is_running();
	if (catch err = running) return false;
	return running;
}

fn void acp_process_close(void* ctx)
{
	Process* proc = (Process*)ctx;
	(void)proc.terminate();
	bool alive = true;
	for (int attempt = 0; attempt < 100; attempt++)
	{
		bool? running = proc.is_running();
		if (catch err = running)
		{
			alive = false;
			break;
		}
		if (!running)
		{
			alive = false;
			break;
		}
		if (attempt < 99) (void)thread::sleep_ms(1);
	}
	if (alive) (void)proc.join();
	(void)proc.destroy();
	alloc::free(mem, proc);
}

fn int acp_reader_main(void* arg)
{
	AcpClient* client = (AcpClient*)arg;
	DString acc;
	acc.init(mem);
	char[4096] chunk;
	bool discarding = false;
	bool stop       = false;
	while (!stop)
	{
		sz? read = client.transport.read(client.transport.ctx, &chunk[0], chunk.len);
		if (catch err = read) break;
		if (read <= 0) break;
		AiLimits limits = client.limits_snapshot();
		usz offset      = 0;
		usz read_len    = (usz)read;
		while (offset < read_len && !stop)
		{
			if (discarding)
			{
				usz skipped = acp_discard_until_newline(chunk[offset:read_len - offset]);
				if (skipped == 0)
				{
					offset = read_len;
					break;
				}
				offset += skipped;
				discarding = false;
				continue;
			}
			acc.append_bytes(chunk[offset:read_len - offset]);
			offset = read_len;
			while (acc.len() > 0)
			{
				AcpFrame frame = acp_frame_next(acc.str_view(), limits.max_message_bytes);
				if (frame.status == AcpFrameStatus.NEED_MORE) break;
				if (frame.status == AcpFrameStatus.OK)
				{
					String line     = frame.body.copy(mem);
					AcpInbound item = { .kind = AcpInboundKind.LINE, .payload = line, .bytes = frame.consumed };
					if (!client.incoming)
					{
						line.free(mem);
						stop = true;
						break;
					}
					if (catch err = client.incoming.push(item))
					{
						line.free(mem);
						stop = true;
						break;
					}
					acc.delete(0, (sz)frame.consumed);
					continue;
				}
				if (frame.status == AcpFrameStatus.MALFORMED)
				{
					AcpInbound item = {
						.kind = AcpInboundKind.MALFORMED,
						.payload = "",
						.bytes = frame.consumed,
					};
					if (!client.incoming)
					{
						stop = true;
						break;
					}
					if (catch err = client.incoming.push(item))
					{
						stop = true;
						break;
					}
					acc.delete(0, (sz)frame.consumed);
					continue;
				}
				if (frame.status == AcpFrameStatus.TOO_LARGE)
				{
					if (frame.consumed > 0)
					{
						AcpInbound item = {
							.kind = AcpInboundKind.OVERSIZED,
							.payload = "",
							.bytes = frame.consumed,
						};
						if (!client.incoming)
						{
							stop = true;
							break;
						}
						if (catch err = client.incoming.push(item))
						{
							stop = true;
							break;
						}
						acc.delete(0, (sz)frame.consumed);
						continue;
					}
					AcpInbound item = {
						.kind = AcpInboundKind.OVERSIZED,
						.payload = "",
						.bytes = 0,
					};
					if (!client.incoming)
					{
						stop = true;
						break;
					}
					if (catch err = client.incoming.push(item))
					{
						stop = true;
						break;
					}
					acc.clear();
					discarding = true;
					break;
				}
			}
		}
	}
	if (!discarding && acc.len() > 0 && client.incoming)
	{
		AcpInbound item = {
			.kind = AcpInboundKind.MALFORMED,
			.payload = "",
			.bytes = (usz)acc.len(),
		};
		if (catch err = client.incoming.push(item))
		{
		}
	}
	acc.free();
	if (client.incoming) client.incoming.close();
	return 0;
}

fn void acp_stderr_push(AcpClient* client, String line)
{
	if (client.stderr_lines == null)
	{
		if (line.len > 0) line.free(mem);
		return;
	}
	String redacted = ai_redact_text(mem, line);
	if (catch err = client.stderr_lines.try_push(redacted))
	{
		if (redacted.len > 0) redacted.free(mem);
	}
}

fn int acp_stderr_main(void* arg)
{
	AcpClient* client = (AcpClient*)arg;
	Process* proc     = client.process;
	if (!proc)
	{
		if (client.stderr_lines) client.stderr_lines.close();
		return 0;
	}
	DString line;
	line.init(mem);
	char[1024] chunk;
	while (true)
	{
		sz? read = proc.read_stderr(&chunk[0], chunk.len);
		if (catch err = read) break;
		if (read <= 0) break;
		AiLimits limits = client.limits_snapshot();
		for (sz i = 0; i < read; i++)
		{
			char c = chunk[i];
			if (c == '\n')
			{
				if (line.len() > 0) acp_stderr_push(client, line.str_view());
				line.clear();
			}
			else if (c != '\r')
			{
				if ((usz)line.len() < limits.max_stderr_line_bytes)
				{
					line.append_char(c);
				}
			}
		}
	}
	if (line.len() > 0) acp_stderr_push(client, line.str_view());
	line.free();
	if (client.stderr_lines) client.stderr_lines.close();
	return 0;
}

fn bool AcpClient.spawn_process(&self)
{
	if (self.argv.len() == 0)
	{
		self.set_last_error("failed to start ACP agent: empty command");
		return false;
	}
	String[] argv = self.argv.entries[0:self.argv.len()];
	Process? spawned = process::spawn(
		argv,
		process::SpawnOptions.INHERIT_ENV,
		{ },
		process::CAPTURE,
		process::CAPTURE,
		process::CAPTURE
	);
	if (catch err = spawned)
	{
		self.set_last_error("failed to start ACP agent process");
		return false;
	}
	Process* proc = alloc::new(mem, Process);
	*proc = spawned;
	self.process = proc;
	self.transport = {
		.ctx = proc,
		.write = &acp_process_write,
		.read = &acp_process_read,
		.is_alive = &acp_process_alive,
		.close = &acp_process_close,
	};
	return true;
}

fn bool AcpClient.start_threads(&self)
{
	AiLimits limits = self.limits_snapshot();
	BufferedChannel{AcpInbound}*? incoming = channel::create_buffered{AcpInbound}(
		mem,
		(sz)(limits.inbound_capacity > 0 ? limits.inbound_capacity : 1)
	);
	if (catch err = incoming)
	{
		self.set_last_error("failed to create ACP inbound queue");
		return false;
	}
	BufferedChannel{String}*? stderr_lines = channel::create_buffered{String}(
		mem,
		(sz)(limits.stderr_capacity > 0 ? limits.stderr_capacity : 1)
	);
	if (catch err = stderr_lines)
	{
		incoming.destroy();
		self.set_last_error("failed to create ACP stderr queue");
		return false;
	}
	self.incoming = incoming;
	self.stderr_lines = stderr_lines;
	self.inbound_closed = false;
	if (catch err = self.reader.create(&acp_reader_main, self))
	{
		self.incoming.destroy();
		self.incoming = null;
		self.stderr_lines.destroy();
		self.stderr_lines = null;
		self.set_last_error("failed to start ACP reader thread");
		return false;
	}
	self.reader_started = true;
	if (self.process)
	{
		if (catch err = self.stderr_reader.create(&acp_stderr_main, self))
		{
			self.stderr_started = false;
		}
		else
		{
			self.stderr_started = true;
		}
	}
	return true;
}

fn void AcpClient.teardown_io(&self, bool close_attached)
{
	if (self.process) (void)self.process.terminate();
	if (self.incoming) self.incoming.close();
	if (self.stderr_lines) self.stderr_lines.close();
	if (self.reader_started)
	{
		(void)self.reader.join();
		self.reader_started = false;
	}
	if (self.stderr_started)
	{
		(void)self.stderr_reader.join();
		self.stderr_started = false;
	}
	if (self.process)
	{
		if (self.transport.close) self.transport.close(self.transport.ctx);
		self.process = null;
		self.transport = { };
	}
	else if (self.attached && close_attached && self.transport.close)
	{
		self.transport.close(self.transport.ctx);
		self.transport.close = null;
	}
	if (self.incoming)
	{
		while (true)
		{
			AcpInbound? maybe = self.incoming.try_pop();
			if (catch err = maybe) break;
			AcpInbound item = maybe;
			if (item.payload.len > 0) item.payload.free(mem);
		}
		self.incoming.destroy();
		self.incoming = null;
	}
	if (self.stderr_lines)
	{
		while (true)
		{
			String? maybe = self.stderr_lines.try_pop();
			if (catch err = maybe) break;
			String line = maybe;
			if (line.len > 0) line.free(mem);
		}
		self.stderr_lines.destroy();
		self.stderr_lines = null;
	}
	self.inbound_closed = false;
}