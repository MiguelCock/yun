module yun;

import raylib6::rl;
import std::io::path;
import std::math::geometry;
import yun::card;
import yun::commands;
import yun::context;
import yun::editor;
import yun::project;
import yun::settings;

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
	ai_panel_persist_reset_project(app, (double)rl::get_time());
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

fn void run_command_files(commands::CommandId id, App* app, project::Project* project)
{
	switch (id)
	{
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
		default:
			return;
	}
}