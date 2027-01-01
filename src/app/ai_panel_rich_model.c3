module yun;

import raylib6::rl;
import std::collections::list;
import yun::ai;
import yun::theme;
import yun::ui;

fn String ai_panel_sanitize_line(Allocator allocator, String line)
{
	return ai::ai_panel_safe_copy(allocator, line);
}

fn float ai_panel_scroll_step()
{
	return (float)ai_panel_tpx(ui::TYPE_TITLE);
}

const float[] AI_RICH_HEADING_SCALE = { 1.5f, 1.34f, 1.22f, 1.12f, 1.06f, 1.0f };
const int AI_RICH_MAX_SPANS         = 48000;
const float AI_RICH_LINE_FACTOR     = 1.25f;

struct AiRichStyle
{
	RLColor fg;
	RLColor bg;
	bool has_bg;
	bool bold;
	bool underline;
	float size;
}

struct AiRichRun
{
	String text;
	AiRichStyle style;
}

struct AiRichToken
{
	String text;
	AiRichStyle style;
	bool space;
	float cols;
}

struct AiRichAnsiSpan
{
	usz start;
	usz end;
	ai::AiAnsiStyle ansi;
}

struct AiRichSpan
{
	String text;
	RLColor fg;
	RLColor bg;
	bool has_bg;
	bool bold;
	bool underline;
	float size;
}

struct AiRichLine
{
	usz first_span;
	usz span_count;
	float height;
	float size;
	float x_offset;
	RLColor bg;
	bool has_bg;
	bool quote_bar;
	bool rule;
	bool bullet;
	float bullet_x;
	RLColor bullet_color;
	int entry_index;
	bool entry_header;
}

struct AiRichFlow
{
	float first_x;
	float next_x;
	bool has_bg;
	RLColor bg;
	bool quote_bar;
	float min_height;
}

struct AiRichBuilder
{
	Allocator allocator;
	Theme* t;
	float max_width;
	float base_size;
	float base_char_w;
	float max_cols;
	int max_lines;
	int max_spans;
	int highlighted_blocks;
	List{AiRichSpan} spans;
	List{AiRichLine} lines;
	List{String} owned;
	bool line_open;
	bool capped;
	usz line_first;
	float line_used_cols;
	float line_size;
	float line_height_min;
	float line_x;
	bool line_has_bg;
	RLColor line_bg;
	bool line_quote;
	bool line_rule;
	bool line_has_content;
	int current_entry;
	bool entry_header_pending;
}

struct AiRichCodeRange
{
	usz start;
	usz end;
}

fn usz ai_rich_utf8_next(String text, usz i)
{
	i++;
	while (i < text.len && (((int)text[i] & 0xC0) == 0x80)) i++;
	return i;
}

fn usz ai_rich_columns(String text)
{
	return (usz)text.utf8_codepoints();
}

fn String ai_rich_trim(String s)
{
	return s.trim(" \t\r");
}

fn bool ai_rich_has_escape(String s)
{
	for (usz i = 0; i < s.len; i++)
	{
		if (s[i] == 0x1B) return true;
	}
	return false;
}

fn void ai_rich_init(
	AiRichBuilder* b,
	Allocator allocator,
	Theme* t,
	float max_width,
	float base_size,
	float base_char_w
)
{
	*b = (AiRichBuilder) {
		.allocator = allocator,
		.t = t,
		.max_width = max_width,
		.base_size = base_size,
		.base_char_w = base_char_w > 0.5f ? base_char_w : base_size * 0.6f,
		.max_cols = max_width / (base_char_w > 0.5f ? base_char_w : base_size * 0.6f),
		.max_lines = AI_PANEL_TRANSCRIPT_MAX_LINES,
		.max_spans = AI_RICH_MAX_SPANS,
		.current_entry = -1,
	};
	b.spans.init(allocator);
	b.lines.init(allocator);
	b.owned.init(allocator);
}

fn void ai_rich_free(AiRichBuilder* b)
{
	for (sz i = 0; i < b.owned.len(); i++)
	{
		String s = b.owned.get(i);
		if (s.len > 0) s.free(b.allocator);
	}
	b.owned.clear();
	b.owned.free();
	b.spans.free();
	b.lines.free();
}

fn String ai_rich_own(AiRichBuilder* b, String s)
{
	if (s.len > 0) b.owned.push(s);
	return s;
}

fn RLColor ai_rich_ansi_palette(Theme* t, int index)
{
	if (index <= 0) return t.panel_dim;
	if (index == 1) return t.palette_red;
	if (index == 2) return t.palette_green;
	if (index == 3) return t.palette_yellow;
	if (index == 4) return t.palette_blue;
	if (index == 5) return t.palette_purple;
	if (index == 6) return t.palette_cyan;
	if (index == 7) return t.panel_text;
	if (index == 8) return t.panel_dim;
	if (index == 9) return t.palette_red;
	if (index == 10) return t.palette_green;
	if (index == 11) return t.palette_yellow;
	if (index == 12) return t.palette_blue;
	if (index == 13) return t.palette_pink;
	if (index == 14) return t.palette_cyan;
	return t.panel_text;
}

fn RLColor ai_rich_ansi_color(Theme* t, ai::AiAnsiColor c)
{
	if (c.rgb)
	{
		return {
			(char)(c.r < 0 ? 0 : (c.r > 255 ? 255 : c.r)),
			(char)(c.g < 0 ? 0 : (c.g > 255 ? 255 : c.g)),
			(char)(c.b < 0 ? 0 : (c.b > 255 ? 255 : c.b)),
			255,
		};
	}
	int index = c.value;
	if (index < 0) index = 0;
	if (index > 255) index = 255;
	if (index < 16) return ai_rich_ansi_palette(t, index);
	if (index < 232)
	{
		int n          = index - 16;
		int r          = n / 36;
		int g          = (n / 6) % 6;
		int b          = n % 6;
		char[6] levels = { 0, 95, 135, 175, 215, 255 };
		return { levels[r], levels[g], levels[b], 255 };
	}
	int gray = 8 + (index - 232) * 10;
	if (gray > 255) gray = 255;
	return { (char)gray, (char)gray, (char)gray, 255 };
}

fn AiRichStyle ai_rich_make_style(
	Theme* t,
	RLColor base_fg,
	float size,
	bool bold,
	bool underline,
	ai::AiAnsiStyle* ansi,
	bool has_base_bg,
	RLColor base_bg
)
{
	RLColor bg     = has_base_bg ? base_bg : t.panel_bg_alt;
	bool has_bg    = has_base_bg;
	RLColor fg     = base_fg;
	bool out_bold  = bold;
	bool out_under = underline;
	bool dim       = false;
	if (ansi != null)
	{
		if (ansi.fg.set) fg = ai_rich_ansi_color(t, ansi.fg);
		if (ansi.bg.set)
		{
			bg = ai_rich_ansi_color(t, ansi.bg);
			has_bg = true;
		}
		if (ansi.inverse)
		{
			RLColor old_fg = fg;
			fg = bg;
			bg = old_fg;
			has_bg = true;
		}
		dim = ansi.dim;
		if (dim) fg = theme::mix(fg, bg, 0.42f);
		fg = theme::ensure_contrast(fg, bg, dim ? 3.0f : 4.5f);
		out_bold = out_bold || ansi.bold;
		out_under = out_under || ansi.underline;
	}
	else
	{
		fg = theme::ensure_contrast(fg, bg, 4.5f);
	}
	return {
		.fg = fg,
		.bg = bg,
		.has_bg = has_bg,
		.bold = out_bold,
		.underline = out_under,
		.size = size,
	};
}