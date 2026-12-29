module yun::editor;

import std::core::dstring;
import yun::input;
import yun::text;

struct TypeResult
{
	bool handled;
	bool changed;
}

struct CommentSyntax
{
	String line;
	String block_open;
	String block_close;
}

fn TypeResult type_codepoint(
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	int codepoint,
	EditorSettings es,
	Allocator allocator,
	double now
)
{
	TypeResult result = { };
	if (codepoint < 32 || codepoint == 127) return result;
	char[4] encoded;
	int count     = utf8_encode(codepoint, &encoded[0]);
	usz sel_start = 0;
	usz sel_end   = 0;
	selection_range(*anchor, *cursor, &sel_start, &sel_end);
	bool has_selection = sel_start < sel_end;
	bool ascii         = codepoint >= 0 && codepoint < 128;
	char c             = ascii ? (char)codepoint : 0;

	if (es.auto_closing_pairs && ascii)
	{
		if (has_selection && (is_pair_opener(c) || is_quote_char(c)))
		{
			char close      = is_pair_opener(c) ? pair_close_for(c) : c;
			String selected = table.slice(sel_start, sel_end - sel_start, allocator);
			DString out;
			out.init(allocator, (sz)(selected.len + 2));
			out.append_char(c);
			if (selected.len > 0) out.append_bytes(selected.ptr[0:selected.len]);
			out.append_char(close);
			history.break_coalescing();
			(void)history.replace(table, sel_start, selected.len, out.str_view(), now);
			history.break_coalescing();
			*anchor = sel_start + 1;
			*cursor = *anchor + selected.len;
			out.free();
			if (selected.len > 0) selected.free(allocator);
			result.handled = true;
			result.changed = true;
			return result;
		}

		if (!has_selection)
		{
			usz pos = *cursor;
			if (is_quote_char(c))
			{
				if (pos < table.length() && table.byte_at(pos) == c)
				{
					*cursor = table.next_boundary(pos);
					*anchor = *cursor;
					result.handled = true;
					return result;
				}
				bool can_open = true;
				if (pos > 0)
				{
					usz prev_pos = table.prev_boundary(pos - 1);
					char prev    = table.byte_at(prev_pos);
					if (escaped_before(table, pos))
					{
						can_open = false;
					}
					else if (input::word_class(prev) == input::WordClass.WORD)
					{
						can_open = false;
					}
					else if (prev == ')' || prev == ']' || prev == '}' || is_quote_char(prev))
					{
						can_open = false;
					}
				}
				if (can_open)
				{
					char[2] pair   = { c, c };
					usz new_cursor = history.insert_with_cursor(table, pos, (String)pair[0:2], 1, now);
					history.break_coalescing();
					*cursor = new_cursor;
					*anchor = *cursor;
					result.handled = true;
					result.changed = true;
					return result;
				}
			}
			else if (is_pair_opener(c))
			{
				char[2] pair   = { c, pair_close_for(c) };
				usz new_cursor = history.insert_with_cursor(table, pos, (String)pair[0:2], 1, now);
				history.break_coalescing();
				*cursor = new_cursor;
				*anchor = *cursor;
				result.handled = true;
				result.changed = true;
				return result;
			}
			else if (c == ')' || c == ']' || c == '}')
			{
				if (pos < table.length() && table.byte_at(pos) == c)
				{
					*cursor = table.next_boundary(pos);
					*anchor = *cursor;
					result.handled = true;
					return result;
				}
			}
		}
	}

	if (ascii && c == '}' && !has_selection && es.auto_indent && *cursor > 0)
	{
		usz pos              = *cursor;
		usz line             = table.line_of(pos);
		usz line_start       = table.line_start(line);
		bool whitespace_only = true;
		usz p                = line_start;
		while (p < pos)
		{
			char wc = table.byte_at(p);
			if (wc != ' ' && wc != '\t')
			{
				whitespace_only = false;
				break;
			}
			p = table.next_boundary(p);
		}
		if (whitespace_only)
		{
			usz removed = outdent_count(table, pos, es.indent_spaces, es.indent_width);
			if (removed > 0 && pos - line_start >= removed)
			{
				usz replace_end          = pos;
				bool consume_next_closer = false;
				bool next_has_nl         = false;
				if (pos < table.length() && table.byte_at(pos) == '\n')
				{
					usz next_start = pos + 1;
					usz next_line  = table.line_of(next_start);
					usz next_len   = line_length_bytes(table, next_line);
					usz next_end   = next_start + next_len;
					usz close_pos  = next_start;
					while (close_pos < next_end)
					{
						char nwc = table.byte_at(close_pos);
						if (nwc != ' ' && nwc != '\t') break;
						close_pos++;
					}
					if (close_pos < next_end && table.byte_at(close_pos) == '}')
					{
						bool only_ws_after = true;
						usz q              = close_pos + 1;
						while (q < next_end)
						{
							char nwc = table.byte_at(q);
							if (nwc != ' ' && nwc != '\t')
							{
								only_ws_after = false;
								break;
							}
							q++;
						}
						if (only_ws_after)
						{
							next_has_nl = next_line + 1 < table.line_count();
							replace_end = next_end + (next_has_nl ? (usz)1 : 0);
							consume_next_closer = true;
						}
					}
				}
				DString out;
				out.init(allocator, (sz)(pos - line_start + 2));
				append_table_bytes(table, line_start + removed, pos, &out);
				out.append_char('}');
				usz inserted_len = out.str_view().len;
				if (consume_next_closer && next_has_nl) out.append_char('\n');
				history.break_coalescing();
				(void)history.replace(table, line_start, replace_end - line_start, out.str_view(), now);
				history.break_coalescing();
				*cursor = line_start + inserted_len;
				*anchor = *cursor;
				out.free();
				result.handled = true;
				result.changed = true;
				return result;
			}
		}
	}

	(void)history.replace(table, sel_start, sel_end - sel_start, (String)encoded[0:count], now);
	*cursor = sel_start + (usz)count;
	*anchor = *cursor;
	result.handled = true;
	result.changed = true;
	return result;
}

fn TypeResult type_text(
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	String text,
	EditorSettings es,
	Allocator allocator,
	double now
)
{
	TypeResult result = { };
	usz index         = 0;
	while (index < text.len)
	{
		int codepoint = 0;
		usz consumed  = utf8_decode(text, index, &codepoint);
		if (consumed == 0) break;
		index += consumed;
		TypeResult one = type_codepoint(table, history, cursor, anchor, codepoint, es, allocator, now);
		if (one.handled) result.handled = true;
		if (one.changed) result.changed = true;
	}
	return result;
}

fn bool delete_edit(
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	bool back,
	bool auto_closing_pairs,
	double now
)
{
	usz start = 0;
	usz end   = 0;
	selection_range(*anchor, *cursor, &start, &end);
	if (start < end)
	{
		history.break_coalescing();
		*cursor = history.replace(table, start, end - start, "", now);
		history.break_coalescing();
		*anchor = *cursor;
		return true;
	}
	if (back)
	{
		if (*cursor == 0) return false;
		if (auto_closing_pairs && *cursor < table.length())
		{
			usz prev    = table.prev_boundary(*cursor - 1);
			char before = table.byte_at(prev);
			char after  = table.byte_at(*cursor);
			if (is_matching_pair(before, after))
			{
				usz next = table.next_boundary(*cursor);
				history.break_coalescing();
				*cursor = history.replace(table, prev, next - prev, "", now);
				history.break_coalescing();
				*anchor = *cursor;
				return true;
			}
		}
		*cursor = history.backspace(table, *cursor, now);
		*anchor = *cursor;
		return true;
	}
	if (*cursor >= table.length()) return false;
	*cursor = history.delete_forward(table, *cursor, now);
	*anchor = *cursor;
	return true;
}

fn bool newline_edit(
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	EditorSettings es,
	Allocator allocator,
	double now
)
{
	usz start = 0;
	usz end   = 0;
	selection_range(*anchor, *cursor, &start, &end);
	if (start == end && es.auto_closing_pairs && es.auto_indent && start > 0 && start < table.length())
	{
		usz prev    = table.prev_boundary(start - 1);
		char before = table.byte_at(prev);
		char after  = table.byte_at(start);
		if (is_pair_opener(before) && pair_close_for(before) == after)
		{
			usz line       = table.line_of(start);
			usz line_start = table.line_start(line);
			usz line_end   = line_start + line_length_bytes(table, line);
			usz indent_end = line_start;
			while (indent_end < line_end)
			{
				char wc = table.byte_at(indent_end);
				if (wc != ' ' && wc != '\t') break;
				indent_end++;
			}
			usz base_len = indent_end - line_start;
			String unit  = indent_unit(allocator, es.indent_spaces, es.indent_width);
			DString out;
			out.init(allocator, (sz)(base_len * 2 + unit.len + 2));
			out.append_char('\n');
			append_table_bytes(table, line_start, indent_end, &out);
			out.append_bytes(unit.ptr[0:unit.len]);
			out.append_char('\n');
			append_table_bytes(table, line_start, indent_end, &out);
			history.break_coalescing();
			(void)history.replace(table, start, 0, out.str_view(), now);
			history.break_coalescing();
			*cursor = start + 1 + base_len + unit.len;
			*anchor = *cursor;
			unit.free(allocator);
			out.free();
			return true;
		}
	}
	String text = newline_text(table, start, es.auto_indent, es.indent_spaces, es.indent_width, allocator);
	history.break_coalescing();
	usz new_cursor = history.replace(table, start, end - start, text, now);
	history.break_coalescing();
	text.free(allocator);
	*cursor = new_cursor;
	*anchor = new_cursor;
	return true;
}