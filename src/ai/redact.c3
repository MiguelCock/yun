module yun::ai;

import std::core::dstring;

fn bool ai_redact_is_alpha(char c)
{
	return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z');
}

fn bool ai_redact_is_digit(char c)
{
	return c >= '0' && c <= '9';
}

fn char ai_redact_lower(char c)
{
	if (c >= 'A' && c <= 'Z') return (char)(c + 32);
	return c;
}

fn bool ai_redact_is_word(char c)
{
	return ai_redact_is_alpha(c) || ai_redact_is_digit(c) || c == '_' || c == '-';
}

fn bool ai_redact_is_token(char c)
{
	return ai_redact_is_alpha(c) || ai_redact_is_digit(c) || c == '_' || c == '-';
}

fn bool ai_redact_ci_starts_at(String text, usz index, String lower_prefix)
{
	if (index + lower_prefix.len > text.len) return false;
	for (usz i = 0; i < lower_prefix.len; i++)
	{
		if (ai_redact_lower(text[index + i]) != lower_prefix[i]) return false;
	}
	return true;
}

fn bool ai_redact_ci_equals(String a, String lower_b)
{
	if (a.len != lower_b.len) return false;
	for (usz i = 0; i < a.len; i++)
	{
		if (ai_redact_lower(a[i]) != lower_b[i]) return false;
	}
	return true;
}

fn bool ai_redact_ci_ends_with(String a, String lower_suffix)
{
	if (a.len < lower_suffix.len) return false;
	usz start = a.len - lower_suffix.len;
	for (usz i = 0; i < lower_suffix.len; i++)
	{
		if (ai_redact_lower(a[start + i]) != lower_suffix[i]) return false;
	}
	return true;
}

fn bool ai_redact_ci_contains(String a, String lower_needle)
{
	if (lower_needle.len == 0) return true;
	if (a.len < lower_needle.len) return false;
	for (usz start = 0; start + lower_needle.len <= a.len; start++)
	{
		bool match = true;
		for (usz i = 0; i < lower_needle.len; i++)
		{
			if (ai_redact_lower(a[start + i]) != lower_needle[i])
			{
				match = false;
				break;
			}
		}
		if (match) return true;
	}
	return false;
}

fn bool ai_redact_sensitive_key(String key)
{
	if (ai_redact_ci_equals(
		key,
		"api_key"
	) || ai_redact_ci_equals(
		key,
		"apikey"
	) || ai_redact_ci_equals(
		key,
		"api-key"
	) || ai_redact_ci_equals(
		key,
		"x-api-key"
	) || ai_redact_ci_equals(
		key,
		"token"
	) || ai_redact_ci_equals(
		key,
		"secret"
	) || ai_redact_ci_equals(
		key,
		"password"
	) || ai_redact_ci_equals(
		key,
		"passwd"
	) || ai_redact_ci_equals(
		key,
		"authorization"
	) || ai_redact_ci_equals(key, "private_key") || ai_redact_ci_equals(key, "client_secret"))
	{
		return true;
	}
	if (ai_redact_ci_ends_with(
		key,
		"_api_key"
	) || ai_redact_ci_ends_with(
		key,
		"_secret"
	) || ai_redact_ci_ends_with(
		key,
		"_password"
	) || ai_redact_ci_ends_with(
		key,
		"_passwd"
	) || ai_redact_ci_ends_with(
		key,
		"_token"
	) || ai_redact_ci_ends_with(
		key,
		"_credential"
	) || ai_redact_ci_ends_with(
		key,
		"_credentials"
	) || ai_redact_ci_ends_with(
		key,
		"-api-key"
	) || ai_redact_ci_ends_with(
		key,
		"-secret"
	) || ai_redact_ci_ends_with(
		key,
		"-password"
	) || ai_redact_ci_ends_with(
		key,
		"-token"
	) || ai_redact_ci_ends_with(key, "-credential") || ai_redact_ci_ends_with(key, "-credentials"))
	{
		return true;
	}
	if (ai_redact_ci_ends_with(key, "_key") || ai_redact_ci_ends_with(key, "-key"))
	{
		if (ai_redact_ci_contains(
			key,
			"api"
		) || ai_redact_ci_contains(
			key,
			"secret"
		) || ai_redact_ci_contains(
			key,
			"access"
		) || ai_redact_ci_contains(key, "private") || ai_redact_ci_contains(key, "client"))
		{
			return true;
		}
	}
	return false;
}

fn bool ai_redact_bytes_equal(String text, usz index, String needle)
{
	if (index + needle.len > text.len) return false;
	for (usz i = 0; i < needle.len; i++)
	{
		if (text[index + i] != needle[i]) return false;
	}
	return true;
}

fn usz ai_redact_token_end(String text, usz start)
{
	usz i = start;
	while (i < text.len && ai_redact_is_token(text[i])) i++;
	return i;
}

fn usz ai_redact_bearer_end(String text, usz start)
{
	usz i = start;
	while (i < text.len)
	{
		char c = text[i];
		if (c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '"' || c == '\'' || c == ',' || c == ';'
			|| c == '&'
			|| c == '}'
			|| c == ']'
			|| c == ')')
		{
			break;
		}
		i++;
	}
	return i;
}

fn usz ai_redact_quoted_end(String text, usz start)
{
	char quote = text[start];
	usz i      = start + 1;
	while (i < text.len)
	{
		char c = text[i];
		if (c == '\\' && i + 1 < text.len)
		{
			i += 2;
			continue;
		}
		if (c == quote) return i + 1;
		i++;
	}
	return text.len;
}

fn usz ai_redact_unquoted_end(String text, usz start)
{
	usz i = start;
	while (i < text.len)
	{
		char c = text[i];
		if (c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == ',' || c == ';' || c == '&' || c == '}' || c == ']'
			|| c == ')'
			|| c == '"'
			|| c == '\'')
		{
			break;
		}
		i++;
	}
	return i;
}

fn usz ai_redact_known_prefix_len(String text, usz index)
{
	if (ai_redact_ci_starts_at(text, index, "sk-")) return 3;
	if (ai_redact_ci_starts_at(text, index, "rk-")) return 3;
	if (ai_redact_ci_starts_at(text, index, "ghp_")) return 4;
	if (ai_redact_ci_starts_at(text, index, "gho_")) return 4;
	if (ai_redact_ci_starts_at(text, index, "ghu_")) return 4;
	if (ai_redact_ci_starts_at(text, index, "ghs_")) return 4;
	if (ai_redact_ci_starts_at(text, index, "ghr_")) return 4;
	if (ai_redact_ci_starts_at(text, index, "github_pat_")) return 11;
	if (ai_redact_ci_starts_at(text, index, "xoxb-")) return 5;
	if (ai_redact_ci_starts_at(text, index, "xoxp-")) return 5;
	if (ai_redact_ci_starts_at(text, index, "xoxa-")) return 5;
	if (ai_redact_ci_starts_at(text, index, "xoxr-")) return 5;
	if (ai_redact_ci_starts_at(text, index, "xoxs-")) return 5;
	if (ai_redact_ci_starts_at(text, index, "akia")) return 4;
	if (ai_redact_ci_starts_at(text, index, "asia")) return 4;
	if (ai_redact_ci_starts_at(text, index, "aiza")) return 4;
	if (ai_redact_ci_starts_at(text, index, "ya29.")) return 5;
	if (ai_redact_ci_starts_at(text, index, "hf_")) return 3;
	return 0;
}

fn void ai_redact_append_slice(DString* out, String text, usz start, usz end)
{
	if (end <= start) return;
	out.append_string(text[start:end - start]);
}

fn String ai_redact_with_secrets(Allocator allocator, String text, String[] secrets)
{
	if (text.len == 0) return "";
	DString out;
	out.init(allocator, (sz)text.len);
	usz i = 0;
	while (i < text.len)
	{
		bool matched_secret = false;
		for (usz s = 0; s < secrets.len; s++)
		{
			String secret = secrets[s];
			if (secret.len == 0) continue;
			if (ai_redact_bytes_equal(text, i, secret))
			{
				out.append_string("[REDACTED]");
				i += secret.len;
				matched_secret = true;
				break;
			}
		}
		if (matched_secret) continue;

		if (i == 0 || !ai_redact_is_word(text[i - 1]))
		{
			if (ai_redact_ci_starts_at(text, i, "bearer ") || ai_redact_ci_starts_at(text, i, "basic "))
			{
				usz token_start = i + 7;
				usz token_end   = ai_redact_bearer_end(text, token_start);
				if (token_end > token_start)
				{
					ai_redact_append_slice(&out, text, i, token_start);
					out.append_string("[REDACTED]");
					i = token_end;
					continue;
				}
			}
		}

		if (i == 0 || !ai_redact_is_token(text[i - 1]))
		{
			usz prefix_len = ai_redact_known_prefix_len(text, i);
			if (prefix_len > 0)
			{
				usz token_end = ai_redact_token_end(text, i + prefix_len);
				if (token_end > i + prefix_len)
				{
					out.append_string("[REDACTED]");
					i = token_end;
					continue;
				}
			}
		}

		if (ai_redact_is_alpha(text[i]) || text[i] == '_')
		{
			if (i == 0 || !ai_redact_is_word(text[i - 1]))
			{
				usz key_end = i;
				while (key_end < text.len && ai_redact_is_word(text[key_end])) key_end++;
				String key = text[i:key_end - i];
				if (ai_redact_sensitive_key(key))
				{
					usz after_key = key_end;
					if (after_key < text.len && text[after_key] == '"' && i > 0 && text[i - 1] == '"')
					{
						after_key++;
					}
					usz p = after_key;
					while (p < text.len && (text[p] == ' ' || text[p] == '\t')) p++;
					if (p < text.len && (text[p] == '=' || text[p] == ':'))
					{
						bool authorization = ai_redact_ci_equals(key, "authorization");
						usz q              = p + 1;
						while (q < text.len && (text[q] == ' ' || text[q] == '\t')) q++;
						if (q < text.len)
						{
							usz val_start = q;
							usz val_end   = val_start;
							char c        = text[val_start];
							if (c == '"' || c == '\'')
							{
								val_end = ai_redact_quoted_end(text, val_start);
							}
							else if (authorization)
							{
								while (val_end < text.len && text[val_end] != '\n' && text[val_end] != '\r'
									&& text[val_end] != ';')
								{
									val_end++;
								}
								while (val_end > val_start && (text[val_end - 1] == ' ' || text[val_end - 1] == '\t'))
								{
									val_end--;
								}
							}
							else
							{
								val_end = ai_redact_unquoted_end(text, val_start);
							}
							if (val_end > val_start)
							{
								ai_redact_append_slice(&out, text, i, val_start);
								out.append_string("[REDACTED]");
								i = val_end;
								continue;
							}
						}
					}
				}
			}
		}

		out.append_char(text[i]);
		i++;
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn String ai_redact_text(Allocator allocator, String text)
{
	String[] no_secrets = { };
	return ai_redact_with_secrets(allocator, text, no_secrets);
}
fn void ai_redact_set(String* field, Allocator allocator, String text)
{
	String redacted = ai_redact_text(allocator, text);
	if (field.len > 0) field.free(allocator);
	*field = redacted;
}