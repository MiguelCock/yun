module yun @test;

import raylib6::rl;
import yun::browser;
import yun::canvas;
import yun::commands;
import yun::connections;
import yun::console;
import yun::git;
import yun::project;
import yun::prompt;
import yun::search;
import yun::test_support;
import yun::topbar;

fn void test_topbar_focus_mode_command_transitions()
{
	@pool()
	{
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::reset_topbar();
		defer test_support::reset_topbar();
		Project project;
		project.init(tmem);
		assert(project.append_card("/root/a.c3", { 200.0f, 150.0f }) == 0);
		project.selected = 0;

		Canvas canvas;
		canvas.init();
		topbar::TopBar bar;
		bar.init();
		bool project_open = true;
		UiMode mode       = UiMode.MOVE;
		App app = {
			.project = &project,
			.canvas = &canvas,
			.ui_mode = &mode,
			.project_open = &project_open,
			.bar = &bar,
		};

		run_command(commands::CommandId.CYCLE_FOCUS, &app);
		assert(project.grabbing);
		assert(mode == UiMode.MOVE);

		project.apply_grab_delta({ 7.0f, 0.0f }, 0.0f);
		assert(project.grab_moved);
		run_command(commands::CommandId.CYCLE_FOCUS, &app);
		assert(!project.grabbing);
		assert(!project.grab_moved);
		assert(mode == UiMode.MOVE);

		run_command(commands::CommandId.CYCLE_FOCUS, &app);
		assert(project.grabbing);
		assert(mode == UiMode.MOVE);
		run_command(commands::CommandId.CYCLE_FOCUS, &app);
		assert(!project.grabbing);
		assert(mode == UiMode.MOVE);

		project.clear_selection_explicit();
		run_command(commands::CommandId.CYCLE_FOCUS, &app);
		assert(mode == UiMode.MOVE);
		assert(!project.grabbing);
		assert(!project.has_selected_item());

		run_command(commands::CommandId.FOCUS_TOP_BAR, &app);
		assert(mode == UiMode.TOP_BAR);
		run_command(commands::CommandId.FOCUS_CANVAS, &app);
		assert(mode == UiMode.MOVE);

		mode = UiMode.TOP_BAR;
		run_command(commands::CommandId.CYCLE_FOCUS, &app);
		assert(mode == UiMode.MOVE);
		project.destroy();
	};
}

fn void test_panel_toggle_commands_close_visible_panels()
{
	@pool()
	{
		App app              = { };
		UiMode mode          = UiMode.MOVE;
		UiMode console_saved = UiMode.MOVE;
		UiMode scm_saved     = UiMode.MOVE;
		bool project_open    = true;
		console::ConsoleManager manager;
		manager.init(tmem);
		defer manager.destroy();
		git::Panel git_panel;
		git_panel.init(tmem);
		defer git_panel.destroy();
		connections::Connections connections;
		connections.init(tmem);
		defer connections.destroy();
		app.console_manager = &manager;
		app.console_panel = manager.active_panel();
		app.git_panel = &git_panel;
		app.connections = &connections;
		app.ui_mode = &mode;
		app.console_saved_mode = &console_saved;
		app.scm_saved_mode = &scm_saved;
		app.project_open = &project_open;

		// Console opens/focuses, then closes even if focus moved away from the console mode.
		run_command(commands::CommandId.TOGGLE_CONSOLE, &app);
		assert(manager.visible);
		assert(mode == UiMode.CONSOLE);
		assert(console_saved == UiMode.MOVE);
		mode = UiMode.MOVE;
		run_command(commands::CommandId.TOGGLE_CONSOLE, &app);
		assert(!manager.visible);
		assert(mode == UiMode.MOVE);

		console_saved = UiMode.EDIT;
		manager.open();
		mode = UiMode.CONSOLE;
		run_command(commands::CommandId.TOGGLE_CONSOLE, &app);
		assert(!manager.visible);
		assert(mode == UiMode.EDIT);

		// Git opens/focuses, then closes even if focus moved away from SCM mode.
		mode = UiMode.MOVE;
		run_command(commands::CommandId.TOGGLE_SCM, &app);
		assert(git_panel.visible);
		assert(mode == UiMode.SCM);
		assert(scm_saved == UiMode.MOVE);
		mode = UiMode.MOVE;
		run_command(commands::CommandId.TOGGLE_SCM, &app);
		assert(!git_panel.visible);
		assert(mode == UiMode.MOVE);

		scm_saved = UiMode.EDIT;
		git_panel.open();
		mode = UiMode.SCM;
		run_command(commands::CommandId.TOGGLE_SCM, &app);
		assert(!git_panel.visible);
		assert(mode == UiMode.EDIT);

		// Connections button toggles the panel as a project-scoped overlay.
		run_command(commands::CommandId.TOGGLE_CONNECTIONS, &app);
		assert(connections.open);
		run_command(commands::CommandId.TOGGLE_CONNECTIONS, &app);
		assert(!connections.open);
	};
}

fn void test_focus_blocks_canvas_navigation_commands()
{
	@pool()
	{
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		Project project;
		project.init(tmem);
		int index = project.append_card("/root/a.c3", { 0.0f, 0.0f });
		assert(index == 0);
		Canvas canvas;
		canvas.init();
		canvas.target = {
			.offset = { 400.0f, 300.0f },
			.target = { 10.0f, 20.0f },
			.rotation = 0.0f,
			.zoom = 1.0f,
		};
		canvas.camera = canvas.target;
		App app = { .project = &project, .canvas = &canvas };

		project.focus_card = 0;
		project.focused = 0;
		canvas.target.zoom = 2.0f;
		canvas.camera.zoom = 2.0f;
		canvas.target.target = { 10.0f, 20.0f };
		float zoom       = canvas.target.zoom;
		RLVector2 target = canvas.target.target;
		run_command(commands::CommandId.PAN_LEFT, &app);
		run_command(commands::CommandId.PAN_RIGHT, &app);
		run_command(commands::CommandId.PAN_UP, &app);
		run_command(commands::CommandId.PAN_DOWN, &app);
		run_command(commands::CommandId.ZOOM_IN, &app);
		run_command(commands::CommandId.ZOOM_OUT, &app);
		run_command(commands::CommandId.ZOOM_RESET, &app);
		run_command(commands::CommandId.ZOOM_FIT, &app);
		run_command(commands::CommandId.MINIMAP_FOCUS, &app);
		assert(canvas.target.zoom == zoom);
		assert(canvas.target.target[0] == target[0] && canvas.target.target[1] == target[1]);

		project.focus_card = -1;
		project.focused = -1;
		canvas.target.zoom = 1.0f;
		canvas.target.target = { 0.0f, 0.0f };
		float step = canvas::settings().key_pan_step;
		run_command(commands::CommandId.PAN_LEFT, &app);
		assert(canvas.target.target[0] == -step && canvas.target.target[1] == 0.0f);
		run_command(commands::CommandId.PAN_DOWN, &app);
		assert(canvas.target.target[1] == step);
		run_command(commands::CommandId.ZOOM_IN, &app);
		assert(canvas.target.zoom > 1.0f);
		project.selected = 0;
		canvas.free_camera();
		run_command(commands::CommandId.ZOOM_RESET, &app);
		assert(canvas.camera_mode == canvas::CameraMode.FREE);
		project.selected = -1;
		canvas.target.zoom = 1.0f;
		canvas.target.target = { 999.0f, 999.0f };
		run_command(commands::CommandId.MINIMAP_FOCUS, &app);
		assert(canvas.target.target[0] != 999.0f || canvas.target.target[1] != 999.0f);
		canvas.lock_camera();
		canvas.target.zoom = 2.0f;
		canvas.target.target = { 999.0f, 999.0f };
		canvas.block_zoom = true;
		run_command(commands::CommandId.ZOOM_FIT, &app);
		assert(canvas.camera_mode == canvas::CameraMode.FREE);
		assert(canvas.target.target[0] != 999.0f || canvas.target.target[1] != 999.0f);
		assert(canvas.target.zoom <= 1.0f);
		float fit_zoom = canvas.target.zoom;
		run_command(commands::CommandId.ZOOM_IN, &app);
		assert(canvas.target.zoom > fit_zoom);
		float zoomed = canvas.target.zoom;
		run_command(commands::CommandId.ZOOM_OUT, &app);
		assert(canvas.target.zoom < zoomed);
		canvas.block_zoom = false;
		project.destroy();
	};
}

fn void test_topbar_overlay_toggle_commands()
{
	@pool()
	{
		App app = { };
		Prompt prompt;
		prompt.init();
		Browser browser;
		browser.init(tmem);
		defer browser.destroy();
		Search search     = { };
		bool project_open = true;
		int pending_kind  = 0;
		app.name_prompt = &prompt;
		app.browser = &browser;
		app.search = &search;
		app.project_open = &project_open;
		app.pending_kind = &pending_kind;

		prompt.open_with("New file", "");
		run_command(commands::CommandId.NEW_FILE, &app);
		assert(!prompt.open);

		browser.open = true;
		run_command(commands::CommandId.OPEN, &app);
		assert(!browser.open);

		search.open = true;
		run_command(commands::CommandId.SEARCH_REPLACE_PROJECT, &app);
		assert(!search.open);
	};
}