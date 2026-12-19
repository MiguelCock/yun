module yun;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::ai;
import yun::commands;
import yun::editor;
import yun::imports;
import yun::input;
import yun::language;
import yun::lsp;
import yun::project;
import yun::settings;
import yun::theme;
import yun::ui;

fn int ai_panel_cycle_agent_index(ai::AiRegistry* registry, String current)
{
	sz count = registry.agents.len();
	if (count == 0) return -1;
	for (sz i = 0; i < count; i++)
	{
		if (registry.agents.get(i).id.compare_to(current) == 0) return (int)((i + 1) % count);
	}
	return 0;
}

fn int ai_panel_cycle_provider_index(ai::AiRegistry* registry, String current)
{
	sz count = registry.providers.len();
	if (count == 0) return -1;
	for (sz i = 0; i < count; i++)
	{
		if (registry.providers.get(i).id.compare_to(current) == 0) return (int)((i + 1) % count);
	}
	return 0;
}

fn int ai_panel_cycle_model_index(ai::AiRegistry* registry, String provider_id, String current)
{
	sz count = registry.models.len();
	if (count == 0) return -1;
	int first         = -1;
	int previous      = -1;
	int current_index = -1;
	int matches       =  0;
	for (sz i = 0; i < count; i++)
	{
		ai::AiModelInfo model = registry.models.get(i);
		if (model.provider_id.compare_to(provider_id) != 0) continue;
		if (first < 0) first = (int)i;
		if (model.id.compare_to(current) == 0) current_index = (int)i;
		if (current_index < 0) previous = (int)i;
		matches++;
	}
	if (matches == 0) return -1;
	if (current_index >= 0)
	{
		for (sz i = (sz)(current_index + 1); i < count; i++)
		{
			if (registry.models.get(i).provider_id.compare_to(provider_id) == 0) return (int)i;
		}
		return first;
	}
	return first;
}

fn void ai_panel_apply_selector_change(App* app, long now_ms)
{
	if (!app || !app.ai) return;
	if (app.ai.runtime_config() != null)
	{
		app.ai.apply_settings(&app.config.settings, (String)app.project.root);
	}
	if (app.ai_panel) ai_panel_after_service_update(app.ai_panel, app.ai, now_ms);
}

fn void ai_panel_cycle_selector(App* app, int which, double now)
{
	(void)now;
	if (!app || !app.ai_panel || !app.ai || !app.ai.enabled()) return;
	ai::AiPanelSession* session = app.ai_panel.active_session();
	if (!session) return;
	ai::AiRegistry* registry = &app.ai.registry;
	if (!app.ai.registry_initialized || !registry) return;
	if (session.mode == ai::AiPanelMode.AGENT)
	{
		if (which != 0) return;
		int index = ai_panel_cycle_agent_index(registry, session.agent_id);
		if (index < 0) return;
		ai::AiAgentProfile profile = registry.agents.get((sz)index);
		app.config.settings.set_string(settings::SettingId.AI_AGENT, profile.id, settings::SettingLayer.GLOBAL);
		app.config.save_global();
		ai_panel_apply_selector_change(app, (long)(now * 1000.0));
		return;
	}
	if (which == 0)
	{
		int index = ai_panel_cycle_provider_index(registry, session.provider_id);
		if (index < 0) return;
		ai::AiProviderInfo provider = registry.providers.get((sz)index);
		app.config.settings.set_string(settings::SettingId.AI_PROVIDER, provider.id, settings::SettingLayer.GLOBAL);
		app.config.save_global();
		ai_panel_apply_selector_change(app, (long)(now * 1000.0));
		return;
	}
	int model_index = ai_panel_cycle_model_index(registry, session.provider_id, session.model_id);
	if (model_index < 0)
	{
		ai_panel_notify(app, "No registered models for this provider; set ai.model in Settings");
		return;
	}
	ai::AiModelInfo model = registry.models.get((sz)model_index);
	app.config.settings.set_string(settings::SettingId.AI_MODEL, model.id, settings::SettingLayer.GLOBAL);
	app.config.save_global();
	ai_panel_apply_selector_change(app, (long)(now * 1000.0));
}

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