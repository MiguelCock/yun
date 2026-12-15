module yun;

import raylib6::rl;
import std::io;
import std::io::file;
import std::io::path;
import std::math::geometry;
import yun::console;
import yun::editor;
import yun::project;
import yun::settings;
import yun::skin;
import yun::topbar;

const String[] VISUAL_STATE_NAMES = {
	"canvas",
	"settings",
	"connections",
	"source-control",
	"console",
	"problems",
	"search",
	"symbols",
	"connections-details",
	"palette",
	"browser",
	"topbar-bottom",
	"topbar-left",
	"topbar-right",
	"topbar-labels",
	"terminal",
	"vim",
	"notifications",
	"imports",
	"imports-far",
	"skin",
	"image-picker",
	"wallpaper",
};

const int VISUAL_STATE_COUNT = (int)VISUAL_STATE_NAMES.len;

struct VisualSuite
{
	bool active;
	String dir;
	int state;
	int frame;
}

VisualSuite g_visual;

fn String visual_shot_path(Allocator allocator, String dir, String name)
{
	if (dir.len > 0 && (dir[^1] == '/' || dir[^1] == '\\')) return string::format(allocator, "%s%s.png", dir, name);
	return string::format(allocator, "%s/%s.png", dir, name);
}

fn void visual_suite_close(App* app)
{
	close_overlays(app);
	app.connections.close();
	app.git_panel.close();
	app.console_manager.close();
	app.browser.open = false;
	*app.ui_mode = UiMode.MOVE;
}

fn void visual_suite_setup(App* app, project::Project* project, int state)
{
	visual_suite_close(app);
	app.config.settings.set_string(settings::SettingId.APP_TOPBAR_POSITION, "top", settings::SettingLayer.GLOBAL);
	topbar::set_position(topbar::TopBarPosition.TOP);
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
			set_console_settings(app.config);
			app.console_manager.apply_settings(console::settings());
			app.console_manager.open();
			focus_console(app);
			if (app.console_manager.active_console())
			{
				Console* terminal_console = app.console_manager.active_console();
				if (terminal_console.start_terminal(80, 24))
				{
					terminal_console.pty.write("printf 'Yun terminal ready\\n'\n");
				}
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
				skin::set_surface_image(skin::SurfaceId.APP, image_path, settings::SettingLayer.PROJECT);
				app.settings_panel.scope = settings::SettingLayer.PROJECT;
				app.settings_panel.skin_surface = skin::SurfaceId.APP;
				app.settings_panel.show_page(settings::SettingPage.SKIN);
				app.settings_panel.open_image_picker(true);
				app.settings_panel.image_picker.select_path(image_path);
			};
		case 22:
			@pool()
			{
				String image_path = string::format(tmem, "%s/wallpaper.bmp", (String)project.root);
				skin::set_surface_image(skin::SurfaceId.CARD, image_path, settings::SettingLayer.PROJECT);
				skin::set_surface_opacity(skin::SurfaceId.CARD, 0.35f, settings::SettingLayer.PROJECT);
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
	}
}

fn void visual_suite_begin(App* app, project::Project* project, String dir)
{
	if (g_visual.active) return;
	g_visual.active = true;
	g_visual.dir = dir.copy(mem);
	g_visual.state = 0;
	g_visual.frame = 0;
	@pool()
	{
		if (catch err = path::mkdir((Path)dir, recursive: true)) return;
		if (catch err = path::mkdir((Path)".yun/visual-tmp", recursive: true)) return;
		io::printfn("visual suite: writing to %s", dir.zstr_tcopy());
	};
	visual_suite_setup(app, project, 0);
}

fn void visual_suite_tick(App* app, project::Project* project)
{
	if (!g_visual.active) return;
	g_visual.frame++;
	int duration = 30;
	if (g_visual.state == 7 && app.symbols.scanning) duration = 240;
	if (g_visual.frame < duration) return;
	@pool()
	{
		String name     = VISUAL_STATE_NAMES[g_visual.state];
		String target   = visual_shot_path(tmem, g_visual.dir, name);
		String temp_rel = string::format(tmem, ".yun/visual-tmp/%s.png", name);
		String cwd      = rl::get_working_directory().str_view();
		String temp_abs = string::format(tmem, "%s/%s", cwd, temp_rel);
		io::printfn("visual suite: %s", target.zstr_tcopy());
		rl::gl_draw_render_batch_active();
		rl::take_screenshot(temp_rel.zstr_tcopy());
		char[]? shot = file::load(tmem, temp_abs);
		if (catch err = shot)
		{
			return;
		}
		(void)file::save((Path)target, shot);
		(void)file::delete(temp_abs);
	};
	g_visual.state++;
	g_visual.frame = 0;
	if (g_visual.state >= VISUAL_STATE_COUNT)
	{
		g_visual.active = false;
		if (g_visual.dir.len) g_visual.dir.free(mem);
		g_visual.dir = "";
		*app.quit_requested = true;
		return;
	}
	visual_suite_setup(app, project, g_visual.state);
}