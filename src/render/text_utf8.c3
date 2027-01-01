module yun::render;

struct RenderUtf8Step
{
	int codepoint;
	int bytes;
	bool valid;
}

fn bool render_utf8_continuation(int byte)
{
	return (byte & 0xC0) == 0x80;
}

fn RenderUtf8Step render_utf8_invalid(int bytes)
{
	return { .codepoint = RENDER_TEXT_REPLACEMENT_CODEPOINT, .bytes = bytes, .valid = false };
}

fn RenderUtf8Step render_utf8_next(String text, usz index)
{
	if (index >= text.len) return render_utf8_invalid(0);
	int b0 = (int)text[index] & 0xFF;
	if (b0 <= 0x7F) return { .codepoint = b0, .bytes = 1, .valid = true };
	if (b0 < 0xC2 || b0 > 0xF4) return render_utf8_invalid(1);
	if (b0 <= 0xDF)
	{
		if (index + 1 >= text.len) return render_utf8_invalid(1);
		int b1 = (int)text[index + 1] & 0xFF;
		if (!render_utf8_continuation(b1)) return render_utf8_invalid(1);
		int cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F);
		return { .codepoint = cp, .bytes = 2, .valid = true };
	}
	if (b0 <= 0xEF)
	{
		if (index + 1 >= text.len) return render_utf8_invalid(1);
		int b1 = (int)text[index + 1] & 0xFF;
		if (!render_utf8_continuation(b1)) return render_utf8_invalid(1);
		if (b0 == 0xE0 && b1 < 0xA0) return render_utf8_invalid(1);
		if (b0 == 0xED && b1 >= 0xA0) return render_utf8_invalid(1);
		if (index + 2 >= text.len) return render_utf8_invalid(2);
		int b2 = (int)text[index + 2] & 0xFF;
		if (!render_utf8_continuation(b2)) return render_utf8_invalid(2);
		int cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F);
		return { .codepoint = cp, .bytes = 3, .valid = true };
	}
	if (index + 1 >= text.len) return render_utf8_invalid(1);
	int b1 = (int)text[index + 1] & 0xFF;
	if (!render_utf8_continuation(b1)) return render_utf8_invalid(1);
	if (b0 == 0xF0 && b1 < 0x90) return render_utf8_invalid(1);
	if (b0 == 0xF4 && b1 >= 0x90) return render_utf8_invalid(1);
	if (index + 2 >= text.len) return render_utf8_invalid(2);
	int b2 = (int)text[index + 2] & 0xFF;
	if (!render_utf8_continuation(b2)) return render_utf8_invalid(2);
	if (index + 3 >= text.len) return render_utf8_invalid(3);
	int b3 = (int)text[index + 3] & 0xFF;
	if (!render_utf8_continuation(b3)) return render_utf8_invalid(3);
	int cp = ((b0 & 0x07) << 18) | ((b1 & 0x3F) << 12) | ((b2 & 0x3F) << 6) | (b3 & 0x3F);
	if (cp > 0x10FFFF) return render_utf8_invalid(3);
	return { .codepoint = cp, .bytes = 4, .valid = true };
}