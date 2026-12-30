module yun;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import yun::ai;
import yun::highlight;
import yun::language;
import yun::theme;
import yun::ui;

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
	float code_x    = ai_panel_pxf(6.0f);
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
			float indent = ai_panel_pxf(2.0f) + ai_panel_pxf(8.0f);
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