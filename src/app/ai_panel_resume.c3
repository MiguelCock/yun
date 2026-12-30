module yun;

import yun::ai;
import yun::settings;

fn bool ai_panel_resume_id_valid(String id)
{
	if (id.len == 0 || id.len > ai::AI_PERSIST_ID_BYTES) return false;
	for (usz i = 0; i < id.len; i++)
	{
		int code = (int)id[i] & 0xFF;
		if (code < 32 || code == 127) return false;
	}
	return true;
}

fn int ai_panel_find_resumable_session(ai::AiPanel* panel, String id)
{
	if (!panel) return -1;
	if (panel.selected_session >= 0 && panel.selected_session < (int)panel.sessions.len())
	{
		ai::AiPanelSession* selected = panel.session_at(panel.selected_session);
		if (selected != null && selected.mode == ai::AiPanelMode.AGENT && selected.remote_session_id.compare_to(
			id
		) == 0)
		{
			return panel.selected_session;
		}
	}
	for (sz i = 0; i < panel.sessions.len(); i++)
	{
		ai::AiPanelSession* session = panel.sessions.get_ref(i);
		if (session.mode == ai::AiPanelMode.AGENT && session.remote_session_id.compare_to(id) == 0)
		{
			return (int)i;
		}
	}
	return -1;
}

fn bool ai_panel_resume_session(App* app, String session_id, double now)
{
	if (!app || !app.ai_panel) return false;
	ai::AiPanel* panel = app.ai_panel;
	String id          = session_id.trim();
	if (!ai_panel_resume_id_valid(id))
	{
		if (panel.active_session() != null)
		{
			panel.add_error(panel.selected_session, "Enter a valid ACP session id (1-256 bytes, no controls)");
		}
		else
		{
			ai_panel_notify(app, "Enter a valid ACP session id");
		}
		return false;
	}
	if (!app.ai || !app.ai.enabled() || app.ai.runtime_config() == null)
	{
		if (panel.active_session() != null)
		{
			panel.add_error(panel.selected_session, "AI is disabled; enable it in Settings > Integrations");
		}
		else
		{
			ai_panel_notify(app, "AI is disabled; enable it in Settings > Integrations");
		}
		return false;
	}
	ai::AiRuntimeConfig* cfg = app.ai.runtime_config();
	if (!cfg.has_agent)
	{
		if (panel.active_session() != null)
		{
			panel.add_error(
				panel.selected_session,
				"No ACP agent configured; choose an agent in Settings > Integrations > AI"
			);
		}
		else
		{
			ai_panel_notify(app, "No ACP agent configured; choose an agent in Settings > Integrations > AI");
		}
		return false;
	}
	int existing      = ai_panel_find_resumable_session(panel, id);
	int session_index = existing;
	if (session_index >= 0)
	{
		panel.select_session(session_index);
		ai::AiPanelSession* session = panel.session_at(session_index);
		if (!session) return false;
		if (ai::ai_panel_session_active_work(session))
		{
			ai_panel_notify(app, "Session is already active or loading");
			return false;
		}
		ai::AcpClient* client = app.ai.acp_client();
		if (client != null && client.status == ai::AcpStatus.READY && client.session_id.compare_to(id) == 0)
		{
			ai::ai_str_clear(&session.error, panel.allocator);
			ai::ai_panel_safe_set(&session.status, panel.allocator, "Session resumed");
			panel.persist_dirty = true;
			return true;
		}
	}
	else
	{
		usz cut         = ai::ai_utf8_prefix_len_safe(id, 32);
		String short_id = id[0:cut];
		String title    = string::format(tmem, "Resumed: %s", short_id);
		session_index = panel.new_session(cfg, ai::AiPanelMode.AGENT, title);
		if (session_index < 0)
		{
			ai_panel_notify(app, "AI session limit reached");
			return false;
		}
	}
	ai::AiError error = { };
	bool ok           = panel.begin_resume_session(app.ai, session_index, id, (long)(now * 1000.0), &error);
	error.destroy(panel.allocator);
	if (ok)
	{
		panel.visible = true;
		panel.focused = true;
		panel.persist_dirty = true;
	}
	return ok;
}

fn void ai_panel_open_resume_chooser(App* app)
{
	if (!app || !app.ai_panel) return;
	if (!app.ai || !app.ai.enabled() || app.ai.runtime_config() == null)
	{
		ai_panel_notify(app, "AI is disabled; enable it in Settings > Integrations");
		return;
	}
	if (!app.ai.runtime_config().has_agent)
	{
		ai_panel_notify(app, "No ACP agent configured; choose an agent in Settings > Integrations > AI");
		return;
	}
	ai_panel_open_chooser(app, ai::AiPanelChooserKind.RESUME);
}