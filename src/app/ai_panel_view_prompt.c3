module yun;

import raylib6::rl;
import std::collections::list;
import std::math;
import std::math::geometry;
import yun::ai;
import yun::theme;
import yun::ui;

fn Rect ai_panel_prompt_text_rect(AiPanelLayout* layout)
{
	return ai_inset_rect(
		layout.input_text,
		ai_panel_pxf(5.0f),
		ai_panel_pxf(4.0f),
		ai_panel_pxf(5.0f),
		ai_panel_pxf(4.0f)
	);
}

fn void ai_prompt_wrap(Rect text_rect, RLFont font, String text, List{AiLineSpan}* spans)
{
	float size   = (float)ai_panel_tpx(13);
	float char_w = ai_panel_char_width(font, size);
	int cols     = ai_panel_cols_for(text_rect.width, char_w);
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
	Rect input         = ai_panel_prompt_text_rect(layout);
	float size         = (float)ai_panel_tpx(13);
	float line_h       = (float)ai_panel_tpx(15);
	float char_w       = ai_panel_char_width(font, size);
	List{AiLineSpan} spans;
	spans.init(tmem);
	ai_prompt_wrap(input, font, panel.prompt, &spans);
	int line = (int)((mouse[1] - input.y) / line_h + panel.prompt_scroll);
	if (line < 0) line = 0;
	if (line >= (int)spans.len()) line = (int)spans.len() - 1;
	AiLineSpan span = spans.get((sz)line);
	int col         = (int)((mouse[0] - input.x) / char_w + 0.5f);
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
	style.bg = ai_panel_alpha_color(style.bg);
	ui::rounded_rect(input, style.radius, enabled ? style.bg : ai_panel_alpha_color(t.control_disabled));
	if (style.border_enabled)
	{
		RLColor border = enabled && panel.focused ? style.focus_border : style.border;
		ui::rounded_rect_lines(input, style.radius, 1.0f, border);
	}
	else if (enabled && panel.focused)
	{
		ui::focus_ring(input);
	}
	float size     = (float)ai_panel_tpx(13);
	float line_h   = (float)ai_panel_tpx(15);
	float char_w   = ai_panel_char_width(font, size);
	Rect text_rect = ai_panel_prompt_text_rect(layout);
	List{AiLineSpan} spans;
	spans.init(tmem);
	ai_prompt_wrap(text_rect, font, panel.prompt, &spans);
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

fn String ai_panel_loading_glyph(double now, bool reduced_motion)
{
	if (reduced_motion) return "...";
	int frame = (int)(now * 6.0);
	if (frame < 0) frame = 0;
	switch (frame % 4)
	{
		case 0:
			return "|";
		case 1:
			return "/";
		case 2:
			return "-";
		case 3:
			return "\\";
	}
	return "|";
}

fn void ai_panel_draw_footer(App* app, AiPanelLayout* layout, RLFont font, ai::AiPanelSession* session, bool enabled)
{
	ai::AiPanel* panel = app.ai_panel;
	bool busy          = session != null && ai::ai_panel_session_active_work(session);
	bool diff_mode     = panel.show_diff && enabled;
	if (!diff_mode)
	{
		ai_panel_draw_prompt(app, layout, font, session, enabled);
		ai_panel_draw_selectors(app, layout, font, session, enabled);
		float button_size = (float)ai_panel_tpx(11);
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
	if (busy)
	{
		String glyph = ai_panel_loading_glyph(rl::get_time(), ui::reduced_motion());
		status = status.len > 0 ? string::format(tmem, "%s %s", glyph, status) : glyph;
	}
	if (status.len > 0)
	{
		String safe_status = ai_panel_sanitize_line(tmem, status);
		float status_size  = (float)ai_panel_tpx(10);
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