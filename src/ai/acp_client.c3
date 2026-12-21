module yun::ai;

import std::collections::list;
import std::collections::object;
import std::core::mem::alloc;
import std::os::process;
import std::thread;
import std::thread::channel;

alias AiWriteFn = fn bool(void* ctx, char[] bytes);
alias AiReadFn = fn sz?(void* ctx, char* buffer, sz size);
alias AiAliveFn = fn bool(void* ctx);
alias AiCloseFn = fn void(void* ctx);

struct AiTransport
{
	void* ctx;
	AiWriteFn write;
	AiReadFn read;
	AiAliveFn is_alive;
	AiCloseFn close;
}

enum AcpStatus : int
{
	STOPPED,
	STARTING,
	READY,
	ERROR,
}

enum AcpPermissionDecisionKind : int
{
	SELECTED,
	CANCELLED,
}

struct AcpPermissionDecision
{
	AcpPermissionDecisionKind kind;
	String option_id;
}

alias AcpPermissionHandler = fn AcpPermissionDecision(void* ctx, AcpPermissionRequest* request);

struct AcpPending
{
	int id;
	long generation;
	String method;
	String session_id;
	long deadline_ms;
	bool deadline_set;
}

struct AcpPendingPermission
{
	AcpRpcId rpc_id;
	String session_id;
	long generation;
	String[16] option_ids;
	sz option_count;
}

struct AcpToolCacheEntry
{
	String session_id;
	String tool_call_id;
	String title;
	String kind;
	String path;
	String command;
	String raw_title;
	String raw_kind;
	String raw_path;
	String raw_command;
	long generation;
}

struct AcpClient
{
	Allocator allocator;
	AiLimits limits;
	Mutex limits_mutex;
	AiTransport transport;
	bool attached;
	AcpStatus status;
	List{String} argv;
	String command;
	String workspace_root;
	Process* process;
	Thread reader;
	bool reader_started;
	Thread stderr_reader;
	bool stderr_started;
	BufferedChannel{AcpInbound}* incoming;
	BufferedChannel{String}* stderr_lines;
	bool inbound_closed;
	long generation;
	long cancel_generation;
	int next_id;
	long clock_ms;
	bool clock_valid;
	long init_request_id;
	bool handshake_done;
	bool initialized;
	AcpAgentCapabilities caps;
	String session_id;
	AcpConfigOptions config_options;
	String available_commands_session;
	AcpAvailableCommands available_commands;
	List{AcpPending} pending;
	List{AcpPendingPermission} pending_permissions;
	List{AcpToolCacheEntry} tool_cache;
	AiEventQueue events;
	AcpPermissionHandler permission_handler;
	void* permission_handler_ctx;
	String last_error;
	int init_failures;
	bool restart_scheduled;
	long restart_at_ms;
	long backoff_ms;
	bool auto_restart;
	bool retry_allowed;
	ulong protocol_errors;
	ulong ignored_messages;
	ulong unknown_updates;
}

fn bool ai_path_absolute(String path)
{
	if (path.len == 0) return false;
	if (path[0] == '/') return true;
	if (path.len >= 3 && path[1] == ':' && (path[2] == '/' || path[2] == '\\'))
	{
		char drive = path[0];
		if ((drive >= 'A' && drive <= 'Z') || (drive >= 'a' && drive <= 'z')) return true;
	}
	if (path.len >= 2 && path[0] == '\\' && path[1] == '\\') return true;
	return false;
}

fn void AcpClient.init(&self, Allocator allocator, String command, String workspace_root)
{
	self.allocator = allocator;
	self.limits = ai_default_limits();
	(void)self.limits_mutex.init();
	self.transport = { };
	self.attached = false;
	self.status = AcpStatus.STOPPED;
	self.argv.init(allocator);
	self.command = ai_str_copy(allocator, command);
	self.workspace_root = ai_str_copy(allocator, workspace_root);
	self.process = null;
	self.reader_started = false;
	self.stderr_started = false;
	self.incoming = null;
	self.stderr_lines = null;
	self.inbound_closed = false;
	self.generation = 0;
	self.cancel_generation = 0;
	self.next_id = 1;
	self.clock_ms = 0;
	self.clock_valid = false;
	self.init_request_id = -1;
	self.handshake_done = false;
	self.initialized = false;
	self.caps.init();
	self.session_id = "";
	acp_config_options_init(&self.config_options, allocator);
	self.available_commands_session = "";
	acp_available_commands_init(&self.available_commands, allocator);
	self.pending.init(allocator);
	self.pending_permissions.init(allocator);
	self.tool_cache.init(allocator);
	self.events.init(allocator, self.limits.event_capacity);
	self.permission_handler = null;
	self.permission_handler_ctx = null;
	self.last_error = "";
	self.init_failures = 0;
	self.restart_scheduled = false;
	self.restart_at_ms = 0;
	self.backoff_ms = 0;
	self.auto_restart = true;
	self.retry_allowed = true;
	self.protocol_errors = 0;
	self.ignored_messages = 0;
	self.unknown_updates = 0;

	List{String} parts;
	parts.init(allocator);
	ai_split_command(allocator, command, &parts);
	for (sz i = 0; i < parts.len(); i++)
	{
		self.argv.push(parts[i]);
	}
	parts.free();
}

fn void acp_pending_clear(AcpPending* pending, Allocator allocator)
{
	ai_str_clear(&pending.method, allocator);
	ai_str_clear(&pending.session_id, allocator);
}

fn void acp_pending_permission_clear(AcpPendingPermission* entry, Allocator allocator)
{
	ai_str_clear(&entry.rpc_id.text, allocator);
	ai_str_clear(&entry.session_id, allocator);
	for (sz i = 0; i < entry.option_count; i++)
	{
		ai_str_clear(&entry.option_ids[i], allocator);
	}
	entry.option_count = 0;
}

fn void AcpClient.clear_pending(&self)
{
	for (sz i = 0; i < self.pending.len(); i++)
	{
		acp_pending_clear(&self.pending[i], self.allocator);
	}
	self.pending.clear();
}

fn void AcpClient.clear_pending_permissions(&self)
{
	for (sz i = 0; i < self.pending_permissions.len(); i++)
	{
		acp_pending_permission_clear(&self.pending_permissions[i], self.allocator);
	}
	self.pending_permissions.clear();
}

fn void acp_tool_cache_entry_clear(AcpToolCacheEntry* entry, Allocator allocator)
{
	ai_str_clear(&entry.session_id, allocator);
	ai_str_clear(&entry.tool_call_id, allocator);
	ai_str_clear(&entry.title, allocator);
	ai_str_clear(&entry.kind, allocator);
	ai_str_clear(&entry.path, allocator);
	ai_str_clear(&entry.command, allocator);
	ai_str_clear(&entry.raw_title, allocator);
	ai_str_clear(&entry.raw_kind, allocator);
	ai_str_clear(&entry.raw_path, allocator);
	ai_str_clear(&entry.raw_command, allocator);
}

fn void AcpClient.clear_tool_cache(&self)
{
	for (sz i = 0; i < self.tool_cache.len(); i++)
	{
		acp_tool_cache_entry_clear(&self.tool_cache[i], self.allocator);
	}
	self.tool_cache.clear();
}

fn void AcpClient.clear_caps(&self)
{
	self.caps.destroy(self.allocator);
	self.caps.init();
}

fn void AcpClient.clear_session_id(&self)
{
	ai_str_clear(&self.session_id, self.allocator);
	acp_config_options_clear(&self.config_options);
	ai_str_clear(&self.available_commands_session, self.allocator);
	acp_available_commands_clear(&self.available_commands);
}

fn void AcpClient.set_last_error(&self, String text)
{
	String redacted = ai_redact_text(self.allocator, text);
	if (self.last_error.len > 0) self.last_error.free(self.allocator);
	self.last_error = redacted;
}

fn void AcpClient.push_event(&self, AiEvent event)
{
	(void)self.events.push(event);
}

fn void AcpClient.emit_error_event(
	&self,
	long request_id,
	String method,
	AiErrorKind kind,
	int rpc_code,
	bool retryable,
	String message
)
{
	AiEvent event = ai_event_make(AiEventKind.ERROR);
	event.request_id = request_id;
	event.generation = self.generation;
	if (method.len > 0) event.method = ai_str_copy(self.allocator, method);
	event.error.set(self.allocator, kind, rpc_code, retryable, message);
	if (event.error.message.len > 0)
	{
		self.set_last_error(event.error.message);
	}
	self.push_event(event);
}

fn void AcpClient.record_protocol_error(&self, String message)
{
	self.protocol_errors++;
	self.emit_error_event(-1, "", AiErrorKind.PROTOCOL, 0, false, message);
}

fn void AcpClient.fail_pending_with_error(&self, AiErrorKind kind, int rpc_code, bool retryable, String message)
{
	for (sz i = 0; i < self.pending.len(); i++)
	{
		AcpPending pending = self.pending[i];
		self.emit_error_event(pending.id, pending.method, kind, rpc_code, retryable, message);
		acp_pending_clear(&pending, self.allocator);
	}
	self.pending.clear();
}

fn AiLimits ai_normalize_limits(AiLimits limits)
{
	if (limits.max_message_bytes == 0) limits.max_message_bytes = AI_DEFAULT_MAX_MESSAGE_BYTES;
	if (limits.inbound_capacity == 0) limits.inbound_capacity = AI_DEFAULT_INBOUND_CAPACITY;
	if (limits.event_capacity == 0) limits.event_capacity = AI_DEFAULT_EVENT_CAPACITY;
	if (limits.max_pending_requests == 0) limits.max_pending_requests = AI_DEFAULT_MAX_PENDING_REQUESTS;
	if (limits.max_pending_permissions == 0)
	{
		limits.max_pending_permissions = AI_DEFAULT_MAX_PENDING_PERMISSIONS;
	}
	if (limits.max_stderr_line_bytes == 0)
	{
		limits.max_stderr_line_bytes = AI_DEFAULT_MAX_STDERR_LINE_BYTES;
	}
	if (limits.stderr_capacity == 0) limits.stderr_capacity = AI_STDERR_QUEUE_CAPACITY;
	if (limits.max_restart_failures <= 0) limits.max_restart_failures = AI_DEFAULT_MAX_RESTART_FAILURES;
	return limits;
}

fn void AcpClient.set_limits(&self, AiLimits limits)
{
	AiLimits normalized = ai_normalize_limits(limits);
	self.limits_mutex.lock();
	self.limits = normalized;
	self.limits_mutex.unlock();
	self.events.capacity = normalized.event_capacity;
}

fn AiLimits AcpClient.limits_snapshot(&self)
{
	self.limits_mutex.lock();
	AiLimits snapshot = self.limits;
	self.limits_mutex.unlock();
	return snapshot;
}

fn void AcpClient.set_permission_handler(&self, AcpPermissionHandler handler, void* ctx)
{
	self.permission_handler = handler;
	self.permission_handler_ctx = ctx;
}

fn void AcpClient.clear_permission_handler(&self)
{
	self.permission_handler = null;
	self.permission_handler_ctx = null;
}

fn void AcpClient.set_auto_restart(&self, bool enabled)
{
	self.auto_restart = enabled;
}

fn void AcpClient.destroy(&self)
{
	self.stop();
	self.events.destroy();
	self.clear_pending();
	self.pending.free();
	self.clear_pending_permissions();
	self.pending_permissions.free();
	self.clear_tool_cache();
	self.tool_cache.free();
	acp_config_options_destroy(&self.config_options);
	self.config_options.options.free();
	acp_available_commands_destroy(&self.available_commands);
	self.available_commands.commands.free();
	for (sz i = 0; i < self.argv.len(); i++)
	{
		ai_str_clear(&self.argv[i], self.allocator);
	}
	self.argv.free();
	ai_str_clear(&self.command, self.allocator);
	ai_str_clear(&self.workspace_root, self.allocator);
	ai_str_clear(&self.last_error, self.allocator);
	self.limits_mutex.destroy();
}

fn bool AcpClient.send_initialize_request(&self)
{
	long id = -1;
	@pool()
	{
		Object* params = acp_initialize_params(tmem);
		id = self.send_request_raw("initialize", params);
	};
	if (id < 0) return false;
	self.init_request_id = id;
	return true;
}

fn void AcpClient.stop(&self)
{
	self.teardown_io(true);
	if (self.attached)
	{
		self.attached = false;
		self.transport = { };
	}
	self.clear_pending();
	self.clear_pending_permissions();
	self.clear_tool_cache();
	self.clear_caps();
	self.clear_session_id();
	self.handshake_done = false;
	self.initialized = false;
	self.init_request_id = -1;
	self.generation++;
	self.status = AcpStatus.STOPPED;
	self.restart_scheduled = false;
	self.restart_at_ms = 0;
	self.backoff_ms = 0;
	self.init_failures = 0;
	self.inbound_closed = false;
}

fn void AcpClient.shutdown(&self)
{
	self.stop();
}

fn bool AcpClient.start(&self)
{
	if (self.status != AcpStatus.STOPPED || self.incoming != null || self.process != null)
	{
		self.stop();
	}
	self.attached = false;
	self.retry_allowed = true;
	self.restart_scheduled = false;
	self.restart_at_ms = 0;
	self.backoff_ms = 0;
	self.init_failures = 0;
	self.generation++;
	self.handshake_done = false;
	self.initialized = false;
	self.clear_session_id();
	self.clear_caps();
	self.clear_tool_cache();
	if (self.argv.len() == 0)
	{
		self.status = AcpStatus.ERROR;
		self.retry_allowed = false;
		self.init_failures = 1;
		self.emit_error_event(-1, "", AiErrorKind.CONFIG, 0, false, "failed to start ACP agent: empty command");
		return false;
	}
	if (!self.spawn_process())
	{
		self.status = AcpStatus.ERROR;
		self.init_failures = 1;
		String message = self.last_error.len > 0 ? self.last_error : "failed to start ACP agent process";
		self.emit_error_event(-1, "", AiErrorKind.TRANSPORT, 0, true, message);
		return false;
	}
	if (!self.start_threads())
	{
		self.teardown_io(true);
		self.status = AcpStatus.ERROR;
		self.init_failures = 1;
		String message = self.last_error.len > 0 ? self.last_error : "failed to start ACP agent threads";
		self.emit_error_event(-1, "", AiErrorKind.INTERNAL, 0, true, message);
		return false;
	}
	self.status = AcpStatus.STARTING;
	if (!self.send_initialize_request())
	{
		if (self.status == AcpStatus.STARTING) self.status = AcpStatus.ERROR;
		if (self.init_failures == 0) self.init_failures = 1;
		return false;
	}
	return true;
}

fn bool AcpClient.attach(&self, AiTransport transport)
{
	if (self.status != AcpStatus.STOPPED || self.incoming != null || self.process != null)
	{
		self.stop();
	}
	self.attached = true;
	self.transport = transport;
	self.retry_allowed = true;
	self.restart_scheduled = false;
	self.restart_at_ms = 0;
	self.backoff_ms = 0;
	self.init_failures = 0;
	self.generation++;
	self.handshake_done = false;
	self.initialized = false;
	self.clear_session_id();
	self.clear_caps();
	self.clear_tool_cache();
	self.status = AcpStatus.STARTING;
	if (!self.send_initialize_request())
	{
		self.status = AcpStatus.ERROR;
		self.init_failures = 1;
		return false;
	}
	return true;
}

fn bool AcpClient.restart(&self)
{
	self.restart_scheduled = false;
	self.restart_at_ms = 0;
	self.teardown_io(false);
	self.clear_pending();
	self.clear_pending_permissions();
	self.clear_tool_cache();
	self.clear_caps();
	self.clear_session_id();
	self.handshake_done = false;
	self.initialized = false;
	self.init_request_id = -1;
	self.generation++;
	self.status = AcpStatus.STOPPED;
	if (self.attached)
	{
		if (self.transport.write == null)
		{
			self.status = AcpStatus.ERROR;
			self.set_last_error("ACP transport is not connected");
			return false;
		}
		self.status = AcpStatus.STARTING;
		if (!self.send_initialize_request())
		{
			self.status = AcpStatus.ERROR;
			return false;
		}
		return true;
	}
	if (self.argv.len() == 0)
	{
		self.status = AcpStatus.ERROR;
		self.set_last_error("failed to start ACP agent: empty command");
		return false;
	}
	if (!self.spawn_process())
	{
		self.status = AcpStatus.ERROR;
		return false;
	}
	if (!self.start_threads())
	{
		self.teardown_io(true);
		self.status = AcpStatus.ERROR;
		return false;
	}
	self.status = AcpStatus.STARTING;
	if (!self.send_initialize_request())
	{
		if (self.status == AcpStatus.STARTING) self.status = AcpStatus.ERROR;
		return false;
	}
	return true;
}