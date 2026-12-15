module yun::editor;

import std::core::dstring;
import yun::text;

const int MAX_DIAGNOSTIC_SEGMENTS = 512;
const int FONT_SIZE_MIN           = 8;
const int FONT_SIZE_MAX           = 48;
const int FONT_SIZE_DEFAULT       = 16;

struct EditorSettings
{
	float line_height;
	float padding_x;
	float padding_y;
	int caret_blink_ms;
	int scroll_margin_lines;
	int wheel_scroll_lines;
	bool show_line_numbers;
	bool vim_mode;
	int indent_width;
	bool indent_spaces;
	bool auto_indent;
	usz history_budget;
	int diagnostic_segments;
	int highlight_max_mb;
}

const EditorSettings DEFAULT_SETTINGS = {
	.line_height = 1.25f,
	.padding_x = 8.0f,
	.padding_y = 6.0f,
	.caret_blink_ms = 500,
	.scroll_margin_lines = 1,
	.wheel_scroll_lines = 3,
	.show_line_numbers = true,
	.vim_mode = false,
	.indent_width = 4,
	.indent_spaces = false,
	.auto_indent = true,
	.history_budget = text::HISTORY_BUDGET,
	.diagnostic_segments = MAX_DIAGNOSTIC_SEGMENTS,
	.highlight_max_mb = 4,
};

EditorSettings g_editor_settings = DEFAULT_SETTINGS;

fn EditorSettings settings()
{
	return g_editor_settings;
}

fn void set_settings(EditorSettings value)
{
	if (value.highlight_max_mb < 0) value.highlight_max_mb = 0;
	g_editor_settings = value;
}

fn usz highlight_max_bytes()
{
	if (g_editor_settings.highlight_max_mb <= 0) return 0;
	return (usz)g_editor_settings.highlight_max_mb * 1024u * 1024u;
}

fn bool highlight_allowed(PieceTable* table)
{
	usz limit = highlight_max_bytes();
	return limit == 0 || table.length() <= limit;
}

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
		while (indent_end < cursor)
		{
			char c = table.char_at(indent_end);
			if (c != ' ' && c != '\t') break;
			indent_end++;
		}
		for (usz i = start; i < indent_end; i++) out.append_char(table.char_at(i));

		bool brace = false;
		usz p      = cursor;
		while (p > 0)
		{
			char c = table.char_at(p - 1);
			if (c == ' ' || c == '\t')
			{
				p--;
				continue;
			}
			brace = c == '{';
			break;
		}
		if (brace)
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

fn int clamp_font_size(int size)
{
	if (size < FONT_SIZE_MIN) return FONT_SIZE_MIN;
	if (size > FONT_SIZE_MAX) return FONT_SIZE_MAX;
	return size;
}

float g_font_size = (float)FONT_SIZE_DEFAULT;

fn void set_font_size(float size)
{
	g_font_size = size;
}

fn void reset_settings()
{
	g_editor_settings = DEFAULT_SETTINGS;
	g_font_size = (float)FONT_SIZE_DEFAULT;
}

fn float text_scale()
{
	return g_font_size / (float)FONT_SIZE_DEFAULT;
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