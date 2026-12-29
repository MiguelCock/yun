module yun::ai;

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