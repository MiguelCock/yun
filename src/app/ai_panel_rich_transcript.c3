module yun;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import std::math;
import yun::ai;
import yun::theme;
import yun::ui;

fn String ai_rich_compact_summary(Allocator allocator, String prefix, String detail, int max_cols)
{
	if (max_cols < 4) max_cols = 4;
	DString combined;
	combined.init(allocator, 128);
	combined.append_string(prefix);
	if (detail.len > 0)
	{
		String plain = ai::ai_sanitize_strip_ansi(allocator, detail);
		DString norm;
		norm.init(allocator, 64);
		bool pending_space = false;
		usz i              = 0;
		while (i < plain.len && norm.len() < 4096)
		{
			char c = plain[i];
			if (c == '\n' || c == '\r') break;
			if (c == '\t' || c == ' ')
			{
				if (norm.len() > 0) pending_space = true;
				i++;
				continue;
			}
			if (pending_space)
			{
				norm.append_char(' ');
				pending_space = false;
			}
			usz next = i + 1;
			while (next < plain.len && (((int)plain[next] & 0xC0) == 0x80)) next++;
			norm.append_bytes(plain[i:next - i]);
			i = next;
		}
		String normalized = norm.str_view();
		if (normalized.len > 0)
		{
			combined.append_string(": ");
			combined.append_string(normalized);
		}
		norm.free();
		if (plain.len > 0) plain.free(allocator);
	}
	String all = combined.str_view().copy(allocator);
	combined.free();
	if (all.utf8_codepoints() <= (sz)max_cols) return all;
	usz keep_cols = max_cols > 3 ? (usz)(max_cols - 3) : (usz)max_cols;
	usz end       = 0;
	usz col       = 0;
	while (end < all.len && col < keep_cols)
	{
		end++;
		while (end < all.len && (((int)all[end] & 0xC0) == 0x80)) end++;
		col++;
	}
	String result = max_cols > 3 ? string::format(allocator, "%s...", all[0:end]) : all[0:end].copy(allocator);
	all.free(allocator);
	return result;
}

fn void ai_rich_build_entry(AiRichBuilder* b, ai::AiPanelEntry* entry)
{
	Theme* t         = b.t;
	RLColor body_fg  = t.panel_text;
	RLColor label_fg = t.panel_dim;
	String label     = "";
	bool has_label   = true;
	float base_size  = (float)ai_panel_tpx(ui::TYPE_BODY);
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
		label = "Status";
		label_fg = t.panel_dim;
		body_fg = t.panel_dim;
	}
	bool collapsible = ai::ai_panel_entry_collapsible(entry.kind);
	if (collapsible && entry.collapsed)
	{
		String prefix = entry.kind == ai::AiPanelEntryKind.STATUS ? "> Status" : string::format(tmem, "> %s", label);
		if (entry.kind == ai::AiPanelEntryKind.THOUGHT && entry.streaming)
		{
			prefix = "> Thinking (streaming)";
		}
		String detail = entry.text;
		if (entry.kind == ai::AiPanelEntryKind.TOOL && detail.len == 0)
		{
			detail = entry.command.len > 0 ? entry.command : entry.path;
		}
		String summary = ai_rich_compact_summary(tmem, prefix, detail, (int)math::max(1.0f, b.max_cols));
		AiRichStyle summary_style = ai_rich_make_style(
			t,
			label_fg,
			(float)ai_panel_tpx(ui::TYPE_CAPTION),
			false,
			false,
			null,
			false,
			t.panel_bg_alt
		);
		ai_rich_emit_single_run(b, summary, summary_style, 0.0f, 0.0f, false, t.panel_bg_alt, false, 0.0f);
		ai_rich_add_spacer(b, b.base_size * 0.35f);
		return;
	}
	if (collapsible && has_label)
	{
		label = string::format(tmem, "v %s", label);
	}
	if (has_label)
	{
		String safe = ai_panel_sanitize_line(tmem, label);
		AiRichStyle label_style = ai_rich_make_style(
			t,
			label_fg,
			(float)ai_panel_tpx(ui::TYPE_CAPTION),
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
				(float)ai_panel_tpx(ui::TYPE_CAPTION),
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
				(float)ai_panel_tpx(ui::TYPE_SMALL),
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
			(float)ai_panel_tpx(ui::TYPE_CAPTION),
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
			String text = string::format(tmem, "%s%s", prefix, dl.text);
			AiRichStyle style = ai_rich_make_style(
				t,
				fg,
				(float)ai_panel_tpx(ui::TYPE_SMALL),
				false,
				false,
				null,
				true,
				line_bg
			);
			AiRichFlow flow = {
				.first_x = ai_panel_pxf(6.0f),
				.next_x = ai_panel_pxf(6.0f),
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
		b.current_entry = (int)e;
		b.entry_header_pending = true;
		ai_rich_build_entry(b, entry);
	}
	b.current_entry = -1;
	if (b.capped && (b.line_open || b.lines.len() > 0))
	{
		AiRichStyle style = ai_rich_make_style(
			b.t,
			b.t.panel_dim,
			(float)ai_panel_tpx(ui::TYPE_CAPTION),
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