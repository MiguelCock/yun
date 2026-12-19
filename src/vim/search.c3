module yun::vim;

import yun::text;

fn void State.set_search_pattern(&self, String pattern, bool forward, bool word_mode)
{
	if (self.search_pattern.len) self.search_pattern.free(self.allocator);
	self.search_pattern = pattern.len > 0 ? pattern.copy(self.allocator) : "";
	self.search_forward = forward;
	self.search_word_mode = word_mode && pattern.len > 0;
	self.last_search_valid = pattern.len > 0;
}

fn void State.clear_search_pattern(&self)
{
	if (self.search_pattern.len) self.search_pattern.free(self.allocator);
	self.search_pattern = "";
	self.last_search_valid = false;
	self.search_word_mode = false;
}

fn bool search_keyword_char(char c)
{
	if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_') return true;
	return ((int)c & 0xFF) >= 0x80;
}

fn bool search_match_at(PieceTable* table, usz offset, String query)
{
	if (offset + query.len > table.length()) return false;
	for (usz i = 0; i < query.len; i++)
	{
		if (table.byte_at(offset + i) != query[i]) return false;
	}
	return true;
}

fn bool search_boundaries_ok(PieceTable* table, usz offset, String query, bool whole_word)
{
	if (!whole_word || query.len == 0) return true;
	if (search_keyword_char(query[0]) && offset > 0 && search_keyword_char(table.byte_at(offset - 1)))
	{
		return false;
	}
	if (search_keyword_char(
		query[query.len - 1]
	) && offset + query.len < table.length() && search_keyword_char(table.byte_at(offset + query.len)))
	{
		return false;
	}
	return true;
}

fn bool search_find(PieceTable* table, usz from, String query, bool forward, bool wrap, bool whole_word, usz* out_start)
{
	usz len = table.length();
	if (query.len == 0 || len < query.len) return false;
	if (from > len) from = len;
	if (forward)
	{
		usz pos = from;
		while (pos + query.len <= len)
		{
			if (search_match_at(table, pos, query) && search_boundaries_ok(table, pos, query, whole_word))
			{
				*out_start = pos;
				return true;
			}
			pos++;
		}
		if (!wrap) return false;
		pos = 0;
		while (pos < from && pos + query.len <= len)
		{
			if (search_match_at(table, pos, query) && search_boundaries_ok(table, pos, query, whole_word))
			{
				*out_start = pos;
				return true;
			}
			pos++;
		}
		return false;
	}
	if (from > 0)
	{
		sz pos = (sz)from - 1;
		while (pos >= 0)
		{
			usz upos = (usz)pos;
			if (search_match_at(table, upos, query) && search_boundaries_ok(table, upos, query, whole_word))
			{
				*out_start = upos;
				return true;
			}
			pos--;
		}
	}
	if (!wrap) return false;
	if (len < query.len) return false;
	sz pos = (sz)(len - query.len);
	while (pos >= 0)
	{
		usz upos = (usz)pos;
		if (upos >= from && search_match_at(table, upos, query) && search_boundaries_ok(table, upos, query, whole_word))
		{
			*out_start = upos;
			return true;
		}
		pos--;
	}
	return false;
}

fn String search_word_at(PieceTable* table, usz cursor, Allocator allocator)
{
	if (table.length() == 0) return "";
	usz line       = table.line_of(cursor);
	usz start_line = table.line_start(line);
	usz end_line   = line_break(table, line);
	usz p          = cursor;
	if (p >= end_line) return "";
	if (!search_keyword_char(table.byte_at(p)))
	{
		while (p < end_line && !search_keyword_char(table.byte_at(p)))
		{
			p = table.next_boundary(p);
		}
		if (p >= end_line) return "";
	}
	usz start = p;
	while (start > start_line)
	{
		usz prev = table.prev_boundary(start - 1);
		if (!search_keyword_char(table.byte_at(prev))) break;
		start = prev;
	}
	usz end = table.next_boundary(p);
	while (end < end_line && search_keyword_char(table.byte_at(end)))
	{
		end = table.next_boundary(end);
	}
	return table.slice(start, end - start, allocator);
}

fn bool search_find_word_target(PieceTable* table, usz cursor, String word, bool forward, int count, usz* out_target)
{
	if (word.len == 0) return false;
	usz len  = table.length();
	usz from = cursor;
	if (forward)
	{
		from = cursor < len ? table.next_boundary(cursor) : len;
	}
	usz hit = 0;
	for (int i = 0; i < count; i++)
	{
		if (!search_find(table, from, word, forward, true, true, &hit)) return false;
		if (i + 1 < count)
		{
			if (forward)
			{
				from = hit + 1 < len ? hit + 1 : len;
			}
			else
			{
				from = hit;
			}
		}
	}
	*out_target = hit;
	return true;
}

fn bool State.search_word_move(&self, PieceTable* table, usz cursor, bool forward, int count, usz* out_target)
{
	if (!self.last_search_valid || self.search_pattern.len == 0) return false;
	return search_find_word_target(table, cursor, self.search_pattern, forward, count, out_target);
}