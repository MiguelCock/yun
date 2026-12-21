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

fn ai::AcpConfigOption* ai_panel_acp_option(ai::AiPanelSession* session, ai::AiPanelChooserKind kind)
{
	if (!session) return null;
	if (kind == ai::AiPanelChooserKind.ACP_MODEL) return ai::acp_config_options_find_model(&session.config_options);
	if (kind == ai::AiPanelChooserKind.ACP_MODE) return ai::acp_config_options_find_mode(&session.config_options);
	if (kind == ai::AiPanelChooserKind.ACP_VARIANT) return ai::acp_config_options_find_variant(&session.config_options);
	return null;
}

fn bool ai_panel_cycle_acp_config(App* app, ai::AiPanelChooserKind kind, double now)
{
	(void)now;
	if (!app || !app.ai_panel) return false;
	ai::AiPanel* panel          = app.ai_panel;
	ai::AiPanelSession* session = panel.active_session();
	if (!session || session.mode != ai::AiPanelMode.AGENT)
	{
		if (session != null) ai_panel_notify(app, "ACP options are only available in agent threads");
		return false;
	}
	ai::AcpConfigOption* option = ai_panel_acp_option(session, kind);
	if (!option || option.values.len() == 0)
	{
		String message = "No ACP config options advertised";
		if (kind == ai::AiPanelChooserKind.ACP_MODEL)
		{
			message = "No ACP model options advertised";
		}
		else if (kind == ai::AiPanelChooserKind.ACP_MODE)
		{
			message = "No ACP mode options advertised";
		}
		else if (kind == ai::AiPanelChooserKind.ACP_VARIANT)
		{
			message = "No ACP effort/variant options advertised";
		}
		ai_panel_notify(app, message);
		return false;
	}
	sz current = -1;
	for (sz i = 0; i < option.values.len(); i++)
	{
		if (option.values.get_ref(i).value.compare_to(option.current_value) == 0)
		{
			current = i;
			break;
		}
	}
	sz next          = (current + 1) % option.values.len();
	String value     = option.values.get_ref(next).value.copy(panel.allocator);
	String config_id = option.id.copy(panel.allocator);
	bool ok          = ai_panel_apply_acp_config(app, panel.selected_session, config_id, value);
	config_id.free(panel.allocator);
	value.free(panel.allocator);
	return ok;
}

fn void ai_panel_cycle_selector(App* app, int which, double now)
{
	if (!app || !app.ai_panel || !app.ai || !app.ai.enabled()) return;
	ai::AiPanelSession* session = app.ai_panel.active_session();
	if (!session) return;
	ai::AiRegistry* registry = &app.ai.registry;
	if (!app.ai.registry_initialized || !registry) return;
	if (session.mode == ai::AiPanelMode.AGENT)
	{
		if (which == 1)
		{
			(void)ai_panel_cycle_acp_config(app, ai::AiPanelChooserKind.ACP_MODEL, now);
			return;
		}
		if (which == 2)
		{
			(void)ai_panel_cycle_acp_config(app, ai::AiPanelChooserKind.ACP_MODE, now);
			return;
		}
		if (which == 3)
		{
			(void)ai_panel_cycle_acp_config(app, ai::AiPanelChooserKind.ACP_VARIANT, now);
			return;
		}
		if (which != 0) return;
		int index = ai_panel_cycle_agent_index(registry, session.agent_id);
		if (index < 0) return;
		ai::AiAgentProfile profile = registry.agents.get((sz)index);
		bool changed               = session.agent_id.compare_to(profile.id) != 0;
		app.config.settings.set_string(settings::SettingId.AI_AGENT, profile.id, settings::SettingLayer.GLOBAL);
		app.config.save_global();
		ai_panel_apply_selector_change(app, (long)(now * 1000.0));
		if (changed) ai_panel_reset_agent_session(session, app.ai_panel.allocator);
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
	if (which != 1) return;
	int model_index = ai_panel_cycle_model_index(registry, session.provider_id, session.model_id);
	if (model_index < 0)
	{
		ai_panel_notify(app, "No registered models for this provider; set the Built-in model id in Settings");
		return;
	}
	ai::AiModelInfo model = registry.models.get((sz)model_index);
	app.config.settings.set_string(settings::SettingId.AI_MODEL, model.id, settings::SettingLayer.GLOBAL);
	app.config.save_global();
	ai_panel_apply_selector_change(app, (long)(now * 1000.0));
}

fn bool ai_panel_builtin_model_ready(App* app)
{
	if (!app || !app.ai || !app.ai.enabled() || app.ai.runtime_config() == null) return false;
	ai::AiRuntimeConfig* cfg = app.ai.runtime_config();
	ai::AiError error        = { };
	bool ok                  = cfg.validate_provider(ai::AiCapability.CHAT, &error);
	error.destroy(cfg.allocator);
	return ok;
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

fn int ai_panel_chooser_count(App* app, ai::AiPanel* panel, ai::AiPanelSession* session, ai::AiPanelChooserKind kind)
{
	if (!app || !app.ai_panel) return 0;
	switch (kind)
	{
		case ai::AiPanelChooserKind.NEW_THREAD:
			if (!app.ai || !app.ai.registry_initialized) return 0;
			return (int)app.ai.registry.agents.len() + (ai_panel_builtin_model_ready(app) ? 1 : 0);
		case ai::AiPanelChooserKind.AGENT:
			if (!app.ai || !app.ai.registry_initialized) return 0;
			return (int)app.ai.registry.agents.len();
		case ai::AiPanelChooserKind.PROVIDER:
			if (!app.ai || !app.ai.registry_initialized) return 0;
			return (int)app.ai.registry.providers.len();
		case ai::AiPanelChooserKind.MODEL:
			if (!app.ai || !app.ai.registry_initialized || !session) return 0;
			int count = 0;
			for (sz i = 0; i < app.ai.registry.models.len(); i++)
			{
				if (app.ai.registry.models.get(i).provider_id.compare_to(session.provider_id) == 0) count++;
			}
			return count;
		case ai::AiPanelChooserKind.ACP_MODEL:
		case ai::AiPanelChooserKind.ACP_MODE:
		case ai::AiPanelChooserKind.ACP_VARIANT:
			if (!session) return 0;
			ai::AcpConfigOption* option = ai_panel_acp_option(session, kind);
			return option != null ? (int)option.values.len() : 0;
		case ai::AiPanelChooserKind.CONTEXT:
			return 4;
		case ai::AiPanelChooserKind.NONE:
			return 0;
	}
}

fn bool ai_panel_chooser_option(
	Allocator allocator,
	App* app,
	ai::AiPanel* panel,
	ai::AiPanelSession* session,
	ai::AiPanelChooserKind kind,
	int index,
	String* label,
	String* description,
	String* value
)
{
	*label = "";
	*description = "";
	*value = "";
	switch (kind)
	{
		case ai::AiPanelChooserKind.NEW_THREAD:
			if (!app.ai || !app.ai.registry_initialized) return false;
			int agent_count = (int)app.ai.registry.agents.len();
			if (index >= 0 && index < agent_count)
			{
				ai::AiAgentProfile agent = app.ai.registry.agents.get((sz)index);
				String name              = agent.display_name.len > 0 ? agent.display_name : agent.id;
				*label = ai_panel_sanitize_line(allocator, name);
				*description = ai_panel_sanitize_line(allocator, agent.id);
				if (agent.command.len > 0)
				{
					*description = string::format(allocator, "ACP - %s - %s", *description, agent.command);
				}
				else
				{
					*description = string::format(allocator, "ACP - %s - custom command", *description);
				}
				if (agent.id.compare_to("custom") != 0 && !app.ai.registry.agent_available(agent.id))
				{
					*description = string::format(allocator, "%s (not found on PATH)", *description);
				}
				*value = agent.id;
				return true;
			}
			if (index == agent_count && ai_panel_builtin_model_ready(app))
			{
				ai::AiRuntimeConfig* cfg = app.ai.runtime_config();
				*label = "Built-in model";
				*description = string::format(
					allocator,
					"Chat with %s / %s",
					cfg.provider_display_name.len > 0 ? cfg.provider_display_name : cfg.provider_id,
					cfg.model_id
				);
				*value = "__builtin__";
				return true;
			}
			return false;
		case ai::AiPanelChooserKind.AGENT:
			if (!app.ai || !app.ai.registry_initialized || index < 0
				|| index >= (int)app.ai.registry.agents.len()) return false;
			ai::AiAgentProfile agent = app.ai.registry.agents.get((sz)index);
			String name = agent.display_name.len > 0 ? agent.display_name : agent.id;
			*label = ai_panel_sanitize_line(allocator, name);
			*description = ai_panel_sanitize_line(allocator, agent.id);
			if (agent.command.len > 0)
			{
				*description = string::format(allocator, "%s - %s", *description, agent.command);
			}
			*value = agent.id;
			return true;
		case ai::AiPanelChooserKind.PROVIDER:
			if (!app.ai || !app.ai.registry_initialized || index < 0
				|| index >= (int)app.ai.registry.providers.len()) return false;
			ai::AiProviderInfo provider = app.ai.registry.providers.get((sz)index);
			String name = provider.display_name.len > 0 ? provider.display_name : provider.id;
			*label = ai_panel_sanitize_line(allocator, name);
			*description = ai_panel_sanitize_line(allocator, provider.id);
			*value = provider.id;
			return true;
		case ai::AiPanelChooserKind.MODEL:
			if (!app.ai || !app.ai.registry_initialized || !session) return false;
			int seen = 0;
			for (sz i = 0; i < app.ai.registry.models.len(); i++)
			{
				ai::AiModelInfo model = app.ai.registry.models.get(i);
				if (model.provider_id.compare_to(session.provider_id) != 0) continue;
				if (seen == index)
				{
					String name = model.display_name.len > 0 ? model.display_name : model.id;
					*label = ai_panel_sanitize_line(allocator, name);
					*description = ai_panel_sanitize_line(allocator, model.id);
					*value = model.id;
					return true;
				}
				seen++;
			}
			return false;
		case ai::AiPanelChooserKind.ACP_MODEL:
		case ai::AiPanelChooserKind.ACP_MODE:
		case ai::AiPanelChooserKind.ACP_VARIANT:
			if (!session) return false;
			ai::AcpConfigOption* option = ai_panel_acp_option(session, kind);
			if (!option || index < 0 || index >= (int)option.values.len()) return false;
			ai::AcpConfigOptionValue item = option.values.get((sz)index);
			String name = item.name.len > 0 ? item.name : item.value;
			*label = ai_panel_sanitize_line(allocator, name);
			*description = item.description.len > 0
				? ai_panel_sanitize_line(allocator, item.description)
				: ai_panel_sanitize_line(allocator, item.value);
			*value = item.value;
			return true;
		case ai::AiPanelChooserKind.CONTEXT:
			switch (index)
			{
				case 0:
					*label = "Add focused file";
					*description = "Include the focused file content";
					*value = "file";
					return true;
				case 1:
					*label = "Add selection";
					*description = "Include the selected lines";
					*value = "selection";
					return true;
				case 2:
					*label = "Add diagnostics";
					*description = "Include LSP diagnostics";
					*value = "diagnostics";
					return true;
				case 3:
					*label = "Add open files";
					*description = "Include other open cards";
					*value = "open";
					return true;
				default:
					return false;
			}
		case ai::AiPanelChooserKind.NONE:
			return false;
	}
}

fn int ai_panel_chooser_current_index(
	App* app,
	ai::AiPanel* panel,
	ai::AiPanelSession* session,
	ai::AiPanelChooserKind kind
)
{
	if (!session) return 0;
	if (kind == ai::AiPanelChooserKind.MODEL || kind == ai::AiPanelChooserKind.PROVIDER)
	{
		int count = ai_panel_chooser_count(app, panel, session, kind);
		for (int i = 0; i < count; i++)
		{
			String label       = "";
			String description = "";
			String value       = "";
			if (!ai_panel_chooser_option(tmem, app, panel, session, kind, i, &label, &description, &value))
			{
				continue;
			}
			String current = kind == ai::AiPanelChooserKind.MODEL ? session.model_id : session.provider_id;
			if (value.compare_to(current) == 0) return i;
		}
		return 0;
	}
	if (kind == ai::AiPanelChooserKind.AGENT)
	{
		int count = ai_panel_chooser_count(app, panel, session, kind);
		for (int i = 0; i < count; i++)
		{
			String label       = "";
			String description = "";
			String value       = "";
			if (!ai_panel_chooser_option(tmem, app, panel, session, kind, i, &label, &description, &value))
			{
				continue;
			}
			if (value.compare_to(session.agent_id) == 0) return i;
		}
		return 0;
	}
	ai::AcpConfigOption* option = ai_panel_acp_option(session, kind);
	if (!option) return 0;
	for (sz i = 0; i < option.values.len(); i++)
	{
		if (option.values.get_ref(i).value.compare_to(option.current_value) == 0) return (int)i;
	}
	return 0;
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
		|| kind == ai::AiPanelChooserKind.NEW_THREAD;
	if (session == null && !no_session_ok)
	{
		ai_panel_notify(app, "Start a thread first");
		return;
	}
	int count = ai_panel_chooser_count(app, panel, session, kind);
	if (count <= 0)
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
	if (panel.chooser_selected >= count) panel.chooser_selected = count - 1;
	panel.chooser_scroll = 0;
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