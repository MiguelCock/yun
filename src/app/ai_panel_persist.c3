module yun;

import yun::ai;
import yun::project;
import yun::settings;

const long AI_PANEL_PERSIST_INTERVAL_MS = 2000;

fn bool ai_panel_persist_enabled(App* app)
{
	if (!app || !app.ai_panel || !app.project || app.project.root.len == 0) return false;
	if (!app.project_open || !*app.project_open) return false;
	if (app.suppress_workspace_save) return false;
	if (!app.config) return false;
	return app.config.settings.get_bool(settings::SettingId.AI_PERSIST_SESSIONS);
}

fn bool ai_panel_persist_save_now(App* app, double now)
{
	if (!ai_panel_persist_enabled(app)) return false;
	long now_ms = (long)(now * 1000.0);
	bool ok     = app.ai_panel.save_sessions((String)app.project.root);
	ai_panel_catalog_record_all(app, now);
	app.ai_panel.persist_last_ms = now_ms;
	return ok;
}

fn void ai_panel_persist_tick(App* app, double now)
{
	if (!ai_panel_persist_enabled(app)) return;
	ai::AiPanel* panel = app.ai_panel;
	if (!panel.persist_dirty) return;
	long now_ms = (long)(now * 1000.0);
	if (panel.persist_last_ms >= 0 && now_ms >= panel.persist_last_ms
		&& now_ms - panel.persist_last_ms < AI_PANEL_PERSIST_INTERVAL_MS) return;
	(void)ai_panel_persist_save_now(app, now);
}

fn void ai_panel_persist_detach_live(App* app, double now)
{
	if (!app) return;
	ai_panel_catalog_record_all(app, now);
	if (app.ai)
	{
		if (app.ai.http_client() != null) app.ai.cancel_http();
		if (app.ai.acp_client() != null) app.ai.cancel_acp();
	}
	if (app.ai_panel)
	{
		app.ai_panel.mark_all_stopped(app.ai, (long)(now * 1000.0));
		app.ai_panel.clear_all_sessions();
		app.ai_panel.persist_dirty = false;
		app.ai_panel.persist_last_ms = -1;
	}
	if (app.ai) app.ai.stop();
}

fn void ai_panel_persist_restore_project(App* app, double now)
{
	if (!app || !app.ai_panel || !app.project || !app.config) return;
	if (app.project.root.len == 0) return;
	if (!app.config.settings.get_bool(settings::SettingId.AI_PERSIST_SESSIONS)) return;
	ai::AiPanel* panel = app.ai_panel;
	bool restored      = panel.load_sessions((String)app.project.root);
	panel.persist_last_ms = (long)(now * 1000.0);
	if (!restored) return;
	if (app.ai && app.ai.enabled() && app.ai.runtime_config() != null)
	{
		ai::AiRuntimeConfig* cfg = app.ai.runtime_config();
		panel.sync_config(cfg);
		for (sz i = 0; i < panel.sessions.len(); i++)
		{
			ai::AiPanelSession* session = panel.sessions.get_ref(i);
			bool has_transcript         = session.entries.len() > 0 || session.remote_session_id.len > 0;
			if (!has_transcript) continue;
			if (session.mode == ai::AiPanelMode.AGENT && !cfg.has_agent)
			{
				panel.add_error(
					(int)i,
					"Restored session has no configured ACP agent; choose an agent in Settings > Integrations > AI or start a new thread."
				);
			}
			else if (session.mode == ai::AiPanelMode.MODEL && (!cfg.has_provider || !cfg.has_model))
			{
				panel.add_error(
					(int)i,
					"Restored session has no configured built-in model; configure Settings > Integrations > AI or start a new thread."
				);
			}
		}
		panel.persist_dirty = false;
		ai_panel_catalog_record_all(app, now);
	}
}

fn void ai_panel_persist_before_switch(App* app, double now)
{
	if (!app) return;
	if (ai_panel_persist_enabled(app))
	{
		(void)ai_panel_persist_save_now(app, now);
	}
	ai_panel_persist_detach_live(app, now);
}

fn void ai_panel_persist_reset_project(App* app, double now)
{
	ai_panel_persist_detach_live(app, now);
}