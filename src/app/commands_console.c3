module yun;

import raylib6::rl;
import std::collections::list;
import std::math::geometry;
import yun::commands;
import yun::config;
import yun::console;
import yun::notify;

fn void notify_console_finishes(console::ConsoleManager* manager, notify::Notifier* notifier, bool console_focused)
{
	int mode = (int)console::settings().notify;
	for (sz i = 0; i < manager.sessions.len(); i++)
	{
		console::ConsoleSession* session = manager.sessions[i];
		int exit_code                    = 0;
		console::ConsoleStatus status;
		if (!session.console.take_notify(&exit_code, &status)) continue;
		if (console_focused) continue;
		if (!console::console_should_notify((console::ConsoleNotify)mode, status, exit_code)) continue;
		@pool()
		{
			String detail;
			if (status == console::ConsoleStatus.FAILED)
			{
				detail = "failed to start";
			}
			else if (status == console::ConsoleStatus.KILLED)
			{
				detail = "stopped";
			}
			else
			{
				detail = string::format(tmem, "exited %d", (long)exit_code);
			}
			notifier.push(string::format(tmem, "Console %s: %s", session.title, detail));
		};
	}
}

fn void focus_console(App* app)
{
	if (!app.console_manager.visible) app.console_manager.open();
	if (*app.ui_mode != UiMode.CONSOLE)
	{
		*app.console_saved_mode = *app.ui_mode;
		*app.ui_mode = UiMode.CONSOLE;
	}
	app.console_panel.focused = true;
	app.console_panel.focus_requested = false;
	app.console_panel.capture_focus();
}

fn void leave_console(App* app)
{
	if (*app.ui_mode != UiMode.CONSOLE) return;
	*app.ui_mode = *app.console_saved_mode;
	app.console_panel.focused = false;
	app.console_panel.release_focus();
}

fn void run_profile(App* app, config::RunProfile* profile)
{
	if (!*app.project_open)
	{
		app.notifier.push("No project open");
		return;
	}
	sync_app_console(app);
	Console* console = app.console;
	if (!console) return;
	if (console.runner.running())
	{
		app.notifier.push("A command is already running");
		return;
	}
	focus_console(app);
	sync_app_console(app);
	console = app.console;
	if (!console) return;
	bool terminal_shell = console.terminal_active && console.pty.running;
	if (!terminal_shell && console.should_use_terminal())
	{
		int cols = 80;
		int rows = 24;
		if (app.console_panel && app.metrics.char_width > 0.0f && app.metrics.line_height > 0.0f)
		{
			Rect area = app.console_panel.terminal_rect();
			if (area.width > 0.0f && area.height > 0.0f)
			{
				cols = console::terminal_cols(area, app.metrics);
				rows = console::terminal_rows(area, app.metrics);
			}
		}
		if (console.start_terminal(cols, rows)) terminal_shell = true;
	}
	@pool()
	{
		List{console::ConsoleEnvVar} env;
		env.init(tmem);
		for (sz i = 0; i < profile.env.len(); i++)
		{
			env.push({ .key = profile.env[i].key, .value = profile.env[i].value });
		}
		String workdir    = console::console_profile_workdir(tmem, (String)app.project.root, console.cwd, profile.cwd);
		bool use_terminal = terminal_shell && console.terminal_active && console.pty.running;
		String wrapped    = use_terminal
			? console::console_profile_command_for_shell(
				tmem,
				console.shell,
				workdir,
				env.entries[0:env.len()],
				profile.command
			)
			: console::console_profile_command(tmem, workdir, env.entries[0:env.len()], profile.command);
		if (wrapped.len == 0)
		{
			app.notifier.push("Profile path or environment is unsafe for cmd");
			return;
		}
		String display = string::format(tmem, "%s: %s", profile.name, profile.command);
		if (use_terminal)
		{
			console.pty.write(wrapped);
			console.pty.write("\r");
			app.console_panel.pinned = app.console_panel.auto_scroll;
		}
		else
		{
			(void)console.run_display(display, wrapped);
		}
	};
	app.console_panel.pinned = app.console_panel.auto_scroll;
}

fn void sync_app_console(App* app)
{
	app.console = app.console_manager.active_console();
	app.console_panel = app.console_manager.active_panel();
}

fn void run_command_console(commands::CommandId id, App* app)
{
	switch (id)
	{
		case commands::CommandId.TOGGLE_CONSOLE:
			{
				if (app.console_manager.visible)
				{
					app.console_manager.close();
					if (*app.ui_mode == UiMode.CONSOLE) *app.ui_mode = *app.console_saved_mode;
				}
				else
				{
					focus_console(app);
				}
				return;
			}
		case commands::CommandId.CONSOLE_RUN:
			{
				focus_console(app);
				(void)app.console.submit();
				app.console_panel.pinned = app.console_panel.auto_scroll;
				return;
			}
		case commands::CommandId.CONSOLE_HISTORY_PREV:
			{
				focus_console(app);
				(void)app.console.history.previous(&app.console.input);
				app.console_panel.input_scroll = 0.0f;
				return;
			}
		case commands::CommandId.CONSOLE_HISTORY_NEXT:
			{
				focus_console(app);
				(void)app.console.history.next(&app.console.input);
				app.console_panel.input_scroll = 0.0f;
				return;
			}
		case commands::CommandId.CONSOLE_CLEAR:
			{
				focus_console(app);
				app.console.clear();
				app.console_panel.scroll = 0;
				app.console_panel.output_scroll_x = 0.0f;
				app.console_panel.pinned = app.console_panel.auto_scroll;
				app.console_panel.clear_selection();
				app.console_panel.find_dirty = true;
				return;
			}
		case commands::CommandId.CONSOLE_KILL:
			{
				focus_console(app);
				app.console.kill();
				return;
			}
		case commands::CommandId.CONSOLE_COPY:
			{
				app.console_panel.copy_selection_or_all(app.console);
				return;
			}
		case commands::CommandId.CONSOLE_FIND:
			{
				focus_console(app);
				app.console_panel.find_open_panel();
				app.console_panel.find_refresh(app.console);
				return;
			}
		case commands::CommandId.CONSOLE_PASTE:
			{
				focus_console(app);
				app.console_panel.paste(app.console);
				return;
			}
		case commands::CommandId.CONSOLE_SCROLL_UP:
			{
				focus_console(app);
				app.console_panel.scroll_by(app.console, app.metrics, -app.console_panel.visible_rows(app.metrics));
				return;
			}
		case commands::CommandId.CONSOLE_SCROLL_DOWN:
			{
				focus_console(app);
				app.console_panel.scroll_by(app.console, app.metrics, app.console_panel.visible_rows(app.metrics));
				return;
			}
		case commands::CommandId.CONSOLE_LEAVE_FOCUS:
			{
				leave_console(app);
				return;
			}
		case commands::CommandId.CONSOLE_FOCUS_PATH:
			{
				focus_console(app);
				sync_app_console(app);
				if (app.console_panel && app.console)
				{
					app.console_panel.start_path_edit(app.console);
				}
				return;
			}
		case commands::CommandId.CONSOLE_NEW_SESSION:
			{
				(void)app.console_manager.add_session();
				sync_app_console(app);
				focus_console(app);
				return;
			}
		case commands::CommandId.CONSOLE_CLOSE_SESSION:
			{
				(void)app.console_manager.close_session(app.console_manager.active);
				sync_app_console(app);
				if (!app.console_manager.visible)
				{
					*app.ui_mode = *app.console_saved_mode;
				}
				else
				{
					app.console_panel.focused = true;
					app.console_panel.capture_focus();
				}
				return;
			}
		case commands::CommandId.CONSOLE_NEXT_SESSION:
			{
				int count = (int)app.console_manager.sessions.len();
				if (count > 1)
				{
					app.console_manager.select((app.console_manager.active + 1) % count);
				}
				sync_app_console(app);
				focus_console(app);
				return;
			}
		case commands::CommandId.CONSOLE_PREV_SESSION:
			{
				int count = (int)app.console_manager.sessions.len();
				if (count > 1)
				{
					int next = app.console_manager.active - 1;
					if (next < 0) next = count - 1;
					app.console_manager.select(next);
				}
				sync_app_console(app);
				focus_console(app);
				return;
			}
		case commands::CommandId.CONSOLE_RUN_PROFILE:
			{
				if (!*app.project_open)
				{
					app.notifier.push("No project open");
					return;
				}
				if (app.config.run_profiles.len() == 0)
				{
					app.notifier.push("No run profiles");
					return;
				}
				if (app.config.run_profiles.len() == 1)
				{
					run_profile(app, &app.config.run_profiles[0]);
					return;
				}
				@pool()
				{
					List{String} labels;
					labels.init(tmem);
					for (sz i = 0; i < app.config.run_profiles.len(); i++)
					{
						labels.push(app.config.run_profiles[i].name);
					}
					RLVector2 center = {
						(float)rl::get_screen_width() / 2.0f - 100.0f,
						(float)rl::get_screen_height() / 2.0f,
					};
					app.profile_menu.open_at(center, labels.entries[0:labels.len()]);
				};
				return;
			}
		default:
			return;
	}
}