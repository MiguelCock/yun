module yun;

import raylib6::rl;
import std::math::geometry;
import yun::canvas;
import yun::commands;
import yun::project;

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

fn void run_command_canvas(commands::CommandId id, App* app, project::Project* project)
{
	switch (id)
	{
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