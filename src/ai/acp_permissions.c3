module yun::ai;

import std::collections::list;
import std::core::mem::alloc;

enum AcpPermissionKind : int
{
	READ_FILE,
	WRITE_FILE,
	DELETE_FILE,
	MOVE_FILE,
	EXECUTE_COMMAND,
	SEARCH,
	FETCH,
	THINK,
	OTHER,
}

enum AcpPermissionOptionKind : int
{
	ALLOW_ONCE,
	ALLOW_ALWAYS,
	REJECT_ONCE,
	REJECT_ALWAYS,
	UNKNOWN,
}

struct AcpPermissionOption
{
	String option_id;
	String name;
	AcpPermissionOptionKind kind;
}

struct AcpPermissionLocation
{
	String path;
	long line;
}

struct AcpPermissionRequest
{
	Allocator allocator;
	AcpRpcId rpc_id;
	String rule_key;
	String session_id;
	String tool_call_id;
	String tool_name;
	String title;
	String kind;
	String path;
	String command;
	String diff_path;
	String diff_old_text;
	String diff_new_text;
	bool has_diff;
	AcpPermissionKind classification;
	List{AcpPermissionOption} options;
	List{AcpPermissionLocation} locations;
}

fn AcpPermissionRequest* acp_permission_new(Allocator allocator)
{
	AcpPermissionRequest* request = alloc::new(allocator, AcpPermissionRequest);
	*request = (AcpPermissionRequest) { };
	request.allocator = allocator;
	request.rpc_id = { .is_string = false, .number = 0, .text = "" };
	request.rule_key = "";
	request.classification = AcpPermissionKind.OTHER;
	request.options.init(allocator);
	request.locations.init(allocator);
	return request;
}

fn void AcpPermissionRequest.free_items(&self)
{
	Allocator allocator = self.allocator;
	ai_str_clear(&self.rpc_id.text, allocator);
	ai_str_clear(&self.rule_key, allocator);
	ai_str_clear(&self.session_id, allocator);
	ai_str_clear(&self.tool_call_id, allocator);
	ai_str_clear(&self.tool_name, allocator);
	ai_str_clear(&self.title, allocator);
	ai_str_clear(&self.kind, allocator);
	ai_str_clear(&self.path, allocator);
	ai_str_clear(&self.command, allocator);
	ai_str_clear(&self.diff_path, allocator);
	ai_str_clear(&self.diff_old_text, allocator);
	ai_str_clear(&self.diff_new_text, allocator);
	self.has_diff = false;
	for (sz i = 0; i < self.options.len(); i++)
	{
		ai_str_clear(&self.options[i].option_id, allocator);
		ai_str_clear(&self.options[i].name, allocator);
	}
	self.options.clear();
	for (sz i = 0; i < self.locations.len(); i++)
	{
		ai_str_clear(&self.locations[i].path, allocator);
	}
	self.locations.clear();
}

fn void acp_permission_destroy(AcpPermissionRequest* self)
{
	Allocator allocator = self.allocator;
	self.free_items();
	self.options.free();
	self.locations.free();
	alloc::free(allocator, self);
}

fn AcpPermissionKind acp_classify_permission_kind(AcpPermissionRequest* request)
{
	if (request.kind.len > 0)
	{
		if (request.kind.compare_to("read") == 0) return AcpPermissionKind.READ_FILE;
		if (request.kind.compare_to("edit") == 0) return AcpPermissionKind.WRITE_FILE;
		if (request.kind.compare_to("write") == 0) return AcpPermissionKind.WRITE_FILE;
		if (request.kind.compare_to("delete") == 0) return AcpPermissionKind.DELETE_FILE;
		if (request.kind.compare_to("move") == 0) return AcpPermissionKind.MOVE_FILE;
		if (request.kind.compare_to("execute") == 0) return AcpPermissionKind.EXECUTE_COMMAND;
		if (request.kind.compare_to("search") == 0) return AcpPermissionKind.SEARCH;
		if (request.kind.compare_to("fetch") == 0) return AcpPermissionKind.FETCH;
		if (request.kind.compare_to("think") == 0) return AcpPermissionKind.THINK;
	}
	if (request.title.len > 0)
	{
		if (ai_ci_contains(request.title, "delete") || ai_ci_contains(request.title, "remove"))
		{
			return AcpPermissionKind.DELETE_FILE;
		}
		if (ai_ci_contains(request.title, "rename") || ai_ci_contains(request.title, "move"))
		{
			return AcpPermissionKind.MOVE_FILE;
		}
		if (ai_ci_contains(
			request.title,
			"write"
		) || ai_ci_contains(
			request.title,
			"edit"
		) || ai_ci_contains(
			request.title,
			"modify"
		) || ai_ci_contains(request.title, "create") || ai_ci_contains(request.title, "patch"))
		{
			return AcpPermissionKind.WRITE_FILE;
		}
		if (ai_ci_contains(
			request.title,
			"execute"
		) || ai_ci_contains(
			request.title,
			"command"
		) || ai_ci_contains(
			request.title,
			"terminal"
		) || ai_ci_contains(
			request.title,
			"shell"
		) || ai_ci_contains(
			request.title,
			"bash"
		) || ai_ci_contains(
			request.title,
			"run "
		) || ai_ci_contains(request.title, "test") || ai_ci_contains(request.title, "build"))
		{
			return AcpPermissionKind.EXECUTE_COMMAND;
		}
		if (ai_ci_contains(
			request.title,
			"search"
		) || ai_ci_contains(request.title, "grep") || ai_ci_contains(request.title, "find"))
		{
			return AcpPermissionKind.SEARCH;
		}
		if (ai_ci_contains(
			request.title,
			"fetch"
		) || ai_ci_contains(request.title, "http") || ai_ci_contains(request.title, "download"))
		{
			return AcpPermissionKind.FETCH;
		}
		if (ai_ci_contains(
			request.title,
			"read"
		) || ai_ci_contains(
			request.title,
			"open"
		) || ai_ci_contains(request.title, "view") || ai_ci_contains(request.title, "inspect"))
		{
			return AcpPermissionKind.READ_FILE;
		}
	}
	if (request.command.len > 0) return AcpPermissionKind.EXECUTE_COMMAND;
	if (request.has_diff) return AcpPermissionKind.WRITE_FILE;
	if (request.path.len > 0) return AcpPermissionKind.READ_FILE;
	return AcpPermissionKind.OTHER;
}

fn void acp_permission_refresh_classification(AcpPermissionRequest* request)
{
	request.classification = acp_classify_permission_kind(request);
}