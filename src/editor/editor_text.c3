module yun::editor;

import std::core::dstring;
import yun::text;

fn String indent_unit(Allocator allocator, bool spaces, int width)
{
	if (!spaces) return "\t".copy(allocator);
	DString out;
	out.init(allocator, (usz)(width > 0 ? width : 1));
	for (int i = 0; i < width; i++) out.append_char(' ');
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn String newline_text(PieceTable* table, usz cursor, bool auto_indent, bool spaces, int width, Allocator allocator)
{
	DString out;
	out.init(allocator, 16);
	out.append_char('\n');
	if (auto_indent)
	{
		usz line       = table.line_of(cursor);
		usz start      = table.line_start(line);
		usz indent_end = start;
		while (indent_end < cursor && indent_end < table.length())
		{
			char c = table.char_at(indent_end);
			if (c != ' ' && c != '\t') break;
			indent_end++;
		}
		for (usz i = start; i < indent_end; i++) out.append_char(table.char_at(i));
		bool bracket = false;
		usz p        = cursor;
		while (p > start)
		{
			char c = table.char_at(p - 1);
			if (c == ' ' || c == '\t')
			{
				p--;
				continue;
			}
			bracket = c == '{' || c == '(' || c == '[';
			break;
		}
		if (bracket)
		{
			if (spaces)
			{
				for (int i = 0; i < width; i++) out.append_char(' ');
			}
			else
			{
				out.append_char('\t');
			}
		}
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn usz outdent_count(PieceTable* table, usz cursor, bool spaces, int width)
{
	usz line  = table.line_of(cursor);
	usz start = table.line_start(line);
	char c    = table.char_at(start);
	if (c == '\t') return 1;
	if (c != ' ') return 0;
	int count = 0;
	while (count < width && table.char_at(start + (usz)count) == ' ') count++;
	return (usz)count;
}

fn int utf8_encode(int codepoint, char* out)
{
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

fn usz insert_text(PieceTable* table, usz cursor, String text)
{
	(void)table.insert(cursor, text);
	return cursor + text.len;
}

fn usz backspace(PieceTable* table, usz cursor)
{
	if (cursor == 0) return 0;
	usz prev = cursor_prev(table, cursor);
	(void)table.delete(prev, cursor - prev);
	return prev;
}

fn usz delete_forward(PieceTable* table, usz cursor)
{
	if (cursor >= table.length()) return cursor;
	usz next = cursor_next(table, cursor);
	(void)table.delete(cursor, next - cursor);
	return cursor;
}