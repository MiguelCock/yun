module yun::ai;

import std::collections::object;
import std::core::dstring;
import std::encoding::json;

struct AiProviderErrorFields
{
	bool found;
	String message;
	String error_type;
	String code_text;
	String status_text;
	int code;
	bool has_code;
}

fn bool ai_error_ci_has_any(String text, String[] needles)
{
	for (usz i = 0; i < needles.len; i++)
	{
		if (ai_redact_ci_contains(text, needles[i])) return true;
	}
	return false;
}

fn void ai_provider_error_extract(Allocator allocator, AiProviderKind kind, Object* root, AiProviderErrorFields* out)
{
	(void)allocator;
	(void)kind;
	*out = { };
	if (!root || !root.is_map() || root.is_null()) return;
	Object* error_obj  = null;
	Object*? error_opt = root.get("error");
	if (try error_value = error_opt)
	{
		if (error_value.is_map() && !error_value.is_null())
		{
			error_obj = error_value;
		}
		else if (error_value.is_string())
		{
			out.found = true;
			out.message = error_value.s;
		}
	}
	if (!error_obj && root.has_key("error"))
	{
		return;
	}
	Object* source = error_obj ? error_obj : root;
	if (!error_obj)
	{
		if (!root.has_key("message") && !root.has_key("status") && !root.has_key("code")) return;
	}
	out.found = true;
	String value;
	if (acp_obj_string(source, "message", &value))
	{
		out.message = value;
	}
	if (acp_obj_string(source, "type", &value))
	{
		out.error_type = value;
	}
	if (acp_obj_string(source, "code", &value))
	{
		out.code_text = value;
	}
	if (acp_obj_string(source, "status", &value))
	{
		out.status_text = value;
	}
	long code_long;
	if (acp_obj_long(source, "code", &code_long))
	{
		out.has_code = true;
		out.code = (int)code_long;
	}
	if (!out.message.len && !out.error_type.len && !out.code_text.len && !out.status_text.len && !out.has_code)
	{
		out.found = false;
	}
}

fn void ai_provider_classify_error(
	int http_status,
	AiProviderErrorFields* fields,
	AiErrorKind* out_kind,
	bool* out_retryable,
	int* out_code
)
{
	int effective_status = http_status;
	if (effective_status <= 0 && fields.has_code && fields.code >= 400 && fields.code <= 599)
	{
		effective_status = fields.code;
	}
	AiErrorKind kind = AiErrorKind.RPC;
	bool retryable   = false;
	int code         = fields.has_code ? fields.code : 0;
	if (effective_status > 0)
	{
		kind = ai_http_status_error_kind(effective_status);
		retryable = ai_http_status_retryable(effective_status);
		code = effective_status;
	}
	const String[] AUTH_TYPES      = {
		"authentication_error",
		"permission_error",
		"invalid_api_key",
		"invalid_api_key_error",
		"unauthenticated",
		"permission_denied",
		"insufficient_permissions",
	};
	const String[] RATE_TYPES      = {
		"rate_limit_error",
		"rate_limit_exceeded",
		"rate_limit",
		"too_many_requests",
		"resource_exhausted",
		"requests_per_minute",
	};
	const String[] OVERLOAD_TYPES  = { "overloaded_error", "overloaded" };
	const String[] TIMEOUT_TYPES   = { "timeout", "deadline_exceeded" };
	const String[] SERVER_TYPES    = {
		"server_error",
		"internal_error",
		"service_unavailable",
		"unavailable",
		"api_error",
		"internal",
	};
	const String[] QUOTA_TYPES     = { "insufficient_quota" };
	const String[] LIMIT_TYPES     = {
		"context_length_exceeded",
		"request_too_large",
		"too_large",
	};
	const String[] INVALID_TYPES   = {
		"invalid_request_error",
		"invalid_argument",
		"bad_request",
		"failed_precondition",
	};
	const String[] NOT_FOUND_TYPES = { "not_found_error", "not_found" };

	String type_text   = fields.error_type;
	String code_text   = fields.code_text;
	String status_text = fields.status_text;
	bool quota         = ai_error_ci_has_any(
		type_text,
		QUOTA_TYPES
	) || ai_error_ci_has_any(code_text, QUOTA_TYPES) || ai_redact_ci_contains(type_text, "insufficient_quota");
	bool auth          = ai_error_ci_has_any(
		type_text,
		AUTH_TYPES
	) || ai_error_ci_has_any(
		code_text,
		AUTH_TYPES
	) || ai_redact_ci_equals(status_text, "unauthenticated") || ai_redact_ci_equals(status_text, "permission_denied");
	bool rate          = ai_error_ci_has_any(
		type_text,
		RATE_TYPES
	) || ai_error_ci_has_any(code_text, RATE_TYPES) || ai_redact_ci_equals(status_text, "resource_exhausted");

	if (effective_status == 401 || effective_status == 403)
	{
		kind = AiErrorKind.AUTH;
		retryable = false;
	}
	else if (quota)
	{
		kind = AiErrorKind.LIMIT;
		retryable = false;
	}
	else if (auth)
	{
		kind = AiErrorKind.AUTH;
		retryable = false;
	}
	else if (rate)
	{
		kind = AiErrorKind.LIMIT;
		retryable = true;
	}
	else if (ai_error_ci_has_any(type_text, OVERLOAD_TYPES) || ai_error_ci_has_any(code_text, OVERLOAD_TYPES))
	{
		kind = AiErrorKind.RPC;
		retryable = true;
	}
	else if (ai_error_ci_has_any(
		type_text,
		TIMEOUT_TYPES
	) || ai_error_ci_has_any(code_text, TIMEOUT_TYPES) || ai_redact_ci_equals(status_text, "deadline_exceeded"))
	{
		kind = AiErrorKind.TIMEOUT;
		retryable = true;
	}
	else if (ai_error_ci_has_any(
		type_text,
		SERVER_TYPES
	) || ai_error_ci_has_any(
		code_text,
		SERVER_TYPES
	) || ai_redact_ci_equals(status_text, "unavailable") || ai_redact_ci_equals(status_text, "internal"))
	{
		if (effective_status != 401 && effective_status != 403)
		{
			kind = AiErrorKind.RPC;
			retryable = true;
		}
	}
	else if (ai_error_ci_has_any(type_text, LIMIT_TYPES) || ai_error_ci_has_any(code_text, LIMIT_TYPES))
	{
		kind = AiErrorKind.LIMIT;
		retryable = false;
	}
	else if (ai_error_ci_has_any(
		type_text,
		INVALID_TYPES
	) || ai_error_ci_has_any(
		code_text,
		INVALID_TYPES
	) || ai_redact_ci_equals(
		status_text,
		"invalid_argument"
	) || ai_redact_ci_equals(status_text, "failed_precondition"))
	{
		kind = AiErrorKind.PROTOCOL;
		retryable = false;
	}
	else if (ai_error_ci_has_any(
		type_text,
		NOT_FOUND_TYPES
	) || ai_error_ci_has_any(code_text, NOT_FOUND_TYPES) || ai_redact_ci_equals(status_text, "not_found"))
	{
		kind = AiErrorKind.UNSUPPORTED;
		retryable = false;
	}
	else if (effective_status == 429)
	{
		kind = AiErrorKind.LIMIT;
		retryable = true;
	}
	*out_kind = kind;
	*out_retryable = retryable;
	*out_code = code;
}

fn String ai_error_truncate_utf8(Allocator allocator, String text, usz max_bytes)
{
	if (text.len <= max_bytes) return text.len > 0 ? text.copy(allocator) : "";
	usz end = max_bytes;
	while (end > 0 && !ai_http_valid_utf8(text[0:end])) end--;
	if (end == 0) return "";
	return text[0:end].copy(allocator);
}

fn void ai_provider_build_error_object(
	Allocator allocator,
	AiProviderKind kind,
	String secret,
	int http_status,
	AiProviderErrorFields* fields,
	bool malformed_body,
	AiError* out_error
)
{
	(void)kind;
	AiErrorKind error_kind;
	bool retryable;
	int rpc_code;
	ai_provider_classify_error(http_status, fields, &error_kind, &retryable, &rpc_code);
	int display_status = http_status;
	if (display_status <= 0 && fields.has_code && fields.code >= 400 && fields.code <= 599)
	{
		display_status = fields.code;
	}
	String message = "";
	@pool()
	{
		if (fields.found && fields.message.len > 0)
		{
			if (display_status > 0)
			{
				message = string::format(tmem, "HTTP %d: %s", display_status, fields.message);
			}
			else
			{
				message = fields.message;
			}
		}
		else if (fields.found && fields.error_type.len > 0)
		{
			message = display_status > 0
				? string::format(tmem, "HTTP %d error: %s", display_status, fields.error_type)
				: fields.error_type;
		}
		else if (fields.found && fields.status_text.len > 0)
		{
			message = display_status > 0
				? string::format(tmem, "HTTP %d error: %s", display_status, fields.status_text)
				: fields.status_text;
		}
		else if (display_status > 0)
		{
			message = malformed_body
				? string::format(tmem, "HTTP %d error (malformed error response)", display_status)
				: string::format(tmem, "HTTP %d error", display_status);
		}
		else
		{
			message = "model provider error";
		}
		String redacted = ai_http_redact_with_secret(tmem, message, secret);
		String clipped  = ai_error_truncate_utf8(tmem, redacted, 1024);
		out_error.set(allocator, error_kind, rpc_code, retryable, clipped);
	};
}

fn void ai_provider_http_error(
	Allocator allocator,
	AiProviderKind kind,
	String secret,
	int status,
	String body,
	AiError* out_error
)
{
	@pool()
	{
		AiProviderErrorFields fields = { };
		bool malformed               = false;
		if (body.len > 0)
		{
			if (!ai_http_valid_utf8(body))
			{
				malformed = true;
			}
			else
			{
				Object*? parsed = json::parse(tmem, body, JsonFlavor.JSON);
				if (catch err = parsed)
				{
					malformed = true;
				}
				else
				{
					ai_provider_error_extract(allocator, kind, parsed, &fields);
				}
			}
		}
		ai_provider_build_error_object(allocator, kind, secret, status, &fields, malformed, out_error);
	};
}

fn bool ai_provider_stream_error(
	Allocator allocator,
	AiProviderKind kind,
	String secret,
	Object* root,
	AiError* out_error
)
{
	AiProviderErrorFields fields = { };
	ai_provider_error_extract(allocator, kind, root, &fields);
	if (!fields.found) return false;
	ai_provider_build_error_object(allocator, kind, secret, 0, &fields, false, out_error);
	return true;
}