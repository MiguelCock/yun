module yun::vim;

import std::collections::list;
import yun::input;
import yun::text;

fn Range range_invalid()
{
	return { .valid = false };
}

fn Range range_make(usz start, usz end, bool linewise)
{
	if (end < start) end = start;
	return { .start = start, .end = end, .linewise = linewise, .valid = true };
}

fn Range linewise_range_for_lines(PieceTable* table, usz first, usz last)
{
	usz count = table.line_count();
	if (count == 0) return range_invalid();
	if (first >= count) first = count - 1;
	if (last >= count) last = count - 1;
	if (last < first) last = first;
	usz start = table.line_start(first);
	usz end   = last + 1 < count ? table.line_start(last + 1) : table.length();
	return range_make(start, end, true);
}

fn bool paragraph_line_blank(PieceTable* table, usz line)
{
	usz start = table.line_start(line);
	usz end   = line_break(table, line);
	for (usz p = start; p < end; p++)
	{
		char c = table.byte_at(p);
		if (c != ' ' && c != '\t' && c != '\r') return false;
	}
	return true;
}

fn Range text_object_paragraph(PieceTable* table, usz cursor, bool around)
{
	if (table.length() == 0) return range_invalid();
	usz count = table.line_count();
	if (count == 0) return range_invalid();
	usz line = table.line_of(cursor);
	if (line >= count) line = count - 1;
	if (paragraph_line_blank(table, line))
	{
		usz first = line;
		while (first > 0 && paragraph_line_blank(table, first - 1)) first--;
		usz last = line;
		while (last + 1 < count && paragraph_line_blank(table, last + 1)) last++;
		if (around)
		{
			if (last + 1 < count)
			{
				last++;
				while (last + 1 < count && !paragraph_line_blank(table, last + 1)) last++;
			}
			else if (first > 0)
			{
				first--;
				while (first > 0 && !paragraph_line_blank(table, first - 1)) first--;
			}
		}
		return linewise_range_for_lines(table, first, last);
	}
	usz first = line;
	while (first > 0 && !paragraph_line_blank(table, first - 1)) first--;
	usz last = line;
	while (last + 1 < count && !paragraph_line_blank(table, last + 1)) last++;
	if (around)
	{
		bool extended = false;
		while (last + 1 < count && paragraph_line_blank(table, last + 1))
		{
			last++;
			extended = true;
		}
		if (!extended)
		{
			while (first > 0 && paragraph_line_blank(table, first - 1)) first--;
		}
	}
	return linewise_range_for_lines(table, first, last);
}

fn bool word_object_span(PieceTable* table, usz cursor, bool big_word, usz* out_start, usz* out_end)
{
	usz len = table.length();
	if (len == 0 || cursor >= len) return false;
	char cls   = table.byte_at(cursor);
	bool space = input::word_class(cls) == input::WordClass.SPACE;
	usz start  = cursor;
	while (start > 0)
	{
		usz prev = table.prev_boundary(start - 1);
		char pc  = table.byte_at(prev);
		bool ps  = input::word_class(pc) == input::WordClass.SPACE;
		if (ps != space) break;
		if (!space && !big_word && input::word_class(pc) != input::word_class(cls)) break;
		if (!space && big_word && input::word_class(pc) == input::WordClass.SPACE) break;
		start = prev;
	}
	usz end = table.next_boundary(cursor);
	while (end < len)
	{
		char nc = table.byte_at(end);
		bool ns = input::word_class(nc) == input::WordClass.SPACE;
		if (ns != space) break;
		if (!space && !big_word && input::word_class(nc) != input::word_class(cls)) break;
		if (!space && big_word && input::word_class(nc) == input::WordClass.SPACE) break;
		end = table.next_boundary(end);
	}
	*out_start = start;
	*out_end = end;
	return true;
}

fn Range text_object_word(PieceTable* table, usz cursor, bool around, bool big_word)
{
	usz start;
	usz end;
	if (!word_object_span(table, cursor, big_word, &start, &end)) return range_invalid();
	if (!around) return range_make(start, end, false);
	usz len = table.length();
	usz p   = end;
	while (p < len && input::word_class(table.byte_at(p)) == input::WordClass.SPACE)
	{
		p = table.next_boundary(p);
	}
	if (p > end) return range_make(start, p, false);
	p = start;
	while (p > 0 && input::word_class(table.byte_at(table.prev_boundary(p - 1))) == input::WordClass.SPACE)
	{
		p = table.prev_boundary(p - 1);
	}
	return range_make(p, end, false);
}

fn bool word_object_space(PieceTable* table, usz offset)
{
	return input::word_class(table.byte_at(offset)) == input::WordClass.SPACE;
}

fn Range text_object_word_count(PieceTable* table, usz cursor, bool around, bool big_word, int count)
{
	Range range = text_object_word(table, cursor, around, big_word);
	if (!range.valid || count <= 1) return range;
	usz len = table.length();
	for (int i = 1; i < count; i++)
	{
		usz p = range.end;
		while (p < len && word_object_space(table, p)) p = table.next_boundary(p);
		if (p >= len) break;
		usz start;
		usz end;
		if (!word_object_span(table, p, big_word, &start, &end)) break;
		(void)start;
		if (around)
		{
			usz q = end;
			while (q < len && word_object_space(table, q)) q = table.next_boundary(q);
			if (q > end) end = q;
		}
		range.end = end;
	}
	return range;
}

fn bool bracket_pair_for(char c, char* out_open, char* out_close)
{
	switch (c)
	{
		case '(':
		case ')':
		case 'b':
			*out_open = '(';
			*out_close = ')';
			return true;
		case '[':
		case ']':
			*out_open = '[';
			*out_close = ']';
			return true;
		case '{':
		case '}':
		case 'B':
			*out_open = '{';
			*out_close = '}';
			return true;
		case '<':
		case '>':
			*out_open = '<';
			*out_close = '>';
			return true;
		default:
			return false;
	}
}

fn bool bracket_enclosing(PieceTable* table, usz cursor, char open, char close, usz* out_open, usz* out_close)
{
	usz len = table.length();
	if (len == 0) return false;
	if (cursor < len)
	{
		char c = table.byte_at(cursor);
		if (c == open)
		{
			int depth = 1;
			usz p     = table.next_boundary(cursor);
			while (p < len)
			{
				char ch = table.byte_at(p);
				if (ch == open) depth++;
				if (ch == close)
				{
					depth--;
					if (depth == 0)
					{
						*out_open = cursor;
						*out_close = p;
						return true;
					}
				}
				p = table.next_boundary(p);
			}
			return false;
		}
		if (c == close)
		{
			int depth = 1;
			usz p     = cursor;
			while (p > 0)
			{
				p = table.prev_boundary(p - 1);
				char ch = table.byte_at(p);
				if (ch == close) depth++;
				if (ch == open)
				{
					depth--;
					if (depth == 0)
					{
						*out_open = p;
						*out_close = cursor;
						return true;
					}
				}
			}
			return false;
		}
	}
	int depth = 0;
	usz p     = cursor < len ? cursor : len - 1;
	while (true)
	{
		char c = table.byte_at(p);
		if (c == close)
		{
			depth++;
		}
		else if (c == open)
		{
			if (depth == 0)
			{
				int forward_depth = 1;
				usz q             = table.next_boundary(p);
				while (q < len)
				{
					char ch = table.byte_at(q);
					if (ch == open) forward_depth++;
					if (ch == close)
					{
						forward_depth--;
						if (forward_depth == 0)
						{
							if (q >= cursor)
							{
								*out_open = p;
								*out_close = q;
								return true;
							}
							break;
						}
					}
					q = table.next_boundary(q);
				}
			}
			else
			{
				depth--;
			}
		}
		if (p == 0) break;
		p = table.prev_boundary(p - 1);
	}
	usz line_end = line_break(table, table.line_of(cursor));
	p = cursor < len ? cursor : len;
	while (p < line_end)
	{
		if (table.byte_at(p) == open)
		{
			int forward_depth = 1;
			usz q             = table.next_boundary(p);
			while (q < len)
			{
				char c = table.byte_at(q);
				if (c == open) forward_depth++;
				if (c == close)
				{
					forward_depth--;
					if (forward_depth == 0)
					{
						*out_open = p;
						*out_close = q;
						return true;
					}
				}
				q = table.next_boundary(q);
			}
			return false;
		}
		p = table.next_boundary(p);
	}
	return false;
}

fn Range text_object_bracket(PieceTable* table, usz cursor, char open, char close, bool around)
{
	usz open_pos;
	usz close_pos;
	if (!bracket_enclosing(table, cursor, open, close, &open_pos, &close_pos)) return range_invalid();
	if (around) return range_make(open_pos, table.next_boundary(close_pos), false);
	usz inner_start = table.next_boundary(open_pos);
	return range_make(inner_start, close_pos, false);
}

fn usz quote_char_byte(int quote_cp)
{
	if (quote_cp == '"') return '"';
	if (quote_cp == '\'') return '\'';
	if (quote_cp == '`') return '`';
	return 0;
}

fn Range text_object_quote(PieceTable* table, usz cursor, int quote_cp, bool around)
{
	char q = (char)quote_char_byte(quote_cp);
	if (q == 0) return range_invalid();
	usz line            = table.line_of(cursor);
	usz start           = table.line_start(line);
	usz end             = line_break(table, line);
	usz open            = 0;
	usz close           = 0;
	bool have_open      = false;
	usz first_open      = 0;
	usz first_close     = 0;
	bool have_first     = false;
	bool have_candidate = false;
	usz p               = start;
	while (p < end)
	{
		char c = table.byte_at(p);
		if (c == q)
		{
			bool escaped = p > start && table.byte_at(p - 1) == '\\';
			if (!escaped)
			{
				if (!have_open)
				{
					open = p;
					have_open = true;
				}
				else
				{
					close = p;
					if (!have_first)
					{
						first_open = open;
						first_close = close;
						have_first = true;
					}
					if (cursor >= open && cursor <= close)
					{
						have_candidate = true;
						break;
					}
					have_open = false;
				}
			}
		}
		p = table.next_boundary(p);
	}
	if (!have_candidate)
	{
		if (!have_first) return range_invalid();
		open = first_open;
		close = first_close;
		if (!around && cursor >= close && cursor > first_close)
		{
			return range_invalid();
		}
	}
	if (around) return range_make(open, table.next_boundary(close), false);
	usz inner_start = table.next_boundary(open);
	return range_make(inner_start, close, false);
}

fn Range text_object_with_count(PieceTable* table, usz cursor, int object_cp, bool around, int count)
{
	if (object_cp == 'w') return text_object_word_count(table, cursor, around, false, count);
	if (object_cp == 'W') return text_object_word_count(table, cursor, around, true, count);
	return text_object_for(table, cursor, object_cp, around);
}

fn Range text_object_for(PieceTable* table, usz cursor, int object_cp, bool around)
{
	char object;
	if (object_cp >= 0 && object_cp <= 255)
	{
		object = (char)object_cp;
	}
	else if (object_cp == 0x2018 || object_cp == 0x2019)
	{
		object = '\'';
	}
	else
	{
		return range_invalid();
	}
	switch (object)
	{
		case 'w':
			return text_object_word(table, cursor, around, false);
		case 'W':
			return text_object_word(table, cursor, around, true);
		case 'p':
		case 'P':
			return text_object_paragraph(table, cursor, around);
		case '"':
		case '\'':
		case '`':
			return text_object_quote(table, cursor, (int)object, around);
		default:
			break;
	}
	char open;
	char close;
	if (bracket_pair_for(object, &open, &close))
	{
		return text_object_bracket(table, cursor, open, close, around);
	}
	return range_invalid();
}