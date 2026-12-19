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

fn usz motion_left(PieceTable* table, usz cursor, int count)
{
	usz start = table.line_start(table.line_of(cursor));
	for (int i = 0; i < count; i++)
	{
		if (cursor <= start) break;
		cursor = table.prev_boundary(cursor - 1);
	}
	return cursor;
}

fn usz motion_right(PieceTable* table, usz cursor, int count)
{
	usz line = table.line_of(cursor);
	usz end  = line_break(table, line);
	for (int i = 0; i < count; i++)
	{
		if (cursor >= end) break;
		cursor = table.next_boundary(cursor);
		if (cursor > end) cursor = end;
	}
	return cursor;
}

fn usz motion_up(PieceTable* table, usz cursor, int count)
{
	usz line = table.line_of(cursor);
	if ((usz)count > line)
	{
		line = 0;
	}
	else
	{
		line -= (usz)count;
	}
	usz col = cursor - table.line_start(table.line_of(cursor));
	return line_offset_for_column(table, line, col, false);
}

fn usz motion_down(PieceTable* table, usz cursor, int count)
{
	usz line      = table.line_of(cursor);
	usz col       = cursor - table.line_start(line);
	usz last_line = table.line_count() > 0 ? table.line_count() - 1 : 0;
	line += (usz)count;
	if (line > last_line) line = last_line;
	return line_offset_for_column(table, line, col, false);
}

fn bool same_word_class(char a, char b, bool big_word)
{
	if (big_word) return !is_space_char(a) && !is_space_char(b);
	input::WordClass ca = input::word_class(a);
	input::WordClass cb = input::word_class(b);
	return ca != input::WordClass.SPACE && ca == cb;
}

fn bool is_space_char(char c)
{
	return input::word_class(c) == input::WordClass.SPACE;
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

fn usz motion_word_forward(PieceTable* table, usz cursor, int count, bool big_word)
{
	usz len = table.length();
	for (int i = 0; i < count; i++)
	{
		if (cursor >= len) break;
		if (!is_space_at(table, cursor))
		{
			char cls = table.byte_at(cursor);
			while (cursor < len && !is_space_at(table, cursor))
			{
				if (!big_word && !same_word_class(cls, table.byte_at(cursor), false)) break;
				cursor = table.next_boundary(cursor);
			}
		}
		while (cursor < len && is_space_at(table, cursor)) cursor = table.next_boundary(cursor);
	}
	return cursor;
}

fn usz motion_word_back(PieceTable* table, usz cursor, int count, bool big_word)
{
	for (int i = 0; i < count; i++)
	{
		if (cursor == 0) break;
		usz pos = table.prev_boundary(cursor - 1);
		while (is_space_at(table, pos))
		{
			if (pos == 0) break;
			pos = table.prev_boundary(pos - 1);
		}
		if (is_space_at(table, pos)) break;
		char cls = table.byte_at(pos);
		while (pos > 0)
		{
			usz prev = table.prev_boundary(pos - 1);
			if (is_space_at(table, prev)) break;
			if (!big_word && !same_word_class(cls, table.byte_at(prev), false)) break;
			pos = prev;
		}
		cursor = pos;
	}
	return cursor;
}

fn usz motion_word_end(PieceTable* table, usz cursor, int count, bool big_word)
{
	usz len = table.length();
	if (len == 0) return 0;
	for (int i = 0; i < count; i++)
	{
		if (cursor >= len) break;
		usz next = table.next_boundary(cursor);
		while (next < len && is_space_at(table, next)) next = table.next_boundary(next);
		if (next >= len)
		{
			cursor = last_content_offset(table);
			break;
		}
		cursor = next;
		char cls = table.byte_at(cursor);
		while (true)
		{
			usz after = table.next_boundary(cursor);
			if (after >= len || is_space_at(table, after)) break;
			if (!big_word && !same_word_class(cls, table.byte_at(after), false)) break;
			cursor = after;
		}
	}
	return cursor;
}

fn usz motion_word_end_back(PieceTable* table, usz cursor, int count, bool big_word)
{
	usz len = table.length();
	if (len == 0) return 0;
	for (int i = 0; i < count; i++)
	{
		if (cursor == 0) break;
		usz p = cursor;
		if (p < len && !is_space_at(table, p))
		{
			char cls = table.byte_at(p);
			while (p > 0)
			{
				usz prev = table.prev_boundary(p - 1);
				if (is_space_at(table, prev)) break;
				if (!big_word && !same_word_class(cls, table.byte_at(prev), false)) break;
				p = prev;
			}
		}
		if (p == 0) break;
		p = table.prev_boundary(p - 1);
		while (p > 0 && is_space_at(table, p)) p = table.prev_boundary(p - 1);
		if (is_space_at(table, p)) break;
		cursor = p;
	}
	return cursor;
}

fn usz motion_goto_line(PieceTable* table, int line)
{
	usz last   = table.line_count() > 0 ? table.line_count() - 1 : 0;
	usz target = line <= 0 ? 0 : (usz)line;
	if (target > last) target = last;
	return line_first_nonblank(table, target);
}

fn usz motion_line_start_nonblank(PieceTable* table, usz cursor)
{
	return line_first_nonblank(table, table.line_of(cursor));
}

fn usz motion_line_end_raw(PieceTable* table, usz cursor)
{
	return line_break(table, table.line_of(cursor));
}

fn usz motion_find_char(PieceTable* table, usz cursor, int target_cp, int count, bool forward, bool till, bool* found)
{
	*found = false;
	usz line  = table.line_of(cursor);
	usz start = table.line_start(line);
	usz end   = line_break(table, line);
	if (count < 1) count = 1;
	int remaining = count;
	if (forward)
	{
		if (cursor >= end) return cursor;
		usz pos = table.next_boundary(cursor);
		while (pos < end)
		{
			int cp;
			usz len;
			if (!utf8_decode_at(table, pos, &cp, &len)) break;
			if (cp == target_cp)
			{
				remaining--;
				if (remaining == 0)
				{
					if (till)
					{
						usz stop = pos > start ? table.prev_boundary(pos - 1) : start;
						*found = true;
						return stop;
					}
					*found = true;
					return pos;
				}
			}
			pos += len;
		}
		return cursor;
	}
	if (cursor <= start) return cursor;
	usz pos = table.prev_boundary(cursor - 1);
	while (true)
	{
		int cp;
		usz len;
		utf8_decode_at(table, pos, &cp, &len);
		if (cp == target_cp)
		{
			remaining--;
			if (remaining == 0)
			{
				if (till)
				{
					usz stop = table.next_boundary(pos);
					if (stop > end) stop = end;
					*found = true;
					return stop;
				}
				*found = true;
				return pos;
			}
		}
		if (pos == start) break;
		pos = table.prev_boundary(pos - 1);
	}
	return cursor;
}

fn Motion motion_invalid()
{
	return { .valid = false, .target = 0, .linewise = false, .inclusive = false, .empty = false };
}

fn Motion motion_at(usz target, bool linewise, bool inclusive)
{
	return { .valid = true, .target = target, .linewise = linewise, .inclusive = inclusive, .empty = false };
}

fn Motion motion_find(PieceTable* table, usz cursor, int cp, int count, bool forward, bool till)
{
	bool found;
	usz target = motion_find_char(table, cursor, cp, count, forward, till, &found);
	if (!found) return motion_invalid();
	return motion_at(target, false, true);
}

fn bool is_bracket_char(char c, char* out_open, char* out_close)
{
	if (c == '(')
	{
		*out_open = '(';
		*out_close = ')';
		return true;
	}
	if (c == ')')
	{
		*out_open = '(';
		*out_close = ')';
		return true;
	}
	if (c == '[')
	{
		*out_open = '[';
		*out_close = ']';
		return true;
	}
	if (c == ']')
	{
		*out_open = '[';
		*out_close = ']';
		return true;
	}
	if (c == '{')
	{
		*out_open = '{';
		*out_close = '}';
		return true;
	}
	if (c == '}')
	{
		*out_open = '{';
		*out_close = '}';
		return true;
	}
	if (c == '<')
	{
		*out_open = '<';
		*out_close = '>';
		return true;
	}
	if (c == '>')
	{
		*out_open = '<';
		*out_close = '>';
		return true;
	}
	return false;
}

fn Motion motion_matching_bracket(PieceTable* table, usz cursor)
{
	if (table.length() == 0) return motion_invalid();
	usz line        = table.line_of(cursor);
	usz end         = line_break(table, line);
	usz pos         = cursor;
	char found_char = 0;
	while (pos < end)
	{
		char c = table.byte_at(pos);
		char open;
		char close;
		if (is_bracket_char(c, &open, &close))
		{
			found_char = c;
			break;
		}
		pos = table.next_boundary(pos);
	}
	if (found_char == 0) return motion_invalid();
	char open;
	char close;
	(void)is_bracket_char(found_char, &open, &close);
	if (found_char == open)
	{
		int depth = 0;
		usz p     = pos;
		while (p < table.length())
		{
			char c = table.byte_at(p);
			if (c == open) depth++;
			if (c == close)
			{
				depth--;
				if (depth == 0)
				{
					return motion_at(p, false, true);
				}
			}
			p = table.next_boundary(p);
		}
		return motion_invalid();
	}
	int depth = 0;
	usz p     = pos;
	while (true)
	{
		char c = table.byte_at(p);
		if (c == close) depth++;
		if (c == open)
		{
			depth--;
			if (depth == 0)
			{
				return motion_at(p, false, true);
			}
		}
		if (p == 0) break;
		p = table.prev_boundary(p - 1);
	}
	return motion_invalid();
}

fn Motion motion_for_key(State* state, PieceTable* table, usz cursor, int key, int count)
{
	(void)state;
	int n    = count > 0 ? count : 1;
	usz next = cursor;
	switch (key)
	{
		case 'h':
			next = motion_left(table, cursor, n);
		case 'l':
			next = motion_right(table, cursor, n);
		case 'j':
			next = motion_down(table, cursor, n);
		case 'k':
			next = motion_up(table, cursor, n);
		case 'w':
			next = motion_word_forward(table, cursor, n, false);
		case 'W':
			next = motion_word_forward(table, cursor, n, true);
		case 'b':
			next = motion_word_back(table, cursor, n, false);
		case 'B':
			next = motion_word_back(table, cursor, n, true);
		case 'e':
			next = motion_word_end(table, cursor, n, false);
		case 'E':
			next = motion_word_end(table, cursor, n, true);
		case '0':
			next = table.line_start(table.line_of(cursor));
		case '^':
			next = motion_line_start_nonblank(table, cursor);
		case '$':
			next = motion_line_end_raw(table, cursor);
		case 'G':
			{
				usz last = table.line_count() > 0 ? table.line_count() - 1 : 0;
				usz line = count > 0 ? (usz)count - 1 : last;
				if (line > last) line = last;
				return motion_at(line_first_nonblank(table, line), true, false);
			}
		case '%':
			return motion_matching_bracket(table, cursor);
		default:
			return motion_invalid();
	}
	bool linewise  = key == 'j' || key == 'k';
	bool inclusive = key == 'e' || key == 'E';
	return motion_at(next, linewise, inclusive);
}

fn Motion motion_goto_count_line(PieceTable* table, int count)
{
	usz last = table.line_count() > 0 ? table.line_count() - 1 : 0;
	usz line = count > 0 ? (usz)count - 1 : 0;
	if (line > last) line = last;
	return motion_at(line_first_nonblank(table, line), true, false);
}

fn Motion motion_percent_line(PieceTable* table, int count)
{
	usz lines = table.line_count();
	if (lines == 0) return motion_invalid();
	int c = count < 0 ? 0 : count;
	if (c > 100) c = 100;
	usz line = ((usz)c * lines) / 100;
	if (line >= lines) line = lines - 1;
	return motion_at(line_first_nonblank(table, line), false, false);
}