module yun;

import std::math::geometry;
import yun::commands;
import yun::editor;
import yun::project;
import yun::settings;
import yun::skin;

fn bool visual_suite_setup_styles(App* app, project::Project* project, int state)
{
	if (state == 72 || state == 73)
	{
		visual_suite_show_collapsed_folder(app, project, state == 72 ? 0.58f : 1.0f);
		return true;
	}
	if (state < 26 || state > 47) return true;
	switch (state)
	{
		case 26:
			visual_suite_show_style(app, project, "paper");
		case 27:
			visual_suite_show_style(app, project, "blueprint");
		case 28:
			visual_suite_show_style_panel(app, project, "paper");
		case 29:
			visual_suite_show_style_panel(app, project, "blueprint");
		case 30:
			visual_suite_show_style(app, project, "terminal");
		case 31:
			visual_suite_show_style_panel(app, project, "terminal");
		case 32:
			visual_suite_show_style_theme(app, project, "paper", "yun_light");
		case 33:
			visual_suite_show_style_theme(app, project, "blueprint", "yun_light");
		case 34:
			visual_suite_show_style_theme(app, project, "terminal", "yun_light");
		case 35:
			visual_suite_show_style_panel_theme(app, project, "paper", "yun_light");
		case 36:
			if (project.folders.len() > 0)
			{
				project.folders[0].collapsed = true;
				project.current_folder = project::ROOT_FOLDER;
				project.select_folder(0);
				project.invalidate_bounds();
				Rect bounds = project.cluster_visual_bounds(0);
				app.canvas.camera.target = {
					bounds.x + bounds.width / 2.0f,
					bounds.y + bounds.height / 2.0f,
				};
				app.canvas.target.target = app.canvas.camera.target;
				app.canvas.camera.zoom = 0.10f;
				app.canvas.target.zoom = 0.10f;
			}
		case 37:
			@pool()
			{
				String image_path = string::format(tmem, "%s/preview.png", (String)project.root);
				skin::set_surface_image(skin::SurfaceId.FOCUS_BACKDROP, image_path, settings::SettingLayer.PROJECT);
				for (sz i = 0; i < project.cards.len(); i++)
				{
					if (project.cards[i].name.compare_to("demo.c3") == 0)
					{
						(void)project.focus((int)i);
						editor::ensure_buffer(&project.cards[i], project.allocator);
						run_command(commands::CommandId.TOGGLE_FOCUS_MODE, app);
						break;
					}
				}
			};
		case 38:
			@pool()
			{
				String image_path = string::format(tmem, "%s/preview.png", (String)project.root);
				skin::set_surface_image(skin::SurfaceId.MENU, image_path, settings::SettingLayer.PROJECT);
				String[] items = { "Open File", "Rename", "Delete", "Cancel" };
				app.context_menu.open_at({ 360.0f, 220.0f }, items);
			};
		case 39:
			@pool()
			{
				String app_path   = string::format(tmem, "%s/preview.png", (String)project.root);
				String panel_path = string::format(tmem, "%s/wallpaper.bmp", (String)project.root);
				skin::set_surface_image(skin::SurfaceId.APP, app_path, settings::SettingLayer.PROJECT);
				skin::set_surface_image(skin::SurfaceId.PANEL, panel_path, settings::SettingLayer.PROJECT);
				app.palette.show();
			};
		case 40:
			@pool()
			{
				visual_suite_show_style(app, project, "paper");
				String card_path         = string::format(tmem, "%s/wallpaper.bmp", (String)project.root);
				String editor_path       = string::format(tmem, "%s/wallpaper.bmp", (String)project.root);
				String closed_path       = string::format(tmem, "%s/preview.png", (String)project.root);
				String folder_path       = string::format(tmem, "%s/wallpaper.bmp", (String)project.root);
				String folder_title_path = string::format(tmem, "%s/preview.png", (String)project.root);
				skin::set_surface_image(skin::SurfaceId.CARD, card_path, settings::SettingLayer.PROJECT);
				skin::set_surface_image(skin::SurfaceId.CARD_EDITOR, editor_path, settings::SettingLayer.PROJECT);
				skin::set_surface_image(skin::SurfaceId.CLOSED_CARD, closed_path, settings::SettingLayer.PROJECT);
				skin::set_surface_image(skin::SurfaceId.FOLDER, folder_path, settings::SettingLayer.PROJECT);
				skin::set_surface_image(
					skin::SurfaceId.FOLDER_TITLE,
					folder_title_path,
					settings::SettingLayer.PROJECT
				);
				skin::set_image_scope(skin::ImageScope.ALL, settings::SettingLayer.PROJECT);
			};
		case 41:
			app.config.settings.set_bool(settings::SettingId.MINIMAP_ENABLED, true, settings::SettingLayer.GLOBAL);
			app.config.settings.set_float(
				settings::SettingId.MINIMAP_ZOOM_THRESHOLD,
				0.0,
				settings::SettingLayer.GLOBAL
			);
			for (sz i = 0; i < project.cards.len(); i++)
			{
				if (project.cards[i].name.compare_to("demo.c3") == 0)
				{
					int index = project.focus((int)i);
					project.selected = index;
					editor::ensure_buffer(&project.cards[index], project.allocator);
					Rect card = project.cards[index].rect;
					app.canvas.camera.target = { card.x + card.width * 0.5f, card.y + card.height * 0.5f };
					app.canvas.target.target = app.canvas.camera.target;
					app.canvas.camera.zoom = 1.5f;
					app.canvas.target.zoom = 1.5f;
					break;
				}
			}
		case 42:
			app.config.settings.set_bool(settings::SettingId.ARROWS_ENABLED, true, settings::SettingLayer.GLOBAL);
			app.config.settings.set_bool(settings::SettingId.ARROWS_RELATED_ONLY, false, settings::SettingLayer.GLOBAL);
			app.config.settings.set_bool(settings::SettingId.ARROWS_DRAW_ON_TOP, true, settings::SettingLayer.GLOBAL);
			for (sz i = 0; i < project.cards.len(); i++)
			{
				project.cards[i].open = false;
				if (project.cards[i].name.compare_to("arrow_main.c3") == 0)
				{
					int index = project.focus((int)i);
					project.selected = index;
					editor::ensure_buffer(&project.cards[index], project.allocator);
				}
			}
			if (project.folders.len() > 0) project.enter_folder(0);
			project.layout();
			visual_suite_fit_effective_cards(app, project, 84.0f);
		case 43:
			app.config.settings.set_string(
				settings::SettingId.CANVAS_CARD_LAYOUT,
				"grid",
				settings::SettingLayer.GLOBAL
			);
			project.set_card_layout(project::CardLayout.GRID);
			visual_suite_show_style(app, project, "paper");
			for (sz i = 0; i < project.cards.len(); i++) project.cards[i].open = false;
			project.layout();
			visual_suite_fit_effective_cards(app, project, 48.0f);
		case 44:
			app.config.settings.set_string(
				settings::SettingId.CANVAS_GRID_STYLE,
				"crosses",
				settings::SettingLayer.GLOBAL
			);
			app.config.settings.set_float(
				settings::SettingId.CANVAS_GRID_LINE_WIDTH,
				2.5,
				settings::SettingLayer.GLOBAL
			);
			app.config.settings.set_float(
				settings::SettingId.CANVAS_GRID_CROSS_SIZE,
				6.0,
				settings::SettingLayer.GLOBAL
			);
			app.config.settings.set_float(
				settings::SettingId.CANVAS_GRID_DOT_RADIUS,
				3.0,
				settings::SettingLayer.GLOBAL
			);
			if (project.cards.len() > 0)
			{
				int index = project.focus(0);
				project.selected = index;
				editor::ensure_buffer(&project.cards[index], project.allocator);
			}
			Rect grid_bounds;
			if (project.content_bounds(&grid_bounds))
			{
				app.canvas.camera.target = {
					grid_bounds.x + grid_bounds.width * 0.5f,
					grid_bounds.y + grid_bounds.height * 0.5f,
				};
				app.canvas.target.target = app.canvas.camera.target;
			}
			app.canvas.camera.zoom = 0.5f;
			app.canvas.target.zoom = 0.5f;
		case 45:
			app.config.settings.set_string(
				settings::SettingId.CANVAS_GRID_STYLE,
				"dots",
				settings::SettingLayer.GLOBAL
			);
			app.config.settings.set_float(
				settings::SettingId.CANVAS_GRID_DOT_RADIUS,
				3.0,
				settings::SettingLayer.GLOBAL
			);
			app.config.settings.set_float(
				settings::SettingId.CANVAS_GRID_LINE_WIDTH,
				2.5,
				settings::SettingLayer.GLOBAL
			);
			app.config.settings.set_float(
				settings::SettingId.CANVAS_GRID_CROSS_SIZE,
				6.0,
				settings::SettingLayer.GLOBAL
			);
			if (project.cards.len() > 0)
			{
				int index = project.focus(0);
				project.selected = index;
				editor::ensure_buffer(&project.cards[index], project.allocator);
			}
			Rect dot_bounds;
			if (project.content_bounds(&dot_bounds))
			{
				app.canvas.camera.target = {
					dot_bounds.x + dot_bounds.width * 0.5f,
					dot_bounds.y + dot_bounds.height * 0.5f,
				};
				app.canvas.target.target = app.canvas.camera.target;
			}
			app.canvas.camera.zoom = 0.5f;
			app.canvas.target.zoom = 0.5f;
		case 46:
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
			run_command(commands::CommandId.TOGGLE_FOCUS_MODE, app);
			app.git_panel.open();
		case 47:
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
			app.canvas.free_camera();
			run_command(commands::CommandId.TOGGLE_FOCUS_MODE, app);
			app.connections.show();
	}
	return true;
}
fn void visual_suite_show_collapsed_folder(App* app, project::Project* project, float zoom)
{
	if (project.folders.len() == 0) return;
	for (sz i = 0; i < project.folders.len(); i++) project.folders[i].collapsed = true;
	project.current_folder = project::ROOT_FOLDER;
	project.select_folder(0);
	project.invalidate_bounds();
	Rect bounds = project.cluster_bounds(0);
	app.canvas.camera.target = {
		.x = bounds.x + bounds.width / 2.0f,
		.y = bounds.y + bounds.height / 2.0f,
	};
	app.canvas.target.target = app.canvas.camera.target;
	app.canvas.camera.zoom = zoom;
	app.canvas.target.zoom = zoom;
}