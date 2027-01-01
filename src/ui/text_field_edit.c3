module yun::ui;

import raylib6::rl;
import std::core::dstring;
import std::math;
import std::math::geometry;

fn void text_field_selection_bounds(usz anchor, usz cursor, usz text_len, usz* start, usz* end)
{
	usz a = anchor > text_len ? text_len : anchor;
	usz b = cursor > text_len ? text_len : cursor;
	if (a <= b)
	{
		if (start != null) *start = a;
		if (end != null) *end = b;
	}
	else
	{
		if (start != null) *start = b;
		if (end != null) *end = a;
	}
}

fn Rect text_field_selection_rect(
	RLFont font,
	Rect field,
	TextFieldStyle style,
	String text,
	float text_size,
	usz anchor,
	usz cursor,
	float scroll
)
{
	usz start = 0;
	usz end   = 0;
	text_field_selection_bounds(anchor, cursor, text.len, &start, &end);
	if (start >= end) return { };
	Rect inner = text_field_inner_rect(field, style);
	if (inner.width <= 0.0f || inner.height <= 0.0f) return { };
	float x1    = text_caret_x(font, text, text_size, start) - scroll;
	float x2    = text_caret_x(font, text, text_size, end) - scroll;
	float left  = math::max(inner.x, inner.x + x1);
	float right = math::min(inner.x + inner.width, inner.x + x2);
	if (right <= left) return { };
	return { .x = left, .y = inner.y, .width = right - left, .height = inner.height };
}

fn int text_field_align_offset(String buffer, int offset)
{
	if (offset <= 0) return 0;
	if ((usz)offset >= buffer.len) return (int)buffer.len;
	return (int)utf8_caret_index(buffer, (usz)offset);
}

fn int text_field_replace_range(char* buffer, int* len, int capacity, int start, int end, String insert)
{
	if (buffer == null || len == null || capacity < 0) return -1;
	int n = *len;
	if (n < 0) n = 0;
	if (n > capacity) n = capacity;
	String current = (String)buffer[0:(usz)n];
	int a          = text_field_align_offset(current, start);
	int b          = text_field_align_offset(current, end);
	if (b < a)
	{
		int temp = a;
		a = b;
		b = temp;
	}
	if (a > n) a = n;
	if (b > n) b = n;
	@pool()
	{
		DString filtered;
		filtered.init(tmem, insert.len);
		usz i = 0;
		while (i < insert.len)
		{
			usz index = i;
			int codepoint;
			if (!decode_utf8_next(insert, &index, &codepoint))
			{
				i++;
				continue;
			}
			i = index;
			if (codepoint < 32 || codepoint == 127) continue;
			char[4] encoded;
			int count = encode_utf8(codepoint, &encoded[0]);
			for (int k = 0; k < count; k++) filtered.append_char(encoded[k]);
		}
		String cleaned = filtered.str_view();
		int available  = capacity - (n - (b - a));
		if (available < 0) available = 0;
		if ((int)cleaned.len > available) cleaned = cleaned[0:utf8_prefix_len(cleaned, (usz)available)];
		int inserted = (int)cleaned.len;
		int tail     = n - b;
		for (int tail_i = tail - 1; tail_i >= 0; tail_i--)
		{
			buffer[a + inserted + tail_i] = buffer[b + tail_i];
		}
		for (int ins_i = 0; ins_i < inserted; ins_i++) buffer[a + ins_i] = cleaned[ins_i];
		int next_len = n - (b - a) + inserted;
		buffer[next_len] = 0;
		*len = next_len;
		filtered.free();
		return a + inserted;
	};
}

fn int text_field_insert_text(char* buffer, int* len, int capacity, int at, String insert)
{
	return text_field_replace_range(buffer, len, capacity, at, at, insert);
}

fn int text_field_delete_range(char* buffer, int* len, int start, int end)
{
	int capacity = len != null ? *len : 0;
	if (capacity < 0) capacity = 0;
	return text_field_replace_range(buffer, len, capacity, start, end, "");
}

fn bool text_field_copy_range(String text, usz anchor, usz cursor)
{
	usz start = 0;
	usz end   = 0;
	text_field_selection_bounds(anchor, cursor, text.len, &start, &end);
	start = utf8_caret_index(text, start);
	end = utf8_caret_index(text, end);
	if (start >= end) return false;
	return clipboard_copy_text(text[start:end - start]);
}

fn int text_field_cut_range(char* buffer, int* len, int start, int end)
{
	if (buffer == null || len == null) return -1;
	int n = *len;
	if (n < 0) n = 0;
	String current = (String)buffer[0:(usz)n];
	usz a          = (usz)text_field_align_offset(current, start);
	usz b          = (usz)text_field_align_offset(current, end);
	if (!text_field_copy_range(current, a, b)) return start;
	return text_field_replace_range(buffer, len, n, start, end, "");
}

fn int text_field_paste_clipboard(Allocator allocator, char* buffer, int* len, int capacity, int start, int end)
{
	String clip = clipboard_read_text(allocator);
	int result  = text_field_replace_range(buffer, len, capacity, start, end, clip);
	if (clip.len) ((String)clip).free(allocator);
	return result;
}