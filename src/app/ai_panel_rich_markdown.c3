module yun;

import raylib6::rl;
import std::collections::list;
import yun::ai;
import yun::theme;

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
	String left    = s.trim_left(" \t\r");
	usz start      = s.len - left.len;
	String trimmed = left.trim_right(" \t\r");
	*first = start;
	*last = start + trimmed.len;
}