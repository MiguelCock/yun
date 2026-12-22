module yun;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import std::math::geometry;
import yun::ai;
import yun::card;
import yun::commands;
import yun::editor;
import yun::imports;
import yun::language;
import yun::lsp;
import yun::project;
import yun::settings;
import yun::workspace;

const usz AI_PANEL_CONTEXT_FILE_BYTES    = 64 * 1024;
const usz AI_PANEL_CONTEXT_SELECTION     = 16 * 1024;
const usz AI_PANEL_CONTEXT_IMPORTS_BYTES = 16 * 1024;
const usz AI_PANEL_CONTEXT_DIAG_BYTES    = 16 * 1024;
const usz AI_PANEL_CONTEXT_OPEN_BYTES    = 32 * 1024;
const int AI_PANEL_CONTEXT_MAX_OPEN      = 8;
const int AI_PANEL_CONTEXT_MAX_DIAGS     = 32;
const int AI_PANEL_HISTORY_MESSAGES      = 20;

fn String ai_panel_truncate(Allocator allocator, String text, usz max_bytes)
{
	if (text.len <= max_bytes) return ai::ai_str_copy(allocator, text);
	usz end = max_bytes;
	while (end > 0 && (((int)text[end] & 0xC0) == 0x80)) end--;
	return string::format(allocator, "%s...", text[0:end]);
}

fn void ai_panel_context_push(
	Allocator allocator,
	List{AiContextItem}* out,
	AiContextKind kind,
	String path,
	String content,
	uint start_line,
	uint end_line
)
{
	AiContextItem item = {
		.kind = kind,
		.path = ai::ai_str_copy(allocator, path),
		.content = ai::ai_str_copy(allocator, content),
		.start_line = start_line,
		.end_line = end_line,
	};
	out.push(item);
}

fn void ai_panel_context_destroy(List{AiContextItem}* list, Allocator allocator)
{
	for (sz i = 0; i < list.len(); i++)
	{
		list.get_ref(i).destroy(allocator);
	}
	list.free();
}

fn void ai_panel_context_clone_item(Allocator allocator, List{AiContextItem}* out, AiContextItem* source)
{
	AiContextItem item = {
		.kind = source.kind,
		.path = ai::ai_str_copy(allocator, source.path),
		.content = ai::ai_str_copy(allocator, source.content),
		.start_line = source.start_line,
		.end_line = source.end_line,
	};
	out.push(item);
}

fn bool ai_panel_privacy_allows(ai::AiRuntimeConfig* cfg, AiContextKind kind)
{
	if (kind == AiContextKind.DIAGNOSTICS) return cfg != null && cfg.context_diagnostics;
	if (kind == AiContextKind.OPEN_FILE) return cfg != null && cfg.context_open_files;
	return true;
}

fn String ai_panel_card_relative(Allocator allocator, App* app, FileCard* card)
{
	if (!app.project || !card) return "";
	String abs = (String)card.path;
	if (app.project.root.len == 0) return abs.copy(allocator);
	return workspace::relative_path(allocator, (String)app.project.root, abs);
}

fn void ai_panel_add_chip_context(App* app, ai::AiPanelSession* session, List{AiContextItem}* out)
{
	if (!app || !session) return;
	ai::AiRuntimeConfig* cfg = app.ai ? app.ai.runtime_config() : null;
	for (sz i = 0; i < session.chips.len(); i++)
	{
		AiContextItem* item = &session.chips.get_ref(i).item;
		if (!ai_panel_privacy_allows(cfg, item.kind)) continue;
		ai_panel_context_clone_item(app.ai_panel.allocator, out, item);
	}
}

fn void ai_panel_add_card_context(App* app, List{AiContextItem}* out, int card_index, bool include_file)
{
	if (!app || !app.project || !app.ai_panel) return;
	if (card_index < 0 || card_index >= (int)app.project.cards.len()) return;
	FileCard* card = &app.project.cards[(sz)card_index];
	if (!card.buffer) return;
	Allocator alloc          = app.ai_panel.allocator;
	ai::AiRuntimeConfig* cfg = app.ai ? app.ai.runtime_config() : null;
	String rel               = ai_panel_card_relative(alloc, app, card);
	if (include_file)
	{
		String full    = card.buffer.slice(0, card.buffer.length(), alloc);
		String bounded = ai_panel_truncate(alloc, full, AI_PANEL_CONTEXT_FILE_BYTES);
		ai_panel_context_push(alloc, out, AiContextKind.FILE, rel, bounded, 0, 0);
		full.free(alloc);
		bounded.free(alloc);
	}
	usz sel_start = 0;
	usz sel_end   = 0;
	editor::selection_range(card.selection_anchor, card.cursor, &sel_start, &sel_end);
	if (sel_start < sel_end)
	{
		String selected = card.buffer.slice(sel_start, sel_end - sel_start, alloc);
		String bounded  = ai_panel_truncate(alloc, selected, AI_PANEL_CONTEXT_SELECTION);
		uint start_line = (uint)(card.buffer.line_of(sel_start) + 1);
		uint end_line   = (uint)(card.buffer.line_of(sel_end > sel_start ? sel_end - 1 : sel_start) + 1);
		ai_panel_context_push(alloc, out, AiContextKind.SELECTION, rel, bounded, start_line, end_line);
		selected.free(alloc);
		bounded.free(alloc);
	}
	if (cfg != null && cfg.context_imports && app.import_index)
	{
		imports::ImportRef[] refs = app.import_index.imports_for((String)card.path);
		if (refs.len > 0)
		{
			DString text;
			text.init(alloc, 128);
			int count = 0;
			for (usz i = 0; i < refs.len && count < 64; i++)
			{
				if (i > 0) text.append_char('\n');
				text.append_string(refs[i].specifier);
				text.append_string(" . ");
				if (refs[i].resolved && refs[i].target_path.len > 0)
				{
					String target_rel = "";
					if (app.project.root.len > 0)
					{
						target_rel = workspace::relative_path(tmem, (String)app.project.root, refs[i].target_path);
					}
					else
					{
						target_rel = refs[i].target_path;
					}
					text.append_string(target_rel);
				}
				else
				{
					text.append_string("(unresolved)");
				}
				count++;
			}
			String import_text = text.str_view();
			String bounded     = ai_panel_truncate(alloc, import_text, AI_PANEL_CONTEXT_IMPORTS_BYTES);
			ai_panel_context_push(alloc, out, AiContextKind.FILE, "imports", bounded, 0, 0);
			bounded.free(alloc);
			text.free();
		}
	}
	if (cfg != null && cfg.context_diagnostics)
	{
		lsp::LspDiagnostic[] diags = lsp::lsp_diagnostics_for((String)card.path);
		if (diags.len > 0)
		{
			DString text;
			text.init(alloc, 128);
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
				if (i > 0) text.append_char('\n');
				(void)text.appendf(
					"%s:%d:%d: %s %s",
					rel,
					(long)(diag.start_line + 1),
					(long)(diag.start_character + 1),
					severity,
					diag.message
				);
				count++;
			}
			String diag_text = text.str_view();
			String bounded   = ai_panel_truncate(alloc, diag_text, AI_PANEL_CONTEXT_DIAG_BYTES);
			ai_panel_context_push(alloc, out, AiContextKind.DIAGNOSTICS, rel, bounded, 0, 0);
			bounded.free(alloc);
			text.free();
		}
	}
	if (cfg != null && cfg.context_open_files)
	{
		int added = 0;
		for (sz i = 0; i < app.project.cards.len() && added < AI_PANEL_CONTEXT_MAX_OPEN; i++)
		{
			if ((int)i == card_index) continue;
			FileCard* other = &app.project.cards[i];
			if (!other.open || !other.buffer) continue;
			String other_rel = ai_panel_card_relative(alloc, app, other);
			String content   = other.buffer.slice(0, other.buffer.length(), alloc);
			String bounded   = ai_panel_truncate(alloc, content, AI_PANEL_CONTEXT_OPEN_BYTES);
			ai_panel_context_push(alloc, out, AiContextKind.OPEN_FILE, other_rel, bounded, 0, 0);
			other_rel.free(alloc);
			content.free(alloc);
			bounded.free(alloc);
			added++;
		}
	}
	rel.free(alloc);
}

fn void ai_panel_add_quick_context(App* app, List{AiContextItem}* out, int card_index)
{
	ai_panel_add_card_context(app, out, card_index, true);
}

fn String ai_panel_language_name(FileCard* card)
{
	if (!card) return "text";
	language::Language lang = language::language_for_path((String)card.path);
	if (lang == language::Language.NONE) return "text";
	String name = language::LANGUAGES[(int)lang].name;
	return name.len > 0 ? name : "text";
}

fn ai::AiPanelMode ai_panel_default_mode(App* app, ai::AiRuntimeConfig* cfg)
{
	if (!cfg) return ai::AiPanelMode.AGENT;
	AiError error    = { };
	bool provider_ok = cfg.validate_provider(ai::AiCapability.CHAT, &error);
	error.destroy(cfg.allocator);
	if (provider_ok) return ai::AiPanelMode.MODEL;
	if (cfg.has_agent) return ai::AiPanelMode.AGENT;
	return ai::AiPanelMode.MODEL;
}

fn void ai_panel_close(App* app)
{
	if (app && app.ai_panel)
	{
		app.ai_panel.close();
		focus_layout_sync(app);
	}
}

fn void ai_panel_ensure_agent_session(App* app, double now)
{
	if (!app || !app.ai_panel || !app.ai || !app.ai.enabled()) return;
	ai::AiPanel* panel          = app.ai_panel;
	ai::AiPanelSession* session = panel.active_session();
	if (!session || session.mode != ai::AiPanelMode.AGENT) return;
	if (session.remote_session_id.len > 0 || session.streaming || session.awaiting_session || session.awaiting_acp_init
		|| session.has_pending_prompt
		|| session.request.active()
		|| session.session_request.active()
		|| session.config_request.active()
		|| session.error.len > 0) return;
	if (!app.ai.runtime_config() || !app.ai.runtime_config().has_agent) return;
	AiError error = { };
	(void)panel.begin_agent_prompt(app.ai, panel.selected_session, "", null, (long)(now * 1000.0), &error);
	error.destroy(panel.allocator);
}

fn void ai_panel_pump_events(App* app, double now)
{
	if (!app || !app.ai_panel) return;
	ai::AiPanel* panel = app.ai_panel;
	if (panel.visible && app.ai && app.ai.enabled())
	{
		panel.sync_config(app.ai.runtime_config());
		ai_panel_ensure_agent_session(app, now);
	}
	bool active      = panel.has_active_work();
	bool visible_acp = panel.visible && app.ai && app.ai.enabled() && app.ai.acp_client() != null
		&& app.ai.acp_client().status != ai::AcpStatus.STOPPED;
	if (!active && !visible_acp) return;
	if (app.ai)
	{
		long now_ms = (long)(now * 1000.0);
		if (active)
		{
			panel.pump_and_consume(app.ai, now_ms);
		}
		else
		{
			panel.pump_idle_agent(app.ai, now_ms);
		}
		if (panel.visible && app.ai.enabled()) panel.sync_config(app.ai.runtime_config());
	}
	if (active) ai_panel_process_proposals(app);
}

fn void ai_panel_after_service_update(ai::AiPanel* panel, ai::AiService* service, long now_ms)
{
	if (!panel || !service) return;
	panel.reconcile_service(service, now_ms);
	if (panel.visible && service.enabled()) panel.sync_config(service.runtime_config());
}

fn void ai_panel_command_toggle(App* app, double now)
{
	if (!app || !app.ai_panel) return;
	ai::AiPanel* panel = app.ai_panel;
	if (panel.visible)
	{
		panel.close();
		focus_layout_sync(app);
		return;
	}
	app_open_ai_panel(app);
	if (app.ai && app.ai.enabled())
	{
		ai::AiRuntimeConfig* cfg = app.ai.runtime_config();
		if (panel.sessions.len() == 0 && panel.new_session(cfg, ai_panel_default_mode(app, cfg), "") < 0)
		{
			if (app.notifier) app.notifier.push("AI session limit reached");
		}
	}
	(void)now;
}

fn void ai_panel_command_new_session(App* app, double now)
{
	if (!app || !app.ai_panel) return;
	ai::AiPanel* panel = app.ai_panel;
	if (!app.ai || !app.ai.enabled())
	{
		app_open_ai_panel(app);
		if (app.notifier) app.notifier.push("AI is disabled; enable it in Settings > Integrations");
		return;
	}
	app_open_ai_panel(app);
	ai::AiRuntimeConfig* cfg    = app.ai.runtime_config();
	ai::AiPanelMode mode        = ai_panel_default_mode(app, cfg);
	ai::AiPanelSession* current = panel.active_session();
	if (current != null) mode = current.mode;
	if (panel.new_session(cfg, mode, "") < 0)
	{
		if (app.notifier) app.notifier.push("AI session limit reached");
	}
	(void)now;
}

fn void ai_panel_command_stop(App* app, double now)
{
	if (!app) return;
	long now_ms        = (long)(now * 1000.0);
	bool enabled       = app.ai != null && app.ai.enabled();
	bool stopped_panel = false;
	if (app.ai_inline) ai_inline_clear(app);
	if (app.ai_panel)
	{
		if (enabled && app.ai && app.ai_panel.has_active_work())
		{
			if (app.ai.http_client() != null) app.ai.cancel_http();
			if (app.ai.acp_client() != null) app.ai.cancel_acp();
		}
		stopped_panel = app.ai_panel.mark_all_stopped(app.ai, now_ms);
		app.ai_panel.show_diff = false;
	}
	if (enabled && app.ai) app.ai.stop();
	(void)stopped_panel;
	if (!enabled)
	{
		if (app.notifier) app.notifier.push("AI is disabled; enable it in Settings > Integrations");
		return;
	}
	if (app.notifier) app.notifier.push("AI stopped");
}

fn void ai_panel_command_quick(App* app, commands::CommandId id, double now)
{
	(void)ai_panel_quick_action(app, id, now);
}

fn ai::AiPanelSession* ai_panel_ensure_session(App* app)
{
	if (!app || !app.ai_panel || !app.ai) return null;
	ai::AiPanel* panel = app.ai_panel;
	if (panel.selected_session < 0 || panel.selected_session >= (int)panel.sessions.len())
	{
		ai::AiRuntimeConfig* cfg = app.ai.runtime_config();
		if (panel.new_session(cfg, ai_panel_default_mode(app, cfg), "") < 0) return null;
	}
	return panel.active_session();
}