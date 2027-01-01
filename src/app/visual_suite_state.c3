module yun;

import raylib6::rl;
import std::collections::list;
import std::io::path;
import std::math;
import std::math::geometry;
import std::math::vector;
import yun::card;
import yun::console;
import yun::editor;
import yun::find;
import yun::findbar;
import yun::input;
import yun::project;
import yun::settings;
import yun::skin;
import yun::symbols;
import yun::theme;
import yun::ui;

fn void visual_suite_reset_baseline(App* app)
{
	project::Project* project = app.project;
	if (project.focus_card >= 0) project.end_focus(app.canvas);
	*app.ui_mode = UiMode.MOVE;
	*app.focus_saved_mode = UiMode.MOVE;
	*app.edit_grace_frames = 0;
	project.grabbing = false;
	project.selected_cluster = -1;
	project.current_folder = project::ROOT_FOLDER;
	for (sz i = 0; i < project.folders.len(); i++)
	{
		project.folders[i].collapsed = false;
		project.folders[i].color = card::ColorTag.NONE;
	}
	if (app.explorer)
	{
		app.explorer.open = false;
		app.explorer.focused = false;
		app.explorer.built = false;
		app.explorer.selected_row = -1;
		app.explorer.scroll = 0;
	}
	for (sz i = 0; i < project.cards.len(); i++)
	{
		project.cards[i].open = true;
		project.cards[i].preview = false;
		project.cards[i].color = card::ColorTag.NONE;
		editor::destroy_folds(&project.cards[i], project.allocator);
	}
	project.focused = -1;
	project.clear_selection();
	project.grab_accum_valid = false;
	project.grab_moved = false;
	project.focus_toggle_requested = false;
	project.drag_card = false;
	project.drag_index = -1;
	project.drag_group.clear();
	project.drag_card_moved = false;
	project.drag_collapse_on_release = false;
	project.marquee_active = false;
	project.marquee_dragging = false;
	project.drag_cluster = false;
	project.drag_cluster_index = -1;
	project.drag_cluster_title = false;
	project.cluster_moved = false;
	project.resizing = false;
	project.resize_card = -1;
	project.resize_handle = -1;
	project.selecting = false;
	project.drop_failed = false;
	project.hover_card = -1;
	project.hover_cluster = -1;
	project.clear_jump();
	project.vim_state.reset();
	for (sz i = 0; i < project.cards.len(); i++)
	{
		project.cards[i].scroll = 0.0f;
		project.cards[i].scroll_x = 0.0f;
		project.cards[i].preview_scroll = 0.0f;
		project.cards[i].cursor = 0;
		project.cards[i].selection_anchor = 0;
		project.cards[i].preferred_column = 0;
	}
	if (project.cards.len() > 0)
	{
		int index = project.focus(0);
		project.select_card(index);
		editor::ensure_buffer(&project.cards[index], project.allocator);
	}
	project.layout();
	app.canvas.velocity = { 0.0f, 0.0f };
	app.canvas.unfollow();
	app.canvas.camera_manual = true;
	app.canvas.free_camera();
	apply_chrome_insets(app.canvas, app.git_panel, false, 0.0f);
	app.canvas.camera.offset = { app.canvas.usable_offset_x(), app.canvas.usable_offset_y() };
	app.canvas.target.offset = app.canvas.camera.offset;
	Rect bounds;
	if (project.content_bounds(&bounds))
	{
		app.canvas.fit_zoom(bounds, rl::get_screen_width(), rl::get_screen_height());
		app.canvas.camera = app.canvas.target;
	}
	else
	{
		app.canvas.camera.target = { 0.0f, 0.0f };
		app.canvas.camera.zoom = 1.0f;
		app.canvas.target = app.canvas.camera;
	}
}

fn void visual_suite_set_browser_display_root(App* app)
{
	if (((String)app.browser.dir).len) ((String)app.browser.dir).free(app.browser.allocator);
	app.browser.dir = (Path)VISUAL_DISPLAY_ROOT.copy(app.browser.allocator);
}

fn void visual_suite_set_picker_display_root(App* app)
{
	if (app.settings_panel.image_picker.dir.len)
	{
		app.settings_panel.image_picker.dir.free(app.settings_panel.image_picker.allocator);
	}
	app.settings_panel.image_picker.dir = VISUAL_DISPLAY_ROOT.copy(app.settings_panel.image_picker.allocator);
}

bool g_visual_input_pointer;
Vec2 g_visual_input_pointer_pos;
bool g_visual_input_left_down;
bool g_visual_input_left_pressed;

fn void visual_suite_reset_input()
{
	g_visual_input_pointer = false;
	g_visual_input_pointer_pos = { 0.0f, 0.0f };
	g_visual_input_left_down = false;
	g_visual_input_left_pressed = false;
}

fn void visual_suite_set_pointer_button(bool down, bool pressed)
{
	g_visual_input_left_down = down;
	g_visual_input_left_pressed = down && pressed;
}

fn void visual_suite_park_pointer()
{
	void* window = visual_glfw_window();
	if (window == null) return;
	double x = g_visual_input_pointer ? (double)g_visual_input_pointer_pos[0] : -4096.0;
	double y = g_visual_input_pointer ? (double)g_visual_input_pointer_pos[1] : -4096.0;
	visual_glfw_cursor(window, x, y);
}

fn void visual_suite_set_pointer(Vec2 point)
{
	g_visual_input_pointer = true;
	g_visual_input_pointer_pos = point;
	visual_suite_park_pointer();
}

fn void visual_suite_apply_ui_scale(App* app, float scale)
{
	if (scale < 0.5f) scale = 0.5f;
	if (scale > 2.0f) scale = 2.0f;
	float current = ui::ui_scale();
	app.config.settings.set_float(settings::SettingId.APP_UI_SCALE, (double)scale, settings::SettingLayer.GLOBAL);
	if (current == scale) return;
	float ratio = scale / current;
	ui::set_ui_scale(scale);
	app.project.scale_geometry(ratio);
	app.canvas.camera.target = {
		app.canvas.camera.target[0] * ratio,
		app.canvas.camera.target[1] * ratio,
	};
	app.canvas.target.target = app.canvas.camera.target;
	app.canvas.camera.offset = { app.canvas.usable_offset_x(), app.canvas.usable_offset_y() };
	app.canvas.target.offset = app.canvas.camera.offset;
}

fn void visual_suite_begin_input_frame(double now)
{
	if (g_visual_input_pointer)
	{
		bool pressed = g_visual_input_left_down && g_visual_input_left_pressed;
		g_visual_input_left_pressed = false;
		input::InputSnapshot snapshot = { };
		snapshot.mouse_x = g_visual_input_pointer_pos[0];
		snapshot.mouse_y = g_visual_input_pointer_pos[1];
		snapshot.mouse_down[(int)rl::RLMouseButton.LEFT] = g_visual_input_left_down;
		snapshot.mouse_pressed[(int)rl::RLMouseButton.LEFT] = pressed;
		input::virtual_begin_frame(snapshot);
		ui::InteractionInput interaction = ui::interaction_input(g_visual_input_pointer_pos, now);
		interaction.set_button(rl::RLMouseButton.LEFT, g_visual_input_left_down, pressed, false);
		ui::interaction_begin_frame(interaction);
		return;
	}
	input::virtual_begin_frame_parked();
	ui::interaction_begin_frame_parked(now);
}

fn void visual_suite_fit_effective_cards(App* app, project::Project* project, float padding_px)
{
	if (project.cards.len() == 0) return;
	Rect bounds = { };
	bool has    = false;
	for (sz i = 0; i < project.cards.len(); i++)
	{
		Rect r = project.cards[i].effective_rect();
		if (r.width <= 0.0f || r.height <= 0.0f) continue;
		if (!has)
		{
			bounds = r;
			has = true;
		}
		else
		{
			float x0 = math::min(bounds.x, r.x);
			float y0 = math::min(bounds.y, r.y);
			float x1 = math::max(bounds.x + bounds.width, r.x + r.width);
			float y1 = math::max(bounds.y + bounds.height, r.y + r.height);
			bounds = { .x = x0, .y = y0, .width = x1 - x0, .height = y1 - y0 };
		}
	}
	if (!has || bounds.width <= 0.0f || bounds.height <= 0.0f) return;
	Rect usable   = app.canvas.usable_rect();
	float pad     = padding_px;
	float avail_w = math::max(1.0f, usable.width - pad * 2.0f);
	float avail_h = math::max(1.0f, usable.height - pad * 2.0f);
	float zoom    = math::min(avail_w / bounds.width, avail_h / bounds.height);
	if (zoom <= 0.0f) zoom = 0.45f;
	app.canvas.camera.zoom = zoom;
	app.canvas.target.zoom = zoom;
	app.canvas.camera.target[0] = bounds.x + bounds.width * 0.5f;
	app.canvas.camera.target[1] = bounds.y + bounds.height * 0.5f;
	app.canvas.target.target = app.canvas.camera.target;
}

fn void visual_suite_show_grid(App* app, project::Project* project, String style)
{
	app.config.settings.set_string(settings::SettingId.CANVAS_GRID_STYLE, style, settings::SettingLayer.GLOBAL);
	if (project.cards.len() > 0)
	{
		int index = project.focus(0);
		project.selected = index;
		editor::ensure_buffer(&project.cards[index], project.allocator);
	}
	Rect bounds;
	if (project.content_bounds(&bounds))
	{
		app.canvas.camera.target = { bounds.x + bounds.width / 2.0f, bounds.y + bounds.height / 2.0f };
		app.canvas.target.target = app.canvas.camera.target;
	}
	app.canvas.camera.zoom = 0.5f;
	app.canvas.target.zoom = 0.5f;
}

fn void visual_suite_show_style(App* app, project::Project* project, String style)
{
	skin::set_preset(style, settings::SettingLayer.PROJECT);
	int chosen = -1;
	if (project.folders.len() > 0)
	{
		project.enter_folder(0);
		for (sz i = 0; i < project.cards.len(); i++)
		{
			if (project.cards[i].folder == 0)
			{
				chosen = (int)i;
				break;
			}
		}
	}
	if (chosen < 0) chosen = project.cards.len() > 0 ? 0 : -1;
	for (sz i = 0; i < project.cards.len(); i++) project.cards[i].open = (int)i == chosen;
	if (chosen >= 0)
	{
		int index = project.focus(chosen);
		project.selected = index;
		editor::ensure_buffer(&project.cards[index], project.allocator);
	}
	Rect bounds;
	if (project.folders.len() > 0)
	{
		bounds = project.cluster_visual_bounds(0);
	}
	else if (project.content_bounds(&bounds))
	{
	}
	app.canvas.camera.target = { bounds.x + bounds.width / 2.0f, bounds.y + bounds.height / 2.0f };
	app.canvas.target.target = app.canvas.camera.target;
	app.canvas.camera.zoom = 0.65f;
	app.canvas.target.zoom = 0.65f;
}

fn void visual_suite_show_style_panel(App* app, project::Project* project, String style)
{
	visual_suite_show_style(app, project, style);
	app.settings_panel.show();
}

fn void visual_suite_set_theme(App* app, String theme_name)
{
	(void)theme::set_by_name(theme_name);
	app.config.settings.set_string(settings::SettingId.APP_THEME, theme_name, settings::SettingLayer.GLOBAL);
}

fn void visual_suite_show_style_theme(App* app, project::Project* project, String style, String theme_name)
{
	visual_suite_set_theme(app, theme_name);
	visual_suite_show_style(app, project, style);
}

fn void visual_suite_show_style_panel_theme(App* app, project::Project* project, String style, String theme_name)
{
	visual_suite_set_theme(app, theme_name);
	visual_suite_show_style(app, project, style);
	app.settings_panel.show();
}

fn int visual_find_card(project::Project* project, String name)
{
	for (sz i = 0; i < project.cards.len(); i++)
	{
		if (project.cards[i].name.compare_to(name) == 0) return (int)i;
	}
	return -1;
}

fn void visual_findbar_clear(findbar::FindBar* bar)
{
	bar.open_for(find::FindField.QUERY);
	while (bar.query_view().len > 0) bar.backspace();
	bar.open_for(find::FindField.REPLACE);
	while (bar.replace_view().len > 0) bar.backspace();
}

fn void visual_findbar_type(findbar::FindBar* bar, find::FindField field, String text)
{
	bar.open_for(field);
	(void)bar.paste_text(text);
}

fn void visual_pan_card(App* app, project::Project* project, int index, float zoom, float pan_x, float pan_y)
{
	Rect card = project.cards[index].rect;
	app.canvas.camera_manual = true;
	app.canvas.free_camera();
	app.canvas.velocity = { 0.0f, 0.0f };
	app.canvas.camera.zoom = zoom;
	app.canvas.target.zoom = zoom;
	app.canvas.camera.target = {
		card.x + card.width * 0.5f + pan_x,
		card.y + card.height * 0.5f + pan_y,
	};
	app.canvas.target.target = app.canvas.camera.target;
}

fn int visual_string_count(String text, String needle)
{
	return (int)text.count(needle);
}

fn bool visual_terminal_prompt_ready(App* app)
{
	Console* terminal_console = app.console_manager.active_console();
	if (!terminal_console || !terminal_console.pty.running) return false;
	bool ready = false;
	@pool()
	{
		String text = terminal_console.terminal.copy_text(tmem);
		ready = visual_string_count(text, "$") >= 1;
	};
	return ready;
}

fn bool visual_terminal_ready(App* app)
{
	Console* terminal_console = app.console_manager.active_console();
	if (!terminal_console || !terminal_console.pty.running) return false;
	bool ready = false;
	@pool()
	{
		String text = terminal_console.terminal.copy_text(tmem);
		ready = text.contains("Yun terminal ready") && visual_string_count(text, "$") >= 2;
	};
	return ready;
}

fn bool visual_shell_ready(App* app)
{
	Console* terminal_console = app.console_manager.active_console();
	if (!terminal_console || !terminal_console.pty.running) return false;
	bool ready = false;
	@pool()
	{
		String text = terminal_console.terminal.copy_text(tmem);
		ready = text.contains("Yun shell ready") && visual_string_count(text, "$") >= 2;
	};
	return ready;
}

fn bool visual_git_ready(App* app)
{
	if (!app.git.checked) return false;
	if (!app.git.is_repo) return true;
	if (app.git.busy || app.git.refreshing || app.git.in_flight_id != 0) return false;
	return app.git.branches_loaded && app.git.has_status;
}

fn bool visual_imports_ready(App* app)
{
	return !app.import_index.scanning && !app.import_index.edges_dirty;
}

fn bool visual_symbols_ready(App* app)
{
	return app.symbols.auto_scan && !app.symbols.scanning && !app.symbols.dirty;
}

fn bool visual_symbol_before(App* app, symbols::SymbolRef a, symbols::SymbolRef b)
{
	symbols::CardSymbols* fa = &app.symbols.files[(sz)a.file];
	symbols::CardSymbols* fb = &app.symbols.files[(sz)b.file];
	int path_cmp             = fa.path.compare_to(fb.path);
	if (path_cmp != 0) return path_cmp < 0;
	symbols::Symbol* sa = &fa.symbols[(sz)a.index];
	symbols::Symbol* sb = &fb.symbols[(sz)b.index];
	if (sa.line != sb.line) return sa.line < sb.line;
	if (sa.column != sb.column) return sa.column < sb.column;
	return sa.name.compare_to(sb.name) < 0;
}

fn void visual_sort_symbols(App* app)
{
	List{symbols::SymbolRef}* matches = &app.symbols.matches;
	for (sz i = 1; i < matches.len(); i++)
	{
		sz j = i;
		while (j > 0 && visual_symbol_before(app, matches.get(j), matches.get(j - 1)))
		{
			matches.swap(j - 1, j);
			j--;
		}
	}
}

fn bool visual_state_ready(App* app, int state)
{
	if (!visual_imports_ready(app)) return false;
	if (!visual_git_ready(app)) return false;
	if (app.symbols.auto_scan && app.symbols.scanning) return false;
	if (state == 7 && !visual_symbols_ready(app)) return false;
	if (state == 15 && !visual_terminal_ready(app)) return false;
	if (state == 52 && !visual_shell_ready(app)) return false;
	if (state == 53 && !ai_inline_ghost_visible(app)) return false;
	return true;
}