module yun::lsp;

import std::collections::list;
import std::collections::object;
import std::core::dstring;
import std::core::mem::alloc;
import std::encoding::json;
import std::io;
import std::os::env;
import std::os::process;
import std::thread;
import std::thread::channel;

alias LspWriteFn = fn bool(void* ctx, char[] bytes);
alias LspReadFn = fn sz?(void* ctx, char* buffer, sz size);
alias LspAliveFn = fn bool(void* ctx);
alias LspCloseFn = fn void(void* ctx);

struct LspTransport
{
	void* ctx;
	LspWriteFn write;
	LspReadFn read;
	LspAliveFn is_alive;
	LspCloseFn close;
}

enum LspStatus : int
{
	STOPPED,
	STARTING,
	READY,
	ERROR,
}

struct LspRequestRef
{
	long owner;
	long generation;
	int id;
}

fn LspRequestRef lsp_request_none()
{
	return { .owner = 0, .generation = 0, .id = -1 };
}

fn bool lsp_request_active(LspRequestRef request)
{
	return request.id >= 0;
}

struct LspPending
{
	int id;
	long generation;
	String method;
}

struct LspNotification
{
	String method;
	Object* message;
}

struct LspResponse
{
	int id;
	long generation;
	String method;
	Object* message;
	bool is_error;
}

struct LspClient
{
	Allocator allocator;
	LspTransport transport;
	LspStatus status;
	String language;
	String root_uri;
	Process* process;
	Thread reader;
	bool reader_started;
	Thread stderr_reader;
	bool stderr_started;
	UnboundedChannel{String}* incoming;
	UnboundedChannel{String}* errors;
	int next_id;
	long owner_id;
	long generation;
	int init_failures;
	bool restart_scheduled;
	bool handshake_done;
	bool initialized_sent;
	List{LspPending} pending;
	List{String} argv;
	List{LspNotification} notifications;
	List{LspResponse} responses;
	LspCapabilities caps;
	String last_error;
	double backoff;
	double restart_at;
}

bool g_lsp_debug_checked = false;
bool g_lsp_debug         = false;
long g_lsp_next_owner_id = 1;

fn bool lsp_debug()
{
	if (!g_lsp_debug_checked)
	{
		g_lsp_debug_checked = true;
		String? value = env::get_var(mem, "YUN_LSP_DEBUG");
		if (try v = value)
		{
			g_lsp_debug = v.len > 0 && v.compare_to("0") != 0;
			v.free(mem);
		}
	}
	return g_lsp_debug;
}

fn void LspClient.init(&self, Allocator allocator, String language, String root_uri)
{
	self.allocator = allocator;
	self.transport = { };
	self.status = LspStatus.STOPPED;
	self.language = language.copy(allocator);
	self.root_uri = root_uri.copy(allocator);
	self.process = null;
	self.reader_started = false;
	self.stderr_started = false;
	self.incoming = null;
	self.errors = null;
	self.next_id = 1;
	self.owner_id = g_lsp_next_owner_id;
	g_lsp_next_owner_id++;
	self.generation = 0;
	self.init_failures = 0;
	self.restart_scheduled = false;
	self.handshake_done = false;
	self.initialized_sent = false;
	self.pending.init(allocator);
	self.argv.init(allocator);
	self.notifications.init(allocator);
	self.responses.init(allocator);
	lsp_capabilities_init(&self.caps, allocator);
	self.last_error = "";
	self.backoff = 0.0;
	self.restart_at = 0.0;
}

fn void LspClient.clear_notifications(&self)
{
	for (sz i = 0; i < self.notifications.len(); i++)
	{
		self.notifications[i].method.free(self.allocator);
		self.notifications[i].message.free();
	}
	self.notifications.clear();
}

fn void LspClient.clear_responses(&self)
{
	for (sz i = 0; i < self.responses.len(); i++)
	{
		self.responses[i].method.free(self.allocator);
		self.responses[i].message.free();
	}
	self.responses.clear();
}

fn void LspClient.set_last_error(&self, String text)
{
	if (self.last_error.len) self.last_error.free(self.allocator);
	self.last_error = text.copy(self.allocator);
}

fn void LspClient.destroy(&self)
{
	self.stop();
	self.clear_notifications();
	self.clear_responses();
	for (sz i = 0; i < self.pending.len(); i++)
	{
		self.pending[i].method.free(self.allocator);
	}
	self.pending.free();
	self.notifications.free();
	self.responses.free();
	lsp_capabilities_free(&self.caps, self.allocator);
	self.language.free(self.allocator);
	self.root_uri.free(self.allocator);
	for (sz i = 0; i < self.argv.len(); i++)
	{
		self.argv[i].free(self.allocator);
	}
	self.argv.free();
	if (self.last_error.len) self.last_error.free(self.allocator);
}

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

fn bool LspClient.send_raw(&self, Allocator allocator, String json)
{
	String frame = jsonrpc_encode(allocator, json);
	return self.transport.write(self.transport.ctx, frame.ptr[0:frame.len]);
}

fn LspRequestRef LspClient.send_request(&self, String method, Object* params)
{
	int id = self.next_id;
	self.next_id++;
	if (lsp_debug()) io::eprintfn("LSP[%s] -> %s (#%d)", self.language, method, id);
	@pool()
	{
		String json = lsp_message(tmem, true, id, method, params);
		if (!self.send_raw(tmem, json)) self.status = LspStatus.ERROR;
	};
	self.pending.push({ .id = id, .generation = self.generation, .method = method.copy(self.allocator) });
	return { .owner = self.owner_id, .generation = self.generation, .id = id };
}

fn void LspClient.send_notification(&self, String method, Object* params)
{
	if (lsp_debug()) io::eprintfn("LSP[%s] -> %s", self.language, method);
	@pool()
	{
		String json = lsp_message(tmem, false, 0, method, params);
		if (!self.send_raw(tmem, json)) self.status = LspStatus.ERROR;
	};
}

fn void LspClient.send_response(&self, long id, String result_json)
{
	@pool()
	{
		String json = lsp_response_message(tmem, id, result_json);
		if (!self.send_raw(tmem, json)) self.status = LspStatus.ERROR;
	};
}

fn void LspClient.pump(&self)
{
	if (self.incoming)
	{
		while (true)
		{
			String? raw = self.incoming.try_pop();
			if (catch err = raw) break;
			self.handle_message(raw);
			raw.free(mem);
		}
	}
	if (self.errors)
	{
		while (true)
		{
			String? line = self.errors.try_pop();
			if (catch err = line) break;
			if (lsp_debug()) io::eprintfn("LSP[%s] %s", self.language, line);
			self.set_last_error(line);
			line.free(mem);
		}
	}
}

fn long? lsp_message_id(Object* id_obj)
{
	if (!id_obj.is_int()) return TYPE_MISMATCH~;
	if (id_obj.i > long::max || id_obj.i < long::min) return TYPE_MISMATCH~;
	return id_obj.to_value(long);
}

fn void LspClient.resolve_pending(&self, int id, Object* message)
{
	sz pending_index = -1;
	for (sz i = 0; i < self.pending.len(); i++)
	{
		if (self.pending[i].id != id) continue;
		if (self.pending[i].generation != self.generation)
		{
			io::eprintfn("LSP: %s ignoring response #%d from stale server generation", self.language, id);
			message.free();
			return;
		}
		pending_index = i;
		break;
	}
	if (pending_index < 0)
	{
		io::eprintfn("LSP: %s ignoring response for unknown request #%d", self.language, id);
		message.free();
		return;
	}
	String method = self.pending[pending_index].method;

	if (message.has_key("error"))
	{
		String msg       = "";
		int code         = 0;
		Object*? err_opt = message.get("error");
		if (try err = err_opt)
		{
			if (err.is_map())
			{
				Object*? code_opt = err.get("code");
				if (try code_obj = code_opt)
				{
					int? parsed = code_obj.to_value(int);
					if (try value = parsed) code = value;
				}
				Object*? m_opt = err.get("message");
				if (try m = m_opt)
				{
					if (m.is_string()) msg = m.s;
				}
			}
		}
		io::eprintfn("LSP: %s %s error (%d): %s", self.language, method, code, msg);
		@pool()
		{
			String detail = string::format(tmem, "%s error (%d): %s", method, code, msg);
			self.set_last_error(detail);
		};
		if (method.compare_to("initialize") == 0)
		{
			self.status = LspStatus.ERROR;
			self.init_failures++;
			self.restart_scheduled = false;
			self.handshake_done = false;
			message.free();
		}
		else
		{
			self.responses.push(
				{
					.id = id,
					.generation = self.generation,
					.method = method.copy(self.allocator),
					.message = message,
					.is_error = true,
				}
			);
		}
	}
	else if (method.compare_to("initialize") == 0)
	{
		Object*? result_opt = message.get("result");
		if (try result = result_opt)
		{
			lsp_parse_capabilities(self.allocator, result, &self.caps);
		}
		io::eprintfn(
			"LSP: %s ready (hover=%b definition=%b completion=%b)",
			self.language,
			self.caps.hover,
			self.caps.definition,
			self.caps.completion
		);
		self.handshake_done = true;
		message.free();
	}
	else
	{
		self.responses.push(
			{
				.id = id,
				.generation = self.generation,
				.method = method.copy(self.allocator),
				.message = message,
			}
		);
	}

	self.pending[pending_index].method.free(self.allocator);
	self.pending.remove_at(pending_index);
}

fn void LspClient.handle_server_request(&self, long id, String method, Object* message)
{
	@pool()
	{
		if (method.compare_to("workspace/configuration") == 0)
		{
			int count           = 0;
			Object*? params_opt = message.get("params");
			if (try params = params_opt)
			{
				if (params.is_map())
				{
					Object*? items_opt = params.get("items");
					if (try items = items_opt)
					{
						if (items.is_array()) count = (int)items.get_len();
					}
				}
			}
			DString out;
			out.init(tmem, (usz)count * 5 + 3);
			out.append_char('[');
			for (int i = 0; i < count; i++)
			{
				if (i > 0) out.append_char(',');
				out.append_string("{}");
			}
			out.append_char(']');
			self.send_response(id, out.str_view());
			out.free();
		}
		else if (method.compare_to("workspace/applyEdit") == 0)
		{
			self.send_response(id, "{\"applied\":false}");
		}
		else
		{
			self.send_response(id, "null");
		}
	};
	message.free();
}

fn void LspClient.handle_message(&self, String json)
{
	Object*? parsed = json::parse(self.allocator, json);
	if (catch err = parsed) return;
	Object* message = parsed;
	if (!message.is_map())
	{
		message.free();
		return;
	}

	if (lsp_debug())
	{
		Object*? method_opt = message.get("method");
		if (try method = method_opt)
		{
			if (method.is_string()) io::eprintfn("LSP[%s] <- %s", self.language, method.s);
		}
		else
		{
			Object*? id_opt = message.get("id");
			if (try id_obj = id_opt)
			{
				long? id = lsp_message_id(id_obj);
				if (try value = id)
				{
					io::eprintfn("LSP[%s] <- response #%d", self.language, value);
				}
			}
		}
	}

	Object*? method_opt = message.get("method");
	if (try method = method_opt)
	{
		if (!method.is_string())
		{
			message.free();
			return;
		}
		Object*? id_opt = message.get("id");
		if (try id_obj = id_opt)
		{
			long? id = lsp_message_id(id_obj);
			if (try value = id)
			{
				self.handle_server_request(value, method.s, message);
				return;
			}
		}
		self.notifications.push({ .method = method.s.copy(self.allocator), .message = message });
		return;
	}

	Object*? id_opt = message.get("id");
	if (try id_obj = id_opt)
	{
		long? id = lsp_message_id(id_obj);
		if (try value = id)
		{
			if (value < int::min || value > int::max)
			{
				io::eprintfn("LSP: %s ignoring response with out-of-range id", self.language);
			}
			else
			{
				self.resolve_pending((int)value, message);
				return;
			}
		}
		else
		{
			io::eprintfn("LSP: %s ignoring response with non-numeric id", self.language);
		}
	}
	message.free();
}