module yun;

import yun::ai;
import yun::editor;
import yun::lsp;
import yun::project;

fn void ai_panel_chip_add_file(App* app)
{
	if (!app || !app.ai_panel || !app.project) return;
	ai::AiPanelSession* session = app.ai_panel.active_session();
	if (!session) return;
	if (app.project.focused < 0 || app.project.focused >= (int)app.project.cards.len())
	{
		ai_panel_notify(app, "Focus a file first");
		return;
	}
	FileCard* card = &app.project.cards[(sz)app.project.focused];
	if (!card.buffer)
	{
		ai_panel_notify(app, "Focus a file first");
		return;
	}
	Allocator alloc = app.ai_panel.allocator;
	String rel      = ai_panel_card_relative(alloc, app, card);
	String full     = card.buffer.slice(0, card.buffer.length(), alloc);
	String content  = ai_panel_truncate(alloc, full, AI_PANEL_CONTEXT_FILE_BYTES);
	full.free(alloc);
	AiContextItem item = {
		.kind = AiContextKind.FILE,
		.path = rel,
		.content = content,
		.start_line = 0,
		.end_line = 0,
	};
	String label = string::format(tmem, "File: %s", card.name);
	app.ai_panel.add_chip(session, label, item);
}

fn void ai_panel_chip_add_selection(App* app)
{
	if (!app || !app.ai_panel || !app.project) return;
	ai::AiPanelSession* session = app.ai_panel.active_session();
	if (!session) return;
	if (app.project.focused < 0 || app.project.focused >= (int)app.project.cards.len())
	{
		ai_panel_notify(app, "Focus a file first");
		return;
	}
	FileCard* card = &app.project.cards[(sz)app.project.focused];
	if (!card.buffer)
	{
		ai_panel_notify(app, "Focus a file first");
		return;
	}
	usz start = 0;
	usz end   = 0;
	editor::selection_range(card.selection_anchor, card.cursor, &start, &end);
	if (start >= end)
	{
		ai_panel_notify(app, "Select text first");
		return;
	}
	Allocator alloc = app.ai_panel.allocator;
	String rel      = ai_panel_card_relative(alloc, app, card);
	String selected = card.buffer.slice(start, end - start, alloc);
	String content  = ai_panel_truncate(alloc, selected, AI_PANEL_CONTEXT_SELECTION);
	selected.free(alloc);
	uint start_line = (uint)(card.buffer.line_of(start) + 1);
	uint end_line   = (uint)(card.buffer.line_of(end > start ? end - 1 : start) + 1);
	AiContextItem item = {
		.kind = AiContextKind.SELECTION,
		.path = rel,
		.content = content,
		.start_line = start_line,
		.end_line = end_line,
	};
	String label = string::format(tmem, "Sel: %s:%d-%d", card.name, (long)start_line, (long)end_line);
	app.ai_panel.add_chip(session, label, item);
}

fn void ai_panel_chip_add_diagnostics(App* app)
{
	if (!app || !app.ai_panel || !app.project) return;
	ai::AiPanelSession* session = app.ai_panel.active_session();
	if (!session) return;
	ai::AiRuntimeConfig* cfg = app.ai ? app.ai.runtime_config() : null;
	if (cfg == null || !cfg.context_diagnostics)
	{
		ai_panel_notify(app, "Diagnostics context is disabled in Settings > Integrations > AI");
		return;
	}
	if (app.project.focused < 0 || app.project.focused >= (int)app.project.cards.len())
	{
		ai_panel_notify(app, "Focus a file first");
		return;
	}
	FileCard* card = &app.project.cards[(sz)app.project.focused];
	if (!card.buffer)
	{
		ai_panel_notify(app, "Focus a file first");
		return;
	}
	lsp::LspDiagnostic[] diags = lsp::lsp_diagnostics_for((String)card.path);
	if (diags.len == 0)
	{
		ai_panel_notify(app, "No diagnostics for the focused file");
		return;
	}
	Allocator alloc = app.ai_panel.allocator;
	String rel      = ai_panel_card_relative(tmem, app, card);
	DString out;
	out.init(alloc, 128);
	int count = 0;
	for (usz i = 0; i < diags.len && count < AI_PANEL_CONTEXT_MAX_DIAGS; i++)
	{
		lsp::LspDiagnostic diag = diags[i];
		String severity         = "H";
		if (diag.severity == lsp::DIAGNOSTIC_ERROR)
		{
			severity = "E";
		}
		else if (diag.severity == lsp::DIAGNOSTIC_WARNING)
		{
			severity = "W";
		}
		else if (diag.severity == lsp::DIAGNOSTIC_INFO)
		{
			severity = "I";
		}
		if (i > 0) out.append_char('\n');
		(void)out.appendf(
			"%s:%d:%d: %s %s",
			rel,
			(long)(diag.start_line + 1),
			(long)(diag.start_character + 1),
			severity,
			diag.message
		);
		count++;
	}
	String content = ai_panel_truncate(alloc, out.str_view(), AI_PANEL_CONTEXT_DIAG_BYTES);
	out.free();
	AiContextItem item = {
		.kind = AiContextKind.DIAGNOSTICS,
		.path = rel.copy(alloc),
		.content = content,
		.start_line = 0,
		.end_line = 0,
	};
	String label = string::format(tmem, "Diagnostics (%d)", (long)count);
	app.ai_panel.add_chip(session, label, item);
}

fn void ai_panel_chip_add_open(App* app)
{
	if (!app || !app.ai_panel || !app.project) return;
	ai::AiPanelSession* session = app.ai_panel.active_session();
	if (!session) return;
	ai::AiRuntimeConfig* cfg = app.ai ? app.ai.runtime_config() : null;
	if (cfg == null || !cfg.context_open_files)
	{
		ai_panel_notify(app, "Open-file context is disabled in Settings > Integrations > AI");
		return;
	}
	Allocator alloc = app.ai_panel.allocator;
	int added       = 0;
	for (sz i = 0; i < app.project.cards.len() && added < AI_PANEL_CONTEXT_MAX_OPEN; i++)
	{
		FileCard* card = &app.project.cards[i];
		if (!card.open || !card.buffer || (int)i == app.project.focused) continue;
		String rel     = ai_panel_card_relative(alloc, app, card);
		String full    = card.buffer.slice(0, card.buffer.length(), alloc);
		String content = ai_panel_truncate(alloc, full, AI_PANEL_CONTEXT_OPEN_BYTES);
		full.free(alloc);
		AiContextItem item = {
			.kind = AiContextKind.OPEN_FILE,
			.path = rel,
			.content = content,
			.start_line = 0,
			.end_line = 0,
		};
		String label = string::format(tmem, "Open: %s", card.name);
		app.ai_panel.add_chip(session, label, item);
		added++;
	}
	if (added == 0) ai_panel_notify(app, "No other open cards");
}