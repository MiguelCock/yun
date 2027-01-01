module yun @test;

import raylib6::rl;
import std::math::geometry;
import yun::browser;
import yun::canvas;
import yun::config;
import yun::connections;
import yun::console;
import yun::git;
import yun::menu;
import yun::notify;
import yun::palette;
import yun::problems;
import yun::project;
import yun::search;
import yun::settings_panel;
import yun::skin;
import yun::symbols;
import yun::test_support;
import yun::ui;
import yun::vim_command;

fn void test_visual_capture_snapshot_reports_real_interaction_state()
{
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		test_support::reset_theme();
		test_support::reset_ui();
		test_support::reset_topbar();
		test_support::reset_canvas();
		canvas::Canvas canvas;
		canvas.init();
		config::Config config;
		config.init(tmem);
		defer config.destroy();
		config.reset();
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		project::Project project;
		project.init(tmem);
		defer project.destroy();
		palette::Palette palette                = { };
		settings_panel::Panel panel             = { };
		connections::Connections connections    = { };
		git::Panel git_panel                    = { };
		console::ConsoleManager console_manager = { };
		problems::Problems problems             = { };
		search::Search search                   = { };
		symbols::Symbols symbols                = { };
		browser::Browser browser                = { };
		menu::Menu context_menu                 = { };
		vim_command::CommandLine vim_command    = { };
		UiMode mode                             = UiMode.MOVE;
		App app = {
			.project = &project,
			.canvas = &canvas,
			.config = &config,
			.browser = &browser,
			.notifier = &notifier,
			.vim_command = &vim_command,
			.palette = &palette,
			.settings_panel = &panel,
			.problems = &problems,
			.connections = &connections,
			.context_menu = &context_menu,
			.search = &search,
			.symbols = &symbols,
			.console_manager = &console_manager,
			.git_panel = &git_panel,
			.ui_mode = &mode,
		};
		ui::set_animations(false);
		ui::interaction_reset();
		ui::InteractionInput input = ui::interaction_input({ 50.0f, 60.0f }, 1.0);
		input.set_button(rl::RLMouseButton.LEFT, true, true, false);
		ui::interaction_begin_frame(input);
		WidgetId widget = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 7);
		Rect bounds     = { .x = 10.0f, .y = 20.0f, .width = 80.0f, .height = 40.0f };
		Rect clip       = { .x = 20.0f, .y = 25.0f, .width = 30.0f, .height = 10.0f };
		ui::interaction_register_target(widget, "capture.target", bounds);
		ui::interaction_push_layer(widget, (int)ui::InteractionLayer.PANEL);
		assert(ui::interaction_hover(widget, bounds));
		assert(ui::interaction_press(widget, bounds));
		ui::interaction_push_clip(bounds);
		ui::interaction_push_clip(clip);
		ui::interaction_consume_pointer();
		ui::interaction_pop_clip();
		ui::interaction_pop_clip();
		ui::interaction_pop_layer();

		VisualSnapshot snap = visual_capture_snapshot(&app, &project, "capture", 3);
		assert(snap.name.compare_to("capture") == 0 && snap.index == 3);
		assert(snap.hovered_widget.compare_to("capture.target") == 0);
		assert(snap.pressed_widget.compare_to("capture.target") == 0);
		assert(snap.press_origin_widget.compare_to("capture.target") == 0);
		assert(snap.pointer_valid && snap.pointer_x == 50.0f && snap.pointer_y == 60.0f);
		assert(snap.pointer_consumed);
		assert(snap.clip_active && snap.clip_x == 20.0f && snap.clip_y == 25.0f);
		assert(snap.clip_width == 30.0f && snap.clip_height == 10.0f);
		assert(snap.layer_depth == 1);
		assert(snap.target_count >= 1);
		assert(snap.reduced_motion && snap.ui_scale == 1.0f);
	};
}