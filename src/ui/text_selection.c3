module yun::ui;

import std::core::dstring;

struct TextSelection
{
	usz anchor;
	usz focus;
}

enum TextCaretMove : int
{
	LEFT,
	RIGHT,
	UP,
	DOWN,
	WORD_LEFT,
	WORD_RIGHT,
	LINE_START,
	LINE_END,
	DOC_START,
	DOC_END,
}

fn void text_selection_clear(TextSelection* sel)
{
	sel.anchor = 0;
	sel.focus = 0;
}

fn void text_selection_set(TextSelection* sel, String text, usz anchor, usz focus)
{
	sel.anchor = text_utf8_align(text, anchor);
	sel.focus = text_utf8_align(text, focus);
}

fn bool text_selection_has(TextSelection sel)
{
	return sel.anchor != sel.focus;
}

fn bool text_selection_bounds(TextSelection sel, usz* start_out, usz* end_out)
{
	if (sel.anchor <= sel.focus)
	{
		*start_out = sel.anchor;
		*end_out = sel.focus;
	}
	else
	{
		*start_out = sel.focus;
		*end_out = sel.anchor;
	}
	return *start_out < *end_out;
}

fn usz text_utf8_next(String text, usz index)
{
	if (index >= text.len) return text.len;
	index++;
	while (index < text.len && (((int)text[index] & 0xC0) == 0x80)) index++;
	return index;
}

fn usz text_utf8_prev(String text, usz index)
{
	if (index == 0 || text.len == 0) return 0;
	if (index > text.len) index = text.len;
	index--;
	while (index > 0 && (((int)text[index] & 0xC0) == 0x80)) index--;
	return index;
}

fn usz text_utf8_align(String text, usz index)
{
	if (index == 0 || text.len == 0) return 0;
	if (index >= text.len) return text.len;
	while (index > 0 && index < text.len && (((int)text[index] & 0xC0) == 0x80)) index--;
	return index;
}

fn usz text_utf8_count(String text)
{
	usz count = 0;
	usz index = 0;
	while (index < text.len)
	{
		index = text_utf8_next(text, index);
		count++;
	}
	return count;
}

fn bool text_ascii_space(char c)
{
	return c == ' ' || c == '\t' || c == '\n' || c == '\r';
}

fn int text_char_class(String text, usz index)
{
	if (index >= text.len) return 0;
	char c = text[index];
	if (text_ascii_space(c)) return 0;
	int b = (int)c & 0xFF;
	if (b >= 0x80) return 1;
	if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_') return 1;
	return 2;
}

fn usz text_word_left(String text, usz offset)
{
	offset = text_utf8_align(text, offset);
	while (offset > 0)
	{
		usz prev = text_utf8_prev(text, offset);
		if (text_char_class(text, prev) != 0) break;
		offset = prev;
	}
	if (offset > 0)
	{
		usz prev = text_utf8_prev(text, offset);
		int cls  = text_char_class(text, prev);
		while (offset > 0)
		{
			prev = text_utf8_prev(text, offset);
			if (text_char_class(text, prev) != cls) break;
			offset = prev;
		}
	}
	return offset;
}

fn usz text_word_right(String text, usz offset)
{
	offset = text_utf8_align(text, offset);
	if (offset >= text.len) return text.len;
	int cls = text_char_class(text, offset);
	while (offset < text.len && text_char_class(text, offset) == cls) offset = text_utf8_next(text, offset);
	while (offset < text.len && text_char_class(text, offset) == 0) offset = text_utf8_next(text, offset);
	return offset;
}

fn bool text_word_bounds(String text, usz offset, usz* start_out, usz* end_out)
{
	offset = text_utf8_align(text, offset);
	if (text.len == 0)
	{
		*start_out = 0;
		*end_out = 0;
		return false;
	}
	usz probe = offset;
	if (probe >= text.len)
	{
		probe = text_utf8_prev(text, text.len);
	}
	else if (text_char_class(text, probe) == 0 && probe > 0)
	{
		usz prev = text_utf8_prev(text, probe);
		if (text_char_class(text, prev) != 0) probe = prev;
	}
	int cls   = text_char_class(text, probe);
	usz start = probe;
	while (start > 0)
	{
		usz prev = text_utf8_prev(text, start);
		if (text_char_class(text, prev) != cls) break;
		start = prev;
	}
	usz end = probe;
	while (end < text.len)
	{
		usz next = text_utf8_next(text, end);
		if (next <= end) break;
		if (text_char_class(text, end) != cls) break;
		end = next;
	}
	*start_out = start;
	*end_out = end;
	return start < end;
}

fn usz text_line_start(String text, usz offset)
{
	offset = text_utf8_align(text, offset);
	usz index = offset;
	while (index > 0 && text[index - 1] != '\n') index--;
	return index;
}

fn usz text_line_end(String text, usz offset)
{
	offset = text_utf8_align(text, offset);
	usz index = offset;
	while (index < text.len && text[index] != '\n') index++;
	return index;
}

fn usz text_caret_move(String text, usz offset, TextCaretMove move)
{
	offset = text_utf8_align(text, offset);
	switch (move)
	{
		case TextCaretMove.LEFT:
			return text_utf8_prev(text, offset);
		case TextCaretMove.RIGHT:
			return text_utf8_next(text, offset);
		case TextCaretMove.WORD_LEFT:
			return text_word_left(text, offset);
		case TextCaretMove.WORD_RIGHT:
			return text_word_right(text, offset);
		case TextCaretMove.LINE_START:
			return text_line_start(text, offset);
		case TextCaretMove.LINE_END:
			return text_line_end(text, offset);
		case TextCaretMove.DOC_START:
			return 0;
		case TextCaretMove.DOC_END:
			return text.len;
		case TextCaretMove.UP:
		case TextCaretMove.DOWN:
			return offset;
	}
}

fn usz text_sanitize_escape_end(String text, usz index)
{
	usz i = index + 1;
	if (i >= text.len) return i;
	char kind = text[i];
	if (kind == '[')
	{
		i++;
		while (i < text.len)
		{
			int b = (int)text[i] & 0xFF;
			i++;
			if (b >= 0x40 && b <= 0x7E) break;
		}
		return i;
	}
	if (kind == ']')
	{
		i++;
		while (i < text.len)
		{
			if (text[i] == 0x07)
			{
				i++;
				break;
			}
			if (text[i] == 0x1B && i + 1 < text.len && text[i + 1] == '\\')
			{
				i += 2;
				break;
			}
			i++;
		}
		return i;
	}
	if (kind == 'P' || kind == '^' || kind == '_' || kind == 'X')
	{
		i++;
		while (i < text.len)
		{
			if (text[i] == 0x1B && i + 1 < text.len && text[i + 1] == '\\')
			{
				i += 2;
				break;
			}
			i++;
		}
		return i;
	}
	return i + 1;
}

fn bool text_utf8_decode(String text, usz* index, int* out_cp)
{
	if (*index >= text.len) return false;
	usz start = *index;
	int b0    = (int)text[*index] & 0xFF;
	if (b0 == 0)
	{
		*index += 1;
		return false;
	}
	if (b0 < 0x80)
	{
		*out_cp = b0;
		*index += 1;
		return true;
	}
	int need   = 0;
	int cp     = 0;
	int min_cp = 0;
	if ((b0 & 0xE0) == 0xC0)
	{
		need = 1;
		cp = b0 & 0x1F;
		min_cp = 0x80;
	}
	else if ((b0 & 0xF0) == 0xE0)
	{
		need = 2;
		cp = b0 & 0x0F;
		min_cp = 0x800;
	}
	else if ((b0 & 0xF8) == 0xF0)
	{
		need = 3;
		cp = b0 & 0x07;
		min_cp = 0x10000;
	}
	else
	{
		*index = start + 1;
		return false;
	}
	if (start + (usz)need >= text.len)
	{
		*index = start + 1;
		return false;
	}
	for (int i = 1; i <= need; i++)
	{
		int b = (int)text[start + (usz)i] & 0xFF;
		if ((b & 0xC0) != 0x80)
		{
			*index = start + 1;
			return false;
		}
		cp = (cp << 6) | (b & 0x3F);
	}
	if (cp < min_cp || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF))
	{
		*index = start + 1;
		return false;
	}
	*out_cp = cp;
	*index = start + (usz)need + 1;
	return true;
}

fn bool text_codepoint_hidden(int cp)
{
	if (cp >= 0x200B && cp <= 0x200F) return true;
	if (cp >= 0x202A && cp <= 0x202E) return true;
	if (cp >= 0x2060 && cp <= 0x206F) return true;
	if (cp == 0x061C) return true;
	if (cp == 0xFEFF) return true;
	if (cp >= 0xFFF9 && cp <= 0xFFFB) return true;
	return false;
}

fn bool text_codepoint_control(int cp)
{
	if (cp == '\n' || cp == '\t') return false;
	if (cp >= 0 && cp < 32) return true;
	if (cp == 127) return true;
	if (cp >= 0x80 && cp <= 0x9F) return true;
	return false;
}

<*
 Appends plain text with ANSI escapes, control/bidi characters, and invalid UTF-8 stripped while normalizing
 newlines and tabs for display and copy.
*>
fn void text_plain_sanitize_append(DString* out, String text)
{
	if (text.len == 0) return;
	usz i = 0;
	while (i < text.len)
	{
		char c = text[i];
		if (c == 0x1B)
		{
			i = text_sanitize_escape_end(text, i);
			continue;
		}
		if (c == '\r')
		{
			if (i + 1 < text.len && text[i + 1] == '\n') i++;
			out.append_char('\n');
			i++;
			continue;
		}
		if (c == '\t')
		{
			for (int k = 0; k < 4; k++) out.append_char(' ');
			i++;
			continue;
		}
		if (c == '\n')
		{
			out.append_char('\n');
			i++;
			continue;
		}
		if ((int)c >= 0 && (int)c < 32 || c == 127)
		{
			i++;
			continue;
		}
		int cp    = 0;
		usz start = i;
		if (!text_utf8_decode(text, &i, &cp))
		{
			if (i <= start) i = start + 1;
			continue;
		}
		if ((int)text[start] >= 0x80 && (text_codepoint_control(cp) || text_codepoint_hidden(cp))) continue;
		if (text_codepoint_hidden(cp)) continue;
		out.append_bytes(text[start:i - start]);
	}
}

<*
 Strips ANSI escapes, control/bidi characters, and invalid UTF-8 while normalizing newlines and tabs for plain-text
 display and copy. Returns an allocator-owned copy, or "" for empty input.
*>
fn String text_plain_sanitize(Allocator allocator, String text)
{
	if (text.len == 0) return "";
	DString out;
	out.init(allocator, (sz)text.len);
	text_plain_sanitize_append(&out, text);
	if (out.len() == 0)
	{
		out.free();
		return "";
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}