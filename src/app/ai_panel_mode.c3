module yun;

import yun::ai;

fn bool ai_panel_cycle_mode(App* app, double now)
{
	(void)now;
	if (!app || !app.ai_panel) return false;
	ai::AiPanel* panel = app.ai_panel;
	if (!app.ai || !app.ai.enabled())
	{
		ai_panel_notify(app, "AI is disabled; enable it in Settings > Integrations");
		return false;
	}
	ai::AiPanelSession* session = panel.active_session();
	if (!session)
	{
		ai_panel_notify(app, "Start a thread first");
		return false;
	}
	if (session.mode != ai::AiPanelMode.AGENT)
	{
		ai_panel_notify(app, "Session mode is only available in agent threads");
		return false;
	}
	ai::AcpConfigOption* option = ai::acp_config_options_find_mode(&session.config_options);
	if (!option)
	{
		ai_panel_notify(app, "No ACP mode options advertised");
		return false;
	}
	if (option.values.len() <= 1)
	{
		ai_panel_notify(app, "No other ACP modes available");
		return false;
	}
	int current = -1;
	for (sz i = 0; i < option.values.len(); i++)
	{
		if (ai::acp_str_equals_ci(option.values.get(i).value, option.current_value))
		{
			current = (int)i;
			break;
		}
	}
	int next          = (current + 1) % (int)option.values.len();
	String config_id  = option.id.copy(panel.allocator);
	String next_value = option.values.get(next).value.copy(panel.allocator);
	bool ok           = ai_panel_apply_acp_config(app, panel.selected_session, config_id, next_value);
	config_id.free(panel.allocator);
	next_value.free(panel.allocator);
	return ok;
}

fn void ai_panel_command_cycle_mode(App* app, double now)
{
	(void)ai_panel_cycle_mode(app, now);
}