module yun;

import raylib6::rl;
import std::io;
import std::io::file;
import std::io::path;
import yun::config;
import yun::console;
import yun::find;
import yun::input;
import yun::project;
import yun::render;
import yun::ui;
import yun::settings;
import yun::skin;
import yun::theme;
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
	"grid-dots",
	"grid-crosses",
	"grid-diamonds",
	"style-paper",
	"style-blueprint",
	"panel-paper",
	"panel-blueprint",
	"style-terminal",
	"panel-terminal",
	"style-paper-light",
	"style-blueprint-light",
	"style-terminal-light",
	"panel-paper-light",
	"folder-far",
	"focus-backdrop",
	"menu-image",
	"palette-image",
	"card-surfaces",
	"minimap-zoom",
	"arrows-closed",
	"closed-cards",
	"grid-custom",
	"grid-custom-dots",
	"focus-git-panel",
	"focus-connections",
	"camera-free",
	"multi-select",
	"findbar-panned",
	"findbar-replaced",
	"console-shell",
	"ai-ghost",
	"ai-chat-streaming",
	"ai-permission",
	"ai-diff-preview",
	"ai-slash-menu",
	"ai-context-menu",
	"ai-focus-resize",
	"ai-model-picker",
	"ai-rich-transcript",
	"color-tags",
	"explorer",
	"folded-code",
	"arrows-overlay",
	"theme-dropdown",
	"far-zoom-icons",
	"editing-ring-clip",
	"update-notice",
	"ai-resume-chooser",
	"ai-transcript-selection",
	"interaction-menu",
	"interaction-menu-light",
	"interaction-palette-disabled",
	"interaction-palette-empty",
	"interaction-scale-125",
	"interaction-hover",
	"interaction-drag",
	"ai-transcript-selection-light",
	"component-states",
	"topbar-hover",
	"topbar-focus",
	"topbar-pressed",
	"topbar-selected",
	"topbar-rail-hover",
	"glass-panel",
	"glass-overlay",
	"glass-panel-light",
	"glass-fallback",
	"glass-liquid",
	"glass-skin-dpi",
};

const int VISUAL_STATE_COUNT      = (int)VISUAL_STATE_NAMES.len;
const int VISUAL_WINDOW_WIDTH     = 1280;
const int VISUAL_WINDOW_HEIGHT    = 720;
const float VISUAL_FRAME_DT       = 1.0f / 60.0f;
const int VISUAL_SETTLE_FRAMES    = 30;
const int VISUAL_MAX_FRAMES       = 600;
const String VISUAL_DISPLAY_ROOT  = "/yun/visual-fixture";
const String VISUAL_MANIFEST_FILE = "manifest.json";

extern fn void* visual_glfw_window() @cname("glfwGetCurrentContext");
extern fn void visual_glfw_cursor(void* window, double x, double y) @cname("_glfwInputCursorPos");
const String VISUAL_SNAPSHOT_DIR = "snapshots";

struct VisualSuite
{
	bool active;
	String dir;
	int state;
	int frame;
	int settle;
	bool terminal_sent;
}

VisualSuite g_visual;
bool g_visual_failed;
double g_visual_clock;

fn bool visual_clear_output(String dir)
{
	if (!path::exists((Path)dir)) return true;
	if (!path::is_dir((Path)dir)) return false;
	PathList? entries = path::ls(tmem, (Path)dir, no_dirs: false, no_symlinks: true, recursive: false, relative: false);
	if (catch err = entries) return false;
	foreach (Path entry : entries)
	{
		if (path::is_dir(entry))
		{
			if (catch err = path::rmtree(entry)) return false;
		}
		else
		{
			if (catch err = path::delete(entry)) return false;
		}
	}
	return true;
}

fn double visual_suite_frame_now(bool visual_mode, float dt)
{
	if (!visual_mode) return rl::get_time();
	g_visual_clock += (double)dt;
	return g_visual_clock;
}

fn int visual_suite_exit_code()
{
	return g_visual_failed ? 1 : 0;
}

fn void visual_suite_prepare_config(config::Config* config, String root)
{
	input::clipboard_reset();
	input::clipboard_mock_set(true);
	config.reset();
	skin::reset();
	if (root.len > 0) config.load_project(root);
	settings::Settings* s = &config.settings;
	s.set_string(settings::SettingId.APP_THEME, "dark", settings::SettingLayer.GLOBAL);
	s.set_string(settings::SettingId.APP_TOPBAR_POSITION, "top", settings::SettingLayer.GLOBAL);
	s.set_bool(settings::SettingId.APP_ANIMATIONS, false, settings::SettingLayer.GLOBAL);
	s.set_string(settings::SettingId.APP_GLASS, "off", settings::SettingLayer.GLOBAL);
	s.set_bool(settings::SettingId.APP_EXTERNAL_RELOAD, false, settings::SettingLayer.GLOBAL);
	s.set_bool(settings::SettingId.APP_SLEEP_EDITORS, false, settings::SettingLayer.GLOBAL);
	s.set_float(settings::SettingId.APP_UI_SCALE, 1.0, settings::SettingLayer.GLOBAL);
	s.set_int(settings::SettingId.APP_UI_FONT_SIZE, 16, settings::SettingLayer.GLOBAL);
	s.set_string(settings::SettingId.APP_UI_FONT_FAMILY, "JetBrains Mono", settings::SettingLayer.GLOBAL);
	s.set_float(settings::SettingId.APP_NOTIFICATIONS_TTL, 4.0, settings::SettingLayer.GLOBAL);
	s.set_int(settings::SettingId.APP_NOTIFICATIONS_MAX, 5, settings::SettingLayer.GLOBAL);
	s.set_string(settings::SettingId.APP_NOTIFICATIONS_POSITION, "bottom_left", settings::SettingLayer.GLOBAL);
	s.set_int(settings::SettingId.EDITOR_FONT_SIZE, 16, settings::SettingLayer.GLOBAL);
	s.set_string(settings::SettingId.EDITOR_FONT_FAMILY, "JetBrains Mono", settings::SettingLayer.GLOBAL);
	s.set_int(settings::SettingId.EDITOR_CARET_BLINK_MS, 0, settings::SettingLayer.GLOBAL);
	s.set_bool(settings::SettingId.EDITOR_AUTOSAVE, false, settings::SettingLayer.GLOBAL);
	s.set_bool(settings::SettingId.CANVAS_SMOOTHING, false, settings::SettingLayer.GLOBAL);
	s.set_bool(settings::SettingId.LSP_ENABLED, false, settings::SettingLayer.GLOBAL);
	s.set_bool(settings::SettingId.MODS_ENABLED, false, settings::SettingLayer.GLOBAL);
	s.set_bool(settings::SettingId.CONSOLE_PTY, false, settings::SettingLayer.GLOBAL);
	s.set_string(settings::SettingId.CONSOLE_SHELL, "", settings::SettingLayer.GLOBAL);
	s.set_int(settings::SettingId.GIT_DEBOUNCE_MS, 0, settings::SettingLayer.GLOBAL);
	s.set_bool(settings::SettingId.APP_UPDATES_ENABLED, false, settings::SettingLayer.GLOBAL);
	s.mark_all_changed();
	config.lsp_enabled = false;
}

fn void visual_suite_close(App* app)
{
	visual_suite_reset_input();
	visual_suite_apply_ui_scale(app, 1.0f);
	input::clipboard_reset();
	input::clipboard_mock_set(true);
	ai_inline_reset(app);
	if (app.ai && app.ai.enabled())
	{
		app.config.settings.set_bool(settings::SettingId.AI_ENABLED, false, settings::SettingLayer.GLOBAL);
		app.ai.apply_settings(&app.config.settings, (String)app.project.root);
	}
	if (app.project.focus_card >= 0) app.project.end_focus(app.canvas);
	close_overlays(app);
	ai_panel_reset_visual(app);
	if (app.find_bar)
	{
		visual_findbar_clear(app.find_bar);
		app.find_bar.close();
		app.find_bar.field = find::FindField.QUERY;
	}
	theme::set_by_name("yun_dark");
	app.config.settings.set_string(settings::SettingId.APP_THEME, "yun_dark", settings::SettingLayer.GLOBAL);
	app.connections.close();
	app.git_panel.close();
	app.console_manager.close();
	app.console_manager.reset((String)app.project.root);
	app.browser.open = false;
	if (app.explorer)
	{
		app.explorer.set_open(app, false);
		app.explorer.selected_row = -1;
	}
	app.notifier.update(1000.0f);
	app.bar.init();
	skin::reset();
	app.settings_panel.page = settings::SettingPage.GENERAL;
	app.settings_panel.scope = settings::SettingLayer.GLOBAL;
	app.settings_panel.skin_surface = skin::SurfaceId.APP;
	app.config.settings.set_bool(settings::SettingId.CONSOLE_PTY, false, settings::SettingLayer.GLOBAL);
	app.config.settings.set_string(settings::SettingId.CONSOLE_SHELL, "", settings::SettingLayer.GLOBAL);
	app.config.settings.clear(settings::SettingId.EDITOR_VIM_MODE, settings::SettingLayer.GLOBAL);
	app.config.settings.set_string(settings::SettingId.CANVAS_GRID_STYLE, "lines", settings::SettingLayer.GLOBAL);
	app.config.settings.clear(settings::SettingId.CANVAS_GRID_LINE_WIDTH, settings::SettingLayer.GLOBAL);
	app.config.settings.clear(settings::SettingId.CANVAS_GRID_DOT_RADIUS, settings::SettingLayer.GLOBAL);
	app.config.settings.clear(settings::SettingId.CANVAS_GRID_CROSS_SIZE, settings::SettingLayer.GLOBAL);
	app.config.settings.clear(settings::SettingId.CANVAS_GRID_CELL, settings::SettingLayer.GLOBAL);
	app.config.settings.set_bool(settings::SettingId.MINIMAP_ENABLED, true, settings::SettingLayer.GLOBAL);
	app.config.settings.set_float(settings::SettingId.MINIMAP_ZOOM_THRESHOLD, 0.0, settings::SettingLayer.GLOBAL);
	app.config.settings.set_bool(settings::SettingId.ARROWS_ENABLED, true, settings::SettingLayer.GLOBAL);
	app.config.settings.set_bool(settings::SettingId.ARROWS_RELATED_ONLY, true, settings::SettingLayer.GLOBAL);
	app.config.settings.set_bool(settings::SettingId.ARROWS_DRAW_ON_TOP, false, settings::SettingLayer.GLOBAL);
	app.config.settings.set_string(settings::SettingId.APP_TOPBAR_POSITION, "top", settings::SettingLayer.GLOBAL);
	app.config.settings.set_string(settings::SettingId.CANVAS_CARD_LAYOUT, "deck", settings::SettingLayer.GLOBAL);
	app.config.settings.set_bool(settings::SettingId.APP_UPDATES_ENABLED, false, settings::SettingLayer.GLOBAL);
	app.config.settings.set_string(settings::SettingId.APP_GLASS, "off", settings::SettingLayer.GLOBAL);
	app.config.settings.set_bool(settings::SettingId.APP_ANIMATIONS, false, settings::SettingLayer.GLOBAL);
	ui::set_glass_mode(ui::GlassMode.OFF);
	ui::set_animations(false);
	render::render_glass_reset();
	app.config.clear_update_state();
	app.project.card_layout = project::CardLayout.DECK;
	topbar::set_position(topbar::TopBarPosition.TOP);
	*app.ui_mode = UiMode.MOVE;
	ui::interaction_reset();
}

fn void visual_suite_fail(App* app, String message)
{
	@pool()
	{
		io::printfn("visual suite: error: %s", message.zstr_tcopy());
	};
	g_visual_failed = true;
	g_visual.active = false;
	if (g_visual.dir.len) g_visual.dir.free(mem);
	g_visual.dir = "";
	*app.quit_requested = true;
}

fn void visual_suite_begin(App* app, project::Project* project, String dir)
{
	if (g_visual.active) return;
	g_visual_failed = false;
	g_visual.active = true;
	g_visual.dir = dir.copy(mem);
	g_visual.state = 0;
	g_visual.frame = 0;
	g_visual.settle = 0;
	g_visual.terminal_sent = false;
	bool ok = true;
	@pool()
	{
		if (!visual_clear_output(dir)) ok = false;
		if (ok)
		{
			if (catch err = path::mkdir((Path)dir, recursive: true)) ok = false;
		}
		if (ok)
		{
			String snapshots = visual_join_path(tmem, dir, VISUAL_SNAPSHOT_DIR);
			if (catch err = path::mkdir((Path)snapshots, recursive: true)) ok = false;
		}
		if (ok)
		{
			String manifest_path = visual_join_path(tmem, dir, VISUAL_MANIFEST_FILE);
			String manifest      = visual_manifest_json(tmem);
			if (catch err = file::save((Path)manifest_path, manifest.ptr[0:manifest.len])) ok = false;
		}
		if (ok)
		{
			(void)path::rmtree((Path)".yun/visual-tmp");
			if (catch err = path::mkdir((Path)".yun/visual-tmp", recursive: true)) ok = false;
		}
	};
	if (!ok)
	{
		visual_suite_fail(app, "could not prepare output directory");
		return;
	}
	if (!visual_suite_setup(app, project, 0))
	{
		visual_suite_fail(app, "state setup failed: canvas");
		return;
	}
	@pool()
	{
		io::printfn("visual suite: writing to %s", dir.zstr_tcopy());
	};
}

fn bool visual_suite_capture(App* app, project::Project* project)
{
	bool ok = true;
	@pool()
	{
		String name     = VISUAL_STATE_NAMES[(sz)g_visual.state];
		String target   = visual_shot_path(tmem, g_visual.dir, name);
		String temp_rel = string::format(tmem, ".yun/visual-tmp/%s.png", name);
		String cwd      = rl::get_working_directory().str_view();
		String temp_abs = string::format(tmem, "%s/%s", cwd, temp_rel);
		io::printfn("visual suite: %s", target.zstr_tcopy());
		rl::gl_draw_render_batch_active();
		rl::take_screenshot(temp_rel.zstr_tcopy());
		char[]? shot = file::load(tmem, temp_abs);
		if (catch load_err = shot)
		{
			ok = false;
		}
		else
		{
			if (catch save_err = file::save((Path)target, shot)) ok = false;
			if (ok)
			{
				VisualSnapshot snap  = visual_capture_snapshot(app, project, name, g_visual.state);
				String json          = visual_snapshot_json(tmem, &snap);
				String snapshot_path = string::format(tmem, "%s/%s/%s.json", g_visual.dir, VISUAL_SNAPSHOT_DIR, name);
				if (catch snap_err = file::save((Path)snapshot_path, json.ptr[0:json.len])) ok = false;
			}
		}
		(void)file::delete(temp_abs);
	};
	return ok;
}

fn void visual_suite_tick(App* app, project::Project* project)
{
	if (!g_visual.active) return;
	visual_suite_park_pointer();
	g_visual.frame++;
	if ((g_visual.state == 15 || g_visual.state == 52) && !g_visual.terminal_sent)
	{
		if (!visual_terminal_prompt_ready(app))
		{
			if (g_visual.frame >= VISUAL_MAX_FRAMES)
			{
				@pool()
				{
					visual_suite_fail(app, "state terminal timed out waiting for prompt");
				};
			}
			return;
		}
		Console* terminal_console = app.console_manager.active_console();
		if (!terminal_console || !terminal_console.pty.running)
		{
			visual_suite_fail(app, "terminal process is not running");
			return;
		}
		if (g_visual.state == 15)
		{
			terminal_console.pty.write("printf 'Yun terminal %s\\n' ready\n");
		}
		else
		{
			terminal_console.pty.write("printf 'Yun shell %s\\n' ready\r");
		}
		g_visual.terminal_sent = true;
		return;
	}
	bool ready = visual_state_ready(app, g_visual.state);
	if (!ready)
	{
		if (g_visual.frame >= VISUAL_MAX_FRAMES)
		{
			@pool()
			{
				visual_suite_fail(
					app,
					string::format(
						tmem,
						"state %s timed out waiting for readiness",
						VISUAL_STATE_NAMES[(sz)g_visual.state]
					)
				);
			};
		}
		return;
	}
	if (g_visual.state == 7 && g_visual.settle == 0) visual_sort_symbols(app);
	if (g_visual.state == 8 && g_visual.settle == 0)
	{
		(void)app.connections.enter_detail_list(project, app.symbols);
	}
	g_visual.settle++;
	if (g_visual.settle < VISUAL_SETTLE_FRAMES) return;
	if (!visual_suite_capture(app, project))
	{
		@pool()
		{
			visual_suite_fail(
				app,
				string::format(tmem, "could not capture state %s", VISUAL_STATE_NAMES[(sz)g_visual.state])
			);
		};
		return;
	}
	g_visual.state++;
	g_visual.frame = 0;
	g_visual.settle = 0;
	if (g_visual.state >= VISUAL_STATE_COUNT)
	{
		g_visual.active = false;
		if (g_visual.dir.len) g_visual.dir.free(mem);
		g_visual.dir = "";
		*app.quit_requested = true;
		return;
	}
	if (!visual_suite_setup(app, project, g_visual.state))
	{
		@pool()
		{
			visual_suite_fail(
				app,
				string::format(tmem, "state setup failed: %s", VISUAL_STATE_NAMES[(sz)g_visual.state])
			);
		};
		return;
	}
}

fn void input_script_prepare_config(config::Config* config)
{
	config.load_global();
	config.settings.mark_all_changed();
	config.lsp_enabled = false;
}