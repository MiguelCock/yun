module yun::ai;

import std::core::dstring;

faultdef ACP_FRAME_TOO_LARGE;
faultdef ACP_FRAME_INVALID;

enum AcpFrameStatus : int
{
	OK,
	NEED_MORE,
	MALFORMED,
	TOO_LARGE,
}

struct AcpFrame
{
	AcpFrameStatus status;
	String body;
	usz consumed;
}

fn bool acp_valid_utf8(char[] bytes)
{
	usz i = 0;
	while (i < bytes.len)
	{
		int b = ((int)bytes[i]) & 0xFF;
		if (b < 0x80)
		{
			i++;
			continue;
		}
		int extra     = 0;
		int codepoint = 0;
		int minimum   = 0;
		if ((b & 0xE0) == 0xC0)
		{
			extra = 1;
			codepoint = (int)(b & 0x1F);
			minimum = 0x80;
		}
		else if ((b & 0xF0) == 0xE0)
		{
			extra = 2;
			codepoint = (int)(b & 0x0F);
			minimum = 0x800;
		}
		else if ((b & 0xF8) == 0xF0)
		{
			extra = 3;
			codepoint = (int)(b & 0x07);
			minimum = 0x10000;
		}
		else
		{
			return false;
		}
		if (i + (usz)extra >= bytes.len) return false;
		for (int j = 1; j <= extra; j++)
		{
			int next = ((int)bytes[i + (usz)j]) & 0xFF;
			if ((next & 0xC0) != 0x80) return false;
			codepoint = (codepoint << 6) | (int)(next & 0x3F);
		}
		if (codepoint < minimum) return false;
		if (codepoint > 0x10FFFF) return false;
		if (codepoint >= 0xD800 && codepoint <= 0xDFFF) return false;
		i += (usz)extra + 1;
	}
	return true;
}

fn AcpFrame acp_frame_next(char[] buffer, usz max_bytes)
{
	AcpFrame result  = { .status = AcpFrameStatus.NEED_MORE, .consumed = 0 };
	bool has_newline = false;
	usz line_end     = 0;
	for (usz i = 0; i < buffer.len; i++)
	{
		if (buffer[i] == '\n')
		{
			has_newline = true;
			line_end = i;
			break;
		}
	}
	if (!has_newline)
	{
		if (buffer.len > max_bytes) result.status = AcpFrameStatus.TOO_LARGE;
		return result;
	}
	usz consumed = line_end + 1;
	usz body_len = line_end;
	if (body_len > 0 && buffer[body_len - 1] == '\r') body_len--;
	if (body_len > max_bytes)
	{
		result.status = AcpFrameStatus.TOO_LARGE;
		result.consumed = consumed;
		return result;
	}
	if (body_len == 0 || !acp_valid_utf8(buffer[0:body_len]))
	{
		result.status = AcpFrameStatus.MALFORMED;
		result.consumed = consumed;
		return result;
	}
	result.status = AcpFrameStatus.OK;
	result.body = (String)buffer[0:body_len];
	result.consumed = consumed;
	return result;
}

fn usz acp_discard_until_newline(char[] buffer)
{
	for (usz i = 0; i < buffer.len; i++)
	{
		if (buffer[i] == '\n') return i + 1;
	}
	return 0;
}

fn String? acp_frame_encode(Allocator allocator, String json, usz max_bytes)
{
	if (json.len == 0 || json.len > max_bytes) return ACP_FRAME_TOO_LARGE~;
	for (usz i = 0; i < json.len; i++)
	{
		char c = json[i];
		if (c == '\n' || c == '\r') return ACP_FRAME_INVALID~;
	}
	if (!acp_valid_utf8(json.ptr[0:json.len])) return ACP_FRAME_INVALID~;
	DString out;
	out.init(allocator, (sz)json.len + 1);
	out.append_string(json);
	out.append_char('\n');
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}