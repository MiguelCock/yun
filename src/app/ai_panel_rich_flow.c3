module yun;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import std::math;
import yun::ai;
import yun::ui;

fn void ai_rich_flush_line(AiRichBuilder* b)
{
	if (!b.line_open) return;
	float height = b.line_rule ? ai_panel_pxf(9.0f) : math::max(b.line_height_min, b.line_size * AI_RICH_LINE_FACTOR);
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
			.entry_index = b.current_entry,
			.entry_header = b.entry_header_pending,
		}
	);
	b.entry_header_pending = false;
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
	if (!ai_rich_begin_line(b, 0.0f, false, b.t.panel_bg_alt, false, true, ai_panel_pxf(9.0f))) return;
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