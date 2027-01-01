module yun;

import yun::ai;

fn String ai_panel_workspace_display(Allocator allocator, App* app, String workspace)
{
	String display = workspace;
	if (g_visual.active && app && app.project && app.project.root.len > 0 && workspace.len > 0
		&& ai::ai_session_catalog_path_eq(
		workspace,
		(String)app.project.root
	))
	{
		display = VISUAL_DISPLAY_ROOT;
	}
	return ai_panel_sanitize_line(allocator, display);
}

fn ai::AcpConfigOption* ai_panel_acp_option(ai::AiPanelSession* session, ai::AiPanelChooserKind kind)
{
	if (!session) return null;
	if (kind == ai::AiPanelChooserKind.ACP_MODEL) return ai::acp_config_options_find_model(&session.config_options);
	if (kind == ai::AiPanelChooserKind.ACP_MODE) return ai::acp_config_options_find_mode(&session.config_options);
	if (kind == ai::AiPanelChooserKind.ACP_VARIANT) return ai::acp_config_options_find_variant(&session.config_options);
	return null;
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

fn bool ai_panel_chooser_filterable(ai::AiPanelChooserKind kind)
{
	return kind == ai::AiPanelChooserKind.ACP_MODEL || kind == ai::AiPanelChooserKind.MODEL
		|| kind == ai::AiPanelChooserKind.RESUME;
}

fn bool ai_panel_resumable_session(App* app, ai::AiPanelSession* session)
{
	if (!app || !app.ai || !session || session.mode != ai::AiPanelMode.AGENT
		|| session.remote_session_id.len == 0) return false;
	ai::AiRuntimeConfig* cfg = app.ai.runtime_config();
	if (cfg == null || !cfg.has_agent) return false;
	if (session.agent_id.len > 0 && cfg.agent_id.len > 0 && session.agent_id.compare_to(cfg.agent_id) != 0)
	{
		return false;
	}
	return true;
}

fn ai::AiPanelSession* ai_panel_resume_session_at(App* app, ai::AiPanel* panel, int index)
{
	if (!app || !panel || index < 0) return null;
	int seen = 0;
	for (sz i = panel.sessions.len(); i > 0; i--)
	{
		ai::AiPanelSession* candidate = panel.sessions.get_ref(i - 1);
		if (!ai_panel_resumable_session(app, candidate)) continue;
		bool duplicate = false;
		for (sz j = i; j < panel.sessions.len(); j++)
		{
			if (panel.sessions.get(j).remote_session_id.compare_to(candidate.remote_session_id) == 0)
			{
				duplicate = true;
				break;
			}
		}
		if (duplicate) continue;
		if (seen == index) return candidate;
		seen++;
	}
	return null;
}

fn int ai_panel_resume_local_count(App* app, ai::AiPanel* panel)
{
	if (!app || !panel) return 0;
	int count = 0;
	for (int i = 0; i < (int)panel.sessions.len(); i++)
	{
		if (ai_panel_resume_session_at(app, panel, i) != null) count++;
	}
	return count;
}

fn int ai_panel_resume_raw_count(App* app, ai::AiPanel* panel)
{
	if (!app || !panel) return 0;
	return ai_panel_resume_local_count(app, panel) + ai_panel_catalog_other_count(app, panel);
}

fn bool ai_panel_contains_ci(String haystack, String needle)
{
	return ai::ai_ci_contains(haystack, needle);
}

fn bool ai_panel_chooser_matches_filter(ai::AiPanel* panel, String label, String description, String value)
{
	if (!panel || panel.chooser_filter.len == 0) return true;
	return ai_panel_contains_ci(
		label,
		panel.chooser_filter
	) || ai_panel_contains_ci(description, panel.chooser_filter) || ai_panel_contains_ci(value, panel.chooser_filter);
}

fn int ai_panel_chooser_count(App* app, ai::AiPanel* panel, ai::AiPanelSession* session, ai::AiPanelChooserKind kind)
{
	int raw = ai_panel_chooser_raw_count(app, panel, session, kind);
	if (!panel || !ai_panel_chooser_filterable(kind) || panel.chooser_filter.len == 0) return raw;
	int count = 0;
	for (int i = 0; i < raw; i++)
	{
		String label       = "";
		String description = "";
		String value       = "";
		if (!ai_panel_chooser_option_raw(tmem, app, panel, session, kind, i, &label, &description, &value))
		{
			continue;
		}
		if (ai_panel_chooser_matches_filter(panel, label, description, value)) count++;
	}
	if (kind == ai::AiPanelChooserKind.RESUME && count == 0 && panel.chooser_filter.trim().len > 0) return 1;
	return count;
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
	if (!panel || !ai_panel_chooser_filterable(kind) || panel.chooser_filter.len == 0)
	{
		return ai_panel_chooser_option_raw(allocator, app, panel, session, kind, index, label, description, value);
	}
	int raw  = ai_panel_chooser_raw_count(app, panel, session, kind);
	int seen = 0;
	for (int i = 0; i < raw; i++)
	{
		String raw_label       = "";
		String raw_description = "";
		String raw_value       = "";
		if (!ai_panel_chooser_option_raw(
			allocator,
			app,
			panel,
			session,
			kind,
			i,
			&raw_label,
			&raw_description,
			&raw_value
		))
		{
			continue;
		}
		if (!ai_panel_chooser_matches_filter(panel, raw_label, raw_description, raw_value)) continue;
		if (seen == index)
		{
			*label = raw_label;
			*description = raw_description;
			*value = raw_value;
			return true;
		}
		seen++;
	}
	if (kind == ai::AiPanelChooserKind.RESUME && index == 0 && panel.chooser_filter.trim().len > 0)
	{
		String trimmed = panel.chooser_filter.trim();
		*label = ai_panel_sanitize_line(allocator, "Use session id");
		*description = ai_panel_sanitize_line(allocator, trimmed);
		*value = trimmed.copy(allocator);
		return true;
	}
	return false;
}

fn int ai_panel_chooser_raw_count(
	App* app,
	ai::AiPanel* panel,
	ai::AiPanelSession* session,
	ai::AiPanelChooserKind kind
)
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
		case ai::AiPanelChooserKind.RESUME:
			return ai_panel_resume_raw_count(app, panel);
		case ai::AiPanelChooserKind.NONE:
			return 0;
	}
}

fn bool ai_panel_chooser_option_raw(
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
		case ai::AiPanelChooserKind.RESUME:
			{
				int local                     = ai_panel_resume_local_count(app, panel);
				ai::AiPanelSession* candidate = index >= 0 && index < local
					? ai_panel_resume_session_at(app, panel, index)
					: null;
				if (candidate)
				{
					String title = candidate.title.len > 0 ? candidate.title : "Untitled session";
					*label = ai_panel_sanitize_line(allocator, title);
					String agent = candidate.agent_name.len > 0 ? candidate.agent_name : candidate.agent_id;
					agent = ai_panel_sanitize_line(allocator, agent);
					String workspace = app.project && app.project.root.len > 0
						? ai_panel_workspace_display(allocator, app, (String)app.project.root)
						: "current project";
					String remote    = ai_panel_sanitize_line(allocator, candidate.remote_session_id);
					*description = string::format(allocator, "%s | %s | %s", agent, workspace, remote);
					*value = candidate.remote_session_id.copy(allocator);
					return true;
				}
				if (index < local) return false;
				ai::AiSessionCatalogEntry* entry = ai_panel_catalog_other_at(app, panel, index - local);
				if (!entry) return false;
				String title = entry.title.len > 0 ? entry.title : "Untitled session";
				*label = ai_panel_sanitize_line(allocator, title);
				String agent     = ai_panel_sanitize_line(allocator, entry.agent_id);
				String workspace = ai_panel_workspace_display(allocator, app, entry.project_root);
				String remote    = ai_panel_sanitize_line(allocator, entry.session_id);
				*description = string::format(allocator, "%s | %s | %s", agent, workspace, remote);
				*value = entry.session_id.copy(allocator);
				return true;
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