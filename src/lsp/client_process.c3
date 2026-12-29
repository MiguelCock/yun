module yun::lsp;

import std::collections::list;
import std::collections::object;
import std::core::dstring;
import std::core::mem::alloc;
import std::io;
import std::os::process;
import std::thread;
import std::thread::channel;

fn bool lsp_process_write(void* ctx, char[] bytes)
{
	Process* proc = (Process*)ctx;
	sz? written   = proc.write_stdin(bytes);
	if (catch err = written) return false;
	return written == bytes.len;
}

fn sz? lsp_process_read(void* ctx, char* buffer, sz size)
{
	Process* proc = (Process*)ctx;
	return proc.read_stdout(buffer, size);
}

fn bool lsp_process_alive(void* ctx)
{
	Process* proc = (Process*)ctx;
	bool? running = proc.is_running();
	if (catch err = running) return false;
	return running;
}

fn void lsp_process_close(void* ctx)
{
	Process* proc = (Process*)ctx;
	(void)proc.terminate();
	(void)proc.destroy();
	alloc::free(mem, proc);
}

fn bool LspClient.spawn(&self, String[] argv)
{
	@pool()
	{
		List{String} args;
		args.init(tmem);
		foreach (String arg : argv) args.push(arg.copy(tmem));
		for (sz i = 0; i < self.argv.len(); i++)
		{
			self.argv[i].free(self.allocator);
		}
		self.argv.clear();
		foreach (String arg : args) self.argv.push(arg.copy(self.allocator));
	};

	String[] spawn_argv = self.argv.entries[0:self.argv.len()];
	Process? spawned = process::spawn(
		spawn_argv,
		process::SpawnOptions.INHERIT_ENV,
		{ },
		process::CAPTURE,
		process::CAPTURE,
		process::CAPTURE
	);
	if (catch err = spawned)
	{
		self.status = LspStatus.ERROR;
		io::eprintfn("LSP: failed to start %s server (%s)", self.language, spawn_argv.len > 0 ? spawn_argv[0] : "");
		return false;
	}
	Process* proc = alloc::new(mem, Process);
	*proc = spawned;
	self.process = proc;
	self.transport = {
		.ctx = proc,
		.write = &lsp_process_write,
		.read = &lsp_process_read,
		.is_alive = &lsp_process_alive,
		.close = &lsp_process_close,
	};
	if (spawn_argv.len > 0) io::eprintfn("LSP: started %s server (%s)", self.language, spawn_argv[0]);
	return true;
}

fn int lsp_reader_main(void* arg)
{
	LspClient* client = (LspClient*)arg;
	DString acc;
	acc.init(mem);
	char[8192] chunk;
	while (true)
	{
		if (!client.transport.is_alive(client.transport.ctx)) break;
		sz? read = client.transport.read(client.transport.ctx, &chunk[0], chunk.len);
		if (catch err = read) break;
		if (read <= 0) break;

		acc.append_bytes(chunk[0:read]);
		while (true)
		{
			usz consumed = 0;
			String? body = jsonrpc_try_parse(acc.str_view(), &consumed);
			if (catch err = body)
			{
				if (consumed > 0)
				{
					if (consumed >= (usz)acc.len())
					{
						acc.clear();
					}
					else
					{
						acc.delete_range(0, (sz)consumed);
					}
					continue;
				}
				break;
			}
			String copy = body.copy(mem);
			(void)client.incoming.push(copy);
			if (consumed >= (usz)acc.len())
			{
				acc.clear();
			}
			else
			{
				acc.delete_range(0, (sz)consumed);
			}
		}
	}
	acc.free();
	client.incoming.close();
	return 0;
}

fn int lsp_stderr_main(void* arg)
{
	LspClient* client = (LspClient*)arg;
	DString line;
	line.init(mem);
	char[1024] chunk;
	while (true)
	{
		if (!client.transport.is_alive(client.transport.ctx)) break;
		Process* proc = client.process;
		if (!proc) break;
		sz? read = proc.read_stderr(&chunk[0], chunk.len);
		if (catch err = read) break;
		if (read <= 0) break;
		for (sz i = 0; i < read; i++)
		{
			if (chunk[i] == '\n')
			{
				(void)client.errors.push(line.str_view().copy(mem));
				line.clear();
			}
			else if (chunk[i] != '\r')
			{
				if (line.len() < 4096) line.append_char(chunk[i]);
			}
		}
	}
	line.free();
	client.errors.close();
	return 0;
}

fn bool LspClient.start_threads(&self)
{
	UnboundedChannel{String}*? incoming = channel::create_unbounded{String}(mem);
	if (catch err = incoming) return false;
	UnboundedChannel{String}*? errors = channel::create_unbounded{String}(mem);
	if (catch err = errors)
	{
		incoming.destroy();
		return false;
	}
	self.incoming = incoming;
	self.errors = errors;

	if (catch err = self.reader.create(&lsp_reader_main, self))
	{
		self.status = LspStatus.ERROR;
		return false;
	}
	self.reader_started = true;

	if (catch err = self.stderr_reader.create(&lsp_stderr_main, self))
	{
		self.stderr_started = false;
	}
	else
	{
		self.stderr_started = true;
	}
	return true;
}

fn void LspClient.stop(&self)
{
	if (self.process) (void)self.process.terminate();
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
		self.transport.close(self.transport.ctx);
		self.process = null;
	}
	if (self.incoming)
	{
		while (true)
		{
			String? queued = self.incoming.try_pop();
			if (catch err = queued) break;
			queued.free(mem);
		}
		self.incoming.destroy();
		self.incoming = null;
	}
	if (self.errors)
	{
		while (true)
		{
			String? queued = self.errors.try_pop();
			if (catch err = queued) break;
			queued.free(mem);
		}
		self.errors.destroy();
		self.errors = null;
	}
	self.status = LspStatus.STOPPED;
}

fn bool LspClient.restart(&self)
{
	self.stop();
	self.restart_scheduled = false;
	self.clear_notifications();
	self.clear_responses();
	self.handshake_done = false;
	self.initialized_sent = false;
	for (sz i = 0; i < self.pending.len(); i++)
	{
		self.pending[i].method.free(self.allocator);
	}
	self.pending.clear();
	lsp_capabilities_free(&self.caps, self.allocator);
	lsp_capabilities_init(&self.caps, self.allocator);
	self.generation++;

	if (!self.spawn(self.argv.entries[0:self.argv.len()])) return false;
	if (!self.start_threads())
	{
		self.stop();
		self.status = LspStatus.ERROR;
		return false;
	}
	@pool()
	{
		Object* params = lsp_initialize_params(tmem, self.root_uri);
		(void)self.send_request("initialize", params);
	};
	if (self.status == LspStatus.ERROR) return false;
	self.status = LspStatus.STARTING;
	return true;
}