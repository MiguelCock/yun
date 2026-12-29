module yun::editor;

import std::math;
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
	bool auto_closing_pairs;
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
	.auto_closing_pairs = true,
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

fn int clamp_font_size(int size)
{
	return math::clamp(size, FONT_SIZE_MIN, FONT_SIZE_MAX);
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