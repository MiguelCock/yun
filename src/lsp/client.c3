module yun::lsp;

import std::collections::list;
import std::collections::object;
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