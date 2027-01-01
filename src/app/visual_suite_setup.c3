module yun;

import raylib6::rl;
import std::math::geometry;
import std::os::env;
import yun::console;
import yun::editor;
import yun::project;
import yun::settings;
import yun::skin;
import yun::topbar;

fn bool visual_suite_setup(App* app, project::Project* project, int state)
{
	visual_suite_park_pointer();
	visual_suite_close(app);
	app.config.settings.set_string(settings::SettingId.APP_TOPBAR_POSITION, "top", settings::SettingLayer.GLOBAL);
	topbar::set_position(topbar::TopBarPosition.TOP);
	visual_suite_reset_baseline(app);
	switch (state)
	{
		case 0:
			if (project.cards.len() > 0)
			{
				int index = project.focus(0);
				project.selected = index;
				editor::ensure_buffer(&project.cards[index], project.allocator);
			}
		case 1:
			app.settings_panel.show();
		case 2:
			for (sz i = 0; i < project.cards.len(); i++)
			{
				if (project.cards[i].name.compare_to("web.ts") == 0)
				{
					int index = project.focus((int)i);
					project.selected = index;
					editor::ensure_buffer(&project.cards[index], project.allocator);
					break;
				}
			}
			app.connections.show();
		case 3:
			app.git_panel.open();
		case 4:
			app.console_manager.open();
			focus_console(app);
		case 5:
			app.problems.show();
		case 6:
			app.search.show_replace();
		case 7:
			app.symbols.show(project);
		case 8:
			for (sz i = 0; i < project.cards.len(); i++)
			{
				if (project.cards[i].name.compare_to("demo.c3") == 0)
				{
					int index = project.focus((int)i);
					project.selected = index;
					editor::ensure_buffer(&project.cards[index], project.allocator);
					break;
				}
			}
			app.connections.show();
		case 9:
			app.palette.show();
		case 10:
			app.browser.open_at((String)project.root);
			visual_suite_set_browser_display_root(app);
		case 11:
			app.config.settings.set_string(
				settings::SettingId.APP_TOPBAR_POSITION,
				"bottom",
				settings::SettingLayer.GLOBAL
			);
			topbar::set_position(topbar::TopBarPosition.BOTTOM);
		case 12:
			app.config.settings.set_string(
				settings::SettingId.APP_TOPBAR_POSITION,
				"left",
				settings::SettingLayer.GLOBAL
			);
			topbar::set_position(topbar::TopBarPosition.LEFT);
		case 13:
			app.config.settings.set_string(
				settings::SettingId.APP_TOPBAR_POSITION,
				"right",
				settings::SettingLayer.GLOBAL
			);
			topbar::set_position(topbar::TopBarPosition.RIGHT);
		case 14:
			*app.ui_mode = UiMode.TOP_BAR;
			app.bar.selected = 1;
			app.bar.expand[1] = 1.0f;
		case 15:
			app.config.settings.set_bool(settings::SettingId.CONSOLE_PTY, true, settings::SettingLayer.GLOBAL);
			$if !env::WIN32:
				app.config.settings.set_string(
					settings::SettingId.CONSOLE_SHELL,
					"/bin/sh",
					settings::SettingLayer.GLOBAL
				);
			$endif
			set_console_settings(app.config);
			app.console_manager.apply_settings(console::settings());
			app.console_manager.open();
			focus_console(app);
			g_visual.terminal_sent = false;
			if (app.console_manager.active_console())
			{
				Console* terminal_console = app.console_manager.active_console();
				if (!terminal_console.start_terminal(80, 24)) return false;
			}
			else
			{
				return false;
			}
		case 16:
			app.config.settings.set_bool(settings::SettingId.EDITOR_VIM_MODE, true, settings::SettingLayer.GLOBAL);
			for (sz i = 0; i < project.cards.len(); i++)
			{
				if (project.cards[i].name.compare_to("demo.c3") == 0)
				{
					int index = project.focus((int)i);
					project.selected = index;
					editor::ensure_buffer(&project.cards[index], project.allocator);
					break;
				}
			}
			*app.ui_mode = UiMode.EDIT;
			app.vim_command.show();
			int demo_index = visual_find_card(project, "demo.c3");
			if (demo_index >= 0) visual_pan_card(app, project, demo_index, 0.85f, 0.0f, 0.0f);
		case 17:
			app.notifier.push("Visual regression check");
		case 18:
			for (sz i = 0; i < project.cards.len(); i++)
			{
				if (project.cards[i].name.compare_to("arrow_main.c3") == 0)
				{
					int index = project.focus((int)i);
					project.selected = index;
					editor::ensure_buffer(&project.cards[index], project.allocator);
					break;
				}
			}
		case 19:
			for (sz i = 0; i < project.cards.len(); i++)
			{
				if (project.cards[i].name.compare_to("arrow_main.c3") == 0)
				{
					int index = project.focus((int)i);
					project.selected = index;
					editor::ensure_buffer(&project.cards[index], project.allocator);
					break;
				}
			}
			Rect bounds;
			if (project.content_bounds(&bounds))
			{
				app.canvas.camera.target = {
					bounds.x + bounds.width / 2.0f,
					bounds.y + bounds.height / 2.0f,
				};
				app.canvas.target.target = app.canvas.camera.target;
			}
			app.canvas.camera.zoom = 0.05f;
			app.canvas.target.zoom = 0.05f;
		case 20:
			app.settings_panel.show_page(settings::SettingPage.SKIN);
		case 21:
			@pool()
			{
				String image_path = string::format(tmem, "%s/preview.png", (String)project.root);
				app.settings_panel.show_page(settings::SettingPage.SKIN);
				app.settings_panel.scope = settings::SettingLayer.PROJECT;
				app.settings_panel.skin_surface = skin::SurfaceId.APP;
				skin::set_surface_image(skin::SurfaceId.APP, image_path, settings::SettingLayer.PROJECT);
				app.settings_panel.open_image_picker(true, (String)project.root);
				app.settings_panel.image_picker.select_path(image_path);
			};
			app.settings_panel.image_picker.sync_preview(1.0e9);
			app.settings_panel.image_picker.update_preview(1.0e9 + 1.0);
			if (app.settings_panel.image_picker.preview.width <= 0) return false;
			visual_suite_set_picker_display_root(app);
		case 22:
			@pool()
			{
				String image_path = string::format(tmem, "%s/wallpaper.bmp", (String)project.root);
				skin::set_surface_image(skin::SurfaceId.CARD, image_path, settings::SettingLayer.PROJECT);
				skin::set_image_scope(skin::ImageScope.ALL, settings::SettingLayer.PROJECT);
				if (project.cards.len() > 0)
				{
					int index = project.focus(0);
					project.selected = index;
					editor::ensure_buffer(&project.cards[index], project.allocator);
					Rect card = project.cards[index].rect;
					app.canvas.camera.target = { card.x + card.width / 2.0f, card.y + card.height / 2.0f };
					app.canvas.target.target = app.canvas.camera.target;
					app.canvas.camera.zoom = 1.0f;
					app.canvas.target.zoom = 1.0f;
				}
			};
		case 23:
			visual_suite_show_grid(app, project, "dots");
		case 24:
			visual_suite_show_grid(app, project, "crosses");
		case 25:
			visual_suite_show_grid(app, project, "diamonds");
	}
	if (!visual_suite_setup_topbar(app, project, state)) return false;
	if (!visual_suite_setup_styles(app, project, state)) return false;
	if (!visual_suite_setup_interaction(app, project, state)) return false;
	if (!visual_suite_setup_ai(app, project, state)) return false;
	if (!visual_suite_setup_showcase(app, project, state)) return false;
	if (!visual_suite_setup_harness(app, project, state)) return false;
	if (!visual_suite_setup_glass(app, project, state)) return false;
	return true;
}

fn bool visual_suite_setup_topbar(App* app, project::Project* project, int state)
{
	if (state < 81 || state > 85) return true;
	(void)project;
	float screen_w = (float)rl::get_screen_width();
	float screen_h = (float)rl::get_screen_height();
	switch (state)
	{
		case 81:
			{
				Rect r = app.bar.button_rect_for(topbar::TopBarPosition.TOP, 7, screen_w, screen_h);
				visual_suite_set_pointer({ r.x + r.width * 0.5f, r.y + r.height * 0.5f });
			}
		case 82:
			{
				*app.ui_mode = UiMode.TOP_BAR;
				app.bar.selected = 1;
			}
		case 83:
			{
				Rect r = app.bar.button_rect_for(topbar::TopBarPosition.TOP, 2, screen_w, screen_h);
				visual_suite_set_pointer({ r.x + r.width * 0.5f, r.y + r.height * 0.5f });
				visual_suite_set_pointer_button(true, true);
			}
		case 84:
			{
				visual_suite_set_theme(app, "yun_light");
				if (app.explorer)
				{
					app.explorer.set_open(app, true);
					app.explorer.focused = false;
				}
				*app.ui_mode = UiMode.TOP_BAR;
				app.bar.selected = 7;
			}
		case 85:
			{
				app.config.settings.set_string(
					settings::SettingId.APP_TOPBAR_POSITION,
					"left",
					settings::SettingLayer.GLOBAL
				);
				topbar::set_position(topbar::TopBarPosition.LEFT);
				Rect r = app.bar.button_rect_for(topbar::TopBarPosition.LEFT, 7, screen_w, screen_h);
				visual_suite_set_pointer({ r.x + r.width * 0.5f, r.y + r.height * 0.5f });
			}
	}
	return true;
}