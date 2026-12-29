module yun::ai;

import std::core::mem;

fn void ai_curl_clear_secrets(AiCurlTransport* curl)
{
	for (sz i = 0; i < curl.secrets.len(); i++)
	{
		String secret = curl.secrets.get(i);
		if (secret.len > 0) secret.free(mem);
	}
	curl.secrets.clear();
}

fn bool ai_curl_has_secret(AiCurlTransport* curl, String candidate)
{
	for (sz i = 0; i < curl.secrets.len(); i++)
	{
		if (curl.secrets.get(i).compare_to(candidate) == 0) return true;
	}
	return false;
}

fn void ai_curl_add_secret(AiCurlTransport* curl, String secret)
{
	if (secret.len == 0) return;
	if (ai_curl_has_secret(curl, secret)) return;
	curl.secrets.push(secret.copy(mem));
}

fn void ai_curl_capture_secrets(AiCurlTransport* curl, AiHttpRequest* request)
{
	ai_curl_clear_secrets(curl);
	for (sz i = 0; i < request.headers.len(); i++)
	{
		AiHttpHeader header = request.headers.get(i);
		if (ai_http_header_name_equal(
			header.name,
			"x-api-key"
		) || ai_http_header_name_equal(header.name, "x-goog-api-key"))
		{
			ai_curl_add_secret(curl, header.value);
		}
		else if (ai_http_header_name_equal(header.name, "authorization"))
		{
			String value = header.value;
			if (value.starts_with("Bearer "))
			{
				value = value[7:value.len - 7];
			}
			else if (value.starts_with("bearer "))
			{
				value = value[7:value.len - 7];
			}
			ai_curl_add_secret(curl, value);
		}
	}
}

fn String ai_curl_redact(AiCurlTransport* curl, Allocator allocator, String text)
{
	if (text.len == 0) return "";
	if (curl.secrets.len() > 0)
	{
		String[] secrets = curl.secrets.entries[0:curl.secrets.len()];
		return ai_redact_with_secrets(allocator, text, secrets);
	}
	return ai_redact_text(allocator, text);
}

fn void ai_curl_set_error(AiCurlTransport* curl, AiErrorKind kind, String message)
{
	curl.error_kind = kind;
	String redacted = ai_curl_redact(curl, curl.allocator, message);
	if (curl.last_error.len > 0) curl.last_error.free(curl.allocator);
	curl.last_error = redacted;
}

fn void ai_curl_clear_error(AiCurlTransport* curl)
{
	ai_str_clear(&curl.last_error, curl.allocator);
	curl.error_kind = AiErrorKind.NONE;
}

fn bool ai_curl_clear_temp(AiCurlTransport* curl)
{
	bool config_ok = ai_http_temp_remove(&curl.temp_config_path, curl.allocator);
	bool body_ok   = ai_http_temp_remove(&curl.temp_body_path, curl.allocator);
	if (!config_ok || !body_ok) curl.temp_cleanup_failures++;
	return config_ok && body_ok;
}

fn void ai_curl_append_stderr_line(AiCurlTransport* curl, String line)
{
	if (line.len == 0) return;
	AiLimits limits = curl.limits_snapshot();
	usz cap         = limits.max_message_bytes;
	if (cap == 0 || cap > AI_HTTP_DEFAULT_MAX_STDERR_BYTES) cap = AI_HTTP_DEFAULT_MAX_STDERR_BYTES;
	String redacted = ai_curl_redact(curl, mem, line);
	if (cap == 0)
	{
		if (redacted.len > 0) redacted.free(mem);
		return;
	}
	if (redacted.len >= cap)
	{
		curl.stderr_capture.clear();
		usz start = redacted.len - cap;
		while (start < redacted.len && (((int)redacted[start]) & 0xC0) == 0x80)
		{
			start++;
		}
		curl.stderr_capture.append_string(redacted[start:redacted.len - start]);
		if (redacted.len > 0) redacted.free(mem);
		return;
	}
	if (curl.stderr_capture.len() > 0)
	{
		usz needed = 1 + redacted.len;
		usz keep   = cap > needed ? cap - needed : 0;
		if ((usz)curl.stderr_capture.len() > keep)
		{
			usz excess = (usz)curl.stderr_capture.len() - keep;
			while (excess < (usz)curl.stderr_capture.len()
				&& (((int)curl.stderr_capture.str_view()[excess]) & 0xC0) == 0x80)
			{
				excess++;
			}
			if (excess > (usz)curl.stderr_capture.len()) excess = (usz)curl.stderr_capture.len();
			curl.stderr_capture.delete(0, (sz)excess);
		}
		if (curl.stderr_capture.len() > 0) curl.stderr_capture.append_char('\n');
	}
	curl.stderr_capture.append_string(redacted);
	if (redacted.len > 0) redacted.free(mem);
}