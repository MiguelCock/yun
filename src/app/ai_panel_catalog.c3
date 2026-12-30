module yun;

import std::io::path;
import yun::ai;
import yun::project;
import yun::recovery;
import yun::settings;

fn bool ai_panel_catalog_enabled(App* app)
{
	if (!app || !app.ai_panel || !app.config || !app.project) return false;
	if (app.project.root.len == 0) return false;
	return app.config.settings.get_bool(settings::SettingId.AI_PERSIST_SESSIONS);
}

fn void ai_panel_catalog_record_session(App* app, ai::AiPanelSession* session, double now)
{
	if (!ai_panel_catalog_enabled(app) || !session || !app.ai_panel.visible) return;
	if (session.mode != ai::AiPanelMode.AGENT) return;
	if (session.remote_session_id.len == 0 || session.agent_id.len == 0) return;
	ai::AiPanel* panel = app.ai_panel;
	String title       = session.title.len > 0
		? session.title
		: string::format(tmem, "Session %s", session.remote_session_id);
	panel.session_catalog.upsert(
		session.remote_session_id,
		session.agent_id,
		(String)app.project.root,
		title,
		(long)(now * 1000.0)
	);
	(void)panel.session_catalog.save();
}

fn void ai_panel_catalog_record_all(App* app, double now)
{
	if (!ai_panel_catalog_enabled(app) || !app.ai_panel.visible) return;
	ai::AiPanel* panel = app.ai_panel;
	bool recorded      = false;
	for (sz i = 0; i < panel.sessions.len(); i++)
	{
		ai::AiPanelSession* session = panel.sessions.get_ref(i);
		if (session.mode != ai::AiPanelMode.AGENT) continue;
		if (session.remote_session_id.len == 0 || session.agent_id.len == 0) continue;
		String title = session.title.len > 0
			? session.title
			: string::format(tmem, "Session %s", session.remote_session_id);
		panel.session_catalog.upsert(
			session.remote_session_id,
			session.agent_id,
			(String)app.project.root,
			title,
			(long)(now * 1000.0)
		);
		recorded = true;
	}
	if (recorded) (void)panel.session_catalog.save();
}

fn bool ai_panel_catalog_available(App* app)
{
	if (!app || !app.ai_panel || !app.config || !app.project) return false;
	return app.config.settings.get_bool(settings::SettingId.AI_PERSIST_SESSIONS);
}

fn int ai_panel_catalog_other_count(App* app, ai::AiPanel* panel)
{
	if (!ai_panel_catalog_available(app)) return 0;
	panel.session_catalog.ensure_loaded();
	String root = (String)app.project.root;
	int count   = 0;
	for (sz i = 0; i < panel.session_catalog.entries.len(); i++)
	{
		ai::AiSessionCatalogEntry* entry = panel.session_catalog.entries.get_ref(i);
		if (root.len > 0 && ai::ai_session_catalog_path_eq(entry.project_root, root)) continue;
		count++;
	}
	return count;
}

fn ai::AiSessionCatalogEntry* ai_panel_catalog_other_at(App* app, ai::AiPanel* panel, int index)
{
	if (!ai_panel_catalog_available(app) || index < 0) return null;
	panel.session_catalog.ensure_loaded();
	String root = (String)app.project.root;
	int seen    = 0;
	for (sz i = 0; i < panel.session_catalog.entries.len(); i++)
	{
		ai::AiSessionCatalogEntry* entry = panel.session_catalog.entries.get_ref(i);
		if (root.len > 0 && ai::ai_session_catalog_path_eq(entry.project_root, root)) continue;
		if (seen == index) return entry;
		seen++;
	}
	return null;
}

fn void ai_panel_cancel_pending_resume(App* app, String message)
{
	if (!app || !app.ai_panel) return;
	app.ai_panel.clear_pending_resume();
	if (message.len > 0 && app.notifier) app.notifier.push(message);
}

fn void ai_panel_begin_pending_project_switch(Shell* s)
{
	if (!s || !s.app.ai_panel) return;
	ai::AiPanel* panel = s.app.ai_panel;
	if (!panel.pending_resume_project_switch || s.opening) return;
	String target = panel.pending_resume_project;
	if (target.len == 0 || !path::is_dir((Path)target))
	{
		ai_panel_cancel_pending_resume(&s.app, "Could not resume session: project folder no longer exists");
		return;
	}
	if (s.project_open)
	{
		(void)recovery::checkpoint(&s.project, &s.canvas, &s.console_manager, !s.app.suppress_workspace_save);
	}
	close_overlays(&s.app);
	s.ui_mode = UiMode.MOVE;
	s.project.clear_selection();
	s.open_job = project::open_job_create(s.project.allocator, &s.project, target);
	s.opening = true;
	panel.pending_resume_project_switch = false;
}