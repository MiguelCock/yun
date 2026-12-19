module yun::editor;

import std::core::dstring;
import yun::language;
import yun::text;

struct LineSelection
{
	usz first_line;
	usz last_line;
	usz start;
	usz end;
}

fn bool is_pair_opener(char c)
{
	return c == '(' || c == '[' || c == '{';
}

fn char pair_close_for(char open)
{
	switch (open)
	{
		case '(':
			return ')';
		case '[':
			return ']';
		case '{':
			return '}';
		default:
			return 0;
	}
}

fn bool is_quote_char(char c)
{
	return c == '"' || c == '\'' || c == '`';
}

fn bool is_matching_pair(char open, char close)
{
	if (is_pair_opener(open)) return pair_close_for(open) == close;
	return is_quote_char(open) && open == close;
}

fn bool is_word_byte(char c)
{
	return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_'
		|| ((int)c & 0x80) != 0;
}

fn bool escaped_before(PieceTable* table, usz offset)
{
	int count = 0;
	usz pos   = offset;
	while (pos > 0)
	{
		usz prev = table.prev_boundary(pos - 1);
		if (table.byte_at(prev) != '\\') break;
		count++;
		pos = prev;
	}
	return (count & 1) != 0;
}

fn usz utf8_decode(String text, usz index, int* out)
{
	if (index >= text.len) return 0;
	int b0 = (int)text[index] & 0xFF;
	if (b0 < 0x80)
	{
		*out = b0;
		return 1;
	}
	int extra;
	int value;
	if ((b0 & 0xE0) == 0xC0)
	{
		extra = 1;
		value = b0 & 0x1F;
	}
	else if ((b0 & 0xF0) == 0xE0)
	{
		extra = 2;
		value = b0 & 0x0F;
	}
	else if ((b0 & 0xF8) == 0xF0)
	{
		extra = 3;
		value = b0 & 0x07;
	}
	else
	{
		*out = b0;
		return 1;
	}
	if (index + (usz)extra >= text.len)
	{
		*out = b0;
		return 1;
	}
	for (int k = 1; k <= extra; k++)
	{
		int b = (int)text[index + (usz)k] & 0xFF;
		if ((b & 0xC0) != 0x80)
		{
			*out = b0;
			return 1;
		}
		value = (value << 6) | (b & 0x3F);
	}
	*out = value;
	return (usz)(extra + 1);
}

fn String normalize_newlines(String text, Allocator allocator)
{
	DString out;
	out.init(allocator, (sz)(text.len + 1));
	usz i = 0;
	while (i < text.len)
	{
		char c = text[i];
		if (c == '\r')
		{
			if (i + 1 < text.len && text[i + 1] == '\n') i++;
			out.append_char('\n');
		}
		else
		{
			out.append_char(c);
		}
		i++;
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn LineSelection selected_lines(PieceTable* table, usz anchor, usz cursor)
{
	usz a      = anchor < cursor ? anchor : cursor;
	usz b      = anchor < cursor ? cursor : anchor;
	usz length = table.length();
	if (a > length) a = length;
	if (b > length) b = length;
	usz first = table.line_of(a);
	usz last  = table.line_of(b);
	usz count = table.line_count();
	if (b > a && last > first && b == table.line_start(last)) last--;
	usz start = table.line_start(first);
	usz end   = last + 1 < count ? table.line_start(last + 1) : length;
	return { .first_line = first, .last_line = last, .start = start, .end = end };
}

fn void line_copy_range(PieceTable* table, usz cursor, usz* start, usz* end)
{
	if (table.length() == 0)
	{
		*start = 0;
		*end = 0;
		return;
	}
	usz line = table.line_of(cursor);
	usz s    = table.line_start(line);
	usz e    = line + 1 < table.line_count() ? table.line_start(line + 1) : table.length();
	if (s == e && line > 0) s = table.line_start(line) - 1;
	*start = s;
	*end = e;
}

fn void line_delete_range(PieceTable* table, usz line, usz* start, usz* end)
{
	usz count = table.line_count();
	usz s     = table.line_start(line);
	usz e     = line + 1 < count ? table.line_start(line + 1) : table.length();
	if (e == table.length() && line > 0 && (e == s || table.byte_at(e - 1) != '\n'))
	{
		s = table.line_start(line) - 1;
	}
	*start = s;
	*end = e;
}

fn void select_line_range(PieceTable* table, usz offset, usz* start, usz* end)
{
	usz line = table.line_of(offset);
	*start = table.line_start(line);
	*end = *start + line_length_bytes(table, line);
}

fn usz line_byte_column(PieceTable* table, usz line, usz offset)
{
	usz start = table.line_start(line);
	return offset > start ? offset - start : 0;
}

fn usz offset_for_line_byte_column(PieceTable* table, usz line, usz column)
{
	if (line >= table.line_count()) return table.length();
	usz start = table.line_start(line);
	usz len   = line_length_bytes(table, line);
	if (column > len) column = len;
	return start + column;
}

fn void append_table_bytes(PieceTable* table, usz start, usz end, DString* out)
{
	usz pos = start;
	while (pos < end)
	{
		out.append_char(table.byte_at(pos));
		pos++;
	}
}

fn bool bytes_match(PieceTable* table, usz offset, String token)
{
	if (token.len == 0 || offset > table.length() || token.len > table.length() - offset) return false;
	for (usz i = 0; i < token.len; i++)
	{
		if (table.byte_at(offset + i) != token[i]) return false;
	}
	return true;
}

fn usz remap_block_offset(
	usz old_offset,
	usz block_start,
	usz block_end,
	usz new_block_end,
	PieceTable* table,
	usz old_line,
	usz new_col
)
{
	if (old_offset < block_start) return old_offset;
	if (old_offset >= block_end) return new_block_end + (old_offset - block_end);
	if (old_line >= table.line_count()) return new_block_end;
	usz start = table.line_start(old_line);
	usz len   = line_length_bytes(table, old_line);
	if (new_col > len) new_col = len;
	return start + new_col;
}

fn bool indent_edit(
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	bool spaces,
	int width,
	Allocator allocator,
	double now
)
{
	usz start = 0;
	usz end   = 0;
	selection_range(*anchor, *cursor, &start, &end);
	if (start == end)
	{
		String unit = indent_unit(allocator, spaces, width);
		history.break_coalescing();
		usz new_cursor = history.replace(table, *cursor, 0, unit, now);
		history.break_coalescing();
		unit.free(allocator);
		*cursor = new_cursor;
		*anchor = new_cursor;
		return true;
	}
	LineSelection sel     = selected_lines(table, *anchor, *cursor);
	String unit           = indent_unit(allocator, spaces, width);
	usz cursor_line       = table.line_of(*cursor);
	usz anchor_line       = table.line_of(*anchor);
	usz cursor_col        = line_byte_column(table, cursor_line, *cursor);
	usz anchor_col        = line_byte_column(table, anchor_line, *anchor);
	usz mapped_cursor_col = cursor_col;
	usz mapped_anchor_col = anchor_col;
	DString out;
	out.init(allocator, (sz)((sel.end - sel.start) + 16));
	bool changed = false;
	for (usz line = sel.first_line; line <= sel.last_line; line++)
	{
		usz lstart    = table.line_start(line);
		usz len       = line_length_bytes(table, line);
		bool has_nl   = line + 1 < table.line_count();
		bool modified = len > 0;
		if (modified)
		{
			out.append_bytes(unit.ptr[0:unit.len]);
			changed = true;
		}
		append_table_bytes(table, lstart, lstart + len, &out);
		if (line == cursor_line) mapped_cursor_col = modified ? cursor_col + unit.len : cursor_col;
		if (line == anchor_line) mapped_anchor_col = modified ? anchor_col + unit.len : anchor_col;
		if (has_nl) out.append_char('\n');
	}
	if (!changed)
	{
		unit.free(allocator);
		out.free();
		return false;
	}
	usz old_block_len = sel.end - sel.start;
	history.break_coalescing();
	usz new_end = history.replace(table, sel.start, old_block_len, out.str_view(), now);
	history.break_coalescing();
	*cursor = remap_block_offset(*cursor, sel.start, sel.end, new_end, table, cursor_line, mapped_cursor_col);
	*anchor = remap_block_offset(*anchor, sel.start, sel.end, new_end, table, anchor_line, mapped_anchor_col);
	unit.free(allocator);
	out.free();
	return true;
}

fn bool outdent_edit(
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	bool spaces,
	int width,
	Allocator allocator,
	double now
)
{
	usz start = 0;
	usz end   = 0;
	selection_range(*anchor, *cursor, &start, &end);
	if (start == end)
	{
		usz count = outdent_count(table, *cursor, spaces, width);
		if (count == 0) return false;
		usz line_start = table.line_start(table.line_of(*cursor));
		usz old_cursor = *cursor;
		history.break_coalescing();
		(void)history.replace(table, line_start, count, "", now);
		history.break_coalescing();
		if (old_cursor > line_start + count)
		{
			*cursor = old_cursor - count;
		}
		else
		{
			*cursor = line_start;
		}
		*anchor = *cursor;
		return true;
	}
	LineSelection sel     = selected_lines(table, *anchor, *cursor);
	usz cursor_line       = table.line_of(*cursor);
	usz anchor_line       = table.line_of(*anchor);
	usz cursor_col        = line_byte_column(table, cursor_line, *cursor);
	usz anchor_col        = line_byte_column(table, anchor_line, *anchor);
	usz mapped_cursor_col = cursor_col;
	usz mapped_anchor_col = anchor_col;
	DString out;
	out.init(allocator, (sz)(sel.end - sel.start));
	bool changed = false;
	for (usz line = sel.first_line; line <= sel.last_line; line++)
	{
		usz lstart  = table.line_start(line);
		usz len     = line_length_bytes(table, line);
		bool has_nl = line + 1 < table.line_count();
		usz removed = 0;
		if (len > 0)
		{
			char first = table.byte_at(lstart);
			if (first == '\t')
			{
				removed = 1;
			}
			else if (first == ' ')
			{
				while (removed < (usz)width && removed < len && table.byte_at(lstart + removed) == ' ')
				{
					removed++;
				}
			}
		}
		if (removed > 0) changed = true;
		append_table_bytes(table, lstart + removed, lstart + len, &out);
		if (line == cursor_line) mapped_cursor_col = cursor_col > removed ? cursor_col - removed : 0;
		if (line == anchor_line) mapped_anchor_col = anchor_col > removed ? anchor_col - removed : 0;
		if (has_nl) out.append_char('\n');
	}
	if (!changed)
	{
		out.free();
		return false;
	}
	usz old_block_len = sel.end - sel.start;
	history.break_coalescing();
	usz new_end = history.replace(table, sel.start, old_block_len, out.str_view(), now);
	history.break_coalescing();
	*cursor = remap_block_offset(*cursor, sel.start, sel.end, new_end, table, cursor_line, mapped_cursor_col);
	*anchor = remap_block_offset(*anchor, sel.start, sel.end, new_end, table, anchor_line, mapped_anchor_col);
	out.free();
	return true;
}

fn usz map_line_up(usz line, usz first, usz last)
{
	if (line >= first && line <= last) return line - 1;
	if (line == first - 1) return last;
	return line;
}

fn usz map_line_down(usz line, usz first, usz last)
{
	if (line >= first && line <= last) return line + 1;
	if (line == last + 1) return first;
	return line;
}

fn bool move_lines_up(PieceTable* table, History* history, usz* cursor, usz* anchor, Allocator allocator, double now)
{
	LineSelection sel = selected_lines(table, *anchor, *cursor);
	if (sel.first_line == 0) return false;
	usz first       = sel.first_line;
	usz last        = sel.last_line;
	usz block_start = sel.start;
	usz block_end   = sel.end;
	usz prev_start  = table.line_start(first - 1);
	usz cursor_line = table.line_of(*cursor);
	usz anchor_line = table.line_of(*anchor);
	usz cursor_col  = line_byte_column(table, cursor_line, *cursor);
	usz anchor_col  = line_byte_column(table, anchor_line, *anchor);
	usz old_cursor  = *cursor;
	usz old_anchor  = *anchor;
	bool block_nl   = block_end > block_start && table.byte_at(block_end - 1) == '\n';
	DString out;
	out.init(allocator, (sz)((block_end - prev_start) + 2));
	if (block_nl)
	{
		append_table_bytes(table, block_start, block_end, &out);
		append_table_bytes(table, prev_start, block_start, &out);
	}
	else
	{
		append_table_bytes(table, block_start, block_end, &out);
		out.append_char('\n');
		append_table_bytes(table, prev_start, block_start - 1, &out);
	}
	history.break_coalescing();
	(void)history.replace(table, prev_start, block_end - prev_start, out.str_view(), now);
	history.break_coalescing();
	usz moved_end = prev_start + (block_end - block_start);
	if (old_cursor == block_end)
	{
		*cursor = moved_end;
	}
	else
	{
		*cursor = offset_for_line_byte_column(table, map_line_up(cursor_line, first, last), cursor_col);
	}
	if (old_anchor == block_end)
	{
		*anchor = moved_end;
	}
	else
	{
		*anchor = offset_for_line_byte_column(table, map_line_up(anchor_line, first, last), anchor_col);
	}
	out.free();
	return true;
}

fn bool move_lines_down(PieceTable* table, History* history, usz* cursor, usz* anchor, Allocator allocator, double now)
{
	LineSelection sel = selected_lines(table, *anchor, *cursor);
	if (sel.last_line + 1 >= table.line_count()) return false;
	usz first       = sel.first_line;
	usz last        = sel.last_line;
	usz block_start = sel.start;
	usz block_end   = sel.end;
	usz next_end    = last + 2 < table.line_count() ? table.line_start(last + 2) : table.length();
	usz cursor_line = table.line_of(*cursor);
	usz anchor_line = table.line_of(*anchor);
	usz cursor_col  = line_byte_column(table, cursor_line, *cursor);
	usz anchor_col  = line_byte_column(table, anchor_line, *anchor);
	usz old_cursor  = *cursor;
	usz old_anchor  = *anchor;
	bool next_nl    = next_end > block_end && table.byte_at(next_end - 1) == '\n';
	DString out;
	out.init(allocator, (sz)((next_end - block_start) + 2));
	if (next_nl)
	{
		append_table_bytes(table, block_end, next_end, &out);
		append_table_bytes(table, block_start, block_end, &out);
	}
	else
	{
		append_table_bytes(table, block_end, next_end, &out);
		out.append_char('\n');
		append_table_bytes(table, block_start, block_end - 1, &out);
	}
	history.break_coalescing();
	usz new_end = history.replace(table, block_start, next_end - block_start, out.str_view(), now);
	history.break_coalescing();
	if (old_cursor == block_end)
	{
		*cursor = new_end;
	}
	else
	{
		*cursor = offset_for_line_byte_column(table, map_line_down(cursor_line, first, last), cursor_col);
	}
	if (old_anchor == block_end)
	{
		*anchor = new_end;
	}
	else
	{
		*anchor = offset_for_line_byte_column(table, map_line_down(anchor_line, first, last), anchor_col);
	}
	out.free();
	return true;
}

fn bool duplicate_lines(PieceTable* table, History* history, usz* cursor, usz* anchor, Allocator allocator, double now)
{
	LineSelection sel = selected_lines(table, *anchor, *cursor);
	usz block_len     = sel.end - sel.start;
	if (block_len == 0) return false;
	usz first       = sel.first_line;
	usz last        = sel.last_line;
	usz count       = last - first + 1;
	usz cursor_line = table.line_of(*cursor);
	usz anchor_line = table.line_of(*anchor);
	usz cursor_col  = line_byte_column(table, cursor_line, *cursor);
	usz anchor_col  = line_byte_column(table, anchor_line, *anchor);
	bool block_nl   = table.byte_at(sel.end - 1) == '\n';
	DString out;
	out.init(allocator, (sz)(block_len + 2));
	if (!block_nl) out.append_char('\n');
	append_table_bytes(table, sel.start, sel.end, &out);
	history.break_coalescing();
	(void)history.replace(table, sel.end, 0, out.str_view(), now);
	history.break_coalescing();
	usz new_cursor_line = cursor_line >= first ? cursor_line + count : cursor_line;
	usz new_anchor_line = anchor_line >= first ? anchor_line + count : anchor_line;
	*cursor = offset_for_line_byte_column(table, new_cursor_line, cursor_col);
	*anchor = offset_for_line_byte_column(table, new_anchor_line, anchor_col);
	out.free();
	return true;
}

fn bool delete_lines(PieceTable* table, History* history, usz* cursor, usz* anchor, double now)
{
	if (table.length() == 0) return false;
	LineSelection sel = selected_lines(table, *anchor, *cursor);
	usz start         = sel.start;
	usz end           = sel.end;
	if (end == table.length() && sel.first_line > 0 && (end == start || table.byte_at(end - 1) != '\n'))
	{
		start = table.line_start(sel.first_line) - 1;
	}
	usz removed = end - start;
	if (removed == 0) return false;
	history.break_coalescing();
	(void)history.replace(table, start, removed, "", now);
	history.break_coalescing();
	if (start > table.length()) start = table.length();
	*cursor = start;
	*anchor = start;
	return true;
}

fn bool join_lines(PieceTable* table, History* history, usz* cursor, usz* anchor, Allocator allocator, double now)
{
	if (table.length() == 0) return false;
	usz first;
	usz last;
	if (*anchor != *cursor)
	{
		LineSelection sel = selected_lines(table, *anchor, *cursor);
		first = sel.first_line;
		last = sel.last_line;
		if (last == first && last + 1 < table.line_count()) last++;
	}
	else
	{
		first = table.line_of(*cursor);
		if (first + 1 >= table.line_count()) return false;
		last = first + 1;
	}
	if (last <= first || last >= table.line_count()) return false;
	usz start = table.line_start(first);
	usz end   = table.line_start(last) + line_length_bytes(table, last);
	DString out;
	out.init(allocator, (sz)(end - start));
	char last_char = 0;
	usz out_len    = 0;
	for (usz line = first; line <= last; line++)
	{
		usz lstart = table.line_start(line);
		usz len    = line_length_bytes(table, line);
		usz a      = lstart;
		usz b      = lstart + len;
		if (line > first)
		{
			while (a < b && (table.byte_at(a) == ' ' || table.byte_at(a) == '\t')) a++;
		}
		while (b > a && (table.byte_at(b - 1) == ' ' || table.byte_at(b - 1) == '\t')) b--;
		if (b <= a) continue;
		if (out_len > 0)
		{
			char next_first = table.byte_at(a);
			bool need_space = true;
			if (last_char == '(' || last_char == '[' || last_char == '{' || last_char == '.') need_space = false;
			if (next_first == ')' || next_first == ']' || next_first == '}' || next_first == ',' || next_first == ';'
				|| next_first == '.') need_space = false;
			if (need_space)
			{
				out.append_char(' ');
				out_len++;
			}
		}
		usz p = a;
		while (p < b)
		{
			char ch = table.byte_at(p);
			out.append_char(ch);
			last_char = ch;
			out_len++;
			p++;
		}
	}
	history.break_coalescing();
	(void)history.replace(table, start, end - start, out.str_view(), now);
	history.break_coalescing();
	*cursor = start + out_len;
	*anchor = *cursor;
	out.free();
	return true;
}

fn CommentSyntax comment_syntax(Language lang)
{
	switch (lang)
	{
		case Language.C3:
		case Language.C:
		case Language.CPP:
		case Language.JAVASCRIPT:
		case Language.TYPESCRIPT:
		case Language.TSX:
		case Language.JAVA:
		case Language.KOTLIN:
		case Language.SCALA:
		case Language.C_SHARP:
		case Language.GO:
		case Language.RUST:
		case Language.ODIN:
		case Language.V:
		case Language.SOL:
		case Language.DART:
		case Language.PHP:
		case Language.GLEAM:
		case Language.GLSL:
		case Language.HLSL:
		case Language.WGSL:
		case Language.SLANG:
		case Language.METAL:
		case Language.SCSS:
		case Language.SASS:
		case Language.LESS:
		case Language.HCL:
			return { .line = "//", .block_open = "/*", .block_close = "*/" };
		case Language.ZIG:
			return { .line = "//", .block_open = "", .block_close = "" };
		case Language.PYTHON:
		case Language.YAML:
		case Language.TOML:
		case Language.BASH:
		case Language.RUBY:
		case Language.R:
		case Language.ELIXIR:
		case Language.NIX:
		case Language.GRAPHQL:
		case Language.DOCKERFILE:
		case Language.INI:
			return { .line = "#", .block_open = "", .block_close = "" };
		case Language.NIM:
			return { .line = "#", .block_open = "#[", .block_close = "]#" };
		case Language.JULIA:
			return { .line = "#", .block_open = "#=", .block_close = "=#" };
		case Language.LUA:
			return { .line = "--", .block_open = "--[[", .block_close = "]]" };
		case Language.SQL:
			return { .line = "--", .block_open = "/*", .block_close = "*/" };
		case Language.HASKELL:
			return { .line = "--", .block_open = "{-", .block_close = "-}" };
		case Language.ERLANG:
			return { .line = "%", .block_open = "", .block_close = "" };
		case Language.LATEX:
			return { .line = "%", .block_open = "", .block_close = "" };
		case Language.CSS:
			return { .line = "", .block_open = "/*", .block_close = "*/" };
		case Language.HTML:
		case Language.XML:
		case Language.MARKDOWN:
		case Language.MARKDOWN_INLINE:
		case Language.VUE:
		case Language.HEEX:
			return { .line = "", .block_open = "<!--", .block_close = "-->" };
		default:
			return { };
	}
}

fn bool toggle_block_comment(
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	Language lang,
	Allocator allocator,
	double now
)
{
	CommentSyntax syn = comment_syntax(lang);
	if (syn.block_open.len == 0 || syn.block_close.len == 0) return false;
	if (table.length() == 0) return false;
	usz start = 0;
	usz end   = 0;
	selection_range(*anchor, *cursor, &start, &end);
	bool had_selection = start < end;
	if (!had_selection)
	{
		usz line = table.line_of(*cursor);
		start = table.line_start(line);
		end = start + line_length_bytes(table, line);
		if (start == end) return false;
	}
	usz replace_start = start;
	usz replace_end   = end;
	usz content_start = start;
	usz inner_len     = end - start;
	bool wrapped      = false;
	if (end - start >= syn.block_open.len + syn.block_close.len && bytes_match(
		table,
		start,
		syn.block_open
	) && bytes_match(table, end - syn.block_close.len, syn.block_close))
	{
		wrapped = true;
		content_start = start + syn.block_open.len;
		inner_len = end - start - syn.block_open.len - syn.block_close.len;
	}
	else if (start >= syn.block_open.len && end + syn.block_close.len <= table.length() && bytes_match(
		table,
		start - syn.block_open.len,
		syn.block_open
	) && bytes_match(table, end, syn.block_close))
	{
		wrapped = true;
		replace_start = start - syn.block_open.len;
		replace_end = end + syn.block_close.len;
		content_start = start;
		inner_len = end - start;
	}
	DString out;
	out.init(allocator, (sz)((replace_end - replace_start) + syn.block_open.len + syn.block_close.len + 2));
	if (wrapped)
	{
		append_table_bytes(table, content_start, content_start + inner_len, &out);
	}
	else
	{
		out.append_bytes(syn.block_open.ptr[0:syn.block_open.len]);
		append_table_bytes(table, start, end, &out);
		out.append_bytes(syn.block_close.ptr[0:syn.block_close.len]);
	}
	history.break_coalescing();
	(void)history.replace(table, replace_start, replace_end - replace_start, out.str_view(), now);
	history.break_coalescing();
	usz inner_start = wrapped ? replace_start : replace_start + syn.block_open.len;
	if (had_selection)
	{
		*anchor = inner_start;
		*cursor = inner_start + inner_len;
	}
	else
	{
		*cursor = inner_start + inner_len;
		*anchor = *cursor;
	}
	out.free();
	return true;
}

fn bool toggle_line_comment(
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	Language lang,
	Allocator allocator,
	double now
)
{
	CommentSyntax syn = comment_syntax(lang);
	if (syn.line.len == 0) return toggle_block_comment(table, history, cursor, anchor, lang, allocator, now);
	if (table.length() == 0) return false;
	LineSelection sel  = selected_lines(table, *anchor, *cursor);
	bool all_commented = true;
	bool any_nonempty  = false;
	for (usz line = sel.first_line; line <= sel.last_line; line++)
	{
		usz lstart = table.line_start(line);
		usz len    = line_length_bytes(table, line);
		if (len == 0) continue;
		any_nonempty = true;
		usz indent_end = 0;
		while (indent_end < len)
		{
			char c = table.byte_at(lstart + indent_end);
			if (c != ' ' && c != '\t') break;
			indent_end++;
		}
		if (!bytes_match(table, lstart + indent_end, syn.line))
		{
			all_commented = false;
			break;
		}
	}
	bool removing         = any_nonempty && all_commented;
	usz cursor_line       = table.line_of(*cursor);
	usz anchor_line       = table.line_of(*anchor);
	usz cursor_col        = line_byte_column(table, cursor_line, *cursor);
	usz anchor_col        = line_byte_column(table, anchor_line, *anchor);
	usz mapped_cursor_col = cursor_col;
	usz mapped_anchor_col = anchor_col;
	DString out;
	out.init(allocator, (sz)((sel.end - sel.start) + 16));
	bool changed = false;
	for (usz line = sel.first_line; line <= sel.last_line; line++)
	{
		usz lstart     = table.line_start(line);
		usz len        = line_length_bytes(table, line);
		bool has_nl    = line + 1 < table.line_count();
		usz indent_end = 0;
		while (indent_end < len)
		{
			char c = table.byte_at(lstart + indent_end);
			if (c != ' ' && c != '\t') break;
			indent_end++;
		}
		if (removing)
		{
			if (len > 0 && bytes_match(table, lstart + indent_end, syn.line))
			{
				usz after_prefix  = indent_end + syn.line.len;
				bool remove_space = after_prefix < len && table.byte_at(lstart + after_prefix) == ' ';
				usz remove_len    = syn.line.len + (remove_space ? 1 : 0);
				append_table_bytes(table, lstart, lstart + indent_end, &out);
				append_table_bytes(table, lstart + indent_end + remove_len, lstart + len, &out);
				changed = true;
				if (line == cursor_line)
				{
					if (cursor_col <= indent_end)
					{
						mapped_cursor_col = cursor_col;
					}
					else if (cursor_col < indent_end + remove_len)
					{
						mapped_cursor_col = indent_end;
					}
					else
					{
						mapped_cursor_col = cursor_col - remove_len;
					}
				}
				if (line == anchor_line)
				{
					if (anchor_col <= indent_end)
					{
						mapped_anchor_col = anchor_col;
					}
					else if (anchor_col < indent_end + remove_len)
					{
						mapped_anchor_col = indent_end;
					}
					else
					{
						mapped_anchor_col = anchor_col - remove_len;
					}
				}
			}
			else
			{
				append_table_bytes(table, lstart, lstart + len, &out);
			}
		}
		else
		{
			append_table_bytes(table, lstart, lstart + indent_end, &out);
			out.append_bytes(syn.line.ptr[0:syn.line.len]);
			out.append_char(' ');
			append_table_bytes(table, lstart + indent_end, lstart + len, &out);
			changed = true;
			if (line == cursor_line)
			{
				mapped_cursor_col = cursor_col < indent_end ? cursor_col : cursor_col + syn.line.len + 1;
			}
			if (line == anchor_line)
			{
				mapped_anchor_col = anchor_col < indent_end ? anchor_col : anchor_col + syn.line.len + 1;
			}
		}
		if (has_nl) out.append_char('\n');
	}
	if (!changed)
	{
		out.free();
		return false;
	}
	usz old_block_len = sel.end - sel.start;
	history.break_coalescing();
	usz new_end = history.replace(table, sel.start, old_block_len, out.str_view(), now);
	history.break_coalescing();
	*cursor = remap_block_offset(*cursor, sel.start, sel.end, new_end, table, cursor_line, mapped_cursor_col);
	*anchor = remap_block_offset(*anchor, sel.start, sel.end, new_end, table, anchor_line, mapped_anchor_col);
	out.free();
	return true;
}