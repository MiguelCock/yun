module yun::vim;

import yun::input;
import yun::text;

fn bool is_space_at(PieceTable* table, usz offset)
{
	return input::word_class(table.byte_at(offset)) == input::WordClass.SPACE;
}

fn usz line_break(PieceTable* table, usz line)
{
	if (table.length() == 0) return 0;
	if (line + 1 >= table.line_count()) return table.length();
	usz next = table.line_start(line + 1);
	return next > 0 ? next - 1 : 0;
}

fn usz line_last(PieceTable* table, usz line)
{
	usz start = table.line_start(line);
	usz end   = line_break(table, line);
	if (end <= start) return start;
	return table.prev_boundary(end - 1);
}

fn usz line_first_nonblank(PieceTable* table, usz line)
{
	usz start = table.line_start(line);
	usz end   = line_break(table, line);
	usz pos   = start;
	while (pos < end)
	{
		char c = table.byte_at(pos);
		if (c != ' ' && c != '\t') break;
		pos = table.next_boundary(pos);
	}
	return pos < end ? pos : line_last(table, line);
}

fn usz clamp_normal_cursor(PieceTable* table, usz cursor)
{
	usz len = table.length();
	if (cursor > len) cursor = len;
	usz line = table.line_of(cursor);
	usz last = line_last(table, line);
	if (cursor > last) cursor = last;
	if (cursor > 0 && cursor < len && (((int)table.byte_at(cursor)) & 0xC0) == 0x80)
	{
		cursor = table.prev_boundary(cursor);
	}
	return cursor;
}

fn int utf8_encode_codepoint(int codepoint, char* out)
{
	if (codepoint < 0) codepoint = 0xFFFD;
	if (codepoint < 0x80)
	{
		out[0] = (char)codepoint;
		return 1;
	}
	if (codepoint < 0x800)
	{
		out[0] = (char)(0xC0 | (codepoint >> 6));
		out[1] = (char)(0x80 | (codepoint & 0x3F));
		return 2;
	}
	if (codepoint < 0x10000)
	{
		out[0] = (char)(0xE0 | (codepoint >> 12));
		out[1] = (char)(0x80 | ((codepoint >> 6) & 0x3F));
		out[2] = (char)(0x80 | (codepoint & 0x3F));
		return 3;
	}
	out[0] = (char)(0xF0 | (codepoint >> 18));
	out[1] = (char)(0x80 | ((codepoint >> 12) & 0x3F));
	out[2] = (char)(0x80 | ((codepoint >> 6) & 0x3F));
	out[3] = (char)(0x80 | (codepoint & 0x3F));
	return 4;
}

fn bool utf8_decode_at(PieceTable* table, usz offset, int* out_codepoint, usz* out_len)
{
	if (offset >= table.length()) return false;
	int b0 = (int)table.byte_at(offset) & 0xFF;
	if (b0 < 0x80)
	{
		*out_codepoint = b0;
		*out_len = 1;
		return true;
	}
	int need;
	int cp;
	int min_cp;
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
		*out_codepoint = 0xFFFD;
		*out_len = 1;
		return true;
	}
	if (offset + (usz)need >= table.length())
	{
		*out_codepoint = 0xFFFD;
		*out_len = 1;
		return true;
	}
	for (int i = 1; i <= need; i++)
	{
		int b = (int)table.byte_at(offset + (usz)i) & 0xFF;
		if ((b & 0xC0) != 0x80)
		{
			*out_codepoint = 0xFFFD;
			*out_len = 1;
			return true;
		}
		cp = (cp << 6) | (b & 0x3F);
	}
	if (cp < min_cp || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF))
	{
		*out_codepoint = 0xFFFD;
		*out_len = 1;
		return true;
	}
	*out_codepoint = cp;
	*out_len = (usz)need + 1;
	return true;
}

fn usz line_offset_for_column(PieceTable* table, usz line, usz target_col, bool allow_eol)
{
	usz start = table.line_start(line);
	usz end   = line_break(table, line);
	if (target_col == 0) return start;
	if (end <= start) return start;
	usz pos = start;
	while (pos < end)
	{
		usz next = table.next_boundary(pos);
		if (next > end) next = end;
		if (next - start > target_col) break;
		pos = next;
	}
	if (allow_eol) return pos > end ? end : pos;
	if (pos >= end) return table.prev_boundary(end - 1);
	return pos;
}

fn usz last_content_offset(PieceTable* table)
{
	usz len = table.length();
	if (len == 0) return 0;
	if (table.byte_at(len - 1) == '\n')
	{
		if (len == 1) return 0;
		return table.prev_boundary(len - 2);
	}
	return table.prev_boundary(len - 1);
}