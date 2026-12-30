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
const long AI_DEFAULT_ACP_PROMPT_TIMEOUT_MS  = 0;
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
	long acp_prompt_timeout_ms;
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
		.acp_prompt_timeout_ms = AI_DEFAULT_ACP_PROMPT_TIMEOUT_MS,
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