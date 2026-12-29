module yun;

import raylib6::rl;
import std::collections::list;
import std::io::path;
import std::math::geometry;
import yun::canvas;
import yun::browser;
import yun::card;
import yun::commands;
import yun::completion;
import yun::config;
import yun::console;
import yun::context;
import yun::editor;
import yun::find;
import yun::imports;
import yun::input;
import yun::keymap;
import yun::lsp;
import yun::notify;
import yun::project;
import yun::settings;
import yun::theme;
import yun::topbar;
import yun::update;
import yun::vim;
import yun::vim_command;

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

fn bool vim_save_current(App* app)
{
	int index = app.project.focused;
	if (index < 0 || index >= (int)app.project.cards.len())
	{
		app.notifier.push("No file to save");
		return false;
	}
	FileCard* card = &app.project.cards[index];
	if (!card.buffer)
	{
		app.notifier.push("No file to save");
		return false;
	}
	if (!editor::save_buffer(card, app.project.allocator))
	{
		@pool()
		{
			String message = string::format(tmem, "Could not save %s", card.name);
			app.notifier.push(message);
		};
		return false;
	}
	if (app.git) app.git.mark_dirty(rl::get_time());
	return true;
}

fn bool vim_resolve_project_path(App* app, Allocator allocator, String path_arg, String* out_path)
{
	if (path_arg.len == 0) return false;
	if (path_arg[0] == '/' || path_arg[0] == '~' || (path_arg.len > 1 && path_arg[1] == ':'))
	{
		String? resolved_opt = project::resolve_path(allocator, path_arg);
		if (catch err = resolved_opt) return false;
		*out_path = resolved_opt;
		return true;
	}
	if (app.project.root.len > 0)
	{
		Path? joined = ((Path)app.project.root).append(allocator, path_arg);
		if (catch err = joined) return false;
		*out_path = (String)joined;
		return true;
	}
	String? resolved_opt = project::resolve_path(allocator, path_arg);
	if (catch err = resolved_opt) return false;
	*out_path = resolved_opt;
	return true;
}

fn bool vim_write_current(App* app, String path_arg)
{
	int index = app.project.focused;
	if (index < 0 || index >= (int)app.project.cards.len())
	{
		app.notifier.push("No file to save");
		return false;
	}
	FileCard* card = &app.project.cards[index];
	if (!card.buffer)
	{
		app.notifier.push("No file to save");
		return false;
	}
	if (path_arg.len == 0) return vim_save_current(app);
	bool ok = false;
	@pool()
	{
		String target = "";
		bool resolved = vim_resolve_project_path(app, tmem, path_arg, &target);
		if (!resolved || target.len == 0)
		{
			app.notifier.push("Could not resolve path");
		}
		else if (target.compare_to((String)card.path) == 0)
		{
			ok = vim_save_current(app);
		}
		else if (card.buffer.save_to_file(target, app.project.allocator))
		{
			ok = true;
		}
		else
		{
			String message = string::format(tmem, "Could not write %s", path_arg);
			app.notifier.push(message);
		}
	};
	return ok;
}

fn void vim_close_current_force(App* app)
{
	project::Project* project = app.project;
	int index                 = project.focus_card >= 0 ? project.focus_card : target_card_index(project);
	if (project.focus_card >= 0)
	{
		project.end_focus(app.canvas);
		*app.ui_mode = *app.focus_saved_mode;
		project.editor_exit();
	}
	else if (*app.ui_mode == UiMode.EDIT || project.editing)
	{
		project.editor_exit();
		*app.ui_mode = UiMode.MOVE;
		if (app.edit_grace_frames) *app.edit_grace_frames = 0;
	}
	if (index < 0 || index >= (int)project.cards.len()) return;
	FileCard* card = &project.cards[index];
	if (card.ephemeral)
	{
		project.discard_ephemeral(-1);
		return;
	}
	if (card.buffer)
	{
		editor::discard_buffer(card, project.allocator);
		if (project.pending_close == index) project.pending_close = -1;
		if (app.mods) app.mods.dispatch_file_close(index);
	}
}

fn void vim_sync_search_state(App* app)
{
	String query = app.find_bar.query_view();
	if (query.len > 0)
	{
		app.project.vim_state.set_search_pattern(query, !app.find_bar.backward, false);
	}
	else
	{
		app.project.vim_state.clear_search_pattern();
	}
}

fn void run_vim_command(App* app, vim_command::CommandLine* line)
{
	String submitted = line.text_view();
	line.add_history(submitted);
	line.close();
	@pool()
	{
		vim_command::Command cmd = vim_command::parse_command(submitted, tmem);
		switch (cmd.kind)
		{
			case vim_command::Kind.NONE:
				return;
			case vim_command::Kind.WRITE:
				if (vim_write_current(app, cmd.arg))
				{
					line.set_message("written");
				}
				else
				{
					line.set_message("write failed", true);
				}
				return;
			case vim_command::Kind.QUIT:
				run_command(commands::CommandId.CLOSE_CARD, app);
				return;
			case vim_command::Kind.QUIT_FORCE:
				vim_close_current_force(app);
				return;
			case vim_command::Kind.WRITE_QUIT:
				if (vim_write_current(app, cmd.arg))
				{
					line.set_message("written");
					run_command(commands::CommandId.CLOSE_CARD, app);
				}
				else
				{
					line.set_message("write failed", true);
				}
				return;
			case vim_command::Kind.SUBSTITUTE:
				{
					int index = app.project.focused;
					if (index < 0 || index >= (int)app.project.cards.len() || !app.project.cards[index].buffer
						|| !app.project.cards[index].history)
					{
						line.set_message("No file to edit", true);
						app.notifier.push("No file to edit");
						return;
					}
					FileCard* card = &app.project.cards[index];
					int replaced = app.project.vim_state.apply_substitution(
						card.buffer,
						card.history,
						&card.cursor,
						&card.selection_anchor,
						cmd.range,
						cmd.pattern,
						cmd.replacement,
						cmd.global,
						rl::get_time(),
						tmem
					);
					if (replaced > 0)
					{
						app.project.finish_edit(app.metrics);
						if (app.git) app.git.mark_dirty(rl::get_time());
						String message = string::format(
							tmem,
							"Replaced %d occurrence%s",
							replaced,
							replaced == 1 ? "" : "s"
						);
						line.set_message(message);
						app.notifier.push(message);
					}
					else
					{
						line.set_message("Pattern not found", true);
						app.notifier.push("Pattern not found");
					}
					return;
				}
			case vim_command::Kind.EDIT:
				{
					if (cmd.arg.len == 0)
					{
						line.set_message("Missing path", true);
						app.notifier.push("Missing path");
						return;
					}
					String resolved = "";
					if (!vim_resolve_project_path(app, tmem, cmd.arg, &resolved))
					{
						line.set_message("Could not resolve path", true);
						app.notifier.push("Could not resolve path");
						return;
					}
					navigate_to_location(app.project, app.canvas, app.metrics, resolved, 0, 0);
					if (app.project.focused < 0)
					{
						line.set_message("Could not open file", true);
						app.notifier.push("Could not open file");
						return;
					}
					*app.ui_mode = UiMode.EDIT;
					return;
				}
			case vim_command::Kind.UNKNOWN:
				{
					String message = string::format(tmem, "Unknown command: %s", cmd.arg.len > 0 ? cmd.arg : submitted);
					line.set_message(message, true);
					app.notifier.push(message);
					return;
				}
		}
	};
}

fn void vim_open_search(App* app, bool backward)
{
	int index = app.project.focused;
	if (index < 0 || index >= (int)app.project.cards.len() || !app.project.cards[index].buffer)
	{
		app.notifier.push("No file to search");
		return;
	}
	app.find_bar.open_for_direction(find::FindField.QUERY, backward);
	app.find_bar.origin = app.project.cards[index].cursor;
	while (rl::get_char_pressed() != 0)
	{
	}
}

fn void vim_repeat_search(App* app, bool opposite)
{
	int index = app.project.focused;
	if (index < 0 || index >= (int)app.project.cards.len() || !app.project.cards[index].buffer)
	{
		return;
	}
	FileCard* card = &app.project.cards[index];
	vim_sync_search_state(app);
	usz start = 0;
	if (!app.find_bar.repeat(card.buffer, card.cursor, opposite, &start))
	{
		app.notifier.push("No previous search");
		return;
	}
	editor::fold_sync_card(card, app.project.allocator);
	card.cursor = start;
	card.selection_anchor = start;
	usz line = card.buffer.line_of(start);
	editor::fold_reveal_line(card, app.project.allocator, line);
	card.cursor = start;
	card.selection_anchor = start;
	card.preferred_column = editor::column_for_offset(card.buffer, line, start);
	float reserve = app.project.editor_bottom_reserve(index, app.metrics, app.project.editing);
	Rect text     = editor::text_rect(card.rect, app.metrics, card.buffer.line_count(), reserve);
	card.scroll = editor::scroll_to_reveal(card.buffer, app.metrics, text.height, start, card.scroll, card.folds);
	card.scroll_x = editor::scroll_x_to_reveal(
		card.buffer,
		app.metrics,
		text.width,
		start,
		card.scroll_x,
		lsp::lsp_inlay_hints_for((String)card.path)
	);
	focus_camera_on_line(app.project, app.canvas, app.metrics, card, line);
}

fn void close_overlays(App* app)
{
	ai_panel_close(app);
	app.browser.close();
	app.palette.close();
	app.settings_panel.close();
	app.problems.close();
	app.name_prompt.close();
	app.vim_command.close();
	app.theme_menu.close();
	app.profile_menu.close();
	app.context_menu.close();
	app.close_menu.close();
	app.delete_menu.close();
	app.reload_menu.close();
	app.recovery_menu.close();
	app.definition_menu.close();
	app.search.close();
	app.symbols.close();
	app.find_bar.close();
}

fn bool poll_overlay_topbar(App* app, bool project_open, bool has_buffer, double now)
{
	if (!app.bar) return false;
	RLVector2 mouse   = input::mouse_position();
	int active_before = app.bar.active;
	bool zoom_hold    = app.bar.zoom_repeat.direction != 0;
	bool engaging     = zoom_hold || ((input::mouse_button_pressed(
		rl::RLMouseButton.LEFT
	) || input::mouse_button_released(
		rl::RLMouseButton.LEFT
	)) && (topbar::contains_screen(mouse) || active_before >= 0));
	int cmd           = app.bar.update(mouse, project_open, has_buffer, now);
	if (cmd >= 0)
	{
		run_command((commands::CommandId)cmd, app);
		return true;
	}
	return engaging;
}

fn void poll_global(keymap::Keymap* keymap, App* app)
{
	int cmd = keymap.poll(commands::CTX_GLOBAL);
	if (cmd >= 0) run_command((commands::CommandId)cmd, app);
}

fn bool poll_ai_panel_toggle(keymap::Keymap* keymap, App* app)
{
	if (!keymap) return false;
	if (!keymap.pressed((int)commands::CommandId.AI_TOGGLE_PANEL, commands::CTX_GLOBAL)) return false;
	run_command(commands::CommandId.AI_TOGGLE_PANEL, app);
	return true;
}

fn int keypad_zoom_command()
{
	if (input::key_pressed_repeat(rl::RLKeyboardKey.KP_ADD)) return (int)commands::CommandId.ZOOM_IN;
	if (input::key_pressed_repeat(rl::RLKeyboardKey.KP_SUBTRACT)) return (int)commands::CommandId.ZOOM_OUT;
	return -1;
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
}

fn void leave_console(App* app)
{
	if (*app.ui_mode != UiMode.CONSOLE) return;
	*app.ui_mode = *app.console_saved_mode;
	app.console_panel.focused = false;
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

fn void open_context_menu(App* app, context::ContextTarget target, int card, int folder, RLVector2 world, int offset)
{
	project::Project* project = app.project;
	app.context_card = card;
	app.context_parent = folder;
	app.context_target = target;
	app.context_world = world;
	app.context_offset = offset;

	bool card_open     = card >= 0 && project.cards[card].open;
	bool card_missing  = card >= 0 && project.cards[card].missing;
	bool editing       = offset >= 0 && card_open && card >= 0 && card == project.focused;
	bool has_selection = editing && project.has_selection();
	app.context_item_count = context::build(
		target,
		card_open,
		card_missing,
		*app.project_open,
		offset >= 0,
		editing,
		has_selection,
		project.focus_card >= 0,
		app.context_items[0:context::CONTEXT_MAX_ITEMS]
	);
	if (target == context::ContextTarget.CARD && card >= 0 && card < (int)project.cards.len())
	{
		int card_folder = project.cards[card].folder;
		if (card_folder != project::ROOT_FOLDER && card_folder >= 0 && card_folder < (int)project.folders.len()
			&& app.context_item_count < context::CONTEXT_MAX_ITEMS)
		{
			app.context_items[app.context_item_count] = {
				.label = "Move to Root",
				.action = context::ContextAction.MOVE_TO_ROOT,
				.enabled = !card_missing,
			};
			app.context_item_count++;
			int parent = project.folders[card_folder].parent;
			if (parent != project::ROOT_FOLDER && app.context_item_count < context::CONTEXT_MAX_ITEMS)
			{
				app.context_items[app.context_item_count] = {
					.label = "Move to Parent Folder",
					.action = context::ContextAction.MOVE_TO_PARENT_FOLDER,
					.enabled = !card_missing,
				};
				app.context_item_count++;
			}
		}
	}
	bool has_color = (target == context::ContextTarget.CARD && card >= 0 && card < (int)project.cards.len())
		|| (target == context::ContextTarget.CLUSTER && folder >= 0 && folder < (int)project.folders.len());
	if (has_color)
	{
		card::ColorTag current = target == context::ContextTarget.CARD
			? project.cards[card].color
			: project.folders[folder].color;
		app.context_color = (int)current;
	}
	if (app.mods && target == context::ContextTarget.CANVAS)
	{
		for (int i = 0; i < app.mods.menu_count() && app.context_item_count < context::CONTEXT_MAX_ITEMS; i++)
		{
			if (!app.mods.menu_available(i)) continue;
			app.context_items[app.context_item_count] = {
				.label = app.mods.menu_label(i),
				.action = context::ContextAction.MOD_ITEM,
				.enabled = true,
				.index = i,
			};
			app.context_item_count++;
		}
	}

	@pool()
	{
		String[context::CONTEXT_MAX_ITEMS] labels;
		bool[context::CONTEXT_MAX_ITEMS] enabled;
		for (usz i = 0; i < app.context_item_count; i++)
		{
			context::ContextItem item = app.context_items[i];
			int cmd                   = context::command_for(item.action);
			String hint               = cmd >= 0 ? app.keymap.shortcut((commands::CommandId)cmd) : "";
			labels[i] = hint.len > 0 ? string::format(tmem, "%s   %s", item.label, hint) : item.label;
			enabled[i] = item.enabled;
		}
		RLVector2 screen = rl::get_world_to_screen2d(world, app.canvas.camera);
		app.context_menu.open_with(screen, labels[0:app.context_item_count], enabled[0:app.context_item_count]);
		if (has_color) app.context_menu.set_color_row(app.context_color);
	};
}

fn void handle_right_click(App* app, project::Project* project, EditorMetrics metrics, RLVector2 world)
{
	int card   = project.hit_test(world);
	int folder = project.cluster_hit(world);

	context::ContextTarget target = context::ContextTarget.CANVAS;
	if (card >= 0)
	{
		target = context::ContextTarget.CARD;
	}
	else if (folder >= 0)
	{
		target = context::ContextTarget.CLUSTER;
	}

	int offset = -1;
	if (card >= 0 && project.cards[card].open && project.cards[card].buffer)
	{
		FileCard* cc = &project.cards[card];
		editor::fold_sync_card(cc, project.allocator);
		float reserve = project.editor_bottom_reserve_for_target(card, metrics, true);
		Rect text     = editor::text_rect(cc.rect, metrics, cc.buffer.line_count(), reserve);
		if (world[0] >= text.x && world[0] <= text.x + text.width && world[1] >= text.y
			&& world[1] <= text.y + text.height)
		{
			offset = (int)editor::offset_for_point(
				cc.buffer,
				world[0] - text.x + metrics.padding_x,
				world[1] - text.y + metrics.padding_y,
				cc.scroll,
				cc.scroll_x,
				metrics,
				lsp::lsp_inlay_hints_for((String)cc.path),
				cc.folds
			);
		}
	}
	if (offset >= 0 && card >= 0)
	{
		int index    = project.focus(card);
		FileCard* cc = &project.cards[index];
		editor::ensure_buffer(cc, project.allocator);
		if (cc.buffer)
		{
			usz sel_start = 0;
			usz sel_end   = 0;
			editor::selection_range(cc.selection_anchor, cc.cursor, &sel_start, &sel_end);
			if (offset < (int)sel_start || offset > (int)sel_end)
			{
				cc.cursor = (usz)offset;
				cc.selection_anchor = cc.cursor;
			}
			usz line = cc.buffer.line_of(cc.cursor);
			cc.preferred_column = editor::column_for_offset(cc.buffer, line, cc.cursor);
			*app.ui_mode = UiMode.EDIT;
			*app.edit_grace_frames = 2;
		}
	}
	open_context_menu(app, target, card, folder, world, offset);
}

fn void reset_project_data(App* app)
{
	project::Project* project = app.project;
	@pool()
	{
		Path? dir = ((Path)project.root).append(tmem, ".yun");
		if (catch err = dir)
		{
			app.notifier.push("Could not resolve project data");
			return;
		}
		(void)path::rmtree(dir);
	};
	app.suppress_workspace_save = true;
	project.layout();
	for (sz i = 0; i < project.folders.len(); i++) project.folders[i].collapsed = true;
	project.editor_exit();
	project.clear_selection();
	project.invalidate_bounds();
	Rect bounds;
	if (project.content_bounds(&bounds))
	{
		float floor = (float)app.config.settings.get_float(settings::SettingId.CANVAS_FIT_MIN_ZOOM);
		app.canvas.fit_zoom_floor(bounds, rl::get_screen_width(), rl::get_screen_height(), floor);
	}
	app.notifier.push("Project data reset");
}

fn bool focus_locks_canvas_command(commands::CommandId id)
{
	switch (id)
	{
		case commands::CommandId.PAN_LEFT:
		case commands::CommandId.PAN_RIGHT:
		case commands::CommandId.PAN_UP:
		case commands::CommandId.PAN_DOWN:
		case commands::CommandId.ZOOM_IN:
		case commands::CommandId.ZOOM_OUT:
		case commands::CommandId.ZOOM_RESET:
		case commands::CommandId.ZOOM_FIT:
		case commands::CommandId.MINIMAP_FOCUS:
			return true;
		default:
			return false;
	}
}

fn bool fit_camera_to_current_target(App* app)
{
	project::Project* project = app.project;
	canvas::Canvas* canvas    = app.canvas;
	if (!project || !canvas) return false;
	Rect target;
	bool found = false;
	if (canvas.camera_mode == canvas::CameraMode.LOCKED)
	{
		found = project.camera_target_rect(&target);
	}
	else
	{
		RLVector2 world =  canvas.screen_to_world(canvas.usable_center_screen());
		bool folder     =  false;
		int index       = -1;
		if (project.camera_crosshair_target(world, &folder, &index))
		{
			target = folder ? project.cluster_visual_bounds(index) : project.cards[index].effective_rect();
			found = true;
		}
	}
	if (!found) return false;
	canvas.fit_target_rect(target);
	return true;
}

fn bool select_camera_target(App* app, RLVector2 world)
{
	bool folder =  false;
	int index   = -1;
	if (!app.project.camera_crosshair_target(world, &folder, &index)) return false;
	if (folder)
	{
		app.project.select_folder(index);
	}
	else
	{
		app.project.select_card(index);
	}
	app.canvas.lock_camera();
	return true;
}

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

fn void run_command(commands::CommandId id, App* app)
{
	project::Project* project = app.project;
	if (app.mods)
	{
		app.mods.dispatch_command(
			(int)id,
			commands::command_name(id),
			commands::command_def(id).label,
			project.focused
		);
	}
	if (project && project.focus_card >= 0 && focus_locks_canvas_command(id)) return;
	if (project)
	{
		project::EditorCommandResult editor_result = project.apply_editor_command(id, app.metrics);
		if (editor_result.handled)
		{
			if (editor_result.changed)
			{
				*app.content_changed = true;
				app.find_bar.mark_dirty();
			}
			if (id == commands::CommandId.COPY && editor_result.copied) app.notifier.push("Copied");
			return;
		}
	}
	switch (id)
	{
		case commands::CommandId.AI_INLINE_TRIGGER:
		case commands::CommandId.AI_INLINE_ACCEPT:
		case commands::CommandId.AI_INLINE_ACCEPT_WORD:
		case commands::CommandId.AI_INLINE_REJECT:
		case commands::CommandId.AI_TOGGLE_PANEL:
		case commands::CommandId.AI_STOP:
		case commands::CommandId.AI_NEW_SESSION:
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
		case commands::CommandId.NEW_FILE:
			{
				if (app.name_prompt.open && *app.pending_kind == 0)
				{
					app.name_prompt.close();
					return;
				}
				if (!*app.project_open)
				{
					app.notifier.push("No project open");
					return;
				}
				RLVector2 center = {
					(float)rl::get_screen_width() / 2.0f,
					(float)rl::get_screen_height() / 2.0f,
				};
				RLVector2 world = app.canvas.screen_to_world(center);
				close_overlays(app);
				*app.pending_kind = 0;
				*app.pending_parent = project.folder_at(world);
				*app.pending_world = world;
				app.name_prompt.open_with("New file", "");
				return;
			}
		case commands::CommandId.NEW_FOLDER:
			{
				if (app.name_prompt.open && *app.pending_kind == 1)
				{
					app.name_prompt.close();
					return;
				}
				if (!*app.project_open)
				{
					app.notifier.push("No project open");
					return;
				}
				RLVector2 center = {
					(float)rl::get_screen_width() / 2.0f,
					(float)rl::get_screen_height() / 2.0f,
				};
				RLVector2 world = app.canvas.screen_to_world(center);
				close_overlays(app);
				*app.pending_kind = 1;
				*app.pending_parent = project.folder_at(world);
				*app.pending_world = world;
				app.name_prompt.open_with("New folder", "");
				return;
			}
		case commands::CommandId.OPEN:
			{
				if (app.browser.open)
				{
					app.browser.close();
					return;
				}
				close_overlays(app);
				app.browser.open_at((String)project.root);
				return;
			}
		case commands::CommandId.SAVE:
			{
				if (!*app.project_open)
				{
					app.notifier.push("No project open");
					return;
				}
				int index = project.focused;
				if (index < 0 || index >= (int)project.cards.len() || !project.cards[index].buffer)
				{
					app.notifier.push("No file to save");
					return;
				}
				if (editor::save_buffer(&project.cards[index], project.allocator))
				{
					app.git.mark_dirty(rl::get_time());
					if (app.mods) app.mods.dispatch_file_save(index);
					app.notifier.push("Saved");
				}
				else
				{
					app.notifier.push("Could not save");
				}
				return;
			}
		case commands::CommandId.SHOW_PALETTE:
			{
				close_overlays(app);
				app.palette.show();
				while (rl::get_char_pressed() != 0)
				{
				}
				return;
			}
		case commands::CommandId.FIND:
		case commands::CommandId.REPLACE:
			{
				int index = project.focused;
				if (!*app.project_open || index < 0 || index >= (int)project.cards.len()
					|| !project.cards[index].buffer)
				{
					app.notifier.push("No file to search");
					return;
				}
				find::FindField field = id == commands::CommandId.REPLACE
					? find::FindField.REPLACE
					: find::FindField.QUERY;
				close_overlays(app);
				app.find_bar.open_for(field);
				while (rl::get_char_pressed() != 0)
				{
				}
				return;
			}
		case commands::CommandId.PROBLEMS:
			{
				close_overlays(app);
				app.problems.show();
				return;
			}
		case commands::CommandId.GO_TO_DEFINITION:
			{
				FileCard* card = project.focused_card();
				if (!card || !card.buffer)
				{
					app.notifier.push("No file to navigate");
					return;
				}
				if (!lsp::lsp_request_definition((String)card.path, card.buffer, card.cursor))
				{
					app.notifier.push("No definition provider");
				}
				return;
			}
		case commands::CommandId.COMPLETE:
			{
				FileCard* card = project.focused_card();
				if (!card || !card.buffer) return;
				completion::completion_request((String)card.path, card.buffer, card.cursor, 1, "");
				return;
			}
		case commands::CommandId.FORMAT_DOCUMENT:
			{
				FileCard* card = project.focused_card();
				if (!card || !card.buffer)
				{
					app.notifier.push("No file to format");
					return;
				}
				if (!lsp::lsp_request_formatting((String)card.path))
				{
					app.notifier.push("No formatter");
				}
				return;
			}
		case commands::CommandId.REFERENCES:
			{
				FileCard* card = project.focused_card();
				if (!card || !card.buffer)
				{
					app.notifier.push("No file to search");
					return;
				}
				if (!lsp::lsp_request_references((String)card.path, card.buffer, card.cursor))
				{
					app.notifier.push("No references provider");
				}
				return;
			}
		case commands::CommandId.RENAME_SYMBOL:
			{
				FileCard* card = project.focused_card();
				if (!card || !card.buffer)
				{
					app.notifier.push("No file to rename");
					return;
				}
				*app.pending_rename_offset = card.cursor;
				if (!lsp::lsp_request_prepare_rename((String)card.path, card.buffer, card.cursor))
				{
					app.notifier.push("No rename provider");
				}
				return;
			}
		case commands::CommandId.CODE_ACTIONS:
			{
				FileCard* card = project.focused_card();
				if (!card || !card.buffer)
				{
					app.notifier.push("No file for code actions");
					return;
				}
				if (!lsp::lsp_request_code_actions((String)card.path, card.buffer, card.cursor))
				{
					app.notifier.push("No code action provider");
				}
				return;
			}
		case commands::CommandId.SELECT_THEME:
			{
				close_overlays(app);
				app.settings_panel.show_page(settings::SettingPage.APPEARANCE);
				app.settings_panel.open_theme_dropdown(app.config);
				return;
			}
		case commands::CommandId.SEARCH_PROJECT:
		case commands::CommandId.SEARCH_REPLACE_PROJECT:
			{
				if (app.search.open)
				{
					app.search.close();
					return;
				}
				if (!*app.project_open)
				{
					app.notifier.push("No project open");
					return;
				}
				close_overlays(app);
				if (id == commands::CommandId.SEARCH_REPLACE_PROJECT)
				{
					app.search.show_replace();
				}
				else
				{
					app.search.show();
				}
				while (rl::get_char_pressed() != 0)
				{
				}
				return;
			}
		case commands::CommandId.SYMBOLS_PROJECT:
			{
				if (!*app.project_open)
				{
					app.notifier.push("No project open");
					return;
				}
				close_overlays(app);
				(void)lsp::lsp_request_workspace_symbols("");
				app.symbols.show(project);
				while (rl::get_char_pressed() != 0)
				{
				}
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
		case commands::CommandId.EXIT_EDITOR:
			project.editor_exit();
			return;
		case commands::CommandId.PAN_LEFT:
			app.canvas.key_pan({ -canvas::settings().key_pan_step, 0.0f });
			return;
		case commands::CommandId.PAN_RIGHT:
			app.canvas.key_pan({ canvas::settings().key_pan_step, 0.0f });
			return;
		case commands::CommandId.PAN_UP:
			app.canvas.key_pan({ 0.0f, -canvas::settings().key_pan_step });
			return;
		case commands::CommandId.PAN_DOWN:
			app.canvas.key_pan({ 0.0f, canvas::settings().key_pan_step });
			return;
		case commands::CommandId.SELECT_LEFT:
		case commands::CommandId.SELECT_RIGHT:
		case commands::CommandId.SELECT_UP:
		case commands::CommandId.SELECT_DOWN:
			{
				project.selection_cleared = false;
				project.ensure_selection();
				project::Dir dir = project::Dir.LEFT;
				if (id == commands::CommandId.SELECT_RIGHT) dir = project::Dir.RIGHT;
				if (id == commands::CommandId.SELECT_UP) dir = project::Dir.UP;
				if (id == commands::CommandId.SELECT_DOWN) dir = project::Dir.DOWN;
				project::NavItem item;
				if (project.item_in_direction(dir, &item)) project.select_nav_item(item);
				return;
			}
		case commands::CommandId.CYCLE_NEXT:
			{
				project::NavItem item;
				if (project.cycle_nav_item(1, &item)) project.select_nav_item(item);
				return;
			}
		case commands::CommandId.CYCLE_PREV:
			{
				project::NavItem item;
				if (project.cycle_nav_item(-1, &item)) project.select_nav_item(item);
				return;
			}
		case commands::CommandId.ZOOM_IN:
			app.canvas.key_zoom(1.0f);
			return;
		case commands::CommandId.ZOOM_OUT:
			app.canvas.key_zoom(-1.0f);
			return;
		case commands::CommandId.FOCUS_TOP_BAR:
			*app.ui_mode = UiMode.TOP_BAR;
			app.bar.clamp_selection(*app.project_open, has_focused_buffer(project));
			return;
		case commands::CommandId.FOCUS_EDITOR:
			enter_edit_mode(project, app.canvas, app.metrics, app.ui_mode, app.edit_grace_frames);
			return;
		case commands::CommandId.TOPBAR_LEFT:
		case commands::CommandId.TOPBAR_UP:
			app.bar.move_selection(-1, *app.project_open, has_focused_buffer(project));
			return;
		case commands::CommandId.TOPBAR_RIGHT:
		case commands::CommandId.TOPBAR_DOWN:
			app.bar.move_selection(1, *app.project_open, has_focused_buffer(project));
			return;
		case commands::CommandId.TOPBAR_ACTIVATE:
			{
				int cmd_id = app.bar.activate(*app.project_open, has_focused_buffer(project));
				if (cmd_id >= 0) run_command((commands::CommandId)cmd_id, app);
				return;
			}
		case commands::CommandId.FOCUS_CANVAS:
			*app.ui_mode = UiMode.MOVE;
			return;
		case commands::CommandId.LEAVE_FOLDER:
			{
				if (project.leave_folder())
				{
					Rect r = project.selected_item_rect();
					if (r.width > 0.0f)
					{
						app.canvas.target.target = { r.x + r.width / 2.0f, r.y + r.height / 2.0f };
					}
				}
				return;
			}
		case commands::CommandId.CYCLE_FOCUS:
			{
				if (*app.ui_mode == UiMode.TOP_BAR)
				{
					*app.ui_mode = UiMode.MOVE;
				}
				else if (project.grabbing)
				{
					if (project.grab_moved) project.snap_selected_to_grid(app.canvas.camera.zoom);
					project.end_grab();
					*app.ui_mode = UiMode.MOVE;
				}
				else if (project.has_selected_item())
				{
					fit_selected_for_grab(project, app.canvas);
					project.begin_grab();
					project.grabbing = true;
				}
				return;
			}
		case commands::CommandId.MINIMIZE_CARD:
			if (project.focus_card >= 0)
			{
				project.end_focus(app.canvas);
				*app.ui_mode = *app.focus_saved_mode;
				project.editor_exit();
				return;
			}
			project.minimize_selected(app.metrics);
			return;
		case commands::CommandId.TOGGLE_FOCUS_MODE:
			{
				if (project.focus_card >= 0)
				{
					project.end_focus(app.canvas);
					*app.ui_mode = *app.focus_saved_mode;
					return;
				}
				int index = focus_mode_target(project, *app.ui_mode);
				if (index < 0)
				{
					app.notifier.push("No file to focus");
					return;
				}
				if (!project.begin_focus(index, app.canvas))
				{
					app.notifier.push("Could not focus file");
					return;
				}
				*app.focus_saved_mode = *app.ui_mode;
				*app.ui_mode = UiMode.EDIT;
				*app.edit_grace_frames = 2;
				return;
			}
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
		case commands::CommandId.PROJECT_DATA:
			{
				app.pending_delete_card = -2;
				RLVector2 center = {
					(float)rl::get_screen_width() / 2.0f,
					(float)rl::get_screen_height() / 2.0f,
				};
				app.delete_menu.open_at(center, { "Open .yun", "Reset project data", "Cancel" });
				return;
			}
		case commands::CommandId.TOGGLE_ARROWS_OVERLAY:
			{
				imports::cycle_mode();
				imports::ImportSettings is = imports::settings();
				bool wrote_global          = false;
				bool wrote_project         = false;
				settings::SettingId[3] ids = {
					settings::SettingId.ARROWS_ENABLED,
					settings::SettingId.ARROWS_RELATED_ONLY,
					settings::SettingId.ARROWS_DRAW_ON_TOP,
				};
				bool[3] values = { is.enabled, is.related_only, is.draw_on_top };
				for (usz i = 0; i < ids.len; i++)
				{
					settings::SettingLayer layer = app.config.settings.source(ids[i]) == settings::SettingLayer.PROJECT
						? settings::SettingLayer.PROJECT
						: settings::SettingLayer.GLOBAL;
					app.config.settings.set_bool(ids[i], values[i], layer);
					if (layer == settings::SettingLayer.PROJECT)
					{
						wrote_project = true;
					}
					else
					{
						wrote_global = true;
					}
				}
				if (wrote_global) (void)app.config.save_global();
				if (wrote_project && *app.project_open)
				{
					(void)app.config.save_project((String)app.project.root);
				}
				return;
			}
		case commands::CommandId.QUIT:
			{
				*app.quit_requested = true;
				return;
			}
		case commands::CommandId.CLOSE_CARD:
			{
				int index = project.focus_card >= 0 ? project.focus_card : target_card_index(project);
				if (project.focus_card >= 0)
				{
					project.end_focus(app.canvas);
					*app.ui_mode = *app.focus_saved_mode;
					project.editor_exit();
				}
				else if (*app.ui_mode == UiMode.EDIT || project.editing)
				{
					project.editor_exit();
					*app.ui_mode = UiMode.MOVE;
					if (app.edit_grace_frames) *app.edit_grace_frames = 0;
				}
				if (index < 0) return;
				FileCard* card = &project.cards[index];
				if (card.ephemeral)
				{
					project.discard_ephemeral(-1);
				}
				else if (card.buffer)
				{
					if (card.dirty)
					{
						project.pending_close = project.focus(index);
					}
					else
					{
						if (editor::unload_buffer(card, project.allocator) && app.mods)
						{
							app.mods.dispatch_file_close(index);
						}
					}
				}
				return;
			}
		case commands::CommandId.TOGGLE_CARD:
			{
				int index = target_card_index(project);
				if (index < 0) return;
				project.set_card_open(index, !project.cards[index].open);
				if (app.mods)
				{
					if (project.cards[index].open)
					{
						app.mods.dispatch_file_open(index);
					}
					else
					{
						app.mods.dispatch_file_close(index);
					}
				}
				return;
			}
		case commands::CommandId.TOGGLE_PREVIEW:
			{
				int index = project.focus_card >= 0 ? project.focus_card : target_card_index(project);
				if (index < 0) return;
				project.toggle_preview(index);
				return;
			}
		case commands::CommandId.RENAME_CARD:
			{
				int index = target_card_index(project);
				if (index < 0) return;
				app.pending_rename_card = index;
				*app.pending_kind = 2;
				app.name_prompt.open_with("Rename", project.cards[index].name);
				return;
			}
		case commands::CommandId.DUPLICATE_CARD:
			{
				int index = target_card_index(project);
				if (index < 0) return;
				RLVector2 pos = project.cards[index].center();
				int duplicate = project.duplicate_card(index, pos);
				if (duplicate < 0)
				{
					app.notifier.push("Could not duplicate");
				}
				else
				{
					project.snap_card_to_grid(duplicate, app.canvas.camera.zoom);
					app.notifier.push("Duplicated");
				}
				return;
			}
		case commands::CommandId.COPY_PATH:
			{
				int index = target_card_index(project);
				if (index < 0) return;
				@pool()
				{
					rl::set_clipboard_text(((String)project.cards[index].path).zstr_tcopy());
				};
				app.notifier.push("Path copied");
				return;
			}
		case commands::CommandId.DELETE_CARD:
			{
				int index = target_card_index(project);
				if (index < 0) return;
				app.pending_delete_card = index;
				RLVector2 center = {
					(float)rl::get_screen_width() / 2.0f,
					(float)rl::get_screen_height() / 2.0f,
				};
				app.delete_menu.open_at(center, { "Delete", "Cancel" });
				return;
			}
		case commands::CommandId.OPEN_CONTEXT_MENU:
			{
				int index = target_card_index(project);
				if (index < 0) return;
				FileCard* card = &project.cards[index];
				open_context_menu(app, context::ContextTarget.CARD, index, project::ROOT_FOLDER, card.center(), -1);
				return;
			}
		case commands::CommandId.MINIMAP_FOCUS:
			{
				Rect bounds;
				if (project.content_bounds(&bounds))
				{
					app.canvas.free_camera();
					app.canvas.target.target = {
						bounds.x + bounds.width / 2.0f,
						bounds.y + bounds.height / 2.0f,
					};
				}
				return;
			}
		case commands::CommandId.ZOOM_RESET:
			(void)fit_camera_to_current_target(app);
			return;
		case commands::CommandId.ZOOM_FIT:
			{
				Rect bounds;
				if (project.content_bounds(&bounds))
				{
					app.canvas.free_camera();
					app.canvas.cancel_motion();
					app.canvas.fit_project(bounds, rl::get_screen_width(), rl::get_screen_height());
				}
				return;
			}
		case commands::CommandId.RELAYOUT:
			{
				if (!project.layout_idle())
				{
					app.notifier.push("Finish the current interaction first");
					return;
				}
				project.invalidate_bounds();
				project.clear_selection();
				app.notifier.push("Canvas relaid out");
				return;
			}
		default:
			return;
	}
}