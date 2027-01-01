module yun;

import raylib6::rl;
import std::collections::list;
import std::math;
import std::math::geometry;
import yun::ai;
import yun::theme;
import yun::ui;

fn void ai_panel_draw_body_surface(Rect body)
{
	if (body.width <= 0.0f || body.height <= 0.0f) return;
	Theme* t = theme::current();
	ui::rounded_rect(body, ui::row_radius(), ai_panel_alpha_color(t.panel_bg_alt));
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
	if (area.width <= ai_panel_pxf(12.0f) || area.height <= 0.0f) return;
	float pad        = ai_panel_pxf(8.0f);
	float width      = math::max(1.0f, area.width - pad * 2.0f);
	float title_size = (float)ai_panel_tpx(14);
	float hint_size  = (float)ai_panel_tpx(11);
	float line_h     = (float)ai_panel_tpx(14);
	float gap        = ai_panel_pxf(4.0f);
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
	Theme* t                = theme::current();
	RLColor selection_color = theme::mix(t.panel_bg_alt, t.link, 0.38f);
	Rect body               = layout.body;
	ai::AiPanel* panel      = app.ai_panel;
	Rect inner              = ai_panel_transcript_inner(layout);
	float base_size         = (float)ai_panel_tpx(13);
	float char_w            = ai_panel_char_width(font, base_size);
	AiRichBuilder builder;
	ai_rich_init(&builder, tmem, t, inner.width, base_size, char_w);
	if (session != null) ai_panel_build_rich_transcript(&builder, app, session);
	ui::SelectableTextLayout text_layout;
	ai_panel_transcript_layout_build(&text_layout, &builder);
	ai_panel_transcript_sync_selection(panel, &builder);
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
		ui::selectable_text_layout_destroy(&text_layout);
		ai_rich_free(&builder);
		return;
	}
	float total_h = 0.0f;
	for (sz i = 0; i < builder.lines.len(); i++)
	{
		total_h += builder.lines.get(i).height;
	}
	float view_h     = inner.height;
	float max_scroll = math::max(0.0f, total_h - view_h);
	if (panel.transcript_pinned) panel.transcript_scroll = max_scroll;
	if (panel.transcript_scroll < 0.0f) panel.transcript_scroll = 0.0f;
	if (panel.transcript_scroll > max_scroll) panel.transcript_scroll = max_scroll;
	ui::SelectableTextState sel_state = ai_panel_transcript_state_from_panel(panel);
	String plain_text                 = ui::selectable_text_layout_text(&text_layout);
	rl::begin_scissor_mode((int)inner.x, (int)inner.y, (int)inner.width, (int)inner.height);
	for (sz i = 0; i < builder.lines.len() && i < text_layout.lines.len(); i++)
	{
		AiRichLine line                  = builder.lines.get(i);
		ui::SelectableTextLine text_line = text_layout.lines.get(i);
		float y                          = inner.y - panel.transcript_scroll + text_line.y;
		if (y + line.height <= inner.y) continue;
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
			continue;
		}
		if (line.has_bg)
		{
			rl::draw_rectangle_rec(
				{ .x = inner.x, .y = y, .width = inner.width, .height = line.height },
				ai_panel_alpha_color(line.bg)
			);
		}
		if (line.quote_bar)
		{
			float bar_h = math::max(0.0f, line.height - ai_panel_pxf(2.0f));
			rl::draw_rectangle_rec(
				{
					.x = inner.x + ai_panel_pxf(2.0f),
					.y = y + ai_panel_pxf(1.0f),
					.width = ai_panel_pxf(2.0f),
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
		for (usz si = 0; si < text_line.segment_count; si++)
		{
			usz index = text_line.first_segment + si;
			if (index >= (usz)text_layout.segments.len()) break;
			ui::SelectableTextSegment seg = text_layout.segments.get((sz)index);
			if (!seg.style.has_bg) continue;
			rl::draw_rectangle_rec(
				{
					.x = inner.x + seg.x - ai_panel_pxf(1.0f),
					.y = y + ai_panel_pxf(1.0f),
					.width = seg.width + ai_panel_pxf(2.0f),
					.height = math::max(0.0f, line.height - ai_panel_pxf(2.0f)),
				},
				ai_panel_alpha_color(seg.style.bg)
			);
		}
		Rect sel_rect;
		if (ui::selectable_text_line_selection_rect(
			&text_layout,
			sel_state.selection,
			i,
			inner,
			panel.transcript_scroll,
			inner,
			&sel_rect
		))
		{
			rl::draw_rectangle_rec(sel_rect, selection_color);
		}
		for (usz si = 0; si < text_line.segment_count; si++)
		{
			usz index = text_line.first_segment + si;
			if (index >= (usz)text_layout.segments.len()) break;
			ui::SelectableTextSegment seg = text_layout.segments.get((sz)index);
			float cx                      = inner.x + seg.x;
			float pad_y                   = (line.height - seg.style.size) * 0.5f;
			if (pad_y < 0.0f) pad_y = 0.0f;
			float ty    = y + pad_y;
			String text = plain_text[seg.start:seg.len];
			if (seg.style.bold)
			{
				ui::text_draw_bold(font, text, cx, ty, seg.style.size, seg.style.fg);
			}
			else
			{
				ui::text_draw(font, text, cx, ty, seg.style.size, seg.style.fg);
			}
			if (seg.style.underline)
			{
				rl::draw_rectangle_rec(
					{
						.x = cx,
						.y = ty + seg.style.size + ai_panel_pxf(1.0f),
						.width = seg.width,
						.height = ai_panel_pxf(1.0f),
					},
					seg.style.fg
				);
			}
		}
	}
	rl::end_scissor_mode();
	Rect track = {
		.x = body.x + body.width - ai_panel_pxf(6.0f),
		.y = inner.y,
		.width = ai_panel_pxf(3.0f),
		.height = inner.height,
	};
	ui::draw_scrollbar(track, total_h, view_h, panel.transcript_scroll, false, t.panel_dim, t.panel_text, t.panel_text);
	ui::selectable_text_layout_destroy(&text_layout);
	ai_rich_free(&builder);
}