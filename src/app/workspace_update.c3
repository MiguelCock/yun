module yun;

import raylib6::rl;
import std::math;
import yun::card;
import yun::canvas;
import yun::connections;
import yun::editor;
import yun::imports;
import yun::input;
import yun::project;
import yun::ui;
import yun::vim;

fn void focus_layout_sync(App* app)
{
	if (!app || !app.project || !app.canvas) return;
	project::Project* project = app.project;
	canvas::Canvas* canvas    = app.canvas;
	float left_dock           = 0.0f;
	if (project.focus_card >= 0)
	{
		if (app.git_panel && app.git_panel.visible) left_dock += app.git_panel.width(canvas);
		if (app.explorer && app.explorer.open) left_dock += app.explorer.width();
	}
	project.focus_left_panel_dock = left_dock;
	float right_obstacle = 0.0f;
	if (project.focus_card >= 0)
	{
		if (app.connections && app.connections.open)
		{
			right_obstacle = app.connections.panel_rect().x;
		}
		if (app.ai_panel && app.ai_panel.visible)
		{
			Rect panel = ai_panel_panel_rect(app);
			if (panel.width > 0.0f && (right_obstacle <= 0.0f || panel.x < right_obstacle))
			{
				right_obstacle = panel.x;
			}
		}
	}
	project.focus_right_obstacle = right_obstacle;
	float focus_right_reserve = 0.0f;
	if (project.focus_card >= 0 && minimap::file_visible(project))
	{
		Rect focus_minimap = minimap::minimap_panel(rl::get_screen_width(), rl::get_screen_height());
		if (focus_minimap.width > 0.0f)
		{
			float focus_margin = project::focus_margin_for(canvas.focus_base_rect(project.focus_left_panel_dock));
			float needed       = focus_minimap.width + 16.0f + ui::pxf(8.0f);
			float reserve      = 2.0f * math::max(0.0f, needed - focus_margin);
			focus_right_reserve = reserve;
		}
	}
	project.focus_right_reserve = focus_right_reserve;
	if (project.focus_card >= 0)
	{
		project.update_focus_rect(canvas);
	}
	else if (canvas.offset_override)
	{
		canvas.clear_offset_override();
	}
}

<* Updates arrows, minimap, marquee, drops, project state, imports, canvas, and pending dialogs inline. *>
macro void @workspace_update(s)
{
	bool focus_active  = s.project.focus_card >= 0;
	bool over_minimap  = minimap::over_screen(&s.project, &s.canvas, s.mouse);
	bool arrows_on_top = imports::draw_on_top();
	bool arrow_blocked = focus_active || s.over_top || over_minimap || (!arrows_on_top && s.project.hit_test(
		s.world
	) >= 0);
	if (arrow_blocked)
	{
		s.import_index.clear_hover();
		s.arrow_hovered = false;
	}
	else
	{
		s.arrow_hovered = s.import_index.hit_test(&s.project, s.canvas.camera, s.world);
	}
	s.arrow_hovered_cache = s.arrow_hovered;
	connections::ConnectionTarget connection = s.connections.update_input(&s.project, &s.import_index, &s.symbols);
	if (connection.valid)
	{
		navigate_to_location(
			&s.project,
			&s.canvas,
			s.metrics,
			connection.path,
			(uint)connection.line,
			(uint)connection.column
		);
	}
	s.canvas.pointer_over_ui = s.over_top || s.project.pointer_over_ui(s.world) || over_minimap || s.arrow_hovered;
	if (!s.over_top)
	{
		if (focus_active)
		{
			minimap::update_file(&s.project, s.metrics);
		}
		else
		{
			minimap::update(&s.project, &s.canvas);
		}
	}

	if (s.project.marquee_active && s.project.marquee_holding)
	{
		if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
		{
			s.project.cancel_marquee();
		}
		else
		{
			s.project.update_marquee(s.world);
			bool released = input::mouse_button_released(rl::RLMouseButton.RIGHT);
			if (released || !input::mouse_button_down(rl::RLMouseButton.RIGHT))
			{
				bool dragged = s.project.marquee_dragging;
				s.project.finish_marquee();
				if (released && !dragged && !s.over_top && !over_minimap)
				{
					handle_right_click(&s.app, &s.project, s.metrics, s.world);
				}
			}
		}
	}
	else if (!s.project.marquee_active && !s.over_top && !over_minimap && input::mouse_button_pressed(
		rl::RLMouseButton.RIGHT
	))
	{
		bool can_marquee = s.ui_mode == UiMode.MOVE && s.project.focus_card < 0 && !s.project.grabbing
			&& !s.project.drag_card
			&& !s.project.drag_cluster
			&& !s.project.resizing
			&& !s.project.selecting;
		if (can_marquee)
		{
			s.project.begin_marquee(s.world, s.canvas.camera.zoom);
		}
		else
		{
			handle_right_click(&s.app, &s.project, s.metrics, s.world);
		}
	}

	if (!s.over_top && !over_minimap && rl::is_file_dropped())
	{
		RLFilePathList files = rl::load_dropped_files();
		for (uint i = 0; i < files.count; i++)
		{
			String path = files.paths[i].str_view().copy(mem);
			if (!rl::is_path_file(files.paths[i]))
			{
				int folder_index = s.project.add_folder_from_disk(path, s.world);
				path.free(mem);
				if (folder_index < 0)
				{
					s.notifier.push("Drop folders from inside the project root");
				}
				else
				{
					s.project.snap_cluster_to_grid(folder_index, s.canvas.camera.zoom);
				}
				continue;
			}
			int card_index = s.project.add_card(path, s.world);
			path.free(mem);
			if (card_index < 0)
			{
				s.notifier.push("Could not add dropped file");
			}
			else
			{
				s.project.snap_card_to_grid(card_index, s.canvas.camera.zoom);
			}
		}
		rl::unload_dropped_files(files);
	}

	focus_layout_sync(&s.app);

	bool suppress_edit_input = (s.ui_mode == UiMode.EDIT && s.edit_grace_frames > 0) || s.ui_mode == UiMode.CONSOLE
		|| s.vim_cmd.open
		|| s.panel_key_consumed
		|| (s.connections.open && s.connections.focused);
	if (!suppress_edit_input && ai_inline_handle_input(&s.app, s.metrics, s.frame_now))
	{
		suppress_edit_input = true;
	}
	double update_t0 = rl::get_time();
	s.project.editing = s.ui_mode == UiMode.EDIT;
	int selected_before  = s.project.selected;
	int cluster_before   = s.project.selected_cluster;
	bool pointer_blocked = s.over_top || over_minimap || s.arrow_hovered || s.font_wheel;
	bool carried_changes = s.content_changed;
	s.content_changed = false;
	ui::interaction_push_layer(
		ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 1),
		(int)ui::InteractionLayer.CANVAS
	);
	ui::interaction_push_clip(s.canvas.usable_rect());
	s.project.update(&s.canvas, &s.keymap, suppress_edit_input, s.metrics, pointer_blocked, &s.content_changed);
	ui::interaction_pop_clip();
	ui::interaction_pop_layer();
	if (carried_changes) s.content_changed = true;
	ai_inline_after_update(&s.app, s.frame_now);
	if (s.project.take_drop_failure()) s.notifier.push("Could not move to folder");
	if (s.canvas.camera_mode == canvas::CameraMode.FREE && s.ui_mode == UiMode.MOVE && s.project.focus_card < 0
		&& !pointer_blocked
		&& !s.project.grabbing)
	{
		bool selection_changed = s.project.selected != selected_before || s.project.selected_cluster != cluster_before;
		if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
		{
			int hit = s.project.hit_test(s.world);
			if ((hit >= 0 && (selection_changed || hit == s.project.selected))
				|| (selection_changed && s.project.selected_cluster >= 0))
			{
				s.canvas.lock_camera();
			}
		}
		if (s.canvas.camera_mode == canvas::CameraMode.FREE && input::mouse_button_released(rl::RLMouseButton.LEFT))
		{
			int folder = s.project.cluster_hit(s.world);
			if (folder >= 0 && folder == s.project.selected_cluster) s.canvas.lock_camera();
		}
	}
	if (s.canvas.camera_mode == canvas::CameraMode.LOCKED && s.project.focus_card < 0 && !s.canvas.camera_manual
		&& !s.project.drag_card
		&& !s.project.drag_cluster
		&& !s.project.resizing
		&& !s.project.selecting)
	{
		Rect target;
		if (s.project.camera_target_rect(&target)) s.canvas.track_target_rect(target);
	}
	if (s.project.focus_toggle_requested)
	{
		s.project.focus_toggle_requested = false;
		run_command(commands::CommandId.TOGGLE_FOCUS_MODE, &s.app);
	}
	switch (s.project.vim_state.take_request())
	{
		case vim::Request.NONE:
			break;
		case vim::Request.COMMAND:
			if (s.project.vim_state.mode != vim::Mode.INSERT)
			{
				s.vim_cmd.set_root((String)s.project.root);
				s.vim_cmd.show();
			}
		case vim::Request.SEARCH_FORWARD:
			vim_open_search(&s.app, false);
		case vim::Request.SEARCH_BACKWARD:
			vim_open_search(&s.app, true);
		case vim::Request.SEARCH_NEXT:
			vim_repeat_search(&s.app, false);
		case vim::Request.SEARCH_PREV:
			vim_repeat_search(&s.app, true);
	}
	if (s.project.autosave_enabled && s.frame_now - s.project.last_autosave >= s.project.autosave_interval)
	{
		s.project.last_autosave = s.frame_now;
		for (sz i = 0; i < s.project.cards.len(); i++)
		{
			if (s.project.cards[i].dirty && s.project.cards[i].buffer)
			{
				if (editor::save_buffer(&s.project.cards[i], s.project.allocator))
				{
					s.git_state.mark_dirty(s.frame_now);
					s.mods.dispatch_file_save((int)i);
				}
			}
		}
	}
	s.update_ms += (rl::get_time() - update_t0) * 1000.0;
	if (s.project.focused != s.last_mod_focus)
	{
		s.last_mod_focus = s.project.focused;
		if (s.project.focused >= 0 && s.project.focused < (int)s.project.cards.len())
		{
			FileCard* focused_card = &s.project.cards[s.project.focused];
			s.last_mod_anchor = focused_card.selection_anchor;
			s.last_mod_cursor = focused_card.cursor;
			if (focused_card.open && focused_card.buffer)
			{
				s.mods.dispatch_file_open(s.project.focused);
			}
		}
	}
	else if (s.project.focused >= 0 && s.project.focused < (int)s.project.cards.len())
	{
		FileCard* focused_card = &s.project.cards[s.project.focused];
		if (focused_card.buffer
			&& (focused_card.selection_anchor != s.last_mod_anchor || focused_card.cursor != s.last_mod_cursor))
		{
			s.last_mod_anchor = focused_card.selection_anchor;
			s.last_mod_cursor = focused_card.cursor;
			s.mods.dispatch_selection(s.project.focused, s.last_mod_anchor, s.last_mod_cursor);
		}
	}
	if (s.ui_mode == UiMode.EDIT && s.project.focused < 0)
	{
		s.ui_mode = UiMode.MOVE;
	}
	if (s.project.focus_card >= 0 && s.project.focused < 0)
	{
		s.project.end_focus(&s.canvas);
		s.ui_mode = s.focus_saved_mode;
	}
	s.project.discard_ephemeral(s.project.focused);
	if (s.content_changed)
	{
		s.find_bar.mark_dirty();
		if (s.project.focused >= 0 && s.project.focused < (int)s.project.cards.len())
		{
			s.import_index.note_edit((String)s.project.cards[s.project.focused].path, s.frame_now);
			s.symbols.note_edit((String)s.project.cards[s.project.focused].path, s.frame_now);
		}
		s.content_changed = false;
	}
	s.import_index.flush_edits(&s.project, s.frame_now);
	s.import_index.sync(&s.project);
	s.import_index.refresh_card_paths(&s.project);
	double imports_t0 = rl::get_time();
	imports::ImportIndex.pump(&s.import_index, &s.project);
	if (s.ai.needs_pump()) (void)s.ai.pump((long)(s.frame_now * 1000.0));
	if (s.deterministic_mode)
	{
		s.import_index.cache_dirty = false;
		s.symbols.cache_dirty = false;
	}
	s.scan_ms += (rl::get_time() - imports_t0) * 1000.0;
	if (s.over_top || over_minimap || s.font_wheel) s.canvas.block_zoom = true;
	s.canvas.block_pan = s.project.focus_card >= 0;
	if (s.project.focus_card >= 0) s.canvas.block_zoom = true;
	s.canvas.update();
	s.hover = compute_hover(&s.project, &s.canvas, s.metrics);

	if (s.arrow_hovered && input::mouse_button_pressed(rl::RLMouseButton.LEFT))
	{
		imports::ImportHit hit = s.import_index.hover;
		if (hit.valid && hit.source >= 0 && hit.source < (int)s.project.cards.len())
		{
			FileCard* src             = &s.project.cards[hit.source];
			imports::ImportRef[] refs = s.import_index.imports_for((String)src.path);
			if (hit.ref_index < refs.len)
			{
				imports::ImportRef ref = refs[hit.ref_index];
				navigate_to_location(
					&s.project,
					&s.canvas,
					s.metrics,
					(String)src.path,
					(uint)ref.line,
					(uint)ref.column
				);
				FileCard* focused = s.project.focused_card();
				if (focused) s.project.set_card_open(s.project.focused, true);
			}
		}
	}

	if (s.project.pending_reload >= 0 && !s.reload_menu.open)
	{
		RLVector2 center = {
			(float)rl::get_screen_width() / 2.0f,
			(float)rl::get_screen_height() / 2.0f,
		};
		s.notifier.push("File changed on disk");
		s.reload_menu.open_at(center, { "Reload", "Keep" });
	}
	if (s.project.pending_close >= 0 && !s.close_menu.open)
	{
		RLVector2 center = {
			(float)rl::get_screen_width() / 2.0f,
			(float)rl::get_screen_height() / 2.0f,
		};
		s.notifier.push("Unsaved changes");
		s.close_menu.open_at(center, { "Discard", "Keep" });
	}
}