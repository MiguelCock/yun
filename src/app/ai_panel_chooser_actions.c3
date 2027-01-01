module yun;

import yun::ai;
import yun::settings;

fn void ai_panel_apply_selector_change(App* app, long now_ms)
{
	if (!app || !app.ai) return;
	if (app.ai.runtime_config() != null)
	{
		app.ai.apply_settings(&app.config.settings, (String)app.project.root);
	}
	if (app.ai_panel) ai_panel_after_service_update(app.ai_panel, app.ai, now_ms);
}

fn bool ai_panel_apply_acp_config(App* app, int session_index, String config_id, String value)
{
	if (!app || !app.ai_panel || !app.ai) return false;
	ai::AiPanel* panel          = app.ai_panel;
	ai::AiPanelSession* session = panel.session_at(session_index);
	if (!session) return false;
	if (!app.ai.enabled() || app.ai.runtime_config() == null)
	{
		ai_panel_notify(app, "AI is disabled; enable it in Settings > Integrations");
		return false;
	}
	if (session.mode != ai::AiPanelMode.AGENT)
	{
		ai_panel_notify(app, "ACP config options are only available in agent threads");
		return false;
	}
	if (session.remote_session_id.len == 0 || app.ai.acp_client() == null
		|| app.ai.acp_client().status != ai::AcpStatus.READY)
	{
		panel.add_error(session_index, "ACP session is not ready yet; wait for the agent to connect");
		return false;
	}
	if (session.config_request.active())
	{
		ai_panel_notify(app, "AI config update is already in progress");
		return false;
	}
	ai::AiRequestRef ref = app.ai.acp_set_config_option(session.remote_session_id, config_id, value);
	if (!ref.active())
	{
		ai::AiError* last  = app.ai.last_error();
		ai::AcpClient* acp = app.ai.acp_client();
		String message     = last != null && last.message.len > 0
			? last.message
			: (acp != null && acp.last_error.len > 0 ? acp.last_error : "Could not update ACP config option");
		String copy        = message.copy(panel.allocator);
		panel.add_error(session_index, copy);
		copy.free(panel.allocator);
		return false;
	}
	session.config_request = ref;
	return true;
}

fn void ai_panel_reset_agent_session(ai::AiPanelSession* session, Allocator allocator)
{
	if (!session) return;
	ai::ai_str_set(&session.remote_session_id, allocator, "");
	ai::ai_str_set(&session.error, allocator, "");
	ai::ai_str_set(&session.status, allocator, "");
	session.set_config_options(null);
	session.set_available_commands(null);
	session.awaiting_acp_init = false;
	session.awaiting_session = false;
	session.init_request_id = -1;
	session.session_request = ai::ai_request_none();
	session.config_request = ai::ai_request_none();
	session.acp_generation = 0;
}

fn void ai_panel_open_chooser(App* app, ai::AiPanelChooserKind kind)
{
	if (!app || !app.ai_panel) return;
	ai::AiPanel* panel = app.ai_panel;
	if (!app.ai || !app.ai.enabled())
	{
		ai_panel_notify(app, "AI is disabled; enable it in Settings > Integrations");
		return;
	}
	if (kind == ai::AiPanelChooserKind.CONTEXT && panel.active_session() == null)
	{
		(void)ai_panel_ensure_session(app);
	}
	ai::AiPanelSession* session = panel.session_at(panel.selected_session);
	bool no_session_ok          = kind == ai::AiPanelChooserKind.AGENT || kind == ai::AiPanelChooserKind.PROVIDER
		|| kind == ai::AiPanelChooserKind.NEW_THREAD
		|| kind == ai::AiPanelChooserKind.RESUME;
	if (session == null && !no_session_ok)
	{
		ai_panel_notify(app, "Start a thread first");
		return;
	}
	int count = ai_panel_chooser_count(app, panel, session, kind);
	if (ai_panel_chooser_filterable(kind)) ai::ai_panel_chooser_filter_clear(panel, panel.allocator);
	count = ai_panel_chooser_count(app, panel, session, kind);
	if (count <= 0 && kind != ai::AiPanelChooserKind.RESUME)
	{
		String message = "No options available";
		switch (kind)
		{
			case ai::AiPanelChooserKind.NEW_THREAD:
				message = "No agents or built-in model configured";
			case ai::AiPanelChooserKind.ACP_MODEL:
				message = "No ACP model options advertised";
			case ai::AiPanelChooserKind.ACP_MODE:
				message = "No ACP mode options advertised";
			case ai::AiPanelChooserKind.ACP_VARIANT:
				message = "No ACP effort/variant options advertised";
			case ai::AiPanelChooserKind.MODEL:
				message = "No registered models for this provider; set the Built-in model id in Settings";
			default:
				break;
		}
		ai_panel_notify(app, message);
		return;
	}
	panel.close_popups();
	panel.chooser_open = true;
	panel.chooser_kind = kind;
	panel.chooser_session_index = panel.selected_session;
	panel.chooser_selected = ai_panel_chooser_current_index(app, panel, session, kind);
	if (panel.chooser_selected < 0) panel.chooser_selected = 0;
	if (count > 0 && panel.chooser_selected >= count) panel.chooser_selected = count - 1;
	if (count <= 0) panel.chooser_selected = 0;
	panel.chooser_scroll = 0;
	panel.chooser_wheel_accum = 0.0f;
	if (panel.chooser_selected >= 6) panel.chooser_scroll = panel.chooser_selected - 5;
}

fn bool ai_panel_chooser_apply(App* app, int index, double now)
{
	if (!app || !app.ai_panel) return false;
	ai::AiPanel* panel          = app.ai_panel;
	ai::AiPanelChooserKind kind = panel.chooser_kind;
	ai::AiPanelSession* session = panel.session_at(panel.chooser_session_index);
	String label                = "";
	String description          = "";
	String value                = "";
	if (!ai_panel_chooser_option(tmem, app, panel, session, kind, index, &label, &description, &value))
	{
		return false;
	}
	if (kind == ai::AiPanelChooserKind.RESUME)
	{
		String id_copy = value.copy(panel.allocator);
		panel.chooser_open = false;
		panel.chooser_kind = ai::AiPanelChooserKind.NONE;
		ai::ai_panel_chooser_filter_clear(panel, panel.allocator);
		bool ok = ai_panel_resume_session(app, id_copy, now);
		id_copy.free(panel.allocator);
		return ok;
	}
	if (kind == ai::AiPanelChooserKind.CONTEXT)
	{
		panel.chooser_open = false;
		panel.chooser_kind = ai::AiPanelChooserKind.NONE;
		if (value.compare_to("file") == 0)
		{
			ai_panel_chip_add_file(app);
		}
		else if (value.compare_to("selection") == 0)
		{
			ai_panel_chip_add_selection(app);
		}
		else if (value.compare_to("diagnostics") == 0)
		{
			ai_panel_chip_add_diagnostics(app);
		}
		else
		{
			ai_panel_chip_add_open(app);
		}
		return true;
	}
	if (kind == ai::AiPanelChooserKind.NEW_THREAD)
	{
		bool builtin      = value.compare_to("__builtin__") == 0;
		String value_copy = value.copy(panel.allocator);
		panel.chooser_open = false;
		panel.chooser_kind = ai::AiPanelChooserKind.NONE;
		if (!builtin)
		{
			app.config.settings.set_string(settings::SettingId.AI_AGENT, value_copy, settings::SettingLayer.GLOBAL);
			app.config.save_global();
			ai_panel_apply_selector_change(app, (long)(now * 1000.0));
		}
		ai::AiRuntimeConfig* cfg = app.ai.runtime_config();
		ai::AiPanelMode mode     = builtin ? ai::AiPanelMode.MODEL : ai::AiPanelMode.AGENT;
		if (panel.new_session(cfg, mode, "") < 0)
		{
			ai_panel_notify(app, "AI session limit reached");
		}
		value_copy.free(panel.allocator);
		return true;
	}
	if (kind == ai::AiPanelChooserKind.AGENT || kind == ai::AiPanelChooserKind.PROVIDER
		|| kind == ai::AiPanelChooserKind.MODEL)
	{
		String value_copy  = value.copy(panel.allocator);
		bool agent_changed = kind == ai::AiPanelChooserKind.AGENT && session != null && session.agent_id.compare_to(
			value_copy
		) != 0;
		panel.chooser_open = false;
		panel.chooser_kind = ai::AiPanelChooserKind.NONE;
		if (kind == ai::AiPanelChooserKind.AGENT)
		{
			app.config.settings.set_string(settings::SettingId.AI_AGENT, value_copy, settings::SettingLayer.GLOBAL);
		}
		else if (kind == ai::AiPanelChooserKind.PROVIDER)
		{
			app.config.settings.set_string(settings::SettingId.AI_PROVIDER, value_copy, settings::SettingLayer.GLOBAL);
		}
		else
		{
			app.config.settings.set_string(settings::SettingId.AI_MODEL, value_copy, settings::SettingLayer.GLOBAL);
		}
		app.config.save_global();
		ai_panel_apply_selector_change(app, (long)(now * 1000.0));
		if (agent_changed) ai_panel_reset_agent_session(session, panel.allocator);
		value_copy.free(panel.allocator);
		return true;
	}
	ai::AcpConfigOption* option = ai_panel_acp_option(session, kind);
	if (!option) return false;
	String config_id  = option.id.copy(panel.allocator);
	String value_copy = value.copy(panel.allocator);
	int session_index = panel.chooser_session_index;
	panel.chooser_open = false;
	panel.chooser_kind = ai::AiPanelChooserKind.NONE;
	bool ok = ai_panel_apply_acp_config(app, session_index, config_id, value_copy);
	config_id.free(panel.allocator);
	value_copy.free(panel.allocator);
	return ok;
}