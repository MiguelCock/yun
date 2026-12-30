module yun;

import raylib6::rl;
import std::collections::list;
import std::math;
import std::math::geometry;
import yun::ai;
import yun::theme;
import yun::ui;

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
	ui::PanelStyle style = ai_panel_panel_style();
	style.fill = ai_panel_alpha_color(t.panel_bg_alt);
	style.shadow_enabled = true;
	ui::panel_draw(card, style);
	float pad           = ai_panel_pxf(7.0f);
	float y             = card.y + ai_panel_pxf(5.0f);
	float size          = (float)ai_panel_tpx(12);
	float small         = (float)ai_panel_tpx(11);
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
	y += ai_panel_pxf(16.0f);
	ui::text_draw_elided(font, title, card.x + pad, y, size, card.width - pad * 2.0f, t.panel_text);
	y += ai_panel_pxf(16.0f);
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
	y += ai_panel_pxf(14.0f);
	if (request.command.len > 0)
	{
		String command = ai_panel_sanitize_line(tmem, request.command);
		String line    = string::format(tmem, "$ %s", command);
		ui::text_draw_elided(font, line, card.x + pad, y, small, card.width - pad * 2.0f, t.panel_text);
		y += ai_panel_pxf(14.0f);
	}
	if (request.has_diff)
	{
		String diff_path    = request.diff_path.len > 0 ? ai_panel_sanitize_line(tmem, request.diff_path) : "";
		String diff_heading = diff_path.len > 0 ? string::format(tmem, "diff: %s", diff_path) : "diff preview";
		ui::text_draw_elided(font, diff_heading, card.x + pad, y, small, card.width - pad * 2.0f, t.panel_dim);
		y += ai_panel_pxf(13.0f);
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
		y += ai_panel_pxf(12.0f);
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
	float opt_y = card.y + card.height - ai_panel_pxf(50.0f);
	ui::text_draw_elided(font, offered, card.x + pad, opt_y, small, card.width - pad * 2.0f, t.panel_dim);
	bool compact    = layout.perm_allow_once.width < ai_panel_pxf(100.0f);
	float perm_size = (float)ai_panel_tpx(compact ? 10 : 11);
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
	float pad        = ai_panel_pxf(5.0f);
	float title_size = (float)ai_panel_tpx(12);
	float small      = (float)ai_panel_tpx(11);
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
		diff.x + pad + ai_panel_pxf(2.0f),
		diff.y + ai_panel_pxf(4.0f),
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
		.x = diff.x + ai_panel_pxf(4.0f),
		.y = diff.y + ai_panel_pxf(55.0f),
		.width = diff.width - ai_panel_pxf(16.0f),
		.height = diff.height - ai_panel_pxf(61.0f),
	};
	if (lines_rect.height <= 0.0f) return;
	String file_path = ai_panel_sanitize_line(tmem, file.path);
	ui::text_draw_elided(
		font,
		file_path,
		diff.x + pad + ai_panel_pxf(2.0f),
		diff.y + ai_panel_pxf(40.0f),
		small,
		diff.width - pad * 2.0f,
		t.panel_dim
	);
	List{AiDisplayLine} lines;
	lines.init(tmem);
	ai_panel_append_diff_lines(app, file, font, (float)ai_panel_tpx(12), lines_rect.width, &lines);
	float line_h     = (float)ai_panel_tpx(14);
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
		.x = diff.x + diff.width - ai_panel_pxf(6.0f),
		.y = lines_rect.y,
		.width = ai_panel_pxf(3.0f),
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