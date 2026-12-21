module yun;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import std::math;
import std::math::geometry;
import yun::ai;
import yun::highlight;
import yun::language;
import yun::skin;
import yun::text;
import yun::theme;
import yun::topbar;
import yun::ui;

fn String ai_panel_sanitize_line(Allocator allocator, String line)
{
	return ai::ai_panel_safe_copy(allocator, line);
}

fn float ai_panel_scroll_step()
{
	return (float)ui::tpx(16);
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
	usz columns = 0;
	for (usz i = 0; i < text.len; i++)
	{
		if (((int)text[i] & 0xC0) != 0x80) columns++;
	}
	return columns;
}

fn String ai_rich_trim(String s)
{
	usz start = 0;
	usz end   = s.len;
	while (start < end && (s[start] == ' ' || s[start] == '\t' || s[start] == '\r')) start++;
	while (end > start && (s[end - 1] == ' ' || s[end - 1] == '\t' || s[end - 1] == '\r')) end--;
	return s[start:end - start];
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

fn void ai_rich_flush_line(AiRichBuilder* b)
{
	if (!b.line_open) return;
	float height = b.line_rule ? ui::pxf(9.0f) : math::max(b.line_height_min, b.line_size * AI_RICH_LINE_FACTOR);
	b.lines.push(
		{
			.first_span = b.line_first,
			.span_count = (usz)b.spans.len() - b.line_first,
			.height = height,
			.size = b.line_size,
			.x_offset = b.line_x,
			.bg = b.line_bg,
			.has_bg = b.line_has_bg,
			.quote_bar = b.line_quote,
			.rule = b.line_rule,
			.bullet = false,
			.bullet_x = 0.0f,
			.bullet_color = b.t.panel_header,
		}
	);
	b.line_open = false;
}

fn bool ai_rich_begin_line(
	AiRichBuilder* b,
	float x_offset,
	bool has_bg,
	RLColor bg,
	bool quote_bar,
	bool rule,
	float min_height
)
{
	ai_rich_flush_line(b);
	if (b.capped) return false;
	if (b.lines.len() >= (sz)b.max_lines)
	{
		b.capped = true;
		return false;
	}
	b.line_open = true;
	b.line_first = (usz)b.spans.len();
	b.line_used_cols = x_offset / b.base_char_w;
	b.line_size = 0.0f;
	b.line_height_min = min_height;
	b.line_x = x_offset;
	b.line_has_bg = has_bg;
	b.line_bg = bg;
	b.line_quote = quote_bar;
	b.line_rule = rule;
	b.line_has_content = false;
	return true;
}

fn void ai_rich_push_span(AiRichBuilder* b, String text, AiRichStyle style)
{
	if (text.len == 0 || !b.line_open || b.capped) return;
	if (b.spans.len() >= (sz)b.max_spans)
	{
		b.capped = true;
		return;
	}
	b.spans.push(
		{
			.text = text,
			.fg = style.fg,
			.bg = style.bg,
			.has_bg = style.has_bg,
			.bold = style.bold,
			.underline = style.underline,
			.size = style.size,
		}
	);
	if (style.size > b.line_size) b.line_size = style.size;
	b.line_has_content = true;
}

fn void ai_rich_add_spacer(AiRichBuilder* b, float height)
{
	ai_rich_flush_line(b);
	if (!ai_rich_begin_line(b, 0.0f, false, b.t.panel_bg_alt, false, false, height)) return;
	ai_rich_flush_line(b);
}

fn void ai_rich_add_rule(AiRichBuilder* b)
{
	ai_rich_flush_line(b);
	if (!ai_rich_begin_line(b, 0.0f, false, b.t.panel_bg_alt, false, true, ui::pxf(9.0f))) return;
	ai_rich_flush_line(b);
}

fn void ai_rich_mark_bullet(AiRichBuilder* b, sz line_index, float x, RLColor color)
{
	if (line_index < 0 || line_index >= b.lines.len()) return;
	AiRichLine* line = b.lines.get_ref(line_index);
	line.bullet = true;
	line.bullet_x = x;
	line.bullet_color = color;
}

fn bool ai_rich_flow_start_line(AiRichBuilder* b, AiRichFlow* flow, bool first)
{
	ai_rich_flush_line(b);
	return ai_rich_begin_line(
		b,
		first ? flow.first_x : flow.next_x,
		flow.has_bg,
		flow.bg,
		flow.quote_bar,
		false,
		flow.min_height
	);
}

fn void ai_rich_place_word_segment(AiRichBuilder* b, String text, AiRichStyle style, AiRichFlow* flow)
{
	if (text.len == 0) return;
	float col_w = style.size / b.base_size;
	usz i       = 0;
	usz seg     = 0;
	while (i < text.len)
	{
		usz next = ai_rich_utf8_next(text, i);
		if (!b.line_open)
		{
			if (!ai_rich_flow_start_line(b, flow, true)) return;
		}
		else if (b.line_has_content && b.line_used_cols + col_w > b.max_cols + 0.001f)
		{
			if (i > seg) ai_rich_push_span(b, text[seg:i - seg], style);
			seg = i;
			if (!ai_rich_flow_start_line(b, flow, false)) return;
		}
		b.line_used_cols += col_w;
		b.line_has_content = true;
		i = next;
	}
	if (i > seg) ai_rich_push_span(b, text[seg:i - seg], style);
}

fn void ai_rich_tokenize_runs(AiRichBuilder* b, List{AiRichRun}* runs, List{AiRichToken}* tokens)
{
	tokens.init(b.allocator);
	for (sz r = 0; r < runs.len(); r++)
	{
		AiRichRun run = runs.get(r);
		String text   = run.text;
		usz i         = 0;
		while (i < text.len)
		{
			bool space = text[i] == ' ' || text[i] == '\t';
			usz j      = i;
			if (space)
			{
				while (j < text.len && (text[j] == ' ' || text[j] == '\t')) j++;
			}
			else
			{
				while (j < text.len && text[j] != ' ' && text[j] != '\t') j = ai_rich_utf8_next(text, j);
			}
			String slice = text[i:j - i];
			float cols   = (float)ai_rich_columns(slice) * (run.style.size / b.base_size);
			tokens.push({ .text = slice, .style = run.style, .space = space, .cols = cols });
			i = j;
		}
	}
}

fn void ai_rich_emit_runs(AiRichBuilder* b, List{AiRichRun}* runs, AiRichFlow* flow)
{
	ai_rich_flush_line(b);
	if (runs.len() == 0 || b.capped) return;
	List{AiRichToken} tokens;
	ai_rich_tokenize_runs(b, runs, &tokens);
	if ((usz)tokens.len() == 0)
	{
		tokens.free();
		return;
	}
	usz i = 0;
	while (i < (usz)tokens.len() && !b.capped)
	{
		AiRichToken first = tokens.get((sz)i);
		if (first.space)
		{
			if (!b.line_open || !b.line_has_content)
			{
				i++;
				continue;
			}
			usz ws_start  = i;
			float ws_cols = 0.0f;
			while (i < (usz)tokens.len() && tokens.get((sz)i).space)
			{
				ws_cols += tokens.get((sz)i).cols;
				i++;
			}
			if (i >= (usz)tokens.len()) break;
			usz word_start  = i;
			usz word_end    = i;
			float word_cols = 0.0f;
			while (word_end < (usz)tokens.len() && !tokens.get((sz)word_end).space)
			{
				word_cols += tokens.get((sz)word_end).cols;
				word_end++;
			}
			if (b.line_has_content && b.line_used_cols + ws_cols + word_cols > b.max_cols + 0.001f)
			{
				if (!ai_rich_flow_start_line(b, flow, false)) break;
			}
			else
			{
				for (usz k = ws_start; k < word_start && !b.capped; k++)
				{
					AiRichToken tok = tokens.get((sz)k);
					b.line_used_cols += tok.cols;
					ai_rich_push_span(b, tok.text, tok.style);
				}
			}
			for (usz k = word_start; k < word_end && !b.capped; k++)
			{
				AiRichToken tok = tokens.get((sz)k);
				ai_rich_place_word_segment(b, tok.text, tok.style, flow);
			}
			i = word_end;
			continue;
		}
		usz word_start  = i;
		usz word_end    = i;
		float word_cols = 0.0f;
		while (word_end < (usz)tokens.len() && !tokens.get((sz)word_end).space)
		{
			word_cols += tokens.get((sz)word_end).cols;
			word_end++;
		}
		if (!b.line_open)
		{
			if (!ai_rich_flow_start_line(b, flow, true)) break;
		}
		else if (b.line_has_content && b.line_used_cols + word_cols > b.max_cols + 0.001f)
		{
			if (!ai_rich_flow_start_line(b, flow, false)) break;
		}
		for (usz k = word_start; k < word_end && !b.capped; k++)
		{
			AiRichToken tok = tokens.get((sz)k);
			ai_rich_place_word_segment(b, tok.text, tok.style, flow);
		}
		i = word_end;
	}
	tokens.free();
	ai_rich_flush_line(b);
}

fn void ai_rich_emit_single_run(
	AiRichBuilder* b,
	String text,
	AiRichStyle style,
	float first_x,
	float next_x,
	bool has_bg,
	RLColor bg,
	bool quote_bar,
	float min_height
)
{
	if (text.len == 0) return;
	List{AiRichRun} runs;
	runs.init(b.allocator);
	runs.push({ .text = text, .style = style });
	AiRichFlow flow = {
		.first_x = first_x,
		.next_x = next_x,
		.has_bg = has_bg,
		.bg = bg,
		.quote_bar = quote_bar,
		.min_height = min_height,
	};
	ai_rich_emit_runs(b, &runs, &flow);
	runs.free();
}

fn usz ai_rich_skip_escape(String text, usz index)
{
	usz i = index + 1;
	if (i >= text.len) return i;
	char kind = text[i];
	if (kind == '[')
	{
		i++;
		while (i < text.len)
		{
			int b = (int)text[i] & 0xFF;
			i++;
			if (b >= 0x40 && b <= 0x7E) break;
		}
		return i;
	}
	if (kind == ']')
	{
		i++;
		while (i < text.len)
		{
			if (text[i] == 0x07)
			{
				i++;
				break;
			}
			if (text[i] == 0x1B && i + 1 < text.len && text[i + 1] == '\\')
			{
				i += 2;
				break;
			}
			i++;
		}
		return i;
	}
	return i + 1;
}

fn void ai_rich_append_plain_line(DString* out, List{AiRichAnsiSpan}* spans, String raw, ai::AiAnsiStyle* ansi)
{
	usz i   = 0;
	usz seg = (usz)out.len();
	while (i < raw.len)
	{
		if (raw[i] == 0x1B)
		{
			bool valid  = false;
			usz seq_len = ai::ai_sanitize_sgr_len(raw, i, &valid);
			if (valid && seq_len >= 3)
			{
				if ((usz)out.len() > seg)
				{
					spans.push({ .start = seg, .end = (usz)out.len(), .ansi = *ansi });
				}
				String params = raw[i + 2:seq_len - 3];
				ai::ai_ansi_apply_codes(ansi, params);
				i += seq_len;
				seg = (usz)out.len();
				continue;
			}
			usz skip = ai_rich_skip_escape(raw, i);
			if (skip <= i) skip = i + 1;
			i = skip;
			continue;
		}
		out.append_char(raw[i]);
		i++;
	}
	if ((usz)out.len() > seg)
	{
		spans.push({ .start = seg, .end = (usz)out.len(), .ansi = *ansi });
	}
}

fn String ai_rich_prepare_line(AiRichBuilder* b, String raw, ai::AiAnsiStyle* ansi, List{AiRichAnsiSpan}* spans)
{
	spans.init(b.allocator);
	if (!ai_rich_has_escape(raw))
	{
		if (raw.len > 0) spans.push({ .start = 0, .end = raw.len, .ansi = *ansi });
		return raw;
	}
	DString out;
	out.init(b.allocator, (sz)raw.len + 8);
	ai_rich_append_plain_line(&out, spans, raw, ansi);
	if ((usz)out.len() == 0)
	{
		out.free();
		return "";
	}
	String plain = out.str_view().copy(b.allocator);
	out.free();
	return ai_rich_own(b, plain);
}

fn void ai_rich_append_ranged_runs(
	AiRichBuilder* b,
	List{AiRichRun}* out,
	String plain,
	usz start,
	usz end,
	List{AiRichAnsiSpan}* ansi_spans,
	RLColor base_fg,
	float size,
	bool bold,
	bool underline,
	bool has_bg,
	RLColor bg
)
{
	if (start >= end || end > plain.len) return;
	usz pos = start;
	for (sz i = 0; i < ansi_spans.len() && pos < end; i++)
	{
		AiRichAnsiSpan sp = ansi_spans.get(i);
		if (sp.end <= pos) continue;
		if (sp.start >= end) break;
		usz a = sp.start > pos ? sp.start : pos;
		usz z = sp.end < end ? sp.end : end;
		if (a >= z) continue;
		AiRichStyle st = ai_rich_make_style(b.t, base_fg, size, bold, underline, &sp.ansi, has_bg, bg);
		out.push({ .text = plain[a:z - a], .style = st });
		pos = z;
	}
	if (pos < end)
	{
		AiRichStyle st = ai_rich_make_style(b.t, base_fg, size, bold, underline, null, has_bg, bg);
		out.push({ .text = plain[pos:end - pos], .style = st });
	}
}

fn void ai_rich_push_generated_run(List{AiRichRun}* out, String text, AiRichStyle style)
{
	if (text.len == 0) return;
	out.push({ .text = text, .style = style });
}

fn bool ai_rich_find_char(String text, usz start, usz end, char c, usz* out)
{
	for (usz i = start; i < end; i++)
	{
		if (text[i] == c)
		{
			*out = i;
			return true;
		}
	}
	return false;
}

fn bool ai_rich_find_pair(String text, usz start, usz end, char c, usz* out)
{
	for (usz i = start; i + 1 < end; i++)
	{
		if (text[i] == c && text[i + 1] == c)
		{
			*out = i;
			return true;
		}
	}
	return false;
}

fn void ai_rich_parse_inline(
	AiRichBuilder* b,
	String plain,
	List{AiRichAnsiSpan}* ansi_spans,
	List{AiRichRun}* out,
	usz start,
	usz end,
	RLColor base_fg,
	float size,
	bool bold,
	bool underline,
	bool has_bg,
	RLColor bg,
	int depth
)
{
	if (start >= end) return;
	if (depth > 4)
	{
		ai_rich_append_ranged_runs(b, out, plain, start, end, ansi_spans, base_fg, size, bold, underline, has_bg, bg);
		return;
	}
	usz plain_start       = start;
	usz i                 = start;
	Theme* t              = b.t;
	AiRichStyle dim_style = ai_rich_make_style(t, t.panel_dim, size, false, false, null, false, t.panel_bg_alt);
	while (i < end)
	{
		char c = plain[i];
		if (c == '`')
		{
			usz close = 0;
			if (ai_rich_find_char(plain, i + 1, end, '`', &close))
			{
				if (i > plain_start)
				{
					ai_rich_append_ranged_runs(
						b,
						out,
						plain,
						plain_start,
						i,
						ansi_spans,
						base_fg,
						size,
						bold,
						underline,
						has_bg,
						bg
					);
				}
				RLColor code_bg = t.panel_bg;
				ai_rich_append_ranged_runs(
					b,
					out,
					plain,
					i + 1,
					close,
					ansi_spans,
					t.hover_code,
					size,
					false,
					false,
					true,
					code_bg
				);
				i = close + 1;
				plain_start = i;
				continue;
			}
		}
		if ((c == '*' || c == '_') && i + 1 < end && plain[i + 1] == c)
		{
			usz close = 0;
			if (ai_rich_find_pair(plain, i + 2, end, c, &close))
			{
				if (i > plain_start)
				{
					ai_rich_append_ranged_runs(
						b,
						out,
						plain,
						plain_start,
						i,
						ansi_spans,
						base_fg,
						size,
						bold,
						underline,
						has_bg,
						bg
					);
				}
				ai_rich_parse_inline(
					b,
					plain,
					ansi_spans,
					out,
					i + 2,
					close,
					base_fg,
					size,
					true,
					underline,
					has_bg,
					bg,
					depth + 1
				);
				i = close + 2;
				plain_start = i;
				continue;
			}
		}
		if (c == '*' || c == '_')
		{
			usz close = 0;
			if (ai_rich_find_char(plain, i + 1, end, c, &close) && close > i + 1)
			{
				if (i > plain_start)
				{
					ai_rich_append_ranged_runs(
						b,
						out,
						plain,
						plain_start,
						i,
						ansi_spans,
						base_fg,
						size,
						bold,
						underline,
						has_bg,
						bg
					);
				}
				RLColor em_fg = theme::ensure_contrast(t.syn_attribute, t.panel_bg_alt, 4.5f);
				ai_rich_parse_inline(
					b,
					plain,
					ansi_spans,
					out,
					i + 1,
					close,
					em_fg,
					size,
					bold,
					underline,
					has_bg,
					bg,
					depth + 1
				);
				i = close + 1;
				plain_start = i;
				continue;
			}
		}
		if (c == '!' && i + 1 < end && plain[i + 1] == '[')
		{
			usz close = 0;
			if (ai_rich_find_char(plain, i + 2, end, ']', &close) && close + 1 < end && plain[close + 1] == '(')
			{
				usz paren = 0;
				if (ai_rich_find_char(plain, close + 2, end, ')', &paren))
				{
					if (i > plain_start)
					{
						ai_rich_append_ranged_runs(
							b,
							out,
							plain,
							plain_start,
							i,
							ansi_spans,
							base_fg,
							size,
							bold,
							underline,
							has_bg,
							bg
						);
					}
					String alt   = plain[i + 2:close - i - 2];
					String shown = string::format(tmem, "[image: %s]", alt);
					ai_rich_push_generated_run(out, shown, dim_style);
					i = paren + 1;
					plain_start = i;
					continue;
				}
			}
		}
		if (c == '[')
		{
			usz close = 0;
			if (ai_rich_find_char(plain, i + 1, end, ']', &close) && close + 1 < end && plain[close + 1] == '(')
			{
				usz paren = 0;
				if (ai_rich_find_char(plain, close + 2, end, ')', &paren))
				{
					if (i > plain_start)
					{
						ai_rich_append_ranged_runs(
							b,
							out,
							plain,
							plain_start,
							i,
							ansi_spans,
							base_fg,
							size,
							bold,
							underline,
							has_bg,
							bg
						);
					}
					String url = ai_rich_trim(plain[close + 2:paren - close - 2]);
					bool safe  = url.len > 0 && ai::ai_sanitize_url_is_safe(url);
					if (safe)
					{
						RLColor link_fg = theme::ensure_contrast(t.link, t.panel_bg_alt, 4.5f);
						ai_rich_parse_inline(
							b,
							plain,
							ansi_spans,
							out,
							i + 1,
							close,
							link_fg,
							size,
							bold,
							true,
							has_bg,
							bg,
							depth + 1
						);
						String suffix = string::format(tmem, " (%s)", url);
						ai_rich_push_generated_run(out, suffix, dim_style);
					}
					else
					{
						ai_rich_parse_inline(
							b,
							plain,
							ansi_spans,
							out,
							i + 1,
							close,
							base_fg,
							size,
							bold,
							underline,
							has_bg,
							bg,
							depth + 1
						);
						ai_rich_push_generated_run(out, " ([blocked link])", dim_style);
					}
					i = paren + 1;
					plain_start = i;
					continue;
				}
			}
		}
		i++;
	}
	if (plain_start < end)
	{
		ai_rich_append_ranged_runs(
			b,
			out,
			plain,
			plain_start,
			end,
			ansi_spans,
			base_fg,
			size,
			bold,
			underline,
			has_bg,
			bg
		);
	}
}

fn void ai_rich_emit_inline(
	AiRichBuilder* b,
	String plain,
	List{AiRichAnsiSpan}* ansi_spans,
	usz start,
	usz end,
	RLColor base_fg,
	float size,
	AiRichFlow* flow,
	bool has_base_bg,
	RLColor base_bg,
	bool bold,
	bool underline
)
{
	if (start >= end || end > plain.len) return;
	List{AiRichRun} runs;
	runs.init(b.allocator);
	ai_rich_parse_inline(
		b,
		plain,
		ansi_spans,
		&runs,
		start,
		end,
		base_fg,
		size,
		bold,
		underline,
		has_base_bg,
		base_bg,
		0
	);
	if (runs.len() > 0) ai_rich_emit_runs(b, &runs, flow);
	runs.free();
}

fn bool ai_rich_fence_start(String line, char* fence_char, int* fence_len, String* info)
{
	String t = ai_rich_trim(line);
	if (t.len < 3) return false;
	char c = t[0];
	if (c != '`' && c != '~') return false;
	usz i = 0;
	while (i < t.len && t[i] == c) i++;
	if (i < 3) return false;
	*fence_char = c;
	*fence_len = (int)i;
	*info = ai_rich_trim(t[i:t.len - i]);
	return true;
}

fn bool ai_rich_fence_end(String line, char fence_char, int fence_len)
{
	String t = ai_rich_trim(line);
	usz i    = 0;
	while (i < t.len && t[i] == fence_char) i++;
	if ((int)i < fence_len) return false;
	while (i < t.len)
	{
		if (t[i] != ' ' && t[i] != '\t') return false;
		i++;
	}
	return true;
}

fn int ai_rich_heading_level(String line, usz* content_start)
{
	usz i = 0;
	while (i < line.len && line[i] == ' ' && i < 3) i++;
	usz h = i;
	while (i < line.len && line[i] == '#') i++;
	if (i == h || i - h > 6) return 0;
	int level = (int)(i - h);
	if (i < line.len && line[i] != ' ' && line[i] != '\t') return 0;
	while (i < line.len && (line[i] == ' ' || line[i] == '\t')) i++;
	*content_start = i;
	return level;
}

fn bool ai_rich_thematic_break(String line)
{
	char marker = 0;
	int count   = 0;
	for (usz i = 0; i < line.len; i++)
	{
		char c = line[i];
		if (c == ' ' || c == '\t' || c == '\r') continue;
		if (marker == 0)
		{
			if (c != '-' && c != '*' && c != '_') return false;
			marker = c;
		}
		else if (c != marker)
		{
			return false;
		}
		count++;
	}
	return count >= 3;
}

fn bool ai_rich_quote_line(String line, usz* content_start)
{
	usz i = 0;
	while (i < line.len && (line[i] == ' ' || line[i] == '\t')) i++;
	if (i >= line.len || line[i] != '>') return false;
	i++;
	if (i < line.len && line[i] == ' ') i++;
	*content_start = i;
	return true;
}

fn bool ai_rich_list_marker(String line, bool* ordered, int* index, usz* content_start, usz* indent_cols)
{
	usz i      = 0;
	usz indent = 0;
	while (i < line.len && (line[i] == ' ' || line[i] == '\t'))
	{
		indent += line[i] == '\t' ? 4 : 1;
		i++;
	}
	if (i >= line.len) return false;
	char c = line[i];
	if (c == '-' || c == '*' || c == '+')
	{
		usz j = i + 1;
		if (j >= line.len || (line[j] != ' ' && line[j] != '\t')) return false;
		while (j < line.len && (line[j] == ' ' || line[j] == '\t')) j++;
		*ordered = false;
		*index = 0;
		*indent_cols = indent;
		*content_start = j;
		return true;
	}
	if (c < '0' || c > '9') return false;
	usz j      = i;
	int value  = 0;
	int digits = 0;
	while (j < line.len && line[j] >= '0' && line[j] <= '9' && digits < 6)
	{
		value = value * 10 + (int)(line[j] - '0');
		j++;
		digits++;
	}
	if (digits == 0 || value <= 0 || j >= line.len) return false;
	if (line[j] != '.' && line[j] != ')') return false;
	j++;
	if (j >= line.len || (line[j] != ' ' && line[j] != '\t')) return false;
	while (j < line.len && (line[j] == ' ' || line[j] == '\t')) j++;
	*ordered = true;
	*index = value;
	*indent_cols = indent;
	*content_start = j;
	return true;
}

fn void ai_rich_trim_bounds(String s, usz* first, usz* last)
{
	usz start = 0;
	usz end   = s.len;
	while (start < end && (s[start] == ' ' || s[start] == '\t' || s[start] == '\r')) start++;
	while (end > start && (s[end - 1] == ' ' || s[end - 1] == '\t' || s[end - 1] == '\r')) end--;
	*first = start;
	*last = end;
}

fn void ai_rich_place_code_segment(AiRichBuilder* b, String text, AiRichStyle style, AiRichFlow* flow)
{
	if (text.len == 0) return;
	float col_w = style.size / b.base_size;
	usz i       = 0;
	usz seg     = 0;
	while (i < text.len)
	{
		usz next = ai_rich_utf8_next(text, i);
		if (!b.line_open)
		{
			if (!ai_rich_begin_line(b, flow.next_x, flow.has_bg, flow.bg, false, false, flow.min_height)) return;
		}
		else if (b.line_has_content && b.line_used_cols + col_w > b.max_cols + 0.001f)
		{
			if (i > seg) ai_rich_push_span(b, text[seg:i - seg], style);
			seg = i;
			if (!ai_rich_begin_line(b, flow.next_x, flow.has_bg, flow.bg, false, false, flow.min_height)) return;
		}
		b.line_used_cols += col_w;
		b.line_has_content = true;
		i = next;
	}
	if (i > seg) ai_rich_push_span(b, text[seg:i - seg], style);
}

fn void ai_rich_emit_code_block(
	AiRichBuilder* b,
	String info,
	String code_plain,
	List{AiRichCodeRange}* ranges,
	List{AiRichAnsiSpan}* ansi_spans
)
{
	if (code_plain.len == 0 || ranges.len() == 0) return;
	Theme* t     = b.t;
	usz info_end = 0;
	while (info_end < info.len && info[info_end] != ' ' && info[info_end] != '\t') info_end++;
	String lang_name           = info[0:info_end];
	language::Language lang    = language::language_for_name(lang_name);
	bool is_diff               = lang == language::Language.DIFF;
	bool use_hl                = lang != language::Language.NONE && !is_diff && code_plain.len <= 16384
		&& ranges.len() <= 200
		&& b.highlighted_blocks < 8;
	PieceTable table;
	highlight::Highlighter* hl = null;
	if (use_hl)
	{
		table.init_from_buffer(b.allocator, code_plain);
		language::LanguageSpec spec = language::LANGUAGES[(int)lang];
		if (spec.extensions.len > 0)
		{
			String sample = string::format(tmem, "snippet%s", spec.extensions[0]);
			hl = highlight::create(b.allocator, &table, sample);
			if (hl != null)
			{
				b.highlighted_blocks++;
				hl.ensure_parsed();
				hl.begin_runs();
			}
		}
	}
	List{highlight::Span} hl_runs;
	hl_runs.init(b.allocator);
	RLColor code_bg = t.panel_bg;
	float code_x    = ui::pxf(6.0f);
	float line_min  = b.base_size * AI_RICH_LINE_FACTOR;
	AiRichFlow flow = {
		.first_x = code_x,
		.next_x = code_x,
		.has_bg = true,
		.bg = code_bg,
		.quote_bar = false,
		.min_height = line_min,
	};
	for (sz li = 0; li < ranges.len() && !b.capped; li++)
	{
		AiRichCodeRange range = ranges.get(li);
		usz ls                = range.start;
		usz le                = range.end;
		if (le > code_plain.len) le = code_plain.len;
		if (ls > le) ls = le;
		String line_text = code_plain[ls:le - ls];
		RLColor line_bg  = code_bg;
		RLColor base_fg  = t.panel_text;
		bool bold_line   = false;
		if (is_diff)
		{
			if (line_text.starts_with(
				"+++ "
			) || line_text.starts_with("--- ") || line_text.starts_with("diff ") || line_text.starts_with("index "))
			{
				base_fg = t.panel_dim;
				bold_line = true;
			}
			else if (line_text.starts_with("@@"))
			{
				line_bg = theme::mix(code_bg, t.link, 0.10f);
				base_fg = t.panel_header;
				bold_line = true;
			}
			else if (line_text.len > 0 && line_text[0] == '+')
			{
				line_bg = theme::mix(code_bg, t.success, 0.16f);
				base_fg = t.success;
			}
			else if (line_text.len > 0 && line_text[0] == '-')
			{
				line_bg = theme::mix(code_bg, t.diag_error, 0.16f);
				base_fg = t.diag_error;
			}
		}
		flow.bg = line_bg;
		ai_rich_flush_line(b);
		if (!ai_rich_begin_line(b, code_x, true, line_bg, false, false, line_min)) break;
		if (hl != null && le > ls)
		{
			hl.runs_for_line(ls, le, &hl_runs);
		}
		else
		{
			hl_runs.clear();
		}
		usz pos     = ls;
		sz ansi_idx = 0;
		sz hl_idx   = 0;
		while (pos < le)
		{
			while (ansi_idx < (sz)ansi_spans.len() && ansi_spans.get(ansi_idx).end <= pos) ansi_idx++;
			ai::AiAnsiStyle ansi_style = { };
			ai::AiAnsiStyle* ansi_ptr  = null;
			usz next                   = le;
			if (ansi_idx < (sz)ansi_spans.len() && ansi_spans.get(ansi_idx).start <= pos)
			{
				AiRichAnsiSpan sp = ansi_spans.get(ansi_idx);
				ansi_style = sp.ansi;
				ansi_ptr = &ansi_style;
				if (sp.end < next) next = sp.end;
			}
			highlight::SyntaxRole role = highlight::SyntaxRole.TEXT;
			bool has_role              = false;
			if (hl != null && !is_diff)
			{
				while (hl_idx < (sz)hl_runs.len() && (usz)hl_runs.get(hl_idx).end <= pos) hl_idx++;
				if (hl_idx < (sz)hl_runs.len())
				{
					highlight::Span hs = hl_runs.get(hl_idx);
					if ((usz)hs.start <= pos && (usz)hs.end > pos)
					{
						role = hs.role;
						has_role = true;
						if ((usz)hs.end < next) next = (usz)hs.end;
					}
				}
			}
			if (next <= pos) next = pos + 1;
			if (next > le) next = le;
			RLColor seg_fg = base_fg;
			if (has_role && role != highlight::SyntaxRole.TEXT && role != highlight::SyntaxRole.NONE)
			{
				seg_fg = highlight::role_color(role);
			}
			AiRichStyle style = ai_rich_make_style(t, seg_fg, b.base_size, bold_line, false, ansi_ptr, true, line_bg);
			ai_rich_place_code_segment(b, code_plain[pos:next - pos], style, &flow);
			pos = next;
		}
		ai_rich_flush_line(b);
	}
	hl_runs.free();
	if (hl != null) highlight::destroy(hl, b.allocator);
	if (use_hl) table.destroy();
}

fn void ai_rich_build_text(AiRichBuilder* b, String raw_text, RLColor body_fg, float base_size)
{
	if (raw_text.len == 0) return;
	Theme* t             = b.t;
	ai::AiAnsiStyle ansi = { };
	bool last_blank      = false;
	usz pos              = 0;
	while (pos < raw_text.len && !b.capped)
	{
		usz e = pos;
		while (e < raw_text.len && raw_text[e] != '\n') e++;
		String raw_line = raw_text[pos:e - pos];
		usz next_pos    = e < raw_text.len ? e + 1 : e;
		usz plain_start = pos;
		pos = next_pos;
		(void)plain_start;
		List{AiRichAnsiSpan} line_spans;
		String plain    = ai_rich_prepare_line(b, raw_line, &ansi, &line_spans);
		char fence_char = 0;
		int fence_len   = 0;
		String info     = "";
		if (ai_rich_fence_start(plain, &fence_char, &fence_len, &info))
		{
			line_spans.free();
			DString full;
			full.init(b.allocator, 256);
			List{AiRichCodeRange} ranges;
			ranges.init(b.allocator);
			List{AiRichAnsiSpan} code_spans;
			code_spans.init(b.allocator);
			bool closed = false;
			while (pos < raw_text.len)
			{
				usz ce = pos;
				while (ce < raw_text.len && raw_text[ce] != '\n') ce++;
				String craw = raw_text[pos:ce - pos];
				usz cnext   = ce < raw_text.len ? ce + 1 : ce;
				pos = cnext;
				DString line_buf;
				line_buf.init(b.allocator, (sz)craw.len + 8);
				List{AiRichAnsiSpan} tmp_spans;
				tmp_spans.init(b.allocator);
				ai_rich_append_plain_line(&line_buf, &tmp_spans, craw, &ansi);
				String cplain = line_buf.str_view();
				if (ai_rich_fence_end(cplain, fence_char, fence_len))
				{
					line_buf.free();
					tmp_spans.free();
					closed = true;
					break;
				}
				usz base = (usz)full.len();
				full.append_string(cplain);
				for (sz si = 0; si < tmp_spans.len(); si++)
				{
					AiRichAnsiSpan sp = tmp_spans.get(si);
					code_spans.push(
						{
							.start = base + sp.start,
							.end = base + sp.end,
							.ansi = sp.ansi,
						}
					);
				}
				usz end_off = (usz)full.len();
				ranges.push({ .start = base, .end = end_off });
				full.append_char('\n');
				line_buf.free();
				tmp_spans.free();
			}
			String code_plain = "";
			if (full.len() > 0)
			{
				String owned = full.str_view().copy(b.allocator);
				code_plain = ai_rich_own(b, owned);
			}
			full.free();
			if (code_plain.len > 0)
			{
				ai_rich_emit_code_block(b, info, code_plain, &ranges, &code_spans);
			}
			ranges.free();
			code_spans.free();
			if (!closed) break;
			last_blank = false;
			continue;
		}
		String trimmed = ai_rich_trim(plain);
		if (trimmed.len == 0)
		{
			line_spans.free();
			if (!last_blank)
			{
				ai_rich_flush_line(b);
				ai_rich_add_spacer(b, b.base_size * 0.5f);
			}
			last_blank = true;
			continue;
		}
		last_blank = false;
		usz content_start = 0;
		int heading       = ai_rich_heading_level(plain, &content_start);
		if (heading > 0)
		{
			float hsize = base_size * AI_RICH_HEADING_SCALE[heading - 1];
			AiRichFlow flow = {
				.first_x = 0.0f,
				.next_x = 0.0f,
				.has_bg = false,
				.bg = t.panel_bg_alt,
				.quote_bar = false,
				.min_height = 0.0f,
			};
			ai_rich_emit_inline(
				b,
				plain,
				&line_spans,
				content_start,
				plain.len,
				t.syn_keyword,
				hsize,
				&flow,
				false,
				t.panel_bg_alt,
				true,
				false
			);
			line_spans.free();
			continue;
		}
		if (ai_rich_thematic_break(plain))
		{
			line_spans.free();
			ai_rich_add_rule(b);
			continue;
		}
		if (ai_rich_quote_line(plain, &content_start))
		{
			float indent = ui::pxf(2.0f) + ui::pxf(8.0f);
			AiRichFlow flow = {
				.first_x = indent,
				.next_x = indent,
				.has_bg = false,
				.bg = t.panel_bg_alt,
				.quote_bar = true,
				.min_height = 0.0f,
			};
			ai_rich_emit_inline(
				b,
				plain,
				&line_spans,
				content_start,
				plain.len,
				t.panel_dim,
				base_size,
				&flow,
				false,
				t.panel_bg_alt,
				false,
				false
			);
			line_spans.free();
			continue;
		}
		bool ordered    = false;
		int list_index  = 0;
		usz list_indent = 0;
		if (ai_rich_list_marker(plain, &ordered, &list_index, &content_start, &list_indent))
		{
			if (list_indent > 24) list_indent = 24;
			float indent_px = (float)list_indent * b.base_char_w;
			String prefix   = ordered ? string::format(tmem, "%d. ", list_index) : "";
			usz prefix_cols = ordered ? ai_rich_columns(prefix) : 2;
			float text_x    = indent_px + (float)prefix_cols * b.base_char_w;
			AiRichFlow flow = {
				.first_x = ordered ? indent_px : text_x,
				.next_x = text_x,
				.has_bg = false,
				.bg = t.panel_bg_alt,
				.quote_bar = false,
				.min_height = 0.0f,
			};
			List{AiRichRun} runs;
			runs.init(b.allocator);
			AiRichStyle marker_style = ai_rich_make_style(
				t,
				t.panel_header,
				base_size,
				false,
				false,
				null,
				false,
				t.panel_bg_alt
			);
			if (ordered) runs.push({ .text = prefix, .style = marker_style });
			ai_rich_parse_inline(
				b,
				plain,
				&line_spans,
				&runs,
				content_start,
				plain.len,
				body_fg,
				base_size,
				false,
				false,
				false,
				t.panel_bg_alt,
				0
			);
			sz first_line = b.lines.len();
			ai_rich_emit_runs(b, &runs, &flow);
			if (!ordered) ai_rich_mark_bullet(b, first_line, indent_px + b.base_char_w * 0.35f, marker_style.fg);
			runs.free();
			line_spans.free();
			continue;
		}
		usz tstart = 0;
		usz tend   = 0;
		ai_rich_trim_bounds(plain, &tstart, &tend);
		if (tstart < tend)
		{
			AiRichFlow flow = {
				.first_x = 0.0f,
				.next_x = 0.0f,
				.has_bg = false,
				.bg = t.panel_bg_alt,
				.quote_bar = false,
				.min_height = 0.0f,
			};
			ai_rich_emit_inline(
				b,
				plain,
				&line_spans,
				tstart,
				tend,
				body_fg,
				base_size,
				&flow,
				false,
				t.panel_bg_alt,
				false,
				false
			);
		}
		line_spans.free();
	}
}

fn void ai_rich_build_entry(AiRichBuilder* b, ai::AiPanelEntry* entry)
{
	Theme* t         = b.t;
	RLColor body_fg  = t.panel_text;
	RLColor label_fg = t.panel_dim;
	String label     = "";
	bool has_label   = true;
	float base_size  = (float)ui::tpx(13);
	if (entry.kind == ai::AiPanelEntryKind.USER)
	{
		label = "You";
		label_fg = t.accent_text;
		body_fg = t.panel_text;
	}
	else if (entry.kind == ai::AiPanelEntryKind.ASSISTANT)
	{
		label = entry.streaming ? "AI (streaming)" : "AI";
		label_fg = t.panel_header;
	}
	else if (entry.kind == ai::AiPanelEntryKind.THOUGHT)
	{
		label = "Thinking";
		label_fg = t.panel_dim;
		body_fg = t.panel_dim;
	}
	else if (entry.kind == ai::AiPanelEntryKind.TOOL)
	{
		String title = entry.tool_title.len > 0 ? entry.tool_title : "Tool";
		label = entry.tool_status.len > 0
			? string::format(tmem, "Tool: %s [%s]", title, entry.tool_status)
			: string::format(tmem, "Tool: %s", title);
		label_fg = t.panel_header;
	}
	else if (entry.kind == ai::AiPanelEntryKind.PLAN)
	{
		label = "Plan";
		label_fg = t.panel_header;
	}
	else if (entry.kind == ai::AiPanelEntryKind.ERROR)
	{
		label = "Error";
		label_fg = t.diag_error;
		body_fg = t.diag_error;
	}
	else
	{
		has_label = false;
		body_fg = t.panel_dim;
	}
	if (has_label)
	{
		String safe = ai_panel_sanitize_line(tmem, label);
		AiRichStyle label_style = ai_rich_make_style(
			t,
			label_fg,
			(float)ui::tpx(11),
			false,
			false,
			null,
			false,
			t.panel_bg_alt
		);
		ai_rich_emit_single_run(b, safe, label_style, 0.0f, 0.0f, false, t.panel_bg_alt, false, 0.0f);
	}
	if (entry.kind == ai::AiPanelEntryKind.TOOL)
	{
		if (entry.path.len > 0)
		{
			String path_line = ai_panel_sanitize_line(tmem, string::format(tmem, "path: %s", entry.path));
			AiRichStyle small = ai_rich_make_style(
				t,
				t.panel_dim,
				(float)ui::tpx(11),
				false,
				false,
				null,
				false,
				t.panel_bg_alt
			);
			ai_rich_emit_single_run(b, path_line, small, 0.0f, 0.0f, false, t.panel_bg_alt, false, 0.0f);
		}
		if (entry.command.len > 0)
		{
			String command_line = ai_panel_sanitize_line(tmem, string::format(tmem, "$ %s", entry.command));
			AiRichStyle cmd = ai_rich_make_style(
				t,
				t.panel_dim,
				(float)ui::tpx(12),
				false,
				false,
				null,
				false,
				t.panel_bg_alt
			);
			ai_rich_emit_single_run(b, command_line, cmd, 0.0f, 0.0f, false, t.panel_bg_alt, false, 0.0f);
		}
	}
	if (entry.text.len > 0)
	{
		ai_rich_build_text(b, entry.text, body_fg, base_size);
	}
	if (entry.kind == ai::AiPanelEntryKind.TOOL && entry.has_diff)
	{
		String diff_label = ai_panel_sanitize_line(tmem, string::format(tmem, "diff: %s", entry.diff_path));
		AiRichStyle small = ai_rich_make_style(
			t,
			t.panel_dim,
			(float)ui::tpx(11),
			false,
			false,
			null,
			false,
			t.panel_bg_alt
		);
		ai_rich_emit_single_run(b, diff_label, small, 0.0f, 0.0f, false, t.panel_bg_alt, false, 0.0f);
		List{ai::AiDiffLine} diff_lines;
		diff_lines.init(tmem);
		ai::ai_diff_compute(tmem, entry.diff_old, entry.diff_new, &diff_lines);
		RLColor code_bg = t.panel_bg;
		for (sz d = 0; d < diff_lines.len() && d < 120 && !b.capped; d++)
		{
			ai::AiDiffLine dl = diff_lines.get(d);
			String prefix     = dl.kind == ai::AiDiffLineKind.ADD
				? "+ "
				: (dl.kind == ai::AiDiffLineKind.REMOVE ? "- " : "  ");
			RLColor line_bg   = code_bg;
			RLColor fg        = t.panel_dim;
			if (dl.kind == ai::AiDiffLineKind.ADD)
			{
				line_bg = theme::mix(code_bg, t.success, 0.16f);
				fg = t.success;
			}
			else if (dl.kind == ai::AiDiffLineKind.REMOVE)
			{
				line_bg = theme::mix(code_bg, t.diag_error, 0.16f);
				fg = t.diag_error;
			}
			String text       = string::format(tmem, "%s%s", prefix, dl.text);
			AiRichStyle style = ai_rich_make_style(t, fg, (float)ui::tpx(12), false, false, null, true, line_bg);
			AiRichFlow flow = {
				.first_x = ui::pxf(6.0f),
				.next_x = ui::pxf(6.0f),
				.has_bg = true,
				.bg = line_bg,
				.quote_bar = false,
				.min_height = 0.0f,
			};
			ai_rich_flow_start_line(b, &flow, true);
			ai_rich_place_code_segment(b, text, style, &flow);
			ai_rich_flush_line(b);
		}
		for (sz d = 0; d < diff_lines.len(); d++) diff_lines.get_ref(d).text.free(tmem);
		diff_lines.free();
	}
	ai_rich_add_spacer(b, b.base_size * 0.55f);
}

fn void ai_panel_build_rich_transcript(AiRichBuilder* b, App* app, ai::AiPanelSession* session)
{
	(void)app;
	if (!session) return;
	for (sz e = 0; e < session.entries.len() && !b.capped; e++)
	{
		ai::AiPanelEntry* entry = session.entries.get_ref(e);
		ai_rich_build_entry(b, entry);
	}
	if (b.capped && (b.line_open || b.lines.len() > 0))
	{
		AiRichStyle style = ai_rich_make_style(
			b.t,
			b.t.panel_dim,
			(float)ui::tpx(11),
			false,
			false,
			null,
			false,
			b.t.panel_bg_alt
		);
		ai_rich_emit_single_run(
			b,
			"... transcript truncated ...",
			style,
			0.0f,
			0.0f,
			false,
			b.t.panel_bg_alt,
			false,
			0.0f
		);
	}
}

fn void ai_panel_display_lines_free(List{AiDisplayLine}* lines, Allocator allocator)
{
	for (sz i = 0; i < lines.len(); i++)
	{
		String text = lines.get(i).text;
		if (text.len > 0) text.free(allocator);
	}
	lines.clear();
	lines.free();
}

fn void ai_panel_append_wrapped(
	Allocator allocator,
	List{AiDisplayLine}* lines,
	String text,
	RLColor color,
	float size,
	int cols
)
{
	List{AiLineSpan} spans;
	spans.init(allocator);
	ai_wrap_spans(allocator, text, cols, &spans);
	for (sz i = 0; i < spans.len(); i++)
	{
		if (lines.len() >= (sz)AI_PANEL_TRANSCRIPT_MAX_LINES) break;
		AiLineSpan span = spans.get(i);
		String slice    = text[span.start:span.len];
		String safe     = ai_panel_sanitize_line(allocator, slice);
		lines.push({ .text = safe, .color = color, .size = size });
	}
	spans.free();
}

fn void ai_panel_draw_body_surface(Rect body)
{
	if (body.width <= 0.0f || body.height <= 0.0f) return;
	Theme* t = theme::current();
	ui::rounded_rect(body, ui::row_radius(), t.panel_bg_alt);
	ui::rounded_rect_lines(body, ui::row_radius(), 1.0f, t.separator);
}

fn void ai_panel_draw_empty_state(
	RLFont font,
	Rect area,
	String title,
	String hint,
	RLColor title_color,
	RLColor hint_color
)
{
	if (area.width <= ui::pxf(12.0f) || area.height <= 0.0f) return;
	float pad        = ui::pxf(8.0f);
	float width      = math::max(1.0f, area.width - pad * 2.0f);
	float title_size = (float)ui::tpx(14);
	float hint_size  = (float)ui::tpx(11);
	float line_h     = (float)ui::tpx(14);
	float gap        = ui::pxf(4.0f);
	List{AiLineSpan} spans;
	spans.init(tmem);
	int hint_lines = 0;
	if (hint.len > 0)
	{
		float char_w = ai_panel_char_width(font, hint_size);
		int cols     = ai_panel_cols_for(width, char_w);
		ai_wrap_spans(tmem, hint, cols, &spans);
		float available = area.height - title_size - gap;
		int max_lines   = available > 0.0f ? (int)(available / line_h) : 0;
		if (max_lines < 0) max_lines = 0;
		if (max_lines > 6) max_lines = 6;
		hint_lines = (int)spans.len();
		if (hint_lines > max_lines) hint_lines = max_lines;
	}
	float total_h = title_size + (hint_lines > 0 ? gap + (float)hint_lines * line_h : 0.0f);
	float y       = area.y + math::max(0.0f, (area.height - total_h) * 0.5f);
	@pool()
	{
		String shown_title = ui::elide_text(font, title, title_size, width);
		if (shown_title.len > 0)
		{
			float title_w = ui::measure_text(font, shown_title, title_size);
			ui::text_draw(font, shown_title, area.x + (area.width - title_w) * 0.5f, y, title_size, title_color);
		}
	};
	y += title_size + gap;
	for (int i = 0; i < hint_lines; i++)
	{
		AiLineSpan span = spans.get((sz)i);
		String slice    = hint[span.start:span.len];
		String safe     = ai_panel_sanitize_line(tmem, slice);
		@pool()
		{
			String shown = ui::elide_text(font, safe, hint_size, width);
			if (shown.len > 0)
			{
				float line_w = ui::measure_text(font, shown, hint_size);
				ui::text_draw(font, shown, area.x + (area.width - line_w) * 0.5f, y, hint_size, hint_color);
			}
		};
		y += line_h;
	}
	spans.free();
}

fn void ai_panel_draw_disabled_hint(App* app, AiPanelLayout* layout, RLFont font)
{
	Theme* t = theme::current();
	ai_panel_draw_empty_state(
		font,
		layout.body,
		"AI is disabled",
		"Enable AI in Settings > Integrations > AI. OpenCode is used automatically when installed.",
		t.panel_dim,
		t.panel_disabled
	);
	(void)app;
}

fn void ai_panel_draw_setup_hint(App* app, AiPanelLayout* layout, RLFont font, ai::AiRuntimeConfig* cfg)
{
	Theme* t    = theme::current();
	String hint = "Choose an ACP agent or configure a built-in model in Settings > Integrations > AI.";
	if (cfg != null)
	{
		if (cfg.has_agent)
		{
			String name = cfg.agent_display_name.len > 0 ? cfg.agent_display_name : cfg.agent_id;
			if (cfg.agent_available())
			{
				hint = string::format(tmem, "%s is ready. Start a thread below.", name);
			}
			else if (cfg.agent_command.len > 0)
			{
				hint = string::format(
					tmem,
					"%s was not found (%s). Install it or set the ACP agent command in Settings > Integrations > AI.",
					name,
					cfg.agent_command
				);
			}
			else
			{
				hint = string::format(tmem, "Set an ACP agent command for %s in Settings > Integrations > AI.", name);
			}
		}
		else if (cfg.has_provider && cfg.has_model)
		{
			hint = "Built-in model configured. Start a thread below.";
		}
	}
	ai_panel_draw_empty_state(font, layout.body, "Start a conversation", hint, t.panel_dim, t.panel_disabled);
	(void)app;
}

fn void ai_panel_draw_transcript(App* app, AiPanelLayout* layout, RLFont font, ai::AiPanelSession* session)
{
	Theme* t        = theme::current();
	Rect body       = layout.body;
	Rect inner      = ai_inset_rect(body, ui::pxf(5.0f), ui::pxf(4.0f), ui::pxf(8.0f), ui::pxf(4.0f));
	float base_size = (float)ui::tpx(13);
	float char_w    = ai_panel_char_width(font, base_size);
	AiRichBuilder builder;
	ai_rich_init(&builder, tmem, t, inner.width, base_size, char_w);
	if (session != null)
	{
		ai_panel_build_rich_transcript(&builder, app, session);
	}
	if (builder.lines.len() == 0)
	{
		if (app.ai && app.ai.enabled() && session == null)
		{
			ai_panel_draw_setup_hint(app, layout, font, app.ai.runtime_config());
		}
		else if (app.ai && app.ai.enabled() && session != null)
		{
			String title = "No messages yet";
			String hint  = "Type a prompt below or use a quick action.";
			if (session.mode == ai::AiPanelMode.AGENT)
			{
				String agent = session.agent_name.len > 0 ? session.agent_name : session.agent_id;
				if (agent.len == 0) agent = "Agent";
				if ((session.awaiting_acp_init || session.awaiting_session) && session.remote_session_id.len == 0)
				{
					title = string::format(tmem, "Starting %s", agent);
					hint = "Loading session and model options.";
				}
				else if (session.remote_session_id.len == 0)
				{
					title = agent;
					hint = "Waiting for the ACP session. A prompt will start it if it is not running yet.";
				}
				else
				{
					title = string::format(tmem, "%s ready", agent);
					hint = "Send a prompt below. Use the selectors above for model, mode, and effort.";
				}
			}
			else
			{
				String provider = session.provider_name.len > 0 ? session.provider_name : session.provider_id;
				if (provider.len == 0) provider = "Built-in model";
				title = provider;
				hint = "Send a prompt below. Built-in models are configured separately from ACP agents in Settings.";
			}
			ai_panel_draw_empty_state(font, body, title, hint, t.panel_dim, t.panel_disabled);
		}
		ai_rich_free(&builder);
		return;
	}
	float total_h = 0.0f;
	for (sz i = 0; i < builder.lines.len(); i++)
	{
		total_h += builder.lines.get(i).height;
	}
	float view_h       = inner.height;
	float max_scroll   = math::max(0.0f, total_h - view_h);
	ai::AiPanel* panel = app.ai_panel;
	if (panel.transcript_pinned) panel.transcript_scroll = max_scroll;
	if (panel.transcript_scroll < 0.0f) panel.transcript_scroll = 0.0f;
	if (panel.transcript_scroll > max_scroll) panel.transcript_scroll = max_scroll;
	rl::begin_scissor_mode((int)inner.x, (int)inner.y, (int)inner.width, (int)inner.height);
	float y = inner.y - panel.transcript_scroll;
	for (sz i = 0; i < builder.lines.len(); i++)
	{
		AiRichLine line = builder.lines.get(i);
		if (y + line.height <= inner.y)
		{
			y += line.height;
			continue;
		}
		if (y >= inner.y + inner.height) break;
		if (line.rule)
		{
			rl::draw_rectangle_rec(
				{
					.x = inner.x,
					.y = y + line.height * 0.5f,
					.width = inner.width,
					.height = 1.0f,
				},
				t.panel_border
			);
			y += line.height;
			continue;
		}
		if (line.has_bg)
		{
			rl::draw_rectangle_rec({ .x = inner.x, .y = y, .width = inner.width, .height = line.height }, line.bg);
		}
		if (line.quote_bar)
		{
			float bar_h = math::max(0.0f, line.height - ui::pxf(2.0f));
			rl::draw_rectangle_rec(
				{
					.x = inner.x + ui::pxf(2.0f),
					.y = y + ui::pxf(1.0f),
					.width = ui::pxf(2.0f),
					.height = bar_h,
				},
				t.panel_border
			);
		}
		if (line.bullet)
		{
			float dot = builder.base_char_w * 0.45f;
			rl::draw_rectangle_rec(
				{
					.x = inner.x + line.bullet_x,
					.y = y + (line.height - dot) * 0.5f,
					.width = dot,
					.height = dot,
				},
				line.bullet_color
			);
		}
		float cx = inner.x + line.x_offset;
		for (usz si = 0; si < line.span_count; si++)
		{
			usz index = line.first_span + si;
			if (index >= (usz)builder.spans.len()) break;
			AiRichSpan sp   = builder.spans.get((sz)index);
			float char_w_sp = builder.base_char_w * sp.size / builder.base_size;
			float span_w    = (float)ai_rich_columns(sp.text) * char_w_sp;
			if (sp.has_bg)
			{
				rl::draw_rectangle_rec(
					{
						.x = cx - ui::pxf(1.0f),
						.y = y + ui::pxf(1.0f),
						.width = span_w + ui::pxf(2.0f),
						.height = math::max(0.0f, line.height - ui::pxf(2.0f)),
					},
					sp.bg
				);
			}
			float pad_y = (line.height - sp.size) * 0.5f;
			if (pad_y < 0.0f) pad_y = 0.0f;
			float ty = y + pad_y;
			ui::text_draw(font, sp.text, cx, ty, sp.size, sp.fg);
			if (sp.bold) ui::text_draw(font, sp.text, cx + ui::pxf(1.0f), ty, sp.size, sp.fg);
			if (sp.underline)
			{
				rl::draw_rectangle_rec(
					{
						.x = cx,
						.y = ty + sp.size + ui::pxf(1.0f),
						.width = span_w,
						.height = ui::pxf(1.0f),
					},
					sp.fg
				);
			}
			cx += span_w;
		}
		y += line.height;
	}
	rl::end_scissor_mode();
	Rect track = {
		.x = body.x + body.width - ui::pxf(6.0f),
		.y = inner.y,
		.width = ui::pxf(3.0f),
		.height = inner.height,
	};
	ui::draw_scrollbar(track, total_h, view_h, panel.transcript_scroll, false, t.panel_dim, t.panel_text, t.panel_text);
	ai_rich_free(&builder);
}

fn void ai_panel_draw_permission(App* app, AiPanelLayout* layout, RLFont font)
{
	ai::AiPanel* panel = app.ai_panel;
	if (panel.permissions.len() == 0 || layout.permission.height <= 0.0f) return;
	int index = panel.selected_permission_index();
	if (index < 0 || index >= (int)panel.permissions.len()) return;
	ai::AiPendingPermission pending   = panel.permissions.get((sz)index);
	ai::AcpPermissionRequest* request = pending.request;
	if (!request) return;
	Theme* t             = theme::current();
	Rect card            = layout.permission;
	ui::PanelStyle style = ui::panel_style();
	style.fill = t.panel_bg_alt;
	style.shadow_enabled = true;
	ui::panel_draw(card, style);
	float pad           = ui::pxf(7.0f);
	float y             = card.y + ui::pxf(5.0f);
	float size          = (float)ui::tpx(12);
	float small         = (float)ui::tpx(11);
	RLColor title_color = theme::ensure_contrast(t.diag_warning, card.y > 0.0f ? t.panel_bg_alt : t.panel_bg, 4.5f);
	String raw_title    = request.title.len > 0
		? request.title
		: (request.tool_name.len > 0 ? request.tool_name : "Permission request");
	String title        = ai_panel_sanitize_line(tmem, raw_title);
	String heading = string::format(
		tmem,
		"Permission required (%d pending)  Ctrl+1 allow once  Ctrl+2 session  Ctrl+3 deny",
		(long)panel.permissions.len()
	);
	ui::text_draw_elided(font, heading, card.x + pad, y, small, card.width - pad * 2.0f, title_color);
	y += ui::pxf(16.0f);
	ui::text_draw_elided(font, title, card.x + pad, y, size, card.width - pad * 2.0f, t.panel_text);
	y += ui::pxf(16.0f);
	String meta = "";
	if (request.kind.len > 0)
	{
		String kind = ai_panel_sanitize_line(tmem, request.kind);
		meta = string::format(tmem, "kind: %s", kind);
	}
	if (request.path.len > 0)
	{
		String path = ai_panel_sanitize_line(tmem, request.path);
		String p    = string::format(tmem, "  path: %s", path);
		meta = string::format(tmem, "%s%s", meta, p);
	}
	ui::text_draw_elided(font, meta, card.x + pad, y, small, card.width - pad * 2.0f, t.panel_dim);
	y += ui::pxf(14.0f);
	if (request.command.len > 0)
	{
		String command = ai_panel_sanitize_line(tmem, request.command);
		String line    = string::format(tmem, "$ %s", command);
		ui::text_draw_elided(font, line, card.x + pad, y, small, card.width - pad * 2.0f, t.panel_text);
		y += ui::pxf(14.0f);
	}
	if (request.has_diff)
	{
		String diff_path    = request.diff_path.len > 0 ? ai_panel_sanitize_line(tmem, request.diff_path) : "";
		String diff_heading = diff_path.len > 0 ? string::format(tmem, "diff: %s", diff_path) : "diff preview";
		ui::text_draw_elided(font, diff_heading, card.x + pad, y, small, card.width - pad * 2.0f, t.panel_dim);
		y += ui::pxf(13.0f);
		String old_preview = ai_panel_sanitize_line(tmem, request.diff_old_text);
		if (old_preview.len > 160)
		{
			usz cut = 160;
			while (cut > 0 && (((int)old_preview[cut] & 0xC0) == 0x80)) cut--;
			old_preview = old_preview[0:cut];
		}
		String new_preview = ai_panel_sanitize_line(tmem, request.diff_new_text);
		if (new_preview.len > 160)
		{
			usz cut = 160;
			while (cut > 0 && (((int)new_preview[cut] & 0xC0) == 0x80)) cut--;
			new_preview = new_preview[0:cut];
		}
		String old_line = string::format(tmem, "- %s", old_preview);
		String new_line = string::format(tmem, "+ %s", new_preview);
		ui::text_draw_elided(font, old_line, card.x + pad, y, small, card.width - pad * 2.0f, t.diag_error);
		y += ui::pxf(12.0f);
		ui::text_draw_elided(font, new_line, card.x + pad, y, small, card.width - pad * 2.0f, t.success);
	}
	String offered = "Offered:";
	for (sz i = 0; i < request.options.len() && i < 6; i++)
	{
		String raw_name = request.options.get(i).name.len > 0
			? request.options.get(i).name
			: request.options.get(i).option_id;
		String name     = ai_panel_sanitize_line(tmem, raw_name);
		offered = string::format(tmem, "%s %s", offered, name);
	}
	float opt_y = card.y + card.height - ui::pxf(50.0f);
	ui::text_draw_elided(font, offered, card.x + pad, opt_y, small, card.width - pad * 2.0f, t.panel_dim);
	bool compact    = layout.perm_allow_once.width < ui::pxf(100.0f);
	float perm_size = (float)ui::tpx(compact ? 10 : 11);
	ai_draw_button(font, layout.perm_allow_once, compact ? "Once" : "Allow once", true, false, perm_size);
	ai_draw_button(font, layout.perm_allow_session, compact ? "Session" : "Allow session", true, false, perm_size);
	ai_draw_button(font, layout.perm_deny, "Deny", true, false, perm_size);
}

fn void ai_panel_append_diff_lines(
	App* app,
	ai::AiProposalFile* file,
	RLFont font,
	float text_size,
	float width,
	List{AiDisplayLine}* lines
)
{
	Theme* t     = theme::current();
	float char_w = ai_panel_char_width(font, text_size);
	int cols     = ai_panel_cols_for(width, char_w);
	for (sz i = 0; i < file.lines.len() && lines.len() < (sz)AI_PANEL_TRANSCRIPT_MAX_LINES; i++)
	{
		ai::AiDiffLine line = file.lines.get(i);
		String marker       = line.kind == ai::AiDiffLineKind.ADD
			? "+"
			: (line.kind == ai::AiDiffLineKind.REMOVE ? "-" : " ");
		RLColor color       = line.kind == ai::AiDiffLineKind.ADD
			? t.success
			: (line.kind == ai::AiDiffLineKind.REMOVE ? t.diag_error : t.panel_dim);
		String safe_line    = ai_panel_sanitize_line(tmem, line.text);
		String full         = string::format(tmem, "%s %s", marker, safe_line);
		List{AiLineSpan} spans;
		spans.init(tmem);
		ai_wrap_spans(tmem, full, cols > 1 ? cols - 1 : 1, &spans);
		for (sz s = 0; s < spans.len() && lines.len() < (sz)AI_PANEL_TRANSCRIPT_MAX_LINES; s++)
		{
			AiLineSpan span = spans.get(s);
			String text     = ai_panel_sanitize_line(tmem, full[span.start:span.len]);
			lines.push({ .text = text, .color = color, .size = text_size });
		}
		spans.free();
	}
	(void)app;
}

fn void ai_panel_draw_diff(App* app, AiPanelLayout* layout, RLFont font)
{
	ai::AiPanel* panel       = app.ai_panel;
	ai::AiProposal* proposal = panel.active_proposal();
	Theme* t                 = theme::current();
	Rect diff                = layout.diff;
	if (!proposal)
	{
		ai_panel_draw_empty_state(font, diff, "No diff preview", "", t.panel_dim, t.panel_disabled);
		return;
	}
	if (panel.selected_file < 0 || panel.selected_file >= (int)proposal.files.len()) panel.selected_file = 0;
	float pad        = ui::pxf(5.0f);
	float title_size = (float)ui::tpx(12);
	float small      = (float)ui::tpx(11);
	String raw_title = proposal.title.len > 0 ? proposal.title : "Proposed changes";
	String title     = ai_panel_sanitize_line(tmem, raw_title);
	String status    = "PENDING";
	if (proposal.status == ai::AiProposalStatus.APPLIED)
	{
		status = "APPLIED";
	}
	else if (proposal.status == ai::AiProposalStatus.REJECTED)
	{
		status = "REJECTED";
	}
	else if (proposal.status == ai::AiProposalStatus.UNDONE)
	{
		status = "UNDONE";
	}
	String heading        = string::format(tmem, "%s  [%s]", title, status);
	RLColor heading_color = proposal.status == ai::AiProposalStatus.APPLIED
		? t.success
		: (proposal.status == ai::AiProposalStatus.REJECTED ? t.diag_error : t.panel_header);
	ui::text_draw_elided(
		font,
		heading,
		diff.x + pad + ui::pxf(2.0f),
		diff.y + ui::pxf(4.0f),
		title_size,
		diff.width - pad * 2.0f,
		heading_color
	);
	int file_count = (int)proposal.files.len();
	for (int f = 0; f < file_count; f++)
	{
		Rect tab = ai_panel_diff_file_rect(diff, f, file_count);
		if (tab.x + tab.width > diff.x + diff.width) break;
		String tab_path = ai_panel_sanitize_line(tmem, proposal.files.get((sz)f).path);
		ai_draw_chip_button(font, tab, tab_path, f == panel.selected_file, true);
	}
	if (proposal.files.len() == 0) return;
	ai::AiProposalFile* file = proposal.files.get_ref((sz)panel.selected_file);
	Rect lines_rect = {
		.x = diff.x + ui::pxf(4.0f),
		.y = diff.y + ui::pxf(55.0f),
		.width = diff.width - ui::pxf(16.0f),
		.height = diff.height - ui::pxf(61.0f),
	};
	if (lines_rect.height <= 0.0f) return;
	String file_path = ai_panel_sanitize_line(tmem, file.path);
	ui::text_draw_elided(
		font,
		file_path,
		diff.x + pad + ui::pxf(2.0f),
		diff.y + ui::pxf(40.0f),
		small,
		diff.width - pad * 2.0f,
		t.panel_dim
	);
	List{AiDisplayLine} lines;
	lines.init(tmem);
	ai_panel_append_diff_lines(app, file, font, (float)ui::tpx(12), lines_rect.width, &lines);
	float line_h     = (float)ui::tpx(14);
	float total_h    = (float)lines.len() * line_h;
	float max_scroll = math::max(0.0f, total_h - lines_rect.height);
	if (panel.transcript_scroll < 0.0f) panel.transcript_scroll = 0.0f;
	if (panel.transcript_scroll > max_scroll) panel.transcript_scroll = max_scroll;
	rl::begin_scissor_mode((int)lines_rect.x, (int)lines_rect.y, (int)lines_rect.width, (int)lines_rect.height);
	float y = lines_rect.y - panel.transcript_scroll;
	for (int i = 0; i < (int)lines.len(); i++)
	{
		if (y >= lines_rect.y + lines_rect.height) break;
		if (y + line_h <= lines_rect.y)
		{
			y += line_h;
			continue;
		}
		AiDisplayLine line = lines.get((sz)i);
		if (y + line_h >= lines_rect.y) ui::text_draw(font, line.text, lines_rect.x, y, line.size, line.color);
		y += line_h;
	}
	rl::end_scissor_mode();
	Rect track = {
		.x = diff.x + diff.width - ui::pxf(6.0f),
		.y = lines_rect.y,
		.width = ui::pxf(3.0f),
		.height = lines_rect.height,
	};
	ui::draw_scrollbar(
		track,
		total_h,
		lines_rect.height,
		panel.transcript_scroll,
		false,
		t.panel_dim,
		t.panel_text,
		t.panel_text
	);
	ai_panel_display_lines_free(&lines, tmem);
	ai_draw_button(font, layout.diff_apply, "Apply", proposal.status == ai::AiProposalStatus.PENDING, false, small);
	ai_draw_button(font, layout.diff_reject, "Reject", proposal.status == ai::AiProposalStatus.PENDING, false, small);
	ai_draw_button(font, layout.diff_undo, "Undo", proposal.status == ai::AiProposalStatus.APPLIED, false, small);
	ai_draw_button(font, layout.diff_close, "Close", true, false, small);
}

fn void ai_prompt_wrap(Rect input, RLFont font, String text, List{AiLineSpan}* spans)
{
	float pad_x  = ui::pxf(5.0f);
	float size   = (float)ui::tpx(13);
	float char_w = ai_panel_char_width(font, size);
	int cols     = ai_panel_cols_for(input.width - pad_x * 2.0f, char_w);
	ai_wrap_spans(tmem, text, cols, spans);
}

fn int ai_prompt_line_for_offset(List{AiLineSpan}* spans, usz offset)
{
	for (sz i = 0; i < spans.len(); i++)
	{
		AiLineSpan span = spans.get(i);
		if (offset >= span.start && offset <= span.start + span.len) return (int)i;
	}
	return (int)spans.len() - 1;
}

fn usz ai_panel_prompt_offset_at(App* app, AiPanelLayout* layout, RLFont font, RLVector2 mouse)
{
	ai::AiPanel* panel = app.ai_panel;
	Rect input         = layout.input;
	float pad_x        = ui::pxf(5.0f);
	float pad_y        = ui::pxf(4.0f);
	float size         = (float)ui::tpx(13);
	float line_h       = (float)ui::tpx(15);
	float char_w       = ai_panel_char_width(font, size);
	List{AiLineSpan} spans;
	spans.init(tmem);
	ai_prompt_wrap(input, font, panel.prompt, &spans);
	int line = (int)((mouse[1] - (input.y + pad_y)) / line_h + panel.prompt_scroll);
	if (line < 0) line = 0;
	if (line >= (int)spans.len()) line = (int)spans.len() - 1;
	AiLineSpan span = spans.get((sz)line);
	int col         = (int)((mouse[0] - (input.x + pad_x)) / char_w + 0.5f);
	if (col < 0) col = 0;
	usz offset = span.start;
	int c      = 0;
	usz i      = span.start;
	usz end    = span.start + span.len;
	while (i < end && c < col)
	{
		usz next = i + 1;
		while (next < end && (((int)panel.prompt[next] & 0xC0) == 0x80)) next++;
		i = next;
		c++;
	}
	offset = i <= end ? i : end;
	spans.free();
	return offset;
}

fn void ai_panel_draw_prompt(App* app, AiPanelLayout* layout, RLFont font, ai::AiPanelSession* session, bool enabled)
{
	ai::AiPanel* panel       = app.ai_panel;
	Theme* t                 = theme::current();
	Rect input               = layout.input;
	ui::TextFieldStyle style = ui::text_field_style();
	ui::rounded_rect(input, style.radius, enabled ? style.bg : t.control_disabled);
	if (style.border_enabled)
	{
		RLColor border = enabled && panel.focused ? style.focus_border : style.border;
		ui::rounded_rect_lines(input, style.radius, 1.0f, border);
	}
	else if (enabled && panel.focused)
	{
		ui::focus_ring(input);
	}
	float pad_x    = ui::pxf(5.0f);
	float pad_y    = ui::pxf(4.0f);
	float size     = (float)ui::tpx(13);
	float line_h   = (float)ui::tpx(15);
	float char_w   = ai_panel_char_width(font, size);
	Rect text_rect = ai_inset_rect(input, pad_x, pad_y, pad_x, pad_y);
	List{AiLineSpan} spans;
	spans.init(tmem);
	ai_prompt_wrap(input, font, panel.prompt, &spans);
	int visible = (int)(text_rect.height / line_h);
	if (visible < 1) visible = 1;
	int caret_line = ai_prompt_line_for_offset(&spans, panel.caret);
	if (caret_line < (int)panel.prompt_scroll) panel.prompt_scroll = (float)caret_line;
	if (caret_line >= (int)panel.prompt_scroll + visible) panel.prompt_scroll = (float)(caret_line - visible + 1);
	if (panel.prompt_scroll < 0.0f) panel.prompt_scroll = 0.0f;
	if (!enabled)
	{
		ui::text_draw_elided(
			font,
			"AI disabled - enable in Settings > Integrations > AI",
			text_rect.x,
			text_rect.y,
			size,
			text_rect.width,
			style.placeholder
		);
		spans.free();
		return;
	}
	if (panel.prompt.len == 0)
	{
		String placeholder = "Message... Enter to send, Shift+Enter for newline";
		if (session != null)
		{
			if (session.mode == ai::AiPanelMode.AGENT)
			{
				String agent = session.agent_name.len > 0 ? session.agent_name : session.agent_id;
				if (agent.len > 0)
				{
					placeholder = string::format(
						tmem,
						"Message %s... Enter to send, Shift+Enter for newline",
						ai_panel_sanitize_line(tmem, agent)
					);
				}
			}
			else
			{
				placeholder = "Message built-in model... Enter to send, Shift+Enter for newline";
			}
		}
		ui::text_draw_elided(font, placeholder, text_rect.x, text_rect.y, size, text_rect.width, style.placeholder);
	}
	usz sel_start = 0;
	usz sel_end   = 0;
	panel.prompt_selection(&sel_start, &sel_end);
	rl::begin_scissor_mode((int)text_rect.x, (int)text_rect.y, (int)text_rect.width, (int)text_rect.height);
	int first = (int)panel.prompt_scroll;
	for (int i = first; i < (int)spans.len() && i < first + visible + 1; i++)
	{
		AiLineSpan span = spans.get((sz)i);
		float y         = text_rect.y + (float)(i - first) * line_h;
		String line     = panel.prompt[span.start:span.len];
		usz line_start  = span.start;
		usz line_end    = span.start + span.len;
		usz a           = sel_start > line_start ? sel_start : line_start;
		usz b           = sel_end < line_end ? sel_end : line_end;
		if (sel_start < sel_end && a < b)
		{
			float x1 = text_rect.x + ui::measure_text(font, panel.prompt[line_start:a - line_start], size);
			float x2 = text_rect.x + ui::measure_text(font, panel.prompt[line_start:b - line_start], size);
			rl::draw_rectangle_rec(
				{
					.x = x1,
					.y = y,
					.width = math::max(1.0f, x2 - x1),
					.height = line_h,
				},
				t.editor_selection
			);
			if (a > line_start) ui::text_draw(
				font,
				panel.prompt[line_start:a - line_start],
				text_rect.x,
				y,
				size,
				style.text
			);
			ui::text_draw(font, panel.prompt[a:b - a], x1, y, size, style.text);
			if (b < line_end) ui::text_draw(font, panel.prompt[b:line_end - b], x2, y, size, style.text);
		}
		else if (span.len > 0)
		{
			ui::text_draw(font, line, text_rect.x, y, size, style.text);
		}
		if (i == caret_line)
		{
			usz prefix_len = panel.caret > span.start ? panel.caret - span.start : 0;
			if (prefix_len > span.len) prefix_len = span.len;
			float caret_x         = text_rect.x + ui::measure_text(font, panel.prompt[span.start:prefix_len], size);
			float caret_x_clamped = math::clamp(caret_x, text_rect.x, text_rect.x + text_rect.width - 1.0f);
			if (panel.focused)
			{
				rl::draw_rectangle_rec(
					{
						.x = caret_x_clamped,
						.y = y,
						.width = 2.0f,
						.height = line_h,
					},
					style.caret
				);
			}
		}
	}
	rl::end_scissor_mode();
	spans.free();
	(void)char_w;
	(void)session;
}

fn void ai_panel_draw_footer(App* app, AiPanelLayout* layout, RLFont font, ai::AiPanelSession* session, bool enabled)
{
	ai::AiPanel* panel = app.ai_panel;
	bool busy          = session != null && (session.streaming || session.has_pending_prompt);
	bool diff_mode     = panel.show_diff && enabled;
	if (!diff_mode)
	{
		ai_panel_draw_prompt(app, layout, font, session, enabled);
		float button_size = (float)ui::tpx(11);
		ai_draw_button(font, layout.send_button, "Send", enabled && session != null && !busy, false, button_size);
		ai_draw_button(font, layout.stop_button, "Stop", enabled && session != null, false, button_size);
		ai_draw_button(
			font,
			layout.retry_button,
			"Retry",
			enabled && session != null && session.last_prompt.len > 0 && !busy,
			false,
			button_size
		);
	}
	if (layout.status.height <= 0.0f) return;
	Theme* t      = theme::current();
	String status = "";
	if (!enabled)
	{
		status = "AI is disabled";
	}
	else if (session != null)
	{
		if (session.status.len > 0)
		{
			status = session.status;
		}
		else if (session.streaming)
		{
			status = "Streaming";
		}
		String usage = ai::ai_panel_session_usage_text(tmem, session);
		if (usage.len > 0)
		{
			status = status.len > 0 ? string::format(tmem, "%s | %s", status, usage) : usage;
		}
	}
	if (status.len > 0)
	{
		String safe_status = ai_panel_sanitize_line(tmem, status);
		float status_size  = (float)ui::tpx(10);
		ui::text_draw_elided(
			font,
			safe_status,
			layout.status.x,
			layout.status.y + (layout.status.height - status_size) * 0.5f,
			status_size,
			layout.status.width,
			t.panel_dim
		);
	}
}
fn String ai_panel_chooser_title(ai::AiPanelChooserKind kind)
{
	switch (kind)
	{
		case ai::AiPanelChooserKind.NEW_THREAD:
			return "New thread";
		case ai::AiPanelChooserKind.AGENT:
			return "Choose ACP agent";
		case ai::AiPanelChooserKind.PROVIDER:
			return "Choose built-in provider";
		case ai::AiPanelChooserKind.MODEL:
			return "Choose built-in model";
		case ai::AiPanelChooserKind.ACP_MODEL:
			return "Choose model";
		case ai::AiPanelChooserKind.ACP_MODE:
			return "Choose session mode";
		case ai::AiPanelChooserKind.ACP_VARIANT:
			return "Choose effort / variant";
		case ai::AiPanelChooserKind.CONTEXT:
			return "Add context items";
		case ai::AiPanelChooserKind.NONE:
			return "";
	}
}

fn void ai_panel_draw_chooser_popup(App* app, AiPanelLayout* layout, RLFont font)
{
	ai::AiPanel* panel = app.ai_panel;
	if (!panel.chooser_open) return;
	ai::AiPanelSession* session = panel.session_at(panel.chooser_session_index);
	ai::AiPanelChooserKind kind = panel.chooser_kind;
	int count                   = ai_panel_chooser_count(app, panel, session, kind);
	int raw_count               = ai_panel_chooser_raw_count(app, panel, session, kind);
	bool filterable             = ai_panel_chooser_filterable(kind);
	bool filtered_empty         = count <= 0 && filterable && panel.chooser_filter.len > 0 && raw_count > 0;
	if (count <= 0 && !filtered_empty) return;
	ai_panel_chooser_sync_scroll(panel, count);
	Rect popup           = ai_panel_chooser_rect(app, layout, count);
	Theme* t             = theme::current();
	ui::PanelStyle style = ui::panel_style();
	style.fill = t.panel_bg_alt;
	style.shadow_enabled = true;
	ui::panel_draw(popup, style);
	String title   = ai_panel_chooser_title(kind);
	float pad_x    = ui::pxf(6.0f);
	String heading = title;
	if (filterable)
	{
		heading = panel.chooser_filter.len > 0
			? string::format(tmem, "%s (%d/%d)", title, count, raw_count)
			: string::format(tmem, "%s (%d)", title, raw_count);
	}
	ui::text_draw_elided(
		font,
		heading,
		popup.x + pad_x,
		popup.y + ui::pxf(4.0f),
		(float)ui::tpx(11),
		popup.width - pad_x * 2.0f,
		theme::ensure_contrast(t.panel_header, t.panel_bg_alt, 3.0f)
	);
	if (filterable)
	{
		Rect field = ai_panel_chooser_filter_rect(popup, kind);
		ui::rounded_rect(field, ui::row_radius(), t.panel_field);
		ui::rounded_rect_lines(field, ui::row_radius(), 1.0f, t.separator);
		float size      = (float)ui::tpx(11);
		float tx        = field.x + ui::pxf(6.0f);
		float ty        = field.y + (field.height - size) * 0.5f;
		float max_w     = math::max(0.0f, field.width - ui::pxf(12.0f));
		bool has_filter = panel.chooser_filter.len > 0;
		String shown    = has_filter ? ai_panel_sanitize_line(tmem, panel.chooser_filter) : "Search models...";
		RLColor color   = has_filter ? t.panel_text : t.panel_disabled;
		ui::text_draw_elided(font, shown, tx, ty, size, max_w, color);
		if (has_filter)
		{
			float tw = ui::measure_text(font, shown, size);
			if (tw <= max_w - 2.0f)
			{
				rl::draw_rectangle_rec(
					{
						.x = tx + tw + 1.0f,
						.y = field.y + ui::pxf(4.0f),
						.width = 1.5f,
						.height = field.height - ui::pxf(8.0f)
					},
					t.panel_caret
				);
			}
		}
	}
	if (count <= 0)
	{
		Rect row = ai_panel_chooser_row_rect(popup, 0, kind);
		ui::text_draw_elided(
			font,
			"No matching models",
			row.x + pad_x,
			row.y + ui::pxf(8.0f),
			(float)ui::tpx(11),
			row.width - pad_x * 2.0f,
			t.panel_dim
		);
		return;
	}
	int visible      = ai_panel_chooser_visible_rows(count);
	float label_size = (float)ui::tpx(11);
	float desc_size  = (float)ui::tpx(10);
	for (int i = 0; i < visible; i++)
	{
		int index = panel.chooser_scroll + i;
		if (index >= count) break;
		Rect row    = ai_panel_chooser_row_rect(popup, i, kind);
		bool chosen = index == panel.chooser_selected;
		if (chosen)
		{
			ui::row(row, t.panel_selected);
		}
		String label       = "";
		String description = "";
		String value       = "";
		if (!ai_panel_chooser_option(tmem, app, panel, session, kind, index, &label, &description, &value))
		{
			continue;
		}
		RLColor label_color = chosen ? theme::ensure_contrast(t.selection_text, t.panel_selected, 4.5f) : t.panel_text;
		RLColor desc_color  = chosen ? theme::ensure_contrast(t.selection_text, t.panel_selected, 3.0f) : t.panel_dim;
		ui::text_draw_elided(
			font,
			label,
			row.x + pad_x,
			row.y + ui::pxf(3.0f),
			label_size,
			row.width - pad_x * 2.0f,
			label_color
		);
		if (description.len > 0)
		{
			ui::text_draw_elided(
				font,
				description,
				row.x + pad_x,
				row.y + ui::pxf(16.0f),
				desc_size,
				row.width - pad_x * 2.0f,
				desc_color
			);
		}
	}
	if (count > visible)
	{
		float row_h = ui::pxf(30.0f);
		float top   = ai_panel_chooser_row_rect(popup, 0, kind).y;
		Rect track = {
			.x = popup.x + popup.width - ui::pxf(5.0f),
			.y = top,
			.width = ui::pxf(3.0f),
			.height = (float)visible * row_h,
		};
		ui::draw_scrollbar(
			track,
			(float)count * row_h,
			(float)visible * row_h,
			(float)panel.chooser_scroll * row_h,
			false,
			t.panel_dim,
			t.panel_text,
			t.panel_text
		);
	}
}

fn void ai_panel_draw_context_menu_popup(App* app, AiPanelLayout* layout, RLFont font)
{
	ai::AiPanel* panel = app.ai_panel;
	if (!panel.context_menu_open) return;
	AiPanelMenuSpec spec;
	Rect menu = ai_panel_context_menu_rect(app, panel, layout, &spec);
	if (spec.count <= 0) return;
	Theme* t             = theme::current();
	ui::PanelStyle style = ui::panel_style();
	style.fill = t.panel_bg_alt;
	style.shadow_enabled = true;
	ui::panel_draw(menu, style);
	float pad_x      = ui::pxf(10.0f);
	float label_size = (float)ui::tpx(11);
	for (int i = 0; i < spec.count; i++)
	{
		Rect row      = ai_panel_menu_row_rect(menu, i);
		bool selected = i == panel.context_menu_selected && spec.enabled[i];
		if (selected)
		{
			ui::row(row, t.panel_selected);
		}
		RLColor color = spec.enabled[i]
			? (selected ? theme::ensure_contrast(t.selection_text, t.panel_selected, 4.5f) : t.panel_text)
			: t.panel_disabled;
		ui::text_draw_elided(
			font,
			spec.labels[i],
			row.x + pad_x,
			row.y + (row.height - label_size) * 0.5f,
			label_size,
			row.width - pad_x * 2.0f,
			color
		);
	}
}

fn void ai_panel_draw_slash_popup(
	App* app,
	AiPanelLayout* layout,
	RLFont font,
	ai::AiPanelSession* session,
	bool enabled
)
{
	ai::AiPanel* panel = app.ai_panel;
	if (!panel.focused || !enabled) return;
	int count       = 0;
	usz token_start = 0;
	usz token_end   = 0;
	if (!ai_panel_slash_visible(app, panel, session, panel.prompt, panel.caret, &count, &token_start, &token_end))
	{
		return;
	}
	AiSlashMatch[AI_PANEL_SLASH_MAX_MATCHES] matches;
	count = ai_panel_slash_matches(
		app,
		panel,
		session,
		panel.prompt,
		panel.caret,
		&matches[0],
		AI_PANEL_SLASH_MAX_MATCHES
	);
	if (count <= 0) return;
	if (panel.slash_selected < 0) panel.slash_selected = 0;
	if (panel.slash_selected >= count) panel.slash_selected = count - 1;
	Rect popup           = ai_panel_slash_popup_rect(layout, count);
	Theme* t             = theme::current();
	ui::PanelStyle style = ui::panel_style();
	style.fill = t.panel_bg_alt;
	style.shadow_enabled = true;
	ui::panel_draw(popup, style);
	int visible     = count < AI_PANEL_SLASH_MAX_VISIBLE ? count : AI_PANEL_SLASH_MAX_VISIBLE;
	int first       = ai_panel_slash_first(panel.slash_selected, visible);
	float pad_x     = ui::pxf(6.0f);
	float name_size = (float)ui::tpx(11);
	float desc_size = (float)ui::tpx(10);
	for (int i = 0; i < visible; i++)
	{
		int index = first + i;
		if (index >= count) break;
		AiSlashMatch match = matches[index];
		Rect row           = ai_panel_slash_row_rect(popup, i);
		bool chosen        = index == panel.slash_selected;
		if (chosen) ui::row(row, t.panel_selected);
		RLColor name_color = chosen ? theme::ensure_contrast(t.selection_text, t.panel_selected, 4.5f) : t.panel_text;
		RLColor desc_color = chosen ? theme::ensure_contrast(t.selection_text, t.panel_selected, 3.0f) : t.panel_dim;
		String safe_name   = ai_panel_sanitize_line(tmem, match.name);
		String hint        = match.input_hint.len > 0 ? ai_panel_sanitize_line(tmem, match.input_hint) : "";
		String label       = hint.len > 0
			? string::format(tmem, "/%s %s", safe_name, hint)
			: string::format(tmem, "/%s", safe_name);
		ui::text_draw_elided(
			font,
			label,
			row.x + pad_x,
			row.y + ui::pxf(2.0f),
			name_size,
			row.width - pad_x * 2.0f,
			name_color
		);
		String description = match.description.len > 0 ? ai_panel_sanitize_line(tmem, match.description) : "";
		if (description.len > 0)
		{
			ui::text_draw_elided(
				font,
				description,
				row.x + pad_x,
				row.y + ui::pxf(15.0f),
				desc_size,
				row.width - pad_x * 2.0f,
				desc_color
			);
		}
	}
}

fn void ai_panel_draw_popups(App* app, AiPanelLayout* layout, RLFont font, ai::AiPanelSession* session, bool enabled)
{
	ai::AiPanel* panel = app.ai_panel;
	ai_panel_draw_slash_popup(app, layout, font, session, enabled);
	ai_panel_draw_chooser_popup(app, layout, font);
	if (panel.context_menu_open) ai_panel_draw_context_menu_popup(app, layout, font);
}