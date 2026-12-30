module yun;

import std::io::path;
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

fn void ai_panel_resume_fail(App* app, String message)
{
	if (!app || !app.ai_panel) return;
	ai::AiPanel* panel = app.ai_panel;
	if (panel.active_session() != null)
	{
		panel.add_error(panel.selected_session, message);
	}
	else
	{
		ai_panel_notify(app, message);
	}
}

fn void ai_panel_resume_add_history_note(ai::AiPanel* panel, ai::AiPanelSession* session)
{
	if (!panel || !session || session.entries.len() > 0) return;
	ai::AiPanelEntry* note = ai::ai_panel_session_add_entry(
		panel.allocator,
		session,
		ai::AiPanelEntryKind.STATUS,
		"Resumed remote session: prior local transcript is unavailable; agent context continues."
	);
	if (note != null)
	{
		note.collapsed = false;
		panel.persist_dirty = true;
	}
}

fn bool ai_panel_queue_cross_project_resume(
	App* app,
	String id,
	String target_root,
	String agent_id,
	String title,
	double now
)
{
	ai::AiPanel* panel = app.ai_panel;
	ai_panel_persist_before_switch(app, now);
	panel.set_pending_resume(id, target_root, agent_id, title);
	panel.visible = true;
	panel.focused = true;
	panel.consumed = false;
	panel.persist_dirty = true;
	if (app.notifier)
	{
		String message = string::format(tmem, "Switching to project %s to resume session %s", target_root, id);
		app.notifier.push(message);
	}
	return true;
}

fn bool ai_panel_resume_session_in_project(App* app, String session_id, String project_root, double now)
{
	if (!app || !app.ai_panel) return false;
	String id = session_id.trim();
	if (!ai_panel_resume_id_valid(id))
	{
		ai_panel_resume_fail(app, "Enter a valid ACP session id (1-256 bytes, no controls)");
		return false;
	}
	if (!app.ai || !app.ai.enabled() || app.ai.runtime_config() == null)
	{
		ai_panel_resume_fail(app, "AI is disabled; enable it in Settings > Integrations");
		return false;
	}
	ai::AiRuntimeConfig* cfg = app.ai.runtime_config();
	if (!cfg.has_agent)
	{
		ai_panel_resume_fail(app, "No ACP agent configured; choose an agent in Settings > Integrations > AI");
		return false;
	}
	if (project_root.len == 0 || !path::is_dir((Path)project_root))
	{
		@pool()
		{
			String message = string::format(tmem, "Project folder no longer exists: %s", project_root);
			ai_panel_resume_fail(app, message);
		};
		return false;
	}
	String current_root = app.project ? (String)app.project.root : "";
	if (current_root.len > 0 && !ai::ai_session_catalog_path_eq(project_root, current_root))
	{
		ai::AiPanel* panel = app.ai_panel;
		String title       = string::format(tmem, "Resumed: %s", id[0:ai::ai_utf8_prefix_len_safe(id, 32)]);
		String root_copy   = project_root.copy(panel.allocator);
		bool queued        = ai_panel_queue_cross_project_resume(app, id, root_copy, cfg.agent_id, title, now);
		root_copy.free(panel.allocator);
		return queued;
	}
	return ai_panel_resume_session(app, id, now);
}

fn bool ai_panel_resume_pending_after_open(App* app, double now)
{
	if (!app || !app.ai_panel) return false;
	ai::AiPanel* panel = app.ai_panel;
	if (panel.pending_resume_id.len == 0) return false;
	String id     = panel.pending_resume_id.copy(panel.allocator);
	String target = panel.pending_resume_project.copy(panel.allocator);
	String agent  = panel.pending_resume_agent.copy(panel.allocator);
	String title  = panel.pending_resume_title.copy(panel.allocator);
	panel.clear_pending_resume();
	bool ok             = false;
	String current_root = app.project ? (String)app.project.root : "";
	if (target.len == 0 || current_root.len == 0 || !ai::ai_session_catalog_path_eq(current_root, target))
	{
		if (app.notifier) app.notifier.push("Project switch did not complete; session was not resumed");
	}
	else if (!app.ai || !app.ai.enabled() || app.ai.runtime_config() == null)
	{
		if (app.notifier) app.notifier.push("AI is disabled; enable it in Settings > Integrations");
	}
	else
	{
		ai::AiRuntimeConfig* cfg = app.ai.runtime_config();
		if (!cfg.has_agent)
		{
			ai_panel_notify(app, "No ACP agent configured; choose an agent in Settings > Integrations > AI");
		}
		else if (agent.len > 0 && cfg.agent_id.compare_to(agent) != 0)
		{
			ai_panel_notify(
				app,
				string::format(
					tmem,
					"Session belongs to ACP agent \"%s\", but current agent is \"%s\"; switch agents to resume it",
					agent,
					cfg.agent_id
				)
			);
		}
		else
		{
			if (title.len == 0)
			{
				usz cut         = ai::ai_utf8_prefix_len_safe(id, 32);
				String short_id = id[0:cut];
				title = string::format(panel.allocator, "Resumed: %s", short_id);
			}
			int session_index = panel.new_session(cfg, ai::AiPanelMode.AGENT, title);
			if (session_index < 0)
			{
				ai_panel_notify(app, "AI session limit reached");
			}
			else
			{
				ai_panel_resume_add_history_note(panel, panel.session_at(session_index));
				ai::AiError error = { };
				ok = panel.begin_resume_session(app.ai, session_index, id, (long)(now * 1000.0), &error);
				error.destroy(panel.allocator);
				if (ok)
				{
					panel.visible = true;
					panel.focused = true;
					panel.persist_dirty = true;
					ai_panel_catalog_record_session(app, panel.session_at(session_index), now);
				}
			}
		}
	}
	id.free(panel.allocator);
	target.free(panel.allocator);
	agent.free(panel.allocator);
	title.free(panel.allocator);
	return ok;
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
			ai_panel_catalog_record_session(app, session, now);
			return true;
		}
	}
	else
	{
		String catalog_title = "";
		if (ai_panel_catalog_available(app))
		{
			panel.session_catalog.ensure_loaded();
			String current_root = app.project ? (String)app.project.root : "";
			int catalog_index   = panel.session_catalog.find_entry(id, current_root, cfg.agent_id);
			if (catalog_index >= 0)
			{
				ai::AiSessionCatalogEntry* entry = panel.session_catalog.entry_at(catalog_index);
				if (entry != null)
				{
					if (entry.project_root.len == 0 || !path::is_dir((Path)entry.project_root))
					{
						@pool()
						{
							String message = string::format(
								tmem,
								"Project folder for session %s no longer exists: %s",
								id,
								entry.project_root
							);
							ai_panel_resume_fail(app, message);
						};
						return false;
					}
					if (entry.agent_id.len > 0 && entry.agent_id.compare_to(cfg.agent_id) != 0)
					{
						@pool()
						{
							String message = string::format(
								tmem,
								"Session belongs to ACP agent \"%s\", but current agent is \"%s\"; switch agents to resume it",
								entry.agent_id,
								cfg.agent_id
							);
							ai_panel_resume_fail(app, message);
						};
						return false;
					}
					if (current_root.len > 0 && !ai::ai_session_catalog_path_eq(entry.project_root, current_root))
					{
						String target_copy = entry.project_root.copy(panel.allocator);
						String agent_copy  = cfg.agent_id.copy(panel.allocator);
						String title_copy  = entry.title.copy(panel.allocator);
						bool queued = ai_panel_queue_cross_project_resume(
							app,
							id,
							target_copy,
							agent_copy,
							title_copy,
							now
						);
						target_copy.free(panel.allocator);
						agent_copy.free(panel.allocator);
						title_copy.free(panel.allocator);
						return queued;
					}
					if (entry.title.len > 0) catalog_title = entry.title.copy(tmem);
				}
			}
		}
		String title = catalog_title.len > 0
			? catalog_title
			: string::format(tmem, "Resumed: %s", id[0:ai::ai_utf8_prefix_len_safe(id, 32)]);
		session_index = panel.new_session(cfg, ai::AiPanelMode.AGENT, title);
		if (session_index < 0)
		{
			ai_panel_notify(app, "AI session limit reached");
			return false;
		}
	}
	ai_panel_resume_add_history_note(panel, panel.session_at(session_index));
	ai::AiError error = { };
	bool ok           = panel.begin_resume_session(app.ai, session_index, id, (long)(now * 1000.0), &error);
	error.destroy(panel.allocator);
	if (ok)
	{
		panel.visible = true;
		panel.focused = true;
		panel.persist_dirty = true;
		ai_panel_catalog_record_session(app, panel.session_at(session_index), now);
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