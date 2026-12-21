module yun::ai;

import std::collections::list;
import std::core::dstring;
import std::core::mem::alloc;

const usz AI_HTTP_DEFAULT_MAX_HEADER_BYTES     = 64 * 1024;
const usz AI_HTTP_DEFAULT_MAX_ERROR_BODY_BYTES = 64 * 1024;
const usz AI_HTTP_DEFAULT_MAX_STDERR_BYTES     = 8 * 1024;
const long AI_HTTP_DEFAULT_CONNECT_TIMEOUT_MS  = 30_000;
const long AI_HTTP_DEFAULT_MAX_OUTPUT_TOKENS   = 4096;
const usz AI_HTTP_CURL_CHUNK_BYTES             = 4096;
const usz AI_HTTP_MAX_HEADER_COUNT             = 256;

const int AI_HTTP_DEFAULT_RETRY_MAX_ATTEMPTS = 3;
const long AI_HTTP_DEFAULT_RETRY_BASE_MS     = 500;
const long AI_HTTP_DEFAULT_RETRY_MAX_MS      = 8000;

enum AiHttpIoStatus : int
{
	DATA,
	WOULD_BLOCK,
	EOF,
	ERROR,
	CANCELLED,
}

struct AiHttpHeader
{
	String name;
	String value;
}

fn void ai_http_header_destroy(AiHttpHeader* header, Allocator allocator)
{
	ai_str_clear(&header.name, allocator);
	ai_str_clear(&header.value, allocator);
}

struct AiHttpRequest
{
	String method;
	String url;
	List{AiHttpHeader} headers;
	String body;
	long timeout_ms;
}

fn void AiHttpRequest.init(&self, Allocator allocator)
{
	self.method = "";
	self.url = "";
	self.headers.init(allocator, 0);
	self.body = "";
	self.timeout_ms = AI_DEFAULT_REQUEST_TIMEOUT_MS;
}

fn void AiHttpRequest.destroy(&self, Allocator allocator)
{
	ai_str_clear(&self.method, allocator);
	ai_str_clear(&self.url, allocator);
	for (sz i = 0; i < self.headers.len(); i++)
	{
		ai_http_header_destroy(&self.headers[i], allocator);
	}
	self.headers.free();
	ai_str_clear(&self.body, allocator);
	self.timeout_ms = 0;
}

fn void AiHttpRequest.add_header(&self, Allocator allocator, String name, String value)
{
	AiHttpHeader header = {
		.name = ai_str_copy(allocator, name),
		.value = ai_str_copy(allocator, value),
	};
	self.headers.push(header);
}

fn void AiHttpRequest.set_method(&self, Allocator allocator, String method)
{
	ai_str_set(&self.method, allocator, method);
}

fn void AiHttpRequest.set_url(&self, Allocator allocator, String url)
{
	ai_str_set(&self.url, allocator, url);
}

fn void AiHttpRequest.set_body(&self, Allocator allocator, String body)
{
	ai_str_set(&self.body, allocator, body);
}

struct AiHttpResponseHead
{
	int status;
	List{AiHttpHeader} headers;
}

fn void AiHttpResponseHead.init(&self, Allocator allocator)
{
	self.status = 0;
	self.headers.init(allocator, 0);
}

fn void AiHttpResponseHead.destroy(&self, Allocator allocator)
{
	for (sz i = 0; i < self.headers.len(); i++)
	{
		ai_http_header_destroy(&self.headers[i], allocator);
	}
	self.headers.free();
	self.status = 0;
}

fn void AiHttpResponseHead.add_header(&self, Allocator allocator, String name, String value)
{
	AiHttpHeader header = {
		.name = ai_str_copy(allocator, name),
		.value = ai_str_copy(allocator, value),
	};
	self.headers.push(header);
}

fn bool ai_http_header_name_equal(String a, String b)
{
	if (a.len != b.len) return false;
	for (usz i = 0; i < a.len; i++)
	{
		char ca = a[i];
		char cb = b[i];
		if (ca >= 'A' && ca <= 'Z') ca = (char)(ca + 32);
		if (cb >= 'A' && cb <= 'Z') cb = (char)(cb + 32);
		if (ca != cb) return false;
	}
	return true;
}

fn String ai_http_response_header(AiHttpResponseHead* head, String name)
{
	for (sz i = 0; i < head.headers.len(); i++)
	{
		if (ai_http_header_name_equal(head.headers[i].name, name)) return head.headers[i].value;
	}
	return "";
}

alias AiHttpStartFn = fn bool(void* ctx, AiHttpRequest* request);
alias AiHttpReadFn = fn AiHttpIoStatus(void* ctx, char* buffer, sz size, sz* out_len);
alias AiHttpAliveFn = fn bool(void* ctx);
alias AiHttpCancelFn = fn void(void* ctx);
alias AiHttpCloseFn = fn void(void* ctx);
alias AiHttpErrorFn = fn String(void* ctx);
alias AiHttpErrorKindFn = fn AiErrorKind(void* ctx);

struct AiHttpTransport
{
	void* ctx;
	AiHttpStartFn start;
	AiHttpReadFn read;
	AiHttpAliveFn is_alive;
	AiHttpCancelFn cancel;
	AiHttpCloseFn close;
	AiHttpErrorFn last_error;
	AiHttpErrorKindFn last_error_kind;
}

fn bool ai_http_valid_utf8(String text)
{
	return acp_valid_utf8(text.ptr[0:text.len]);
}

fn bool ai_http_is_token_char(char c)
{
	if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')) return true;
	switch (c)
	{
		case '!':
		case '#':
		case '$':
		case '%':
		case '&':
		case '\'':
		case '*':
		case '+':
		case '-':
		case '.':
		case '^':
		case '_':
		case '`':
		case '|':
		case '~':
			return true;
		default:
			return false;
	}
}

fn bool ai_http_valid_method(String method)
{
	if (method.len == 0) return false;
	for (usz i = 0; i < method.len; i++)
	{
		if (!ai_http_is_token_char(method[i])) return false;
	}
	return true;
}

fn bool ai_http_valid_header_name(String name)
{
	if (name.len == 0) return false;
	for (usz i = 0; i < name.len; i++)
	{
		if (!ai_http_is_token_char(name[i])) return false;
	}
	return true;
}

fn bool ai_http_valid_header_value(String value)
{
	for (usz i = 0; i < value.len; i++)
	{
		int c = ((int)value[i]) & 0xFF;
		if (c < 0x20 || c == 0x7F) return false;
	}
	return ai_http_valid_utf8(value);
}

fn bool ai_http_valid_url(String url)
{
	if (url.len == 0) return false;
	bool https = url.starts_with("https://");
	bool http  = url.starts_with("http://");
	if (!http && !https) return false;
	usz scheme_len = https ? 8 : 7;
	if (url.len <= scheme_len) return false;
	usz i = scheme_len;
	while (i < url.len && url[i] != '/' && url[i] != '?' && url[i] != '#') i++;
	if (i == scheme_len) return false;
	for (i = 0; i < url.len; i++)
	{
		int c = ((int)url[i]) & 0xFF;
		if (c <= 0x20 || c == 0x7F || c == '"' || c == '\\') return false;
	}
	return ai_http_valid_utf8(url);
}

fn bool ai_http_validate_request(AiHttpRequest* request)
{
	if (!ai_http_valid_method(request.method)) return false;
	if (!ai_http_valid_url(request.url)) return false;
	for (sz i = 0; i < request.headers.len(); i++)
	{
		if (!ai_http_valid_header_name(request.headers[i].name)) return false;
		if (!ai_http_valid_header_value(request.headers[i].value)) return false;
	}
	for (usz i = 0; i < request.body.len; i++)
	{
		if (request.body[i] == '\0') return false;
	}
	return true;
}

fn bool ai_http_parse_status_line(String line, int* out_status)
{
	if (!line.starts_with("HTTP/")) return false;
	usz i = 5;
	while (i < line.len && line[i] != ' ' && line[i] != '\t') i++;
	while (i < line.len && (line[i] == ' ' || line[i] == '\t')) i++;
	if (i + 3 > line.len) return false;
	int status = 0;
	for (int digit = 0; digit < 3; digit++)
	{
		char c = line[i + (usz)digit];
		if (c < '0' || c > '9') return false;
		status = status * 10 + (int)(c - '0');
	}
	if (i + 3 < line.len)
	{
		char next = line[i + 3];
		if (next != ' ' && next != '\t') return false;
	}
	if (status < 100 || status > 999) return false;
	*out_status = status;
	return true;
}

fn String ai_http_trim_ascii_spaces(String text)
{
	usz start = 0;
	usz end   = text.len;
	while (start < end && (text[start] == ' ' || text[start] == '\t')) start++;
	while (end > start && (text[end - 1] == ' ' || text[end - 1] == '\t')) end--;
	return text[start:end - start];
}

fn bool ai_http_parse_head(Allocator allocator, String raw, AiHttpResponseHead* out)
{
	out.init(allocator);
	if (raw.len == 0) return false;
	usz line_start = 0;
	bool first     = true;
	while (line_start <= raw.len)
	{
		usz line_end = line_start;
		while (line_end < raw.len && raw[line_end] != '\n') line_end++;
		usz len = line_end - line_start;
		if (len > 0 && raw[line_start + len - 1] == '\r') len--;
		String line = raw[line_start:len];
		if (first)
		{
			if (!ai_http_parse_status_line(line, &out.status))
			{
				out.destroy(allocator);
				out.init(allocator);
				return false;
			}
			first = false;
		}
		else if (line.len == 0)
		{
			break;
		}
		else
		{
			if (out.headers.len() >= (sz)AI_HTTP_MAX_HEADER_COUNT)
			{
				out.destroy(allocator);
				out.init(allocator);
				return false;
			}
			sz colon = -1;
			for (usz i = 0; i < line.len; i++)
			{
				if (line[i] == ':')
				{
					colon = (sz)i;
					break;
				}
			}
			if (colon <= 0)
			{
				out.destroy(allocator);
				out.init(allocator);
				return false;
			}
			String name  = line[0:(usz)colon];
			String value = ai_http_trim_ascii_spaces(line[(usz)colon + 1:line.len - (usz)colon - 1]);
			if (!ai_http_valid_header_name(name) || !ai_http_valid_header_value(value))
			{
				out.destroy(allocator);
				out.init(allocator);
				return false;
			}
			out.add_header(allocator, name, value);
		}
		if (line_end >= raw.len) break;
		line_start = line_end + 1;
	}
	if (out.status == 0)
	{
		out.destroy(allocator);
		out.init(allocator);
		return false;
	}
	return true;
}

fn bool ai_http_find_head_end(String bytes, usz* out_end)
{
	for (usz i = 0; i < bytes.len; i++)
	{
		if (bytes[i] == '\n')
		{
			if (i + 1 < bytes.len && bytes[i + 1] == '\n')
			{
				*out_end = i + 2;
				return true;
			}
		}
		if (bytes[i] == '\r' && i + 3 < bytes.len && bytes[i + 1] == '\n' && bytes[i + 2] == '\r'
			&& bytes[i + 3] == '\n')
		{
			*out_end = i + 4;
			return true;
		}
	}
	return false;
}

fn bool ai_http_status_retryable(int status)
{
	if (status == 408 || status == 425 || status == 429) return true;
	return status >= 500 && status <= 599;
}

fn AiErrorKind ai_http_status_error_kind(int status)
{
	switch (status)
	{
		case 401:
		case 403:
			return AiErrorKind.AUTH;
		case 408:
		case 504:
			return AiErrorKind.TIMEOUT;
		case 429:
			return AiErrorKind.LIMIT;
		case 400:
		case 405:
		case 406:
		case 409:
		case 410:
		case 413:
		case 414:
		case 415:
		case 422:
			return AiErrorKind.PROTOCOL;
		case 404:
			return AiErrorKind.UNSUPPORTED;
		default:
			return AiErrorKind.RPC;
	}
}

fn String ai_http_redact_with_secret(Allocator allocator, String text, String secret)
{
	if (text.len == 0) return "";
	if (secret.len > 0)
	{
		String[1] secrets = { secret };
		return ai_redact_with_secrets(allocator, text, secrets[0:1]);
	}
	return ai_redact_text(allocator, text);
}

struct AiHttpRetryPolicy
{
	int max_attempts;
	long base_delay_ms;
	long max_delay_ms;
}

fn AiHttpRetryPolicy ai_http_default_retry_policy()
{
	return {
		.max_attempts = AI_HTTP_DEFAULT_RETRY_MAX_ATTEMPTS,
		.base_delay_ms = AI_HTTP_DEFAULT_RETRY_BASE_MS,
		.max_delay_ms = AI_HTTP_DEFAULT_RETRY_MAX_MS,
	};
}

struct AiHttpRetryState
{
	int failed_attempts;
	bool exhausted;
	bool retry_scheduled;
	long delay_ms;
	long next_retry_at_ms;
}

fn void AiHttpRetryState.init(&self)
{
	*self = { };
}

fn void AiHttpRetryState.reset(&self)
{
	*self = { };
}

fn bool AiHttpRetryState.record_failure(&self, long now_ms, bool retryable, AiHttpRetryPolicy policy)
{
	self.failed_attempts++;
	if (!retryable || policy.max_attempts <= 0)
	{
		self.exhausted = true;
		self.retry_scheduled = false;
		self.delay_ms = 0;
		self.next_retry_at_ms = 0;
		return false;
	}
	if (self.failed_attempts >= policy.max_attempts)
	{
		self.exhausted = true;
		self.retry_scheduled = false;
		self.delay_ms = 0;
		self.next_retry_at_ms = 0;
		return false;
	}
	long delay = policy.base_delay_ms > 0 ? policy.base_delay_ms : 1;
	int shifts = self.failed_attempts - 1;
	if (shifts > 30) shifts = 30;
	for (int i = 0; i < shifts; i++)
	{
		if (policy.max_delay_ms > 0 && delay >= policy.max_delay_ms) break;
		delay += delay;
	}
	if (policy.max_delay_ms > 0 && delay > policy.max_delay_ms) delay = policy.max_delay_ms;
	self.delay_ms = delay;
	self.next_retry_at_ms = now_ms + delay;
	self.retry_scheduled = true;
	self.exhausted = false;
	return true;
}

fn void AiHttpRetryState.record_success(&self)
{
	self.reset();
}

fn bool AiHttpRetryState.retry_ready(&self, long now_ms)
{
	return self.retry_scheduled && !self.exhausted && now_ms >= self.next_retry_at_ms;
}