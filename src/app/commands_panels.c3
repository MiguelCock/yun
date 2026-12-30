module yun;

import raylib6::rl;
import yun::commands;
import yun::settings;
import yun::update;

fn void app_open_ai_panel(App* app)
{
	if (!app || !app.ai_panel) return;
	if (app.connections && app.connections.open) app.connections.close();
	app.ai_panel.open();
	focus_layout_sync(app);
}

fn void app_open_connections_panel(App* app)
{
	if (!app || !app.connections) return;
	if (app.ai_panel && app.ai_panel.visible) ai_panel_close(app);
	app.connections.show();
	focus_layout_sync(app);
}

fn void app_open_git_panel(App* app)
{
	if (!app || !app.git_panel) return;
	if (app.explorer && app.explorer.open) app.explorer.set_open(app, false);
	app.git_panel.open();
	if (app.ui_mode && app.scm_saved_mode && *app.ui_mode != UiMode.SCM)
	{
		*app.scm_saved_mode = *app.ui_mode;
	}
	if (app.ui_mode) *app.ui_mode = UiMode.SCM;
	focus_layout_sync(app);
}

fn void run_ai_command(commands::CommandId id, App* app)
{
	double now = rl::get_time();
	if (id == commands::CommandId.AI_TOGGLE_PANEL)
	{
		ai_panel_command_toggle(app, now);
		return;
	}
	if (!app.notifier) return;
	switch (id)
	{
		case commands::CommandId.AI_STOP:
			ai_panel_command_stop(app, now);
			return;
		case commands::CommandId.AI_NEW_SESSION:
			ai_panel_command_new_session(app, now);
			return;
		case commands::CommandId.AI_CYCLE_MODE:
			ai_panel_command_cycle_mode(app, now);
			return;
		case commands::CommandId.AI_RESUME_SESSION:
			if (!app.ai || !app.ai.enabled())
			{
				app.notifier.push("AI is disabled; enable it in Settings > Integrations");
				return;
			}
			app_open_ai_panel(app);
			ai_panel_open_resume_chooser(app);
			return;
		case commands::CommandId.AI_INLINE_TRIGGER:
			if (!app.ai || !app.ai.enabled())
			{
				app.notifier.push("AI is disabled; enable it in Settings > Integrations");
				return;
			}
			(void)ai_inline_command_trigger(app);
			return;
		case commands::CommandId.AI_INLINE_ACCEPT:
			if (!app.ai || !app.ai.enabled())
			{
				app.notifier.push("AI is disabled; enable it in Settings > Integrations");
				return;
			}
			ai_inline_command_accept(app, false);
			return;
		case commands::CommandId.AI_INLINE_ACCEPT_WORD:
			if (!app.ai || !app.ai.enabled())
			{
				app.notifier.push("AI is disabled; enable it in Settings > Integrations");
				return;
			}
			ai_inline_command_accept(app, true);
			return;
		case commands::CommandId.AI_INLINE_REJECT:
			if (!app.ai || !app.ai.enabled())
			{
				app.notifier.push("AI is disabled; enable it in Settings > Integrations");
				return;
			}
			ai_inline_command_reject(app);
			return;
		case commands::CommandId.AI_QUICK_EXPLAIN:
		case commands::CommandId.AI_QUICK_FIX:
		case commands::CommandId.AI_QUICK_REFACTOR:
		case commands::CommandId.AI_QUICK_ADD_TESTS:
		case commands::CommandId.AI_QUICK_DOCUMENT:
			ai_panel_command_quick(app, id, now);
			return;
		default:
			return;
	}
}

fn void run_command_panels(commands::CommandId id, App* app)
{
	switch (id)
	{
		case commands::CommandId.AI_INLINE_TRIGGER:
		case commands::CommandId.AI_INLINE_ACCEPT:
		case commands::CommandId.AI_INLINE_ACCEPT_WORD:
		case commands::CommandId.AI_INLINE_REJECT:
		case commands::CommandId.AI_TOGGLE_PANEL:
		case commands::CommandId.AI_STOP:
		case commands::CommandId.AI_NEW_SESSION:
		case commands::CommandId.AI_RESUME_SESSION:
		case commands::CommandId.AI_CYCLE_MODE:
		case commands::CommandId.AI_QUICK_EXPLAIN:
		case commands::CommandId.AI_QUICK_FIX:
		case commands::CommandId.AI_QUICK_REFACTOR:
		case commands::CommandId.AI_QUICK_ADD_TESTS:
		case commands::CommandId.AI_QUICK_DOCUMENT:
			run_ai_command(id, app);
			return;
		case commands::CommandId.CHECK_FOR_UPDATES:
			switch (app.update.request_manual(app.config, update::now_seconds()))
			{
				case update::UpdateManualResult.STARTED:
					app.notifier.push("Checking for updates...");
				case update::UpdateManualResult.DISABLED:
					app.notifier.push("Update checks are disabled in Settings");
				case update::UpdateManualResult.BUSY:
					app.notifier.push("Update check already in progress");
				case update::UpdateManualResult.FAILED:
					{
						String error = app.update.error();
						app.notifier.push(error.len > 0 ? error : "Update check failed");
					}
			}
			return;
		case commands::CommandId.SELECT_THEME:
			{
				close_overlays(app);
				app.settings_panel.show_page(settings::SettingPage.APPEARANCE);
				app.settings_panel.open_theme_dropdown(app.config);
				return;
			}
		case commands::CommandId.TOGGLE_SETTINGS:
			{
				bool was_open = app.settings_panel.open;
				close_overlays(app);
				if (!was_open) app.settings_panel.show();
				while (rl::get_char_pressed() != 0)
				{
				}
				return;
			}
		case commands::CommandId.TOGGLE_SCM:
			{
				if (app.git_panel.visible)
				{
					app.git_panel.close();
					if (*app.ui_mode == UiMode.SCM) *app.ui_mode = *app.scm_saved_mode;
					focus_layout_sync(app);
				}
				else
				{
					app_open_git_panel(app);
				}
				return;
			}
		case commands::CommandId.TOGGLE_CONNECTIONS:
			{
				if (!*app.project_open)
				{
					app.notifier.push("No project open");
					return;
				}
				if (app.connections.open)
				{
					app.connections.close();
					focus_layout_sync(app);
				}
				else
				{
					app_open_connections_panel(app);
				}
				return;
			}
		case commands::CommandId.TOGGLE_EXPLORER:
			{
				if (!*app.project_open)
				{
					app.notifier.push("No project open");
					return;
				}
				app.explorer.toggle(app);
				return;
			}
		default:
			return;
	}
}