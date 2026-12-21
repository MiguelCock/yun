module yun;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import std::math;
import std::math::geometry;
import yun::ai;
import yun::skin;
import yun::theme;
import yun::topbar;
import yun::ui;

fn String ai_panel_sanitize_line(Allocator allocator, String line)
{
	return ai::ai_panel_safe_copy(allocator, line);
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

fn void ai_panel_build_transcript_lines(
	Allocator allocator,
	App* app,
	ai::AiPanelSession* session,
	RLFont font,
	float text_size,
	float max_width,
	List{AiDisplayLine}* lines
)
{
	(void)font;
	(void)text_size;
	(void)app;
	Theme* t             = theme::current();
	int tool_diffs_drawn = 0;
	int max_tool_diffs   = 8;
	float char_w         = ai_panel_char_width(font, (float)ui::tpx(13));
	int cols             = ai_panel_cols_for(max_width, char_w);
	int max_lines        = AI_PANEL_TRANSCRIPT_MAX_LINES;
	if (!session) return;
	for (sz e = 0; e < session.entries.len(); e++)
	{
		if (lines.len() >= (sz)max_lines) break;
		ai::AiPanelEntry* entry = session.entries.get_ref(e);
		RLColor body_color      = t.panel_text;
		RLColor label_color     = t.panel_dim;
		String label            = "";
		bool has_label          = true;
		float size              = (float)ui::tpx(13);
		if (entry.kind == ai::AiPanelEntryKind.USER)
		{
			label = "You";
			label_color = t.accent_text;
			body_color = t.panel_text;
		}
		else if (entry.kind == ai::AiPanelEntryKind.ASSISTANT)
		{
			label = entry.streaming ? "AI (streaming)" : "AI";
			label_color = t.panel_header;
		}
		else if (entry.kind == ai::AiPanelEntryKind.THOUGHT)
		{
			label = "Thinking";
			label_color = t.panel_dim;
			body_color = t.panel_dim;
		}
		else if (entry.kind == ai::AiPanelEntryKind.TOOL)
		{
			String title = entry.tool_title.len > 0 ? entry.tool_title : "Tool";
			label = entry.tool_status.len > 0
				? string::format(tmem, "Tool: %s [%s]", title, entry.tool_status)
				: string::format(tmem, "Tool: %s", title);
			label_color = t.panel_header;
		}
		else if (entry.kind == ai::AiPanelEntryKind.PLAN)
		{
			label = "Plan";
			label_color = t.panel_header;
		}
		else if (entry.kind == ai::AiPanelEntryKind.ERROR)
		{
			label = "Error";
			label_color = t.diag_error;
			body_color = t.diag_error;
		}
		else
		{
			has_label = false;
			body_color = t.panel_dim;
		}
		RLColor adjusted = label_color;
		if (entry.kind == ai::AiPanelEntryKind.USER) adjusted = theme::ensure_contrast(label_color, t.panel_bg, 3.0f);
		if (has_label && lines.len() < (sz)max_lines)
		{
			lines.push(
				{ .text = ai_panel_sanitize_line(allocator, label), .color = adjusted, .size = (float)ui::tpx(11) }
			);
		}
		if (entry.kind == ai::AiPanelEntryKind.TOOL && lines.len() < (sz)max_lines)
		{
			if (entry.path.len > 0)
			{
				String path_line = string::format(tmem, "path: %s", entry.path);
				if (lines.len() < (sz)max_lines)
				{
					lines.push(
						{
							.text = ai_panel_sanitize_line(allocator, path_line),
							.color = t.panel_dim,
							.size = (float)ui::tpx(11)
						}
					);
				}
			}
			if (entry.command.len > 0)
			{
				String command_line = string::format(tmem, "$ %s", entry.command);
				ai_panel_append_wrapped(allocator, lines, command_line, t.panel_dim, (float)ui::tpx(12), cols);
			}
		}
		if (entry.text.len > 0 && lines.len() < (sz)max_lines)
		{
			ai_panel_append_wrapped(allocator, lines, entry.text, body_color, size, cols);
		}
		if (entry.kind == ai::AiPanelEntryKind.TOOL && entry.has_diff && lines.len() < (sz)max_lines
			&& tool_diffs_drawn < max_tool_diffs)
		{
			tool_diffs_drawn++;
			String diff_label = string::format(tmem, "diff: %s", entry.diff_path);
			lines.push(
				{
					.text = ai_panel_sanitize_line(allocator, diff_label),
					.color = t.panel_dim,
					.size = (float)ui::tpx(11)
				}
			);
			List{ai::AiDiffLine} diff_lines;
			diff_lines.init(tmem);
			ai::ai_diff_compute(tmem, entry.diff_old, entry.diff_new, &diff_lines);
			for (sz d = 0; d < diff_lines.len() && lines.len() < (sz)(max_lines - 1) && d < 120; d++)
			{
				ai::AiDiffLine dl = diff_lines.get(d);
				String prefix     = dl.kind == ai::AiDiffLineKind.ADD
					? "+ "
					: (dl.kind == ai::AiDiffLineKind.REMOVE ? "- " : "  ");
				String text       = string::format(tmem, "%s%s", prefix, dl.text);
				RLColor color     = dl.kind == ai::AiDiffLineKind.ADD
					? t.success
					: (dl.kind == ai::AiDiffLineKind.REMOVE ? t.diag_error : t.panel_dim);
				ai_panel_append_wrapped(allocator, lines, text, color, (float)ui::tpx(12), cols);
			}
			for (sz d = 0; d < diff_lines.len(); d++) diff_lines.get_ref(d).text.free(tmem);
			diff_lines.free();
		}
		if (lines.len() < (sz)max_lines)
		{
			lines.push({ .text = "", .color = t.panel_text, .size = (float)ui::tpx(4) });
		}
	}
	if (lines.len() >= (sz)max_lines && session.entries.len() > 0)
	{
		lines.push(
			{
				.text = ai_panel_sanitize_line(allocator, "... transcript truncated ..."),
				.color = t.panel_dim,
				.size = (float)ui::tpx(11)
			}
		);
	}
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
	Theme* t   = theme::current();
	Rect body  = layout.body;
	Rect inner = ai_inset_rect(body, ui::pxf(5.0f), ui::pxf(4.0f), ui::pxf(8.0f), ui::pxf(4.0f));
	List{AiDisplayLine} lines;
	lines.init(tmem);
	float line_h = (float)ui::tpx(15);
	float char_w = ai_panel_char_width(font, (float)ui::tpx(13));
	int cols     = ai_panel_cols_for(inner.width, char_w);
	(void)cols;
	if (session != null)
	{
		ai_panel_build_transcript_lines(tmem, app, session, font, (float)ui::tpx(13), inner.width, &lines);
	}
	if (lines.len() == 0)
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
		ai_panel_display_lines_free(&lines, tmem);
		return;
	}
	float total_h      = (float)lines.len() * line_h;
	float view_h       = inner.height;
	float max_scroll   = math::max(0.0f, (total_h - view_h) / line_h);
	ai::AiPanel* panel = app.ai_panel;
	if (panel.transcript_pinned) panel.transcript_scroll = max_scroll;
	if (panel.transcript_scroll < 0.0f) panel.transcript_scroll = 0.0f;
	if (panel.transcript_scroll > max_scroll) panel.transcript_scroll = max_scroll;
	int first  = (int)panel.transcript_scroll;
	float frac = panel.transcript_scroll - (float)first;
	rl::begin_scissor_mode((int)inner.x, (int)inner.y, (int)inner.width, (int)inner.height);
	float y = inner.y - frac * line_h;
	for (int i = first; i < (int)lines.len(); i++)
	{
		if (y >= inner.y + inner.height) break;
		AiDisplayLine line = lines.get((sz)i);
		if (y + line_h >= inner.y && line.text.len > 0)
		{
			ui::text_draw(font, line.text, inner.x, y, line.size, line.color);
		}
		y += line_h;
	}
	rl::end_scissor_mode();
	Rect track = {
		.x = body.x + body.width - ui::pxf(6.0f),
		.y = inner.y,
		.width = ui::pxf(3.0f),
		.height = inner.height,
	};
	ui::draw_scrollbar(
		track,
		total_h,
		view_h,
		panel.transcript_scroll * line_h,
		false,
		t.panel_dim,
		t.panel_text,
		t.panel_text
	);
	ai_panel_display_lines_free(&lines, tmem);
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
	float max_scroll = math::max(0.0f, (total_h - lines_rect.height) / line_h);
	if (panel.transcript_scroll < 0.0f) panel.transcript_scroll = 0.0f;
	if (panel.transcript_scroll > max_scroll) panel.transcript_scroll = max_scroll;
	int first  = (int)panel.transcript_scroll;
	float frac = panel.transcript_scroll - (float)first;
	rl::begin_scissor_mode((int)lines_rect.x, (int)lines_rect.y, (int)lines_rect.width, (int)lines_rect.height);
	float y = lines_rect.y - frac * line_h;
	for (int i = first; i < (int)lines.len(); i++)
	{
		if (y >= lines_rect.y + lines_rect.height) break;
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
		panel.transcript_scroll * line_h,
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