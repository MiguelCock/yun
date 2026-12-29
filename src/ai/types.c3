module yun::ai;

import std::collections::list;

const int ACP_PROTOCOL_VERSION = 1;

const usz AI_DEFAULT_MAX_MESSAGE_BYTES       = 4 * 1024 * 1024;
const usz AI_DEFAULT_INBOUND_CAPACITY        = 128;
const usz AI_DEFAULT_EVENT_CAPACITY          = 1024;
const usz AI_DEFAULT_MAX_PENDING_REQUESTS    = 128;
const usz AI_DEFAULT_MAX_PENDING_PERMISSIONS = 64;
const usz AI_DEFAULT_MAX_STDERR_LINE_BYTES   = 4096;
const long AI_DEFAULT_REQUEST_TIMEOUT_MS     = 120_000;
const int AI_DEFAULT_MAX_RESTART_FAILURES    = 5;
const long AI_RESTART_BACKOFF_MIN_MS         = 1000;
const long AI_RESTART_BACKOFF_MAX_MS         = 8000;
const usz AI_STDERR_QUEUE_CAPACITY           = 64;
const usz AI_TOOL_CACHE_CAPACITY             = 128;
const usz AI_TOOL_CACHE_RAW_BYTES            = 64 * 1024;

struct AiLimits
{
	usz max_message_bytes;
	usz inbound_capacity;
	usz event_capacity;
	usz max_pending_requests;
	usz max_pending_permissions;
	usz max_stderr_line_bytes;
	usz stderr_capacity;
	long request_timeout_ms;
	int max_restart_failures;
}

fn AiLimits ai_default_limits()
{
	return {
		.max_message_bytes = AI_DEFAULT_MAX_MESSAGE_BYTES,
		.inbound_capacity = AI_DEFAULT_INBOUND_CAPACITY,
		.event_capacity = AI_DEFAULT_EVENT_CAPACITY,
		.max_pending_requests = AI_DEFAULT_MAX_PENDING_REQUESTS,
		.max_pending_permissions = AI_DEFAULT_MAX_PENDING_PERMISSIONS,
		.max_stderr_line_bytes = AI_DEFAULT_MAX_STDERR_LINE_BYTES,
		.stderr_capacity = AI_STDERR_QUEUE_CAPACITY,
		.request_timeout_ms = AI_DEFAULT_REQUEST_TIMEOUT_MS,
		.max_restart_failures = AI_DEFAULT_MAX_RESTART_FAILURES,
	};
}

fn String ai_str_copy(Allocator allocator, String text)
{
	if (text.len == 0) return "";
	return text.copy(allocator);
}

fn void ai_str_set(String* field, Allocator allocator, String text)
{
	if (field.len > 0) field.free(allocator);
	*field = text.len > 0 ? text.copy(allocator) : "";
}

fn void ai_str_clear(String* field, Allocator allocator)
{
	if (field.len > 0) field.free(allocator);
	*field = "";
}

fn bool ai_ci_equals(String a, String b)
{
	return a.compare_to_ignore_case(b) == 0;
}

fn bool ai_ci_starts_at(String text, usz index, String prefix)
{
	if (index + prefix.len > text.len) return false;
	return text[index:prefix.len].compare_to_ignore_case(prefix) == 0;
}

fn bool ai_ci_starts_with(String text, String prefix)
{
	return ai_ci_starts_at(text, 0, prefix);
}

fn bool ai_ci_ends_with(String text, String suffix)
{
	if (suffix.len > text.len) return false;
	return text[text.len - suffix.len:suffix.len].compare_to_ignore_case(suffix) == 0;
}

fn bool ai_ci_contains(String haystack, String needle)
{
	if (needle.len == 0) return true;
	if (needle.len > haystack.len) return false;
	for (usz i = 0; i + needle.len <= haystack.len; i++)
	{
		if (ai_ci_starts_at(haystack, i, needle)) return true;
	}
	return false;
}

fn bool ai_char_is_space(char c)
{
	return c == ' ' || c == '\t' || c == '\n' || c == '\r';
}

enum AiCapability : int
{
	CHAT,
	INLINE_COMPLETION,
	TOOLS,
	STREAMING,
}

struct AiCapabilities
{
	bool chat;
	bool inline_completion;
	bool tools;
	bool streaming;
}

fn bool AiCapabilities.has(&self, AiCapability capability)
{
	switch (capability)
	{
		case AiCapability.CHAT:
			return self.chat;
		case AiCapability.INLINE_COMPLETION:
			return self.inline_completion;
		case AiCapability.TOOLS:
			return self.tools;
		case AiCapability.STREAMING:
			return self.streaming;
	}
}

fn AiCapabilities ai_capabilities_full()
{
	return {
		.chat = true,
		.inline_completion = true,
		.tools = true,
		.streaming = true,
	};
}

fn AiCapabilities ai_capabilities_agent()
{
	return {
		.chat = true,
		.inline_completion = false,
		.tools = true,
		.streaming = true,
	};
}

enum AiProviderKind : int
{
	ANTHROPIC,
	OPENAI,
	GEMINI,
	OPENAI_COMPATIBLE,
}

struct AiProviderInfo
{
	String id;
	String display_name;
	AiProviderKind kind;
	AiCapabilities capabilities;
	String default_endpoint;
	String secret_env;
	String default_model;
	bool requires_secret;
}

struct AiModelInfo
{
	String provider_id;
	String id;
	String display_name;
	AiCapabilities capabilities;
	uint context_window;
	uint max_output_tokens;
}

struct AiAgentProfile
{
	String id;
	String display_name;
	String command;
	AiCapabilities capabilities;
	bool configurable_command;
}

struct AiSettings
{
	bool enabled;
	String provider_id;
	String model_id;
	String agent_id;
	String agent_command;
	String endpoint;
	String secret_env;
	String workspace_root;
}

fn void AiSettings.init(&self)
{
	*self = { };
}

fn void AiSettings.destroy(&self, Allocator allocator)
{
	ai_str_clear(&self.provider_id, allocator);
	ai_str_clear(&self.model_id, allocator);
	ai_str_clear(&self.agent_id, allocator);
	ai_str_clear(&self.agent_command, allocator);
	ai_str_clear(&self.endpoint, allocator);
	ai_str_clear(&self.secret_env, allocator);
	ai_str_clear(&self.workspace_root, allocator);
	self.enabled = false;
}

struct AiStoredSession
{
	String id;
	String agent_id;
	String workspace_root;
	double updated_at;
}

fn void AiStoredSession.init(&self)
{
	*self = { };
}

fn void AiStoredSession.destroy(&self, Allocator allocator)
{
	ai_str_clear(&self.id, allocator);
	ai_str_clear(&self.agent_id, allocator);
	ai_str_clear(&self.workspace_root, allocator);
}

enum AiRole : int
{
	SYSTEM,
	USER,
	ASSISTANT,
	TOOL,
}

struct AiMessage
{
	AiRole role;
	String content;
	String name;
}

fn void AiMessage.init(&self)
{
	*self = { };
}

fn void AiMessage.destroy(&self, Allocator allocator)
{
	ai_str_clear(&self.content, allocator);
	ai_str_clear(&self.name, allocator);
}

fn AiMessage ai_message_make(Allocator allocator, AiRole role, String content)
{
	AiMessage message = { .role = role };
	ai_str_set(&message.content, allocator, content);
	return message;
}

fn AiMessage AiMessage.copy(&self, Allocator allocator)
{
	AiMessage message = { .role = self.role };
	ai_str_set(&message.content, allocator, self.content);
	ai_str_set(&message.name, allocator, self.name);
	return message;
}

enum AiContextKind : int
{
	FILE,
	SELECTION,
	DIAGNOSTICS,
	OPEN_FILE,
	SYMBOL,
}

struct AiContextItem
{
	AiContextKind kind;
	String path;
	String content;
	uint start_line;
	uint end_line;
}

fn void AiContextItem.init(&self)
{
	*self = { };
}

fn void AiContextItem.destroy(&self, Allocator allocator)
{
	ai_str_clear(&self.path, allocator);
	ai_str_clear(&self.content, allocator);
}

fn void ai_context_items_destroy(AiContextItem[] items, Allocator allocator)
{
	for (usz i = 0; i < items.len; i++)
	{
		items[i].destroy(allocator);
	}
}

fn void ai_context_item_clone_push(Allocator allocator, List{AiContextItem}* out, AiContextItem* source)
{
	AiContextItem item = {
		.kind = source.kind,
		.path = ai_str_copy(allocator, source.path),
		.content = ai_str_copy(allocator, source.content),
		.start_line = source.start_line,
		.end_line = source.end_line,
	};
	out.push(item);
}

struct AiUsage
{
	ulong input_tokens;
	ulong output_tokens;
	ulong total_tokens;
	ulong context_used;
	ulong context_size;
	double cost_amount;
	String cost_currency;
}

fn void AiUsage.init(&self)
{
	*self = { };
}

fn void AiUsage.destroy(&self, Allocator allocator)
{
	ai_str_clear(&self.cost_currency, allocator);
}

enum AiErrorKind : int
{
	NONE,
	CANCELLED,
	TIMEOUT,
	TRANSPORT,
	PROTOCOL,
	UNSUPPORTED,
	LIMIT,
	AUTH,
	RPC,
	CONFIG,
	INTERNAL,
}

struct AiError
{
	AiErrorKind kind;
	int rpc_code;
	bool retryable;
	String message;
}

fn void AiError.init(&self)
{
	*self = { };
}

fn void AiError.destroy(&self, Allocator allocator)
{
	ai_str_clear(&self.message, allocator);
	self.kind = AiErrorKind.NONE;
	self.rpc_code = 0;
	self.retryable = false;
}

fn void AiError.set(&self, Allocator allocator, AiErrorKind kind, int rpc_code, bool retryable, String message)
{
	ai_str_clear(&self.message, allocator);
	self.kind = kind;
	self.rpc_code = rpc_code;
	self.retryable = retryable;
	if (message.len > 0)
	{
		String redacted = ai_redact_text(allocator, message);
		if (redacted.len > 0)
		{
			self.message = redacted;
		}
		else
		{
			self.message = "";
		}
	}
}

enum AiEventKind : int
{
	NONE,
	INITIALIZED,
	SESSION_READY,
	TEXT_DELTA,
	THOUGHT_DELTA,
	USER_DELTA,
	TOOL_CALL,
	TOOL_CALL_UPDATE,
	PLAN,
	USAGE,
	PERMISSION_REQUEST,
	PROMPT_DONE,
	ERROR,
	CONFIG_OPTIONS,
	AVAILABLE_COMMANDS,
}

struct AiEvent
{
	AiEventKind kind;
	long request_id;
	long generation;
	String method;
	String session_id;
	String text;
	String path;
	String command;
	String diff_path;
	String diff_old_text;
	String diff_new_text;
	bool has_diff;
	String tool_call_id;
	String tool_title;
	String tool_kind;
	String tool_status;
	String stop_reason;
	AiUsage usage;
	bool has_usage;
	AiError error;
	AcpPermissionRequest* permission;
	AcpConfigOptions* config_options;
	AcpAvailableCommands* available_commands;
}

fn AiEvent ai_event_make(AiEventKind kind)
{
	return { .kind = kind, .request_id = -1 };
}

fn void AiEvent.destroy(&self, Allocator allocator)
{
	ai_str_clear(&self.method, allocator);
	ai_str_clear(&self.session_id, allocator);
	ai_str_clear(&self.text, allocator);
	ai_str_clear(&self.path, allocator);
	ai_str_clear(&self.command, allocator);
	ai_str_clear(&self.diff_path, allocator);
	ai_str_clear(&self.diff_old_text, allocator);
	ai_str_clear(&self.diff_new_text, allocator);
	self.has_diff = false;
	ai_str_clear(&self.tool_call_id, allocator);
	ai_str_clear(&self.tool_title, allocator);
	ai_str_clear(&self.tool_kind, allocator);
	ai_str_clear(&self.tool_status, allocator);
	ai_str_clear(&self.stop_reason, allocator);
	self.usage.destroy(allocator);
	self.error.destroy(allocator);
	if (self.permission != null)
	{
		acp_permission_destroy(self.permission);
		self.permission = null;
	}
	if (self.config_options != null)
	{
		acp_config_options_free(self.config_options);
		self.config_options = null;
	}
	if (self.available_commands != null)
	{
		acp_available_commands_free(self.available_commands);
		self.available_commands = null;
	}
	self.kind = AiEventKind.NONE;
	self.request_id = -1;
}

struct AiCancellation
{
	long generation;
}

fn void AiCancellation.init(&self)
{
	self.generation = 0;
}

fn long AiCancellation.begin(&self)
{
	self.generation++;
	return self.generation;
}

fn long AiCancellation.cancel(&self)
{
	self.generation++;
	return self.generation;
}

fn bool AiCancellation.is_current(&self, long generation)
{
	return generation != 0 && self.generation == generation;
}

struct AiRequestRef
{
	long id;
	long generation;
}

fn AiRequestRef ai_request_none()
{
	return { .id = -1, .generation = 0 };
}

fn bool AiRequestRef.active(&self)
{
	return self.id >= 0;
}