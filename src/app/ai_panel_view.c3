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

fn void ai_panel_draw_disabled_hint(App* app, AiPanelLayout* layout, RLFont font)
{
	Theme* t = theme::current();
	ui::empty_state_styled(
		font,
		layout.body,
		"AI is disabled",
		"Enable AI and configure a provider/model or ACP agent in Settings > Integrations > AI (global settings only).",
		t.panel_dim,
		t.panel_disabled
	);
	(void)app;
}

fn void ai_panel_draw_setup_hint(AiPanelLayout* layout, RLFont font, ai::AiRuntimeConfig* cfg)
{
	Theme* t    = theme::current();
	String hint = "Configure a provider and model or an ACP agent in Settings > Integrations > AI.";
	if (cfg != null)
	{
		if (cfg.provider_id.len == 0
			&& cfg.agent_id.len == 0) hint = "Choose a provider/model or ACP agent in Settings > Integrations > AI.";
	}
	ui::empty_state_styled(font, layout.body, "Start a conversation", hint, t.panel_dim, t.panel_disabled);
}

fn void ai_panel_draw_transcript(App* app, AiPanelLayout* layout, RLFont font, ai::AiPanelSession* session)
{
	Theme* t  = theme::current();
	Rect body = layout.body;
	ui::rounded_rect(body, ui::row_radius(), t.panel_bg_alt);
	Rect inner = ai_inset_rect(body, ui::pxf(6.0f), ui::pxf(6.0f), ui::pxf(10.0f), ui::pxf(6.0f));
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
			ai_panel_draw_setup_hint(layout, font, app.ai.runtime_config());
		}
		else if (app.ai && app.ai.enabled() && session != null)
		{
			ui::empty_state_styled(
				font,
				body,
				"No messages yet",
				"Type a prompt below or use a quick action.",
				t.panel_dim,
				t.panel_disabled
			);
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
	if (panel.permissions.len() == 0) return;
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
	ai_draw_button(font, layout.perm_allow_once, "Allow once", true, false);
	ai_draw_button(font, layout.perm_allow_session, "Allow session", true, false);
	ai_draw_button(font, layout.perm_deny, "Deny", true, false);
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
	ui::rounded_rect(diff, ui::row_radius(), t.panel_bg_alt);
	if (!proposal)
	{
		ui::empty_state(font, diff, "No diff preview", "");
		return;
	}
	if (panel.selected_file < 0 || panel.selected_file >= (int)proposal.files.len()) panel.selected_file = 0;
	float pad        = ui::pxf(6.0f);
	float title_size = (float)ui::tpx(13);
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
		diff.y + ui::pxf(6.0f),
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
		.y = diff.y + ui::pxf(52.0f),
		.width = diff.width - ui::pxf(16.0f),
		.height = diff.height - ui::pxf(58.0f),
	};
	if (lines_rect.height <= 0.0f) return;
	String file_path = ai_panel_sanitize_line(tmem, file.path);
	ui::text_draw_elided(
		font,
		file_path,
		diff.x + pad + ui::pxf(2.0f),
		diff.y + ui::pxf(32.0f),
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
	ai_draw_button(font, layout.diff_apply, "Apply", proposal.status == ai::AiProposalStatus.PENDING, false);
	ai_draw_button(font, layout.diff_reject, "Reject", proposal.status == ai::AiProposalStatus.PENDING, false);
	ai_draw_button(font, layout.diff_undo, "Undo", proposal.status == ai::AiProposalStatus.APPLIED, false);
	ai_draw_button(font, layout.diff_close, "Close", true, false);
}

fn void ai_prompt_wrap(Rect input, RLFont font, String text, List{AiLineSpan}* spans)
{
	float pad_x  = ui::pxf(7.0f);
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
	float pad_x        = ui::pxf(7.0f);
	float pad_y        = ui::pxf(6.0f);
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
	float pad_x    = ui::pxf(7.0f);
	float pad_y    = ui::pxf(6.0f);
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
			"AI disabled - configure in Settings > Integrations",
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
		ui::text_draw_elided(
			font,
			"Ask AI... Enter to send, Shift+Enter for newline",
			text_rect.x,
			text_rect.y,
			size,
			text_rect.width,
			style.placeholder
		);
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
	if (panel.show_diff && enabled)
	{
		return;
	}
	bool busy = session != null
		&& (session.streaming || session.awaiting_session || session.awaiting_acp_init || session.has_pending_prompt);
	ai_panel_draw_prompt(app, layout, font, session, enabled);
	ai_draw_button(font, layout.send_button, "Send", enabled && session != null && !busy, false);
	ai_draw_button(font, layout.stop_button, "Stop", enabled && session != null, false);
	ai_draw_button(
		font,
		layout.retry_button,
		"Retry",
		enabled && session != null && session.last_prompt.len > 0 && !busy,
		false
	);
	Theme* t      = theme::current();
	String status = "";
	if (session != null)
	{
		if (session.status.len > 0)
		{
			status = session.status;
		}
		else if (session.streaming)
		{
			status = "Streaming";
		}
	}
	String usage = session != null ? ai::ai_panel_session_usage_text(tmem, session) : "";
	if (usage.len > 0)
	{
		status = status.len > 0 ? string::format(tmem, "%s  |  %s", status, usage) : usage;
	}
	if (!enabled)
	{
		status = "AI is disabled";
	}
	else if (status.len == 0 && session != null && session.mode == ai::AiPanelMode.AGENT && !busy)
	{
		status = "Agent mode - prompts and tool permissions use ACP";
	}
	else if (status.len == 0 && session != null && session.mode == ai::AiPanelMode.MODEL && !busy)
	{
		status = "Model mode - streaming chat over HTTP provider";
	}
	if (status.len > 0)
	{
		String safe_status = ai_panel_sanitize_line(tmem, status);
		ui::text_draw_elided(
			font,
			safe_status,
			layout.status.x,
			layout.status.y + ui::pxf(3.0f),
			(float)ui::tpx(11),
			layout.status.width,
			t.panel_dim
		);
	}
}