module yun;

import raylib6::rl;
import std::core::dstring;
import std::io;
import std::io::file;
import std::io::path;
import std::math::geometry;
import yun::editor;
import yun::project;
import yun::settings;
import yun::skin;
import yun::theme;

const String[] MATRIX_PRESETS  = {
	"classic",
	"paper",
	"blueprint",
	"terminal",
};
const String[] MATRIX_CARDS    = {
	"flat",
	"paper",
	"blueprint",
	"terminal",
};
const String[] MATRIX_FOLDERS  = {
	"classic",
	"explorer",
	"tray",
	"box",
};
const String[] MATRIX_ZOOMS    = {
	"far",
	"close",
};
const int MATRIX_SETTLE_FRAMES = 2;
const int MATRIX_COMBO_FRAMES  = 900;
const float MATRIX_FAR_ZOOM    = 0.34f;
const float MATRIX_CLOSE_ZOOM  = 1.0f;
const String MATRIX_MANIFEST   = "manifest.json";

struct UiMatrix
{
	bool active;
	String dir;
	String surface;
	String filter_preset;
	String filter_theme;
	String filter_card;
	String filter_folder;
	String filter_zoom;
	int pi;
	int ti;
	int ci;
	int fi;
	int zi;
	int frame;
	int settle;
	int captures;
	int showcase_folder;
	bool needs_setup;
	bool failed;
	DString manifest;
}

UiMatrix g_matrix;

fn bool matrix_match(String filter, String value)
{
	if (filter.len == 0 || filter.compare_to("all") == 0) return true;
	return filter.compare_to(value) == 0;
}

fn String matrix_arg(String[] args, String prefix)
{
	for (usz i = 1; i < args.len; i++)
	{
		if (args[i].starts_with(prefix)) return args[i][prefix.len..];
	}
	return "";
}

fn String matrix_theme_name()
{
	return theme::name(g_matrix.ti);
}

fn String matrix_preset_name()
{
	return MATRIX_PRESETS[(usz)g_matrix.pi];
}

fn String matrix_card_name()
{
	return MATRIX_CARDS[(usz)g_matrix.ci];
}

fn String matrix_folder_name()
{
	return MATRIX_FOLDERS[(usz)g_matrix.fi];
}

fn String matrix_zoom_name()
{
	return matrix_canvas_surface() ? MATRIX_ZOOMS[(usz)g_matrix.zi] : "open";
}

fn bool matrix_canvas_surface()
{
	return g_matrix.surface.compare_to("canvas") == 0;
}

fn bool matrix_at_end()
{
	if (g_matrix.pi >= (int)MATRIX_PRESETS.len) return true;
	if (!matrix_canvas_surface()) return g_matrix.ti >= theme::count();
	return g_matrix.ti >= theme::count() || g_matrix.ci >= (int)MATRIX_CARDS.len
		|| g_matrix.fi >= (int)MATRIX_FOLDERS.len
		|| g_matrix.zi >= (int)MATRIX_ZOOMS.len;
}

fn bool matrix_valid()
{
	if (!matrix_match(g_matrix.filter_preset, matrix_preset_name())) return false;
	if (!matrix_match(g_matrix.filter_theme, matrix_theme_name())) return false;
	if (!matrix_canvas_surface()) return true;
	if (!matrix_match(g_matrix.filter_card, matrix_card_name())) return false;
	if (!matrix_match(g_matrix.filter_folder, matrix_folder_name())) return false;
	if (!matrix_match(g_matrix.filter_zoom, matrix_zoom_name())) return false;
	return true;
}

fn bool matrix_step_one()
{
	if (matrix_canvas_surface())
	{
		g_matrix.zi++;
		if (g_matrix.zi < (int)MATRIX_ZOOMS.len) return true;
		g_matrix.zi = 0;
		g_matrix.fi++;
		if (g_matrix.fi < (int)MATRIX_FOLDERS.len) return true;
		g_matrix.fi = 0;
		g_matrix.ci++;
		if (g_matrix.ci < (int)MATRIX_CARDS.len) return true;
		g_matrix.ci = 0;
		g_matrix.ti++;
		if (g_matrix.ti < theme::count()) return true;
		g_matrix.ti = 0;
		g_matrix.pi++;
		return g_matrix.pi < (int)MATRIX_PRESETS.len;
	}
	g_matrix.ti++;
	if (g_matrix.ti < theme::count()) return true;
	g_matrix.ti = 0;
	g_matrix.pi++;
	return g_matrix.pi < (int)MATRIX_PRESETS.len;
}

fn bool matrix_skip_to_valid()
{
	while (!matrix_at_end())
	{
		if (matrix_valid()) return true;
		if (!matrix_step_one()) return false;
	}
	return false;
}

fn void matrix_setup_showcase(project::Project* project)
{
	int folder_index = 0;
	for (sz i = 0; i < project.folders.len(); i++)
	{
		String path = (String)project.folders[i].path;
		if (path.contains("src"))
		{
			folder_index = (int)i;
			break;
		}
	}
	g_matrix.showcase_folder = folder_index;
	if (project.folders.len() > 0)
	{
		project.enter_folder(folder_index);
	}
	int chosen = -1;
	for (sz i = 0; i < project.cards.len(); i++)
	{
		if (project.folders.len() > 0 && project.cards[i].folder != folder_index) continue;
		if (project.cards[i].name.compare_to("main.c3") == 0)
		{
			chosen = (int)i;
			break;
		}
		if (chosen < 0) chosen = (int)i;
	}
	if (chosen < 0 && project.cards.len() > 0) chosen = 0;
	for (sz i = 0; i < project.cards.len(); i++) project.cards[i].open = (int)i == chosen;
	if (chosen >= 0)
	{
		int index = project.focus(chosen);
		project.select_card(index);
		editor::ensure_buffer(&project.cards[index], project.allocator);
	}
	project.selected_cluster = -1;
	bool far = matrix_zoom_name().compare_to("far") == 0;
	if (far && project.folders.len() > 0)
	{
		project.clear_selection();
		project.focused = -1;
		project.select_folder(folder_index);
	}
}

fn void matrix_camera(App* app, project::Project* project)
{
	if (!matrix_canvas_surface()) return;
	bool far = MATRIX_ZOOMS[(usz)g_matrix.zi].compare_to("far") == 0;
	if (far)
	{
		Rect bounds;
		bool has = false;
		if (project.folders.len() > 0)
		{
			bounds = project.cluster_visual_bounds(g_matrix.showcase_folder);
			has = true;
		}
		else if (project.content_bounds(&bounds))
		{
			has = true;
		}
		if (!has) return;
		app.canvas.camera.target = { bounds.x + bounds.width / 2.0f, bounds.y + bounds.height / 2.0f };
		app.canvas.target.target = app.canvas.camera.target;
		app.canvas.camera.zoom = MATRIX_FAR_ZOOM;
		app.canvas.target.zoom = MATRIX_FAR_ZOOM;
		return;
	}
	if (project.selected >= 0 && project.selected < (int)project.cards.len())
	{
		Rect card = project.cards[(sz)project.selected].rect;
		if (card.width > 0.0f && card.height > 0.0f)
		{
			app.canvas.camera.target = { card.x + card.width / 2.0f, card.y + card.height / 2.0f };
			app.canvas.target.target = app.canvas.camera.target;
			app.canvas.camera.zoom = MATRIX_CLOSE_ZOOM;
			app.canvas.target.zoom = MATRIX_CLOSE_ZOOM;
		}
	}
}

fn void matrix_apply_combo(App* app, project::Project* project)
{
	close_overlays(app);
	String theme_name = matrix_theme_name();
	(void)theme::set_by_name(theme_name);
	app.config.settings.set_string(settings::SettingId.APP_THEME, theme_name, settings::SettingLayer.GLOBAL);
	skin::set_preset(matrix_preset_name(), settings::SettingLayer.PROJECT);
	if (matrix_canvas_surface())
	{
		skin::set_card_style(skin::card_style_for_name(matrix_card_name()), settings::SettingLayer.PROJECT);
		skin::set_folder_style(skin::folder_style_for_name(matrix_folder_name()), settings::SettingLayer.PROJECT);
	}
	*app.ui_mode = UiMode.MOVE;
	app.canvas.camera_manual = true;
	app.canvas.free_camera();
	bool matrix_far = matrix_zoom_name().compare_to("far") == 0;
	if (g_matrix.surface.compare_to("settings") == 0)
	{
		app.settings_panel.show_page(settings::SettingPage.SKIN);
	}
	else if (g_matrix.surface.compare_to("palette") == 0)
	{
		app.palette.show();
	}
	else
	{
		matrix_setup_showcase(project);
		if (!matrix_far) *app.ui_mode = UiMode.EDIT;
	}
	matrix_camera(app, project);
}

fn String matrix_capture_name(Allocator allocator)
{
	if (matrix_canvas_surface())
	{
		return string::format(
			allocator,
			"canvas__%s__%s__%s__%s__%s.png",
			matrix_preset_name(),
			matrix_card_name(),
			matrix_folder_name(),
			matrix_theme_name(),
			matrix_zoom_name()
		);
	}
	return string::format(allocator, "%s__%s__%s.png", g_matrix.surface, matrix_preset_name(), matrix_theme_name());
}

fn void matrix_append_manifest(String name)
{
	DString* out = &g_matrix.manifest;
	if (g_matrix.captures > 0) out.append_string(",\n");
	out.append_string("    { \"image\": ");
	visual_json_string(out, name);
	out.append_string(", \"surface\": ");
	visual_json_string(out, g_matrix.surface);
	out.append_string(", \"preset\": ");
	visual_json_string(out, matrix_preset_name());
	out.append_string(", \"theme\": ");
	visual_json_string(out, matrix_theme_name());
	if (matrix_canvas_surface())
	{
		out.append_string(", \"card_style\": ");
		visual_json_string(out, matrix_card_name());
		out.append_string(", \"folder_style\": ");
		visual_json_string(out, matrix_folder_name());
		out.append_string(", \"zoom\": ");
		visual_json_string(out, matrix_zoom_name());
	}
	out.append_string(" }");
}

fn bool matrix_capture(App* app, project::Project* project)
{
	(void)project;
	bool ok = true;
	@pool()
	{
		String name     = matrix_capture_name(tmem);
		String target   = visual_join_path(tmem, g_matrix.dir, name);
		String temp_rel = string::format(tmem, ".yun/matrix-tmp/%s", name);
		String cwd      = rl::get_working_directory().str_view();
		String temp_abs = string::format(tmem, "%s/%s", cwd, temp_rel);
		io::printfn("ui-matrix: %s", target.zstr_tcopy());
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
		}
		(void)file::delete(temp_abs);
		matrix_append_manifest(name);
	};
	return ok;
}

fn void matrix_fail(App* app, String message)
{
	@pool()
	{
		io::printfn("ui-matrix: error: %s", message.zstr_tcopy());
	};
	g_matrix.failed = true;
	g_matrix.active = false;
	*app.quit_requested = true;
}

fn bool matrix_advance()
{
	if (!matrix_step_one()) return false;
	return matrix_skip_to_valid();
}

fn void matrix_write_manifest()
{
	if (g_matrix.manifest.str_view().len == 0) return;
	g_matrix.manifest.append_string("\n  ]\n}\n");
	@pool()
	{
		String path_name = visual_join_path(tmem, g_matrix.dir, MATRIX_MANIFEST);
		(void)file::save((Path)path_name, g_matrix.manifest.str_view().ptr[0:g_matrix.manifest.str_view().len]);
	};
	g_matrix.manifest.free();
	g_matrix.manifest = (DString) { };
}

fn void ui_matrix_begin(App* app, project::Project* project, String dir, String[] args)
{
	if (g_matrix.active) return;
	g_matrix = { };
	g_matrix.dir = dir.copy(mem);
	g_matrix.surface = matrix_arg(args, "--ui-matrix-surface=").copy(mem);
	if (g_matrix.surface.len == 0) g_matrix.surface = "canvas".copy(mem);
	g_matrix.filter_preset = matrix_arg(args, "--ui-matrix-preset=").copy(mem);
	g_matrix.filter_theme = matrix_arg(args, "--ui-matrix-theme=").copy(mem);
	g_matrix.filter_card = matrix_arg(args, "--ui-matrix-card=").copy(mem);
	g_matrix.filter_folder = matrix_arg(args, "--ui-matrix-folder=").copy(mem);
	g_matrix.filter_zoom = matrix_arg(args, "--ui-matrix-zoom=").copy(mem);
	bool ok = true;
	if (!matrix_skip_to_valid()) ok = false;
	@pool()
	{
		if (ok && !visual_clear_output(dir)) ok = false;
		if (ok)
		{
			if (catch err = path::mkdir((Path)dir, recursive: true)) ok = false;
		}
		if (ok)
		{
			(void)path::rmtree((Path)".yun/matrix-tmp");
			if (catch err = path::mkdir((Path)".yun/matrix-tmp", recursive: true)) ok = false;
		}
	};
	if (!ok)
	{
		matrix_fail(app, "no matching captures or could not prepare output directory");
		return;
	}
	visual_suite_close(app);
	g_matrix.manifest.init(mem, 4096);
	g_matrix.manifest.append_string("{\n  \"version\": 1,\n  \"suite\": \"yun-ui-matrix\",\n  \"captures\": [\n");
	g_matrix.active = true;
	g_matrix.needs_setup = true;
	g_matrix.frame = 0;
	g_matrix.settle = 0;
	g_matrix.captures = 0;
	@pool()
	{
		io::printfn("ui-matrix: writing to %s", dir.zstr_tcopy());
	};
	(void)project;
}

fn void ui_matrix_tick(App* app, project::Project* project)
{
	if (!g_matrix.active) return;
	visual_suite_park_pointer();
	g_matrix.frame++;
	if (!visual_state_ready(app, 0))
	{
		if (g_matrix.frame >= MATRIX_COMBO_FRAMES)
		{
			matrix_fail(app, "timed out waiting for project readiness");
		}
		return;
	}
	if (g_matrix.needs_setup)
	{
		matrix_apply_combo(app, project);
		g_matrix.needs_setup = false;
		g_matrix.settle = 0;
		g_matrix.frame = 0;
		return;
	}
	if (g_matrix.settle < MATRIX_SETTLE_FRAMES)
	{
		matrix_camera(app, project);
		g_matrix.settle++;
		return;
	}
	if (!matrix_capture(app, project))
	{
		matrix_fail(app, "could not capture matrix screenshot");
		return;
	}
	g_matrix.captures++;
	if (!matrix_advance())
	{
		matrix_write_manifest();
		g_matrix.active = false;
		*app.quit_requested = true;
		@pool()
		{
			io::printfn("ui-matrix: captured %d states", g_matrix.captures);
		};
		return;
	}
	g_matrix.needs_setup = true;
}

fn int ui_matrix_exit_code()
{
	return g_matrix.failed ? 1 : 0;
}

fn bool ui_matrix_enabled()
{
	return g_matrix.dir.len > 0;
}