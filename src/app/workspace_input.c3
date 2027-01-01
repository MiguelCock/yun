module yun;

import raylib6::rl;
import yun::canvas;
import yun::commands;
import yun::connections;
import yun::editor;
import yun::input;
import yun::project;
import yun::topbar;
import yun::update;

<* Dispatches workspace mouse, keyboard, mode, and panel focus input inline. *>
macro void @workspace_input(s)
{
	if (s.ui_mode == UiMode.EDIT && s.edit_grace_frames > 0)
	{
		while (input::char_pressed() != 0)
		{
		}
		s.edit_grace_frames--;
	}
	s.mouse = input::mouse_position();
	s.world = s.canvas.screen_to_world(s.mouse);
	bool over_update = update::notice_contains(&s.config, s.font, s.mouse);
	if (over_update && input::mouse_button_pressed(rl::RLMouseButton.LEFT))
	{
		update::NoticeAction action = update::notice_click(&s.config, s.font, s.mouse);
		if (action == update::NoticeAction.OPEN_RELEASE)
		{
			if (!s.update_check.open_url(s.config.update_release_url))
			{
				s.notifier.push("Could not open browser");
			}
		}
	}
	s.explorer.update_input(&s.app, s.mouse, s.frame_now);
	bool over_explorer    = s.explorer.contains_screen(s.mouse);
	bool over_connections = s.connections.contains_screen(s.mouse);
	if (s.diff_view.open)
	{
		s.diff_view.update(&s.git_state, &s.canvas, s.frame_now);
		if (s.diff_view.close_requested)
		{
			s.diff_view.close_requested = false;
			s.ui_mode = s.diff_saved_mode;
		}
	}
	if (s.conflict_view.open)
	{
		s.conflict_view.update(&s.git_state, &s.canvas, s.frame_now);
		if (s.conflict_view.close_requested)
		{
			s.conflict_view.close_requested = false;
			s.ui_mode = s.conflict_saved_mode;
		}
	}
	if (s.history_view.open && !s.diff_view.open && !s.conflict_view.open)
	{
		s.history_view.update(&s.git_state, &s.canvas, s.frame_now);
		if (s.history_view.close_requested)
		{
			s.history_view.close_requested = false;
			s.ui_mode = s.history_saved_mode;
		}
	}
	if (!s.diff_view.open && !s.conflict_view.open)
	{
		s.console_panel.update_mouse(&s.console_manager, s.console, s.metrics, s.frame_now);
	}
	s.console_manager.sync_height();
	s.console = s.console_manager.active_console();
	s.console_panel = s.console_manager.active_panel();
	s.app.console = s.console;
	s.app.console_panel = s.console_panel;
	s.git_panel.bottom_inset = (s.console_manager.visible
		? ui::pxf(s.console_panel.height)
		: 0.0f) + (topbar::position() == topbar::TopBarPosition.BOTTOM
			? topbar::thickness_for(topbar::TopBarPosition.BOTTOM)
			: 0.0f);
	bool over_console  = s.console_panel.contains_screen(s.mouse);
	bool over_git      = s.git_panel.contains_screen(&s.canvas, s.mouse);
	bool over_ai       = ai_panel_contains_screen(&s.app, s.mouse);
	bool editors_dirty = false;
	for (sz i = 0; i < s.project.cards.len(); i++)
	{
		if (s.project.cards[i].dirty)
		{
			editors_dirty = true;
			break;
		}
	}
	if (!s.diff_view.open && !s.conflict_view.open && !s.history_view.open)
	{
		s.git_panel.update(&s.git_state, &s.canvas, s.frame_now, s.ui_mode == UiMode.SCM, editors_dirty);
	}
	if (s.git_panel.focus_requested)
	{
		if (s.ui_mode != UiMode.SCM) s.scm_saved_mode = s.ui_mode;
		s.ui_mode = UiMode.SCM;
		s.git_panel.focused = true;
		s.git_panel.focus_requested = false;
	}
	if (s.ui_mode == UiMode.SCM && s.git_panel.leave_requested)
	{
		s.ui_mode = s.scm_saved_mode;
		s.git_panel.focused = false;
	}
	if (s.ui_mode == UiMode.SCM && input::mouse_button_pressed(
		rl::RLMouseButton.LEFT
	) && !over_git && !ui::interaction_pointer_consumed())
	{
		s.ui_mode = s.scm_saved_mode;
		s.git_panel.focused = false;
	}
	String git_open_path = "";
	if (s.git_panel.take_open(&git_open_path))
	{
		navigate_to_location(&s.project, &s.canvas, s.metrics, git_open_path, 0, 0);
		git_open_path.free(mem);
		s.ui_mode = UiMode.EDIT;
		s.edit_grace_frames = 2;
	}
	String resolve_rel = "";
	String resolve_abs = "";
	if (s.git_panel.take_resolve(&resolve_rel, &resolve_abs))
	{
		s.conflict_view.open_file(resolve_rel, resolve_abs);
		resolve_rel.free(mem);
		resolve_abs.free(mem);
		if (s.ui_mode != UiMode.CONFLICT) s.conflict_saved_mode = s.ui_mode;
		s.ui_mode = UiMode.CONFLICT;
	}
	String history_path = "";
	if (s.git_panel.take_history(&history_path))
	{
		s.history_view.open_history(&s.git_state, history_path);
		if (history_path.len > 0) history_path.free(mem);
		if (s.ui_mode != UiMode.HISTORY) s.history_saved_mode = s.ui_mode;
		s.ui_mode = UiMode.HISTORY;
	}
	s.over_top = s.diff_view.open || topbar::contains_screen(
		s.mouse
	) || over_update || over_explorer || over_connections || over_console || over_git || over_ai;

	if (s.console_panel.leave_requested)
	{
		if (s.ui_mode == UiMode.CONSOLE) s.ui_mode = s.console_saved_mode;
		s.console_panel.focused = false;
		s.console_panel.leave_requested = false;
	}
	if (s.console_panel.focus_requested)
	{
		if (s.ui_mode != UiMode.CONSOLE) s.console_saved_mode = s.ui_mode;
		s.ui_mode = UiMode.CONSOLE;
		s.console_panel.focused = true;
		s.console_panel.capture_focus();
		s.console_panel.focus_requested = false;
	}

	s.font_wheel = false;
	if (!s.over_top && project::ctrl_down())
	{
		float wheel = input::mouse_wheel_move();
		if (wheel != 0.0f)
		{
			int step = wheel > 0.0f ? 1 : -1;
			int next = editor::clamp_font_size(s.font_size + step);
			if (next != s.font_size)
			{
				s.config.settings.set_int(
					settings::SettingId.EDITOR_FONT_SIZE,
					(long)next,
					settings::SettingLayer.GLOBAL
				);
				s.config.save_global();
				s.font_indicator_until = s.frame_now + 1.2;
			}
			s.font_wheel = true;
		}
	}

	if (s.ui_mode == UiMode.EDIT)
	{
		if (s.keymap.pressed((int)commands::CommandId.FIND, commands::CTX_EDIT))
		{
			run_command(commands::CommandId.FIND, &s.app);
		}
		else if (!editor::settings().vim_mode && s.keymap.pressed((int)commands::CommandId.REPLACE, commands::CTX_EDIT))
		{
			run_command(commands::CommandId.REPLACE, &s.app);
		}
	}

	int key_cmd = -1;
	if (!s.diff_view.open && !s.conflict_view.open && !s.history_view.open) key_cmd = s.keymap.poll(
		commands::CTX_GLOBAL
	);
	if (key_cmd >= 0) run_command((commands::CommandId)key_cmd, &s.app);

	int bar_cmd = -1;
	if (!s.diff_view.open && !s.conflict_view.open && !s.history_view.open)
	{
		@pool()
		{
			topbar::TopBarFrame frame = topbar_frame_for_shell(s);
			bar_cmd = s.bar.update_frame_screen(frame, s.frame_now, s.ui_mode == UiMode.TOP_BAR);
		};
	}
	if (bar_cmd >= 0) run_command((commands::CommandId)bar_cmd, &s.app);

	if (s.explorer.open && s.explorer.focused)
	{
		s.explorer.handle_keys(&s.app, s.frame_now);
		while (input::char_pressed() != 0)
		{
		}
	}
	else if (s.connections.open && s.connections.focused)
	{
		s.panel_key_consumed = true;
		connections::ConnectionTarget target = s.connections.handle_keys(&s.project, &s.import_index, &s.symbols);
		if (target.valid)
		{
			navigate_to_location(&s.project, &s.canvas, s.metrics, target.path, (uint)target.line, (uint)target.column);
		}
		while (input::char_pressed() != 0)
		{
		}
	}
	else if (s.ui_mode == UiMode.CONSOLE)
	{
		if (s.console_panel.update_input(s.console, &s.keymap, s.metrics))
		{
			s.ui_mode = s.console_saved_mode;
			s.console_panel.focused = false;
			s.console_panel.release_focus();
		}
	}
	else if (s.ui_mode == UiMode.TOP_BAR)
	{
		int bar_key_cmd = -1;
		if (bar_cmd < 0)
		{
			bar_key_cmd = s.keymap.poll_exact(commands::CTX_TOP_BAR);
			if (bar_key_cmd < 0 && input::key_pressed(rl::RLKeyboardKey.SPACE))
			{
				bar_key_cmd = (int)commands::CommandId.TOPBAR_ACTIVATE;
			}
			if (bar_key_cmd < 0 && input::key_pressed(rl::RLKeyboardKey.TAB))
			{
				bar_key_cmd = (int)commands::CommandId.FOCUS_CANVAS;
			}
		}
		if (bar_key_cmd >= 0) run_command((commands::CommandId)bar_key_cmd, &s.app);
		while (input::char_pressed() != 0)
		{
		}
	}
	else if (s.ui_mode == UiMode.DIFF)
	{
		while (input::char_pressed() != 0)
		{
		}
	}
	else if (s.ui_mode == UiMode.CONFLICT)
	{
		while (input::char_pressed() != 0)
		{
		}
	}
	else if (s.ui_mode == UiMode.HISTORY)
	{
		while (input::char_pressed() != 0)
		{
		}
	}
	else if (s.ui_mode == UiMode.SCM)
	{
		while (input::char_pressed() != 0)
		{
		}
	}
	else if (s.ui_mode == UiMode.MOVE)
	{
		s.project.ensure_selection();

		if (s.project.grabbing)
		{
			if (s.keymap.pressed((int)commands::CommandId.CYCLE_FOCUS, commands::CTX_MOVE))
			{
				run_command(commands::CommandId.CYCLE_FOCUS, &s.app);
			}
			else if (input::key_pressed(
				rl::RLKeyboardKey.ESCAPE
			) || input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
			{
				if (s.project.grab_moved) s.project.snap_selected_to_grid(s.canvas.camera.zoom);
				s.project.end_grab();
			}
			else
			{
				float grid = s.project.grid_snap_step(&s.canvas);
				if (grid > 0.0f)
				{
					RLVector2 direction = { 0.0f, 0.0f };
					if (input::key_pressed(
						rl::RLKeyboardKey.LEFT
					) || input::key_pressed_repeat(
						rl::RLKeyboardKey.LEFT
					) || input::key_pressed(
						rl::RLKeyboardKey.H
					) || input::key_pressed_repeat(rl::RLKeyboardKey.H)) direction[0] -= 1.0f;
					if (input::key_pressed(
						rl::RLKeyboardKey.RIGHT
					) || input::key_pressed_repeat(
						rl::RLKeyboardKey.RIGHT
					) || input::key_pressed(
						rl::RLKeyboardKey.L
					) || input::key_pressed_repeat(rl::RLKeyboardKey.L)) direction[0] += 1.0f;
					if (input::key_pressed(
						rl::RLKeyboardKey.UP
					) || input::key_pressed_repeat(
						rl::RLKeyboardKey.UP
					) || input::key_pressed(
						rl::RLKeyboardKey.K
					) || input::key_pressed_repeat(rl::RLKeyboardKey.K)) direction[1] -= 1.0f;
					if (input::key_pressed(
						rl::RLKeyboardKey.DOWN
					) || input::key_pressed_repeat(
						rl::RLKeyboardKey.DOWN
					) || input::key_pressed(
						rl::RLKeyboardKey.J
					) || input::key_pressed_repeat(rl::RLKeyboardKey.J)) direction[1] += 1.0f;
					if (direction[0] != 0.0f || direction[1] != 0.0f)
					{
						s.project.apply_grab_delta({ direction[0] * grid, direction[1] * grid }, grid);
					}
				}
				else
				{
					float zoom      = s.canvas.camera.zoom > 0.0f ? s.canvas.camera.zoom : 1.0f;
					float speed     = project::shift_down() ? GRAB_MOVE_FINE_SPEED : GRAB_MOVE_SPEED;
					float step      = speed * s.dt / zoom;
					RLVector2 delta = { 0.0f, 0.0f };
					if (input::key_down(
						rl::RLKeyboardKey.LEFT
					) || input::key_down(rl::RLKeyboardKey.H)) delta[0] -= step;
					if (input::key_down(
						rl::RLKeyboardKey.RIGHT
					) || input::key_down(rl::RLKeyboardKey.L)) delta[0] += step;
					if (input::key_down(rl::RLKeyboardKey.UP) || input::key_down(rl::RLKeyboardKey.K)) delta[1] -= step;
					if (input::key_down(
						rl::RLKeyboardKey.DOWN
					) || input::key_down(rl::RLKeyboardKey.J)) delta[1] += step;
					if (delta[0] != 0.0f || delta[1] != 0.0f) s.project.apply_grab_delta(delta, 0.0f);
				}
			}
			while (input::char_pressed() != 0)
			{
			}
		}
		else if (s.canvas.camera_mode == canvas::CameraMode.FREE && s.project.focus_card < 0)
		{
			if (input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
			{
				RLVector2 crosshair = s.canvas.screen_to_world(s.canvas.usable_center_screen());
				(void)select_camera_target(&s.app, crosshair);
				s.move_repeat.reset();
			}
			else
			{
				bool fine           = input::key_down(
					rl::RLKeyboardKey.LEFT_SHIFT
				) || input::key_down(rl::RLKeyboardKey.RIGHT_SHIFT);
				float speed         = fine ? FREE_CAMERA_PAN_FINE_SPEED : FREE_CAMERA_PAN_SPEED;
				float step          = speed * s.dt;
				RLVector2 pan_delta = { 0.0f, 0.0f };
				if (input::key_down(
					rl::RLKeyboardKey.LEFT
				) || input::key_down(rl::RLKeyboardKey.H)) pan_delta[0] -= step;
				if (input::key_down(
					rl::RLKeyboardKey.RIGHT
				) || input::key_down(rl::RLKeyboardKey.L)) pan_delta[0] += step;
				if (input::key_down(rl::RLKeyboardKey.UP) || input::key_down(rl::RLKeyboardKey.K)) pan_delta[1] -= step;
				if (input::key_down(
					rl::RLKeyboardKey.DOWN
				) || input::key_down(rl::RLKeyboardKey.J)) pan_delta[1] += step;
				if (pan_delta[0] != 0.0f || pan_delta[1] != 0.0f) s.canvas.key_pan(pan_delta);

				int free_cmd = s.keymap.poll_exact(commands::CTX_MOVE);
				if (free_cmd < 0) free_cmd = keypad_zoom_command();
				bool ignored = is_select_command(
					free_cmd
				) || free_cmd
					== (int)commands::CommandId.PAN_LEFT || free_cmd
						== (int)commands::CommandId.PAN_RIGHT || free_cmd
							== (int)commands::CommandId.PAN_UP || free_cmd
								== (int)commands::CommandId.PAN_DOWN || free_cmd
									== (int)commands::CommandId.FOCUS_EDITOR;
				if (free_cmd >= 0 && !ignored)
				{
					run_command((commands::CommandId)free_cmd, &s.app);
				}
			}
			while (input::char_pressed() != 0)
			{
			}
		}
		else
		{
			int move_cmd = s.keymap.poll_exact(commands::CTX_MOVE);
			if (move_cmd < 0 && input::key_pressed(
				rl::RLKeyboardKey.LEFT
			)) move_cmd = (int)commands::CommandId.SELECT_LEFT;
			if (move_cmd < 0 && input::key_pressed(
				rl::RLKeyboardKey.RIGHT
			)) move_cmd = (int)commands::CommandId.SELECT_RIGHT;
			if (move_cmd < 0 && input::key_pressed(rl::RLKeyboardKey.UP)) move_cmd = (int)commands::CommandId.SELECT_UP;
			if (move_cmd < 0 && input::key_pressed(
				rl::RLKeyboardKey.DOWN
			)) move_cmd = (int)commands::CommandId.SELECT_DOWN;
			if (move_cmd < 0 && input::key_pressed(
				rl::RLKeyboardKey.I
			)) move_cmd = (int)commands::CommandId.FOCUS_EDITOR;
			if (move_cmd < 0 && input::key_pressed(
				rl::RLKeyboardKey.ESCAPE
			)) move_cmd = (int)commands::CommandId.LEAVE_FOLDER;
			if (move_cmd < 0) move_cmd = keypad_zoom_command();
			int held_dir    = held_move_dir(&s.keymap);
			double move_now = s.frame_now;
			if (move_cmd >= 0)
			{
				run_command((commands::CommandId)move_cmd, &s.app);
				if (is_select_command(move_cmd))
				{
					s.move_repeat.start(held_dir, move_now);
				}
				else
				{
					s.move_repeat.reset();
				}
			}
			else
			{
				int repeat_cmd = s.move_repeat.tick(held_dir, move_now);
				if (repeat_cmd != 0) run_command((commands::CommandId)repeat_cmd, &s.app);
			}

			while (input::char_pressed() != 0)
			{
			}
		}
	}
}