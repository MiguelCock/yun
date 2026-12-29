module yun::ai;

import std::core::dstring;

enum AiInlineCompletionStatus : int
{
	OK,
	EMPTY,
	OVERSIZED,
	INVALID,
}

fn bool ai_inline_completion_open_fence(String line, char* out_char, int* out_count)
{
	usz start = 0;
	usz end   = line.len;
	while (start < end && (line[start] == ' ' || line[start] == '\t' || line[start] == '\r')) start++;
	while (end > start && (line[end - 1] == ' ' || line[end - 1] == '\t' || line[end - 1] == '\r')) end--;
	if (end - start < 3) return false;
	char fence = line[start];
	if (fence != '`' && fence != '~') return false;
	int count = 0;
	while (start + (usz)count < end && line[start + (usz)count] == fence) count++;
	if (count < 3) return false;
	*out_char = fence;
	*out_count = count;
	return true;
}

fn bool ai_inline_completion_fence_line(String line, char* out_char, int* out_count)
{
	usz start = 0;
	usz end   = line.len;
	while (start < end && (line[start] == ' ' || line[start] == '\t' || line[start] == '\r')) start++;
	while (end > start && (line[end - 1] == ' ' || line[end - 1] == '\t' || line[end - 1] == '\r')) end--;
	if (end - start < 3) return false;
	char fence = line[start];
	if (fence != '`' && fence != '~') return false;
	int count = 0;
	for (usz i = start; i < end; i++)
	{
		if (line[i] == fence)
		{
			count++;
		}
		else if (line[i] == ' ' || line[i] == '\t')
		{
			break;
		}
		else
		{
			count = 0;
			break;
		}
	}
	if (count < 3) return false;
	*out_char = fence;
	*out_count = count;
	return true;
}

<*
 Normalizes a provider completion: converts CRLF/CR to LF, validates UTF-8 and control characters, and
 strips one Markdown code fence only when the entire response is wrapped in matching fences. Rejects
 empty/whitespace-only, oversized, or invalid completions.
*>
fn AiInlineCompletionStatus ai_inline_normalize_completion(Allocator allocator, String raw, String* out)
{
	*out = "";
	if (raw.len == 0) return AiInlineCompletionStatus.EMPTY;
	if (!ai_http_valid_utf8(raw)) return AiInlineCompletionStatus.INVALID;
	DString normalized;
	normalized.init(allocator, (sz)(raw.len + 1));
	for (usz i = 0; i < raw.len; i++)
	{
		char c = raw[i];
		if (c == '\r')
		{
			if (i + 1 < raw.len && raw[i + 1] == '\n') i++;
			normalized.append_char('\n');
		}
		else
		{
			normalized.append_char(c);
		}
	}
	String text = normalized.str_view();
	for (usz i = 0; i < text.len; i++)
	{
		char c = text[i];
		if ((int)c == 0)
		{
			normalized.free();
			return AiInlineCompletionStatus.INVALID;
		}
		int b = (int)c & 0xFF;
		if ((b < 0x20 && c != '\n' && c != '\t') || b == 0x7F)
		{
			normalized.free();
			return AiInlineCompletionStatus.INVALID;
		}
	}
	usz content_start = 0;
	usz content_end   = text.len;
	usz first_nl      = text.len;
	for (usz i = 0; i < text.len; i++)
	{
		if (text[i] == '\n')
		{
			first_nl = i;
			break;
		}
	}
	char open_char   = 0;
	int open_count   = 0;
	bool first_fence = ai_inline_completion_open_fence(text[0:first_nl], &open_char, &open_count);
	if (first_fence && first_nl < text.len)
	{
		usz last_end = text.len;
		while (last_end > 0 && ai_char_is_space(text[last_end - 1])) last_end--;
		if (last_end > first_nl)
		{
			usz last_start = last_end;
			while (last_start > 0 && text[last_start - 1] != '\n') last_start--;
			char close_char = 0;
			int close_count = 0;
			bool close_fence = ai_inline_completion_fence_line(
				text[last_start:last_end - last_start],
				&close_char,
				&close_count
			);
			if (close_fence && close_char == open_char && close_count >= open_count && last_start > first_nl + 1)
			{
				content_start = first_nl + 1;
				content_end = last_start;
				if (content_end > content_start && text[content_end - 1] == '\n') content_end--;
			}
		}
	}
	usz content_len = content_end > content_start ? content_end - content_start : 0;
	if (content_len == 0)
	{
		normalized.free();
		return AiInlineCompletionStatus.EMPTY;
	}
	bool any_non_space = false;
	int lines          = 1;
	for (usz i = content_start; i < content_end; i++)
	{
		char c = text[i];
		if (c == '\n') lines++;
		if (!ai_char_is_space(c)) any_non_space = true;
	}
	if (!any_non_space)
	{
		normalized.free();
		return AiInlineCompletionStatus.EMPTY;
	}
	if (content_len > (usz)AI_INLINE_MAX_COMPLETION_BYTES || lines > AI_INLINE_MAX_COMPLETION_LINES)
	{
		normalized.free();
		return AiInlineCompletionStatus.OVERSIZED;
	}
	*out = text[content_start:content_len].copy(allocator);
	normalized.free();
	return AiInlineCompletionStatus.OK;
}

fn String ai_inline_completion_status_name(AiInlineCompletionStatus status)
{
	switch (status)
	{
		case OK:
			return "ok";
		case EMPTY:
			return "empty";
		case OVERSIZED:
			return "oversized";
		case INVALID:
			return "invalid";
	}
}

<* Returns the UTF-8 byte length accepted by a word-wise completion accept. *>
fn usz ai_inline_accept_word_len(String text)
{
	if (text.len == 0) return 0;
	usz pos = 0;
	while (pos < text.len)
	{
		int b     = (int)text[pos] & 0xFF;
		bool word = (b >= 'a' && b <= 'z') || (b >= 'A' && b <= 'Z') || (b >= '0' && b <= '9') || b == '_' || b >= 0x80;
		if (word) break;
		if (ai_inline_utf8_continuation(text[pos]))
		{
			pos++;
		}
		else
		{
			pos++;
		}
	}
	if (pos >= text.len) return text.len;
	usz start = pos;
	while (pos < text.len)
	{
		int b     = (int)text[pos] & 0xFF;
		bool word = (b >= 'a' && b <= 'z') || (b >= 'A' && b <= 'Z') || (b >= '0' && b <= '9') || b == '_' || b >= 0x80;
		if (!word) break;
		if (ai_inline_utf8_continuation(text[pos]))
		{
			pos++;
		}
		else
		{
			pos++;
		}
	}
	return pos > start ? pos : text.len;
}

fn String ai_inline_error_kind_name(AiErrorKind kind)
{
	switch (kind)
	{
		case NONE:
			return "unknown error";
		case CANCELLED:
			return "cancelled";
		case TIMEOUT:
			return "timed out";
		case TRANSPORT:
			return "transport error";
		case PROTOCOL:
			return "protocol error";
		case UNSUPPORTED:
			return "unsupported capability";
		case LIMIT:
			return "limit exceeded";
		case AUTH:
			return "authentication failed";
		case RPC:
			return "provider error";
		case CONFIG:
			return "configuration error";
		case INTERNAL:
			return "internal error";
	}
}