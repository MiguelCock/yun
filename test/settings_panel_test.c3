module yun::settings_panel @test;

import raylib6::rl;
import std::io::path;
import std::os::env;
import std::math;
import yun::commands;
import yun::config;
import yun::input;
import yun::notify;
import yun::ui;
import yun::image_picker;
import yun::keymap;
import yun::settings;
import yun::skin;
import yun::test_support;
import yun::theme;

fn void test_command_descriptions()
{
	for (usz i = 0; i < commands::command_count(); i++)
	{
		String description = commands::command_description((commands::CommandId)i);
		assert(description.len > 0);
		for (usz c = 0; c < description.len; c++) assert(description[c] != '\n');
	}
}

fn void test_command_groups()
{
	assert(commands::COMMAND_GROUPS.len == 8);
	bool[8] used;
	for (usz i = 0; i < commands::command_count(); i++)
	{
		String group =  commands::command_group((commands::CommandId)i);
		int found    = -1;
		for (usz g = 0; g < commands::COMMAND_GROUPS.len; g++)
		{
			if (commands::COMMAND_GROUPS[g].compare_to(group) == 0) found = (int)g;
		}
		assert(found >= 0);
		used[found] = true;
	}
	for (usz g = 0; g < commands::COMMAND_GROUPS.len; g++) assert(used[g]);
	assert(commands::command_group(commands::CommandId.SAVE).compare_to("General") == 0);
	assert(commands::command_group(commands::CommandId.PAN_LEFT).compare_to("Canvas") == 0);
	assert(commands::command_group(commands::CommandId.UNDO).compare_to("Editor") == 0);
	assert(commands::command_group(commands::CommandId.CONSOLE_RUN).compare_to("Console") == 0);
	assert(commands::command_group(commands::CommandId.LIST_UP).compare_to("Overlays") == 0);
	assert(commands::command_group(commands::CommandId.SETTINGS_RESET).compare_to("Settings") == 0);
	assert(commands::command_group(commands::CommandId.TOPBAR_LEFT).compare_to("Top bar") == 0);
	assert(commands::command_group(commands::CommandId.TOGGLE_CONSOLE).compare_to("Console") == 0);
	assert(commands::command_group(commands::CommandId.TOGGLE_SETTINGS).compare_to("Settings") == 0);
	assert(commands::command_group(commands::CommandId.FOCUS_TOP_BAR).compare_to("Top bar") == 0);
}

fn void test_keys_grouped_rows()
{
	@pool()
	{
		Panel p;
		p.init(tmem);
		p.show();
		p.set_page(settings::SettingPage.KEYS);

		assert(p.rows.len() == (sz)commands::command_count() + (sz)commands::COMMAND_GROUPS.len + 1);
		String current    = "";
		int command_rows  = 0;
		int headers       = 0;
		bool found_action = false;
		for (sz i = 0; i < p.rows.len(); i++)
		{
			Row row = p.rows[i];
			if (row.kind == RowKind.HEADER)
			{
				current = row.section;
				headers++;
				bool known = false;
				for (usz g = 0; g < commands::COMMAND_GROUPS.len; g++)
				{
					if (commands::COMMAND_GROUPS[g].compare_to(current) == 0) known = true;
				}
				assert(known);
			}
			if (row.kind == RowKind.COMMAND)
			{
				command_rows++;
				assert(current.len > 0);
				assert(commands::command_group(row.command).compare_to(current) == 0);
			}
			if (row.kind == RowKind.ACTION) found_action = true;
		}
		assert(command_rows == (int)commands::command_count());
		assert(headers == (int)commands::COMMAND_GROUPS.len);
		assert(found_action);
		assert(p.selected_row() >= 0);
		assert(p.rows[p.rows.len() - 1].kind == RowKind.ACTION);

		p.layout_keys(2);
		int first  = -1;
		int second = -1;
		int third  = -1;
		for (sz i = 0; i < p.rows.len(); i++)
		{
			if (p.rows[i].kind != RowKind.COMMAND) continue;
			if (first < 0)
			{
				first = (int)i;
			}
			else if (second < 0)
			{
				second = (int)i;
			}
			else if (third < 0)
			{
				third = (int)i;
				break;
			}
		}
		assert(first >= 0 && second >= 0 && third >= 0);
		assert(p.rows[first].grid_col == 0);
		assert(p.rows[second].grid_col == 1);
		assert(p.rows[first].grid_y == p.rows[second].grid_y);
		assert(p.rows[third].grid_y > p.rows[first].grid_y);
		p.destroy();
	};
}

fn void test_key_search_description_and_group()
{
	assert(command_matches(commands::CommandId.SAVE, "disk"));
	assert(!command_matches(commands::CommandId.QUIT, "disk"));
	assert(command_matches(commands::CommandId.LIST_UP, "overlays"));
	assert(command_matches(commands::CommandId.SAVE, "general"));
	assert(command_matches(commands::CommandId.SAVE, "save"));
	assert(command_matches(commands::CommandId.SAVE, "save_file") == false);
	assert(!command_matches(commands::CommandId.SAVE, "zzzzz"));
}

fn void test_key_filters()
{
	@pool()
	{
		config::Config cfg;
		cfg.init(tmem);
		cfg.set_key_binding("save", "Ctrl+O", settings::SettingLayer.GLOBAL);
		cfg.set_key_binding("quit", "", settings::SettingLayer.GLOBAL);

		keymap::Keymap km;
		km.init(tmem);
		km.build(&cfg);

		Panel p;
		p.init(tmem);
		p.set_sources(&km, &cfg);
		p.show();
		p.set_page(settings::SettingPage.KEYS);

		p.set_key_filter(KeyFilter.ALL);
		int all_rows = 0;
		for (sz i = 0; i < p.rows.len(); i++)
		{
			if (p.rows[i].kind == RowKind.COMMAND) all_rows++;
		}
		assert(all_rows == (int)commands::command_count());

		p.set_key_filter(KeyFilter.CONFLICTS);
		bool conflict_save = false;
		bool conflict_open = false;
		bool conflict_quit = false;
		for (sz i = 0; i < p.rows.len(); i++)
		{
			if (p.rows[i].kind != RowKind.COMMAND) continue;
			if (p.rows[i].command == commands::CommandId.SAVE) conflict_save = true;
			if (p.rows[i].command == commands::CommandId.OPEN) conflict_open = true;
			if (p.rows[i].command == commands::CommandId.QUIT) conflict_quit = true;
		}
		assert(conflict_save);
		assert(conflict_open);
		assert(!conflict_quit);

		p.set_key_filter(KeyFilter.MODIFIED);
		bool modified_save = false;
		bool modified_quit = false;
		bool modified_open = false;
		for (sz i = 0; i < p.rows.len(); i++)
		{
			if (p.rows[i].kind != RowKind.COMMAND) continue;
			if (p.rows[i].command == commands::CommandId.SAVE) modified_save = true;
			if (p.rows[i].command == commands::CommandId.QUIT) modified_quit = true;
			if (p.rows[i].command == commands::CommandId.OPEN) modified_open = true;
		}
		assert(modified_save);
		assert(modified_quit);
		assert(!modified_open);

		p.set_key_filter(KeyFilter.UNBOUND);
		bool unbound_quit       = false;
		bool unbound_new_folder = false;
		bool unbound_save       = false;
		for (sz i = 0; i < p.rows.len(); i++)
		{
			if (p.rows[i].kind != RowKind.COMMAND) continue;
			if (p.rows[i].command == commands::CommandId.QUIT) unbound_quit = true;
			if (p.rows[i].command == commands::CommandId.NEW_FOLDER) unbound_new_folder = true;
			if (p.rows[i].command == commands::CommandId.SAVE) unbound_save = true;
		}
		assert(unbound_quit);
		assert(unbound_new_folder);
		assert(!unbound_save);

		p.destroy();
		km.destroy();
		cfg.destroy();
	};
}

fn void test_key_selection_movement()
{
	@pool()
	{
		Panel p;
		p.init(tmem);
		p.show();
		p.set_page(settings::SettingPage.KEYS);
		p.layout_keys(2);

		int first  = -1;
		int second = -1;
		int third  = -1;
		int last   = -1;
		for (sz i = 0; i < p.rows.len(); i++)
		{
			if (p.rows[i].kind != RowKind.COMMAND) continue;
			if (first < 0)
			{
				first = (int)i;
			}
			else if (second < 0)
			{
				second = (int)i;
			}
			else if (third < 0)
			{
				third = (int)i;
			}
			last = (int)i;
		}
		assert(first >= 0 && second >= 0 && third >= 0 && last >= 0);

		p.selected = first;
		p.move_keys_horizontal(1);
		assert(p.selected == second);
		p.move_keys_horizontal(-1);
		assert(p.selected == first);
		p.move_keys_vertical(1);
		assert(p.selected == third);
		p.move_keys_edge(true);
		assert(p.selected == last);
		p.move_keys_edge(false);
		assert(p.selected == first);
		p.move_keys_page(1);
		assert(p.selected != first);
		p.destroy();
	};
}

fn void test_keys_filter()
{
	@pool()
	{
		Panel p;
		p.init(tmem);
		p.show();
		p.append_query('s');
		p.append_query('a');
		p.append_query('v');
		p.append_query('e');
		p.rebuild();

		bool found_save = false;
		for (sz i = 0; i < p.rows.len(); i++)
		{
			if (p.rows[i].kind == RowKind.COMMAND && p.rows[i].command == commands::CommandId.SAVE) found_save = true;
		}
		assert(found_save);
		p.destroy();
	};
}

fn void test_step_int_clamps()
{
	settings::SettingSpec s = settings::SETTINGS[(int)settings::SettingId.EDITOR_FONT_SIZE];
	assert(step_int(s, 16, 1) == 17);
	assert(step_int(s, 16, -1) == 15);
	assert(step_int(s, 48, 1) == 48);
	assert(step_int(s, 8, -1) == 8);
}

fn void test_step_float_clamps()
{
	settings::SettingSpec s = {
		.kind = settings::SettingKind.FLOAT,
		.min = 0.5,
		.max = 2.0,
		.step = 0.25,
	};
	assert(step_float(s, 1.0, 1) == 1.25);
	assert(step_float(s, 2.0, 1) == 2.0);
	assert(step_float(s, 0.5, -1) == 0.5);
}

fn void test_enum_next_wraps()
{
	String[] options = settings::SETTINGS[(int)settings::SettingId.APP_THEME].options;
	assert(options.len >= 2);
	assert(enum_next(options, "yun_dark", 1).compare_to("yun_dark_darker") == 0);
	assert(enum_next(options, "yun_dark", -1).compare_to("github_light") == 0);
	assert(enum_next(options, "github_light", 1).compare_to("yun_dark") == 0);
	assert(enum_next(options, "unknown", 1).compare_to("yun_dark") == 0);
	assert(enum_next(options, "unknown", -1).compare_to("github_light") == 0);
}

fn void test_matches()
{
	assert(matches("editor", "Font size", "font_size", "Editor font size in pixels.", ""));
	assert(matches("editor", "Font size", "font_size", "Editor font size in pixels.", "font"));
	assert(matches("editor", "Font size", "font_size", "Editor font size in pixels.", "edf"));
	assert(!matches("editor", "Font size", "font_size", "Editor font size in pixels.", "zzz"));
}
fn void test_page_mapping()
{
	assert(settings::page_for(settings::SettingId.APP_THEME) == settings::SettingPage.APPEARANCE);
	assert(settings::page_for(settings::SettingId.EDITOR_FONT_SIZE) == settings::SettingPage.EDITOR);
	assert(settings::page_for(settings::SettingId.CANVAS_GRID_CELL) == settings::SettingPage.CANVAS);
	assert(settings::page_for(settings::SettingId.CANVAS_GRID_STYLE) == settings::SettingPage.CANVAS);
	assert(settings::page_for(settings::SettingId.SEARCH_MAX_RESULTS) == settings::SettingPage.ADVANCED);
	assert(settings::page_for(settings::SettingId.CANVAS_SNAP_TO_GRID) == settings::SettingPage.CANVAS);
	assert(settings::page_for(settings::SettingId.CANVAS_SNAP_STEP) == settings::SettingPage.CANVAS);
	assert(settings::page_for(settings::SettingId.CONSOLE_MAX_LINES) == settings::SettingPage.CONSOLE);
	assert(settings::page_for(settings::SettingId.CONSOLE_NOTIFY) == settings::SettingPage.CONSOLE);
	assert(settings::page_for(settings::SettingId.CONSOLE_RESTORE_SESSIONS) == settings::SettingPage.CONSOLE);
	assert(settings::page_for(settings::SettingId.CONSOLE_AUTO_SCROLL) == settings::SettingPage.CONSOLE);
	assert(settings::page_for(settings::SettingId.CONSOLE_AUTOCOMPLETE) == settings::SettingPage.CONSOLE);
	assert(settings::page_for(settings::SettingId.LSP_ENABLED) == settings::SettingPage.INTEGRATIONS);
	assert(settings::page_for(settings::SettingId.APP_SKIP_SUBMODULES) == settings::SettingPage.GENERAL);
	assert(settings::page_for(settings::SettingId.APP_UPDATES_ENABLED) == settings::SettingPage.GENERAL);
	assert(settings::setting_is_global_only(settings::SettingId.APP_UPDATES_ENABLED));
}

fn void test_page_rows()
{
	@pool()
	{
		Panel p;
		p.init(tmem);
		p.show();
		p.set_page(settings::SettingPage.APPEARANCE);

		bool found_setting = false;
		bool found_reset   = false;
		for (sz i = 0; i < p.rows.len(); i++)
		{
			if (p.rows[i].kind == RowKind.SETTING) found_setting = true;
			if (p.rows[i].kind == RowKind.PAGE_RESET) found_reset = true;
			assert(p.rows[i].kind != RowKind.COMMAND);
		}
		assert(found_setting);
		assert(found_reset);
		p.destroy();
	};
}

fn void test_cross_page_search()
{
	@pool()
	{
		Panel p;
		p.init(tmem);
		p.show();
		p.append_query('w');
		p.append_query('o');
		p.append_query('r');
		p.append_query('k');
		p.append_query('e');
		p.append_query('r');
		p.append_query('s');
		p.rebuild();

		bool found_advanced = false;
		for (sz i = 0; i < p.rows.len(); i++)
		{
			if (p.rows[i].kind == RowKind.SETTING
				&& p.rows[i].page == settings::SettingPage.ADVANCED) found_advanced = true;
		}
		assert(found_advanced);
		p.destroy();
	};
}

fn void test_skin_page_registered()
{
	assert(settings::page_label(settings::SettingPage.SKIN).compare_to("Skin") == 0);
	@pool()
	{
		Panel p;
		p.init(tmem);
		p.show();
		p.set_page(settings::SettingPage.SKIN);
		assert(p.skin_row(SkinItem.PRESET) >= 0);
		assert(p.skin_row(SkinItem.CARD_STYLE) >= 0);
		assert(p.skin_row(SkinItem.FOLDER_STYLE) >= 0);
		assert(p.skin_row(SkinItem.CLOSED_HEIGHT) >= 0);
		assert(p.skin_row(SkinItem.LANGUAGE_COLORS) >= 0);
		assert(p.skin_row(SkinItem.IMAGE_SCOPE) >= 0);
		assert(p.skin_row(SkinItem.CARD_LAYOUT) >= 0);
		assert(p.skin_row(SkinItem.SURFACE) >= 0);
		assert(p.skin_row(SkinItem.IMAGE) >= 0);
		assert(p.skin_row(SkinItem.BROWSE) >= 0);
		assert(p.skin_row(SkinItem.FIT) >= 0);
		assert(p.skin_row(SkinItem.OPACITY) >= 0);
		assert(p.skin_row(SkinItem.TINT) >= 0);
		assert(p.skin_row(SkinItem.SCRIM) >= 0);
		assert(p.skin_row(SkinItem.SPEED) >= 0);
		assert(p.skin_row(SkinItem.FPS) >= 0);
		assert(p.skin_row(SkinItem.RELOAD) >= 0);
		assert(p.skin_row(SkinItem.RESET) >= 0);
		assert(skin_item_label(SkinItem.FIT).compare_to("Fit") == 0);
		assert(skin_item_key(SkinItem.FIT).compare_to("skin_surface_fit") == 0);
		assert(skin_item_label(SkinItem.OPACITY).compare_to("Opacity") == 0);
		assert(skin_item_label(SkinItem.FPS).compare_to("FPS") == 0);
		assert(skin_item_key(SkinItem.OPACITY).compare_to("skin_surface_opacity") == 0);
		assert(skin_item_key(SkinItem.FPS).compare_to("skin_surface_fps") == 0);
		assert(!skin_item_description(SkinItem.OPACITY).contains("fixed"));
		assert(!skin_item_description(SkinItem.FPS).contains("fixed"));
		assert(p.rows[p.skin_row(SkinItem.OPACITY)].section.compare_to("Surface") == 0);
		assert(p.rows[p.skin_row(SkinItem.FPS)].section.compare_to("Surface") == 0);
		bool found_style   = false;
		bool found_surface = false;
		bool found_actions = false;
		for (sz i = 0; i < p.rows.len(); i++)
		{
			if (p.rows[i].kind != RowKind.HEADER) continue;
			if (p.rows[i].section.compare_to("Style") == 0) found_style = true;
			if (p.rows[i].section.compare_to("Surface") == 0) found_surface = true;
			if (p.rows[i].section.compare_to("Actions") == 0) found_actions = true;
		}
		assert(found_style && found_surface && found_actions);
		p.destroy();
	};
}

fn void test_skin_page_steps_and_persists()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "settings-skin-steps");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root = tmp.path;

		test_support::reset_skin(tmem);
		defer skin::shutdown();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		skin::set_base(string::format(tmem, "%s/.yun", (String)root), settings::SettingLayer.PROJECT);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.set_page(settings::SettingPage.SKIN);
		p.scope = settings::SettingLayer.PROJECT;

		p.selected = p.skin_row(SkinItem.PRESET);
		assert(p.selected >= 0);
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(skin::preset().compare_to("paper") == 0);

		Path cfg_path = tmp.child(tmem, ".yun/config.json");
		assert(path::exists(cfg_path));
		String raw = (String)test_support::read_file(tmem, cfg_path);
		assert(raw.contains("\"skin\""));
		assert(raw.contains("\"preset\":\"paper\""));

		p.selected = p.skin_row(SkinItem.OPACITY);
		float opacity_before = skin::surface(skin::SurfaceId.APP).opacity;
		assert(math::abs(opacity_before - skin::SURFACE_IMAGE_OPACITY) < 0.0001f);
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(math::abs(skin::surface(skin::SurfaceId.APP).opacity - (opacity_before + 0.05f)) < 0.0001f);
		assert(skin::surface_source(skin::SurfaceId.APP, skin::SurfaceField.OPACITY) == settings::SettingLayer.PROJECT);

		p.selected = p.skin_row(SkinItem.FPS);
		float fps_before = skin::surface(skin::SurfaceId.APP).fps;
		assert(math::abs(fps_before - skin::SURFACE_IMAGE_FPS) < 0.0001f);
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(math::abs(skin::surface(skin::SurfaceId.APP).fps - (fps_before + 1.0f)) < 0.0001f);
		assert(skin::surface_source(skin::SurfaceId.APP, skin::SurfaceField.FPS) == settings::SettingLayer.PROJECT);

		p.selected = p.skin_row(SkinItem.SPEED);
		float before = skin::surface(skin::SurfaceId.APP).speed;
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(skin::surface(skin::SurfaceId.APP).speed > before);

		raw = (String)test_support::read_file(tmem, cfg_path);
		assert(raw.contains("\"opacity\":0.300"));
		assert(raw.contains("\"fps\":25.000"));

		p.selected = p.skin_row(SkinItem.FIT);
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(skin::surface(skin::SurfaceId.APP).fit == skin::SurfaceFit.CONTAIN);

		p.selected = p.skin_row(SkinItem.SURFACE);
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(p.skin_surface == skin::SurfaceId.CARD);

		p.selected = p.skin_row(SkinItem.CLOSED_HEIGHT);
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(skin::closed_height() > 96.0f);

		p.selected = p.skin_row(SkinItem.IMAGE_SCOPE);
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(skin::image_scope() == skin::ImageScope.ALL);
	};
}

fn void test_skin_page_opacity_fps_rows_edit_reset_persist()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "settings-skin-rows");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root = tmp.path;

		test_support::reset_skin(tmem);
		defer skin::shutdown();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		skin::set_base(string::format(tmem, "%s/.yun", (String)root), settings::SettingLayer.PROJECT);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.set_page(settings::SettingPage.SKIN);
		p.scope = settings::SettingLayer.PROJECT;

		int opacity_row = p.skin_row(SkinItem.OPACITY);
		int fps_row     = p.skin_row(SkinItem.FPS);
		assert(opacity_row >= 0);
		assert(fps_row >= 0);
		assert(p.rows[opacity_row].section.compare_to("Surface") == 0);
		assert(p.rows[fps_row].section.compare_to("Surface") == 0);
		assert(p.skin_source(SkinItem.OPACITY, &cfg) == settings::SettingLayer.DEFAULT);
		assert(p.skin_source(SkinItem.FPS, &cfg) == settings::SettingLayer.DEFAULT);

		DString text;
		text.init(tmem, 32);
		p.skin_value_text(&text, SkinItem.OPACITY, &cfg);
		assert(text.str_view().compare_to("0.25") == 0);
		text.clear();
		p.skin_value_text(&text, SkinItem.FPS, &cfg);
		assert(text.str_view().compare_to("24") == 0);

		p.selected = opacity_row;
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(math::abs(skin::surface(skin::SurfaceId.APP).opacity - 0.30f) < 0.0001f);
		assert(skin::surface_source(skin::SurfaceId.APP, skin::SurfaceField.OPACITY) == settings::SettingLayer.PROJECT);
		text.clear();
		p.skin_value_text(&text, SkinItem.OPACITY, &cfg);
		assert(text.str_view().compare_to("0.30") == 0);
		assert(p.skin_source(SkinItem.OPACITY, &cfg) == settings::SettingLayer.PROJECT);
		Path cfg_path = tmp.child(tmem, ".yun/config.json");
		String raw    = (String)test_support::read_file(tmem, cfg_path);
		assert(raw.contains("\"opacity\":0.300"));

		p.selected = fps_row;
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(math::abs(skin::surface(skin::SurfaceId.APP).fps - 25.0f) < 0.0001f);
		assert(skin::surface_source(skin::SurfaceId.APP, skin::SurfaceField.FPS) == settings::SettingLayer.PROJECT);
		text.clear();
		p.skin_value_text(&text, SkinItem.FPS, &cfg);
		assert(text.str_view().compare_to("25") == 0);
		assert(p.skin_source(SkinItem.FPS, &cfg) == settings::SettingLayer.PROJECT);
		raw = (String)test_support::read_file(tmem, cfg_path);
		assert(raw.contains("\"fps\":25.000"));

		skin::set_surface_opacity(skin::SurfaceId.APP, 1.0f, settings::SettingLayer.PROJECT);
		p.selected = opacity_row;
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(skin::surface(skin::SurfaceId.APP).opacity == skin::SURFACE_OPACITY_MAX);
		skin::set_surface_opacity(skin::SurfaceId.APP, 0.0f, settings::SettingLayer.PROJECT);
		p.change_skin(&cfg, -1, true, (String)root, null);
		assert(skin::surface(skin::SurfaceId.APP).opacity == skin::SURFACE_OPACITY_MIN);

		skin::set_surface_fps(skin::SurfaceId.APP, skin::SURFACE_FPS_MAX, settings::SettingLayer.PROJECT);
		p.selected = fps_row;
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(skin::surface(skin::SurfaceId.APP).fps == skin::SURFACE_FPS_MAX);
		skin::set_surface_fps(skin::SurfaceId.APP, skin::SURFACE_FPS_MIN, settings::SettingLayer.PROJECT);
		p.change_skin(&cfg, -1, true, (String)root, null);
		assert(skin::surface(skin::SurfaceId.APP).fps == skin::SURFACE_FPS_MIN);

		p.selected = opacity_row;
		p.reset_skin_selected(&cfg, true, (String)root, null);
		assert(math::abs(skin::surface(skin::SurfaceId.APP).opacity - skin::SURFACE_IMAGE_OPACITY) < 0.0001f);
		assert(skin::surface_source(skin::SurfaceId.APP, skin::SurfaceField.OPACITY) == settings::SettingLayer.DEFAULT);
		p.selected = fps_row;
		p.reset_skin_selected(&cfg, true, (String)root, null);
		assert(math::abs(skin::surface(skin::SurfaceId.APP).fps - skin::SURFACE_IMAGE_FPS) < 0.0001f);
		assert(skin::surface_source(skin::SurfaceId.APP, skin::SurfaceField.FPS) == settings::SettingLayer.DEFAULT);
		assert(p.skin_source(SkinItem.OPACITY, &cfg) == settings::SettingLayer.DEFAULT);
		assert(p.skin_source(SkinItem.FPS, &cfg) == settings::SettingLayer.DEFAULT);
		assert(!skin::has_output(settings::SettingLayer.PROJECT));
		if (path::exists(cfg_path))
		{
			String saved = (String)test_support::read_file(tmem, cfg_path);
			assert(!saved.contains("\"opacity\""));
			assert(!saved.contains("\"fps\""));
		}
		text.free();
	};
}

fn void test_skin_page_text_edit_validation()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "settings-skin-edit");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root = tmp.path;

		test_support::reset_skin(tmem);
		defer skin::shutdown();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		skin::set_base(string::format(tmem, "%s/.yun", (String)root), settings::SettingLayer.PROJECT);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.set_page(settings::SettingPage.SKIN);
		p.scope = settings::SettingLayer.PROJECT;

		p.selected = p.skin_row(SkinItem.TINT);
		p.start_skin_edit(&cfg);
		assert(p.skin_editing);
		String invalid = "#zzzzzz";
		p.skin_edit_len = (int)invalid.len;
		for (usz i = 0; i < invalid.len; i++) p.skin_edit_buf[i] = invalid[i];
		p.skin_edit_buf[p.skin_edit_len] = 0;
		assert(!p.commit_skin_edit(&cfg, true, (String)root, null));
		assert(p.skin_editing);

		String valid = "#11223344";
		p.skin_edit_len = (int)valid.len;
		for (usz i = 0; i < valid.len; i++) p.skin_edit_buf[i] = valid[i];
		p.skin_edit_buf[p.skin_edit_len] = 0;
		assert(p.commit_skin_edit(&cfg, true, (String)root, null));
		assert(!p.skin_editing);
		assert(skin::surface(skin::SurfaceId.APP).tint[0] == 0x11);
		assert(skin::surface(skin::SurfaceId.APP).tint[1] == 0x22);
		assert(skin::surface(skin::SurfaceId.APP).tint[2] == 0x33);
		assert(skin::surface(skin::SurfaceId.APP).tint[3] == 0x44);

		p.selected = p.skin_row(SkinItem.IMAGE);
		p.start_skin_edit(&cfg);
		String unsupported = "notes.txt";
		p.skin_edit_len = (int)unsupported.len;
		for (usz i = 0; i < unsupported.len; i++) p.skin_edit_buf[i] = unsupported[i];
		p.skin_edit_buf[p.skin_edit_len] = 0;
		assert(!p.commit_skin_edit(&cfg, true, (String)root, null));
		assert(p.skin_editing);

		String image = "pics/card.png";
		p.skin_edit_len = (int)image.len;
		for (usz i = 0; i < image.len; i++) p.skin_edit_buf[i] = image[i];
		p.skin_edit_buf[p.skin_edit_len] = 0;
		assert(p.commit_skin_edit(&cfg, true, (String)root, null));
		assert(skin::surface(skin::SurfaceId.APP).image.compare_to("pics/card.png") == 0);
		String expected = string::format(tmem, "%s/.yun/pics/card.png", (String)root);
		assert(skin::surface(skin::SurfaceId.APP).path.compare_to(expected) == 0);
	};
}

fn void test_skin_image_filter_and_paste()
{
	assert(image_path_supported("card.png"));
	assert(image_path_supported("card.PNG"));
	assert(!image_path_supported("card.txt"));
	assert(!image_path_supported("card"));

	char[SKIN_EDIT_MAX + 1] buf;
	buf[0] = 0;
	int len = skin_paste_text(&buf[0], 0, "  #112233\n");
	assert(len == 7);
	assert(((String)buf[0:len]).compare_to("#112233") == 0);
	assert(buf[len] == 0);

	len = skin_paste_text(&buf[0], len, " #445566\n");
	assert(((String)buf[0:len]).compare_to("#112233#445566") == 0);
	assert(buf[len] == 0);

	char[SKIN_EDIT_MAX + 1] control;
	control[0] = 0;
	int control_len = skin_paste_text(&control[0], 0, "a\tb\nc");
	assert(control_len == 3);
	assert(((String)control[0:control_len]).compare_to("abc") == 0);

	char[600] long_text;
	for (usz i = 0; i < 600; i++) long_text[i] = 'x';
	char[SKIN_EDIT_MAX + 1] limited;
	limited[0] = 0;
	int limited_len = skin_paste_text(&limited[0], 0, (String)long_text[0:600]);
	assert(limited_len == SKIN_EDIT_MAX);
	assert(limited[SKIN_EDIT_MAX] == 0);
}

fn void test_skin_browse_row_opens_picker()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "settings-skin-browse");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root  = tmp.path;
		Path yun   = tmp.make_dir(tmem, ".yun");
		Path image = tmp.write_text(tmem, "card.png", "x");

		test_support::reset_skin(tmem);
		defer skin::shutdown();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		skin::set_base(string::format(tmem, "%s/.yun", (String)root), settings::SettingLayer.PROJECT);
		skin::set_surface_image(skin::SurfaceId.APP, (String)image, settings::SettingLayer.PROJECT);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.set_page(settings::SettingPage.SKIN);
		p.scope = settings::SettingLayer.PROJECT;
		p.selected = p.skin_row(SkinItem.BROWSE);
		assert(p.selected >= 0);

		p.open_image_picker(true, (String)root);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)root) == 0);
		int image_index = -1;
		for (sz i = 0; i < p.image_picker.entries.len(); i++)
		{
			if (p.image_picker.entries[i].path.compare_to((String)image) == 0) image_index = (int)i;
		}
		assert(image_index >= 0);
		p.image_picker.selected = image_index;
		assert(p.image_picker.activate_selected() == image_picker::PickerAction.SELECTED);
		p.accept_image_picker(&cfg, true, (String)root, null);
		assert(skin::surface(skin::SurfaceId.APP).image.compare_to((String)image) == 0);

		skin::set_surface_image(skin::SurfaceId.APP, "", settings::SettingLayer.PROJECT);
		p.open_image_picker(true, (String)root);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)yun) == 0);
		p.image_picker.cancel();
	};
}

fn void test_image_picker_prefers_images_folder()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "settings-images-folder");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root   = tmp.path;
		Path yun    = tmp.make_dir(tmem, ".yun");
		Path images = tmp.make_dir(tmem, "images");
		Path image  = tmp.write_text(tmem, "card.png", "x");

		test_support::reset_skin(tmem);
		defer skin::shutdown();
		skin::set_base(string::format(tmem, "%s/.yun", (String)root), settings::SettingLayer.PROJECT);
		skin::set_surface_image(skin::SurfaceId.APP, (String)image, settings::SettingLayer.PROJECT);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.set_page(settings::SettingPage.SKIN);
		p.scope = settings::SettingLayer.PROJECT;
		p.open_image_picker(true, (String)root);
		Path images_path = tmp.child(tmem, "images");
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)images_path) == 0);
		p.image_picker.cancel();

		String trailing_root = string::format(tmem, "%s/", (String)root);
		p.open_image_picker(true, trailing_root);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)images_path) == 0);
		p.image_picker.cancel();

		Path global_base   = tmp.child(tmem, "global");
		Path global_images = tmp.make_dir(tmem, "global/images");
		skin::set_base((String)global_base, settings::SettingLayer.GLOBAL);
		p.scope = settings::SettingLayer.GLOBAL;
		p.open_image_picker(true, (String)root);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)global_images) == 0);
		p.image_picker.cancel();

		Path no_images_root = tmp.make_dir(tmem, "no-images");
		Path no_images_yun  = tmp.make_dir(tmem, "no-images/.yun");
		skin::set_base(string::format(tmem, "%s/.yun", (String)no_images_root), settings::SettingLayer.PROJECT);
		skin::set_surface_image(skin::SurfaceId.APP, "", settings::SettingLayer.PROJECT);
		p.scope = settings::SettingLayer.PROJECT;
		p.open_image_picker(true, (String)no_images_root);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)no_images_yun) == 0);
		p.image_picker.cancel();

		Path project_image = tmp.write_text(tmem, "no-images/photo.png", "x");
		skin::set_surface_image(skin::SurfaceId.APP, (String)project_image, settings::SettingLayer.PROJECT);
		p.open_image_picker(true, (String)no_images_root);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)no_images_root) == 0);
		p.image_picker.cancel();

		p.scope = settings::SettingLayer.GLOBAL;
		p.open_image_picker(true, (String)no_images_root);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)global_images) == 0);
		p.image_picker.cancel();

		skin::set_surface_image(skin::SurfaceId.APP, "", settings::SettingLayer.PROJECT);
		skin::set_surface_image(skin::SurfaceId.APP, "", settings::SettingLayer.GLOBAL);
		Path global_no_images = tmp.make_dir(tmem, "global-no-images");
		skin::set_base((String)global_no_images, settings::SettingLayer.GLOBAL);
		p.scope = settings::SettingLayer.GLOBAL;
		p.open_image_picker(true, (String)no_images_root);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)global_no_images) == 0);
		p.image_picker.cancel();

		skin::set_surface_image(skin::SurfaceId.APP, (String)image, settings::SettingLayer.GLOBAL);
		p.open_image_picker(true, (String)no_images_root);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)root) == 0);
		p.image_picker.cancel();
		skin::set_surface_image(skin::SurfaceId.APP, "", settings::SettingLayer.GLOBAL);

		Path empty_project_images = tmp.make_dir(tmem, "empty-images-project/images");
		Path empty_project_root   = tmp.child(tmem, "empty-images-project");
		skin::set_base(string::format(tmem, "%s/.yun", (String)empty_project_root), settings::SettingLayer.PROJECT);
		p.scope = settings::SettingLayer.PROJECT;
		p.open_image_picker(true, (String)empty_project_root);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)empty_project_images) == 0);
		p.image_picker.cancel();

		skin::set_base(string::format(tmem, "%s/.yun", (String)root), settings::SettingLayer.PROJECT);
		p.scope = settings::SettingLayer.PROJECT;
		p.open_image_picker(true, "");
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)images_path) == 0);
		p.image_picker.cancel();
		(void)yun;
	};
}

fn void test_image_picker_fallback_is_scope_scoped()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "settings-picker-scope");
		defer test_support::temp_dir_cleanup(&tmp);
		Path project_dir = tmp.make_dir(tmem, "project");
		Path project_yun = tmp.make_dir(tmem, "project/.yun");
		Path project_img = tmp.write_text(tmem, "project-override/app.png", "x");
		Path global_base = tmp.make_dir(tmem, "global");
		Path global_img  = tmp.write_text(tmem, "global-current/app.png", "x");

		test_support::reset_skin(tmem);
		defer skin::shutdown();
		skin::set_base((String)project_yun, settings::SettingLayer.PROJECT);
		skin::set_base((String)global_base, settings::SettingLayer.GLOBAL);
		skin::set_surface_image(skin::SurfaceId.APP, (String)project_img, settings::SettingLayer.PROJECT);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.scope = settings::SettingLayer.GLOBAL;
		p.open_image_picker(true, (String)project_dir);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)global_base) == 0);
		p.image_picker.cancel();

		skin::set_surface_image(skin::SurfaceId.APP, "", settings::SettingLayer.PROJECT);
		skin::set_surface_image(skin::SurfaceId.APP, (String)global_img, settings::SettingLayer.GLOBAL);
		p.scope = settings::SettingLayer.PROJECT;
		p.open_image_picker(true, (String)project_dir);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)project_yun) == 0);
		p.image_picker.cancel();
	};
}

fn void test_skin_page_reload_and_reset_actions()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "settings-skin-actions");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root           = tmp.path;
		Path expected_image = tmp.child(tmem, ".yun/reload-card.png");
		(void)tmp.write_text(
			tmem,
			".yun/config.json",
			"{\"skin\":{\"preset\":\"glass\",\"surfaces\":{\"card\":{\"image\":\"reload-card.png\",\"opacity\":0.6,\"fps\":18}}}}"
		);

		test_support::reset_skin(tmem);
		defer skin::shutdown();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.set_page(settings::SettingPage.SKIN);
		p.scope = settings::SettingLayer.PROJECT;

		p.selected = p.skin_row(SkinItem.RELOAD);
		assert(p.selected >= 0);
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(skin::preset().compare_to("classic") == 0);
		assert(skin::surface(skin::SurfaceId.CARD).image.compare_to("reload-card.png") == 0);
		assert(skin::surface(skin::SurfaceId.CARD).path.compare_to((String)expected_image) == 0);
		assert(math::abs(skin::surface(skin::SurfaceId.CARD).opacity - 0.6f) < 0.0001f);
		assert(math::abs(skin::surface(skin::SurfaceId.CARD).fps - 18.0f) < 0.0001f);
		assert(skin::surface_source(
			skin::SurfaceId.CARD,
			skin::SurfaceField.OPACITY
		) == settings::SettingLayer.PROJECT);
		assert(skin::surface_source(skin::SurfaceId.CARD, skin::SurfaceField.FPS) == settings::SettingLayer.PROJECT);

		p.selected = p.skin_row(SkinItem.RESET);
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(skin::preset_source() != settings::SettingLayer.PROJECT);
		assert(skin::surface_source(skin::SurfaceId.CARD, skin::SurfaceField.IMAGE) != settings::SettingLayer.PROJECT);
		assert(skin::surface_source(
			skin::SurfaceId.CARD,
			skin::SurfaceField.OPACITY
		) != settings::SettingLayer.PROJECT);
		assert(skin::surface_source(skin::SurfaceId.CARD, skin::SurfaceField.FPS) != settings::SettingLayer.PROJECT);
		assert(math::abs(skin::surface(skin::SurfaceId.CARD).opacity - skin::SURFACE_IMAGE_OPACITY) < 0.0001f);
		assert(math::abs(skin::surface(skin::SurfaceId.CARD).fps - skin::SURFACE_IMAGE_FPS) < 0.0001f);
		assert(!skin::has_output(settings::SettingLayer.PROJECT));
	};
}

fn void test_value_column_uses_scaled_width()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		Panel panel;
		Rect frame = { .x = 10.0f, .y = 20.0f, .width = 800.0f, .height = 600.0f };
		ui::set_ui_scale(1.0f);
		assert(panel.value_x(frame) == 810.0f - (float)ui::px(240));
		ui::set_ui_scale(2.0f);
		assert(panel.value_x(frame) == 810.0f - (float)ui::px(240));
		ui::set_ui_scale(1.0f);
	};
}

fn void test_page_and_filter_hit_testing()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	@pool()
	{
		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.set_page(settings::SettingPage.KEYS);

		for (int i = 0; i < (int)settings::SettingPage.COUNT; i++)
		{
			Rect page    = p.page_rect(i);
			RLVector2 at = { page.x + page.width / 2.0f, page.y + page.height / 2.0f };
			assert(p.page_at(at) == i);
		}
		assert(p.page_at({ -100.0f, -100.0f }) == -1);
		assert(p.page_at({ 5000.0f, 5000.0f }) == -1);

		for (int i = 0; i < (int)KeyFilter.COUNT; i++)
		{
			Rect filter  = p.filter_rect(i);
			RLVector2 at = { filter.x + filter.width / 2.0f, filter.y + filter.height / 2.0f };
			assert(p.filter_at(at) == i);
		}
		Rect last = p.filter_rect((int)KeyFilter.COUNT - 1);
		assert(p.filter_at({ last.x + last.width + 100.0f, last.y + 1.0f }) == -1);
		assert(key_filter_label(KeyFilter.ALL).compare_to("All") == 0);
		assert(key_filter_label(KeyFilter.CONFLICTS).compare_to("Conflicts") == 0);
		assert(key_filter_label(KeyFilter.MODIFIED).compare_to("Modified") == 0);
		assert(key_filter_label(KeyFilter.UNBOUND).compare_to("Unbound") == 0);
		assert(key_filter_label(KeyFilter.COUNT).compare_to("All") == 0);
	};
}

fn void test_update_closed_keeps_state()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	@pool()
	{
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.close();
		p.consumed = true;
		p.update(&km, &cfg, true, "", null);
		assert(!p.open);
		assert(p.consumed);
		assert(p.keymap == null);
		assert(p.config == null);
	};
}

fn void test_update_binds_sources_and_clamps_scope()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	@pool()
	{
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.scope = settings::SettingLayer.PROJECT;
		p.consumed = true;
		p.update(&km, &cfg, false, "", null);
		assert(p.open);
		assert(!p.consumed);
		assert(p.scope == settings::SettingLayer.GLOBAL);
		assert(p.keymap == &km);
		assert(p.config == &cfg);
	};
}

fn void test_update_dispatches_open_image_picker()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "settings-panel-update-picker");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root = tmp.path;
		(void)tmp.write_text(tmem, "photo.png", "x");

		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		assert(p.image_picker.open_at((String)root));
		p.update(&km, &cfg, true, (String)root, null);
		assert(p.consumed);
		assert(p.image_picker.open);
		assert(p.open);

		p.close();
		assert(!p.image_picker.open);
	};
}

fn void test_update_capture_consumes_input()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	@pool()
	{
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.set_page(settings::SettingPage.KEYS);
		p.start_capture(commands::CommandId.SAVE);
		p.update(&km, &cfg, true, "", null);
		assert(p.capturing);
		assert(p.consumed);
		assert(p.open);
		p.close();
		assert(!p.capturing);
	};
}

fn void test_page_switch_resets_focus_and_filters()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	@pool()
	{
		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.set_page(settings::SettingPage.KEYS);
		p.append_query('s');
		p.rebuild();
		p.set_key_filter(KeyFilter.CONFLICTS);
		p.selected = 5;
		p.scroll_px = 40.0f;

		p.set_page(settings::SettingPage.EDITOR);
		assert(p.query_len == 0);
		assert(p.query_view().len == 0);
		assert(p.key_filter == KeyFilter.ALL);
		assert(p.scroll_px == 0.0f);
		assert(p.selected_row() >= 0);
		int row = p.selected_row();
		assert(p.rows[row].kind != RowKind.HEADER);

		p.set_page(settings::SettingPage.APPEARANCE);
		for (int i = 0; i < 40; i++)
		{
			p.move_selection(1);
			int current = p.selected_row();
			assert(current >= 0);
			assert(p.rows[current].kind != RowKind.HEADER);
		}
		p.move_selection(-1000);
		int first = p.selected_row();
		assert(first >= 0);
		assert(p.rows[first].kind != RowKind.HEADER);
		p.selected = (int)p.rows.len() - 1;
		p.clamp_selection();
		int last = p.selected_row();
		assert(last >= 0);
		assert(p.rows[last].kind != RowKind.HEADER);
	};
}

fn void test_scope_toggle_requires_project()
{
	@pool()
	{
		Panel p;
		p.init(tmem);
		defer p.destroy();
		assert(p.scope_label().compare_to("Global") == 0);
		p.toggle_scope(false);
		assert(p.scope == settings::SettingLayer.GLOBAL);
		p.toggle_scope(true);
		assert(p.scope == settings::SettingLayer.PROJECT);
		assert(p.scope_label().compare_to("Project") == 0);
		p.toggle_scope(true);
		assert(p.scope == settings::SettingLayer.GLOBAL);
	};
}
fn void test_row_viewport_metrics()
{
	@pool()
	{
		Panel p;
		p.init(tmem);
		defer p.destroy();
		ui::set_ui_scale(1.0f);
		defer test_support::reset_ui();
		assert(row_view_height(RowKind.HEADER) == (float)ui::px(HEADER_HEIGHT));
		assert(row_view_height(RowKind.SETTING) == (float)ui::px(ROW_HEIGHT));
		assert(row_view_height(RowKind.SKIN) == (float)ui::px(ROW_HEIGHT));
		assert(row_fits_viewport(74.0f, 46.0f, 120.0f));
		assert(!row_fits_viewport(75.0f, 46.0f, 120.0f));
		assert(!row_fits_viewport(120.0f, 46.0f, 120.0f));
		assert(row_fits_viewport(80.0f, 32.0f, 120.0f));
	};
}
fn void test_unified_list_layout_and_section_dividers() @test
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_topbar();
		defer test_support::reset_topbar();
		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		settings::SettingPage[] pages = {
			settings::SettingPage.GENERAL,
			settings::SettingPage.APPEARANCE,
			settings::SettingPage.EDITOR,
			settings::SettingPage.CANVAS,
			settings::SettingPage.INTEGRATIONS,
			settings::SettingPage.KEYS,
			settings::SettingPage.CONSOLE,
			settings::SettingPage.ADVANCED,
			settings::SettingPage.SKIN,
		};
		for (usz pi = 0; pi < pages.len; pi++)
		{
			p.set_page(pages[pi]);
			assert(p.rows.len() > 0);
			assert(p.content_height > 0.0f);
			int dividers = 0;
			for (sz i = 0; i < p.rows.len(); i++)
			{
				Row row = p.rows[i];
				float h = row_view_height(row.kind);
				assert(h > 0.0f);
				if (row.kind == RowKind.HEADER) assert(h == (float)ui::px(HEADER_HEIGHT));
				if (row.section_end)
				{
					dividers++;
					float bottom = row.grid_y + h;
					assert(row.divider_y > bottom);
					assert(row.divider_y < bottom + (float)ui::px(SECTION_DIVIDER_HEIGHT));
				}
				if (i + 1 < p.rows.len())
				{
					Row next = p.rows[i + 1];
					if (row.section_end)
					{
						assert(next.grid_y >= row.divider_y);
						assert(next.grid_y > row.grid_y + h);
					}
					else if (pages[pi] != settings::SettingPage.KEYS)
					{
						assert(next.grid_y >= row.grid_y + h - 0.001f);
					}
				}
			}
			assert(dividers > 0);
		}
	};
}

fn void test_scroll_clamp_and_reveal_helpers() @test
{
	assert(clamp_list_scroll(50.0f, 1000.0f, 300.0f) == 50.0f);
	assert(clamp_list_scroll(-10.0f, 1000.0f, 300.0f) == 0.0f);
	assert(clamp_list_scroll(900.0f, 1000.0f, 300.0f) == 700.0f);
	assert(clamp_list_scroll(10.0f, 100.0f, 300.0f) == 0.0f);
	assert(clamp_list_scroll(10.0f, 100.0f, 0.0f) == 0.0f);
	assert(reveal_list_scroll(0.0f, 100.0f, 146.0f, 300.0f) == 0.0f);
	assert(reveal_list_scroll(100.0f, 50.0f, 96.0f, 300.0f) == 50.0f);
	assert(reveal_list_scroll(0.0f, 250.0f, 296.0f, 200.0f) == 96.0f);
	assert(reveal_list_scroll(20.0f, 10.0f, 40.0f, 200.0f) == 10.0f);
	assert(reveal_list_scroll(20.0f, 10.0f, 40.0f, 0.0f) == 0.0f);
	assert(scroll_list_by(100.0f, -1.0f, 50.0f, 500.0f, 200.0f) == 150.0f);
	assert(scroll_list_by(100.0f, 1.0f, 50.0f, 500.0f, 200.0f) == 50.0f);
	assert(scroll_list_by(100.0f, 1.0f, 500.0f, 500.0f, 200.0f) == 0.0f);
	assert(scroll_list_by(250.0f, -4.0f, 50.0f, 500.0f, 200.0f) == 300.0f);
}

fn void test_section_header_color_contrast() @test
{
	@pool()
	{
		test_support::reset_theme();
		defer test_support::reset_theme();
		String[2] themes = { "yun_dark", "yun_light" };
		for (usz i = 0; i < themes.len; i++)
		{
			assert(theme::set_by_name(themes[i]));
			Theme* t = theme::current();
			assert(theme::contrast(section_header_color(t), t.panel_bg) >= 4.5f);
		}
	};
}
fn void test_editor_page_includes_auto_closing_pairs()
{
	@pool()
	{
		Panel p;
		p.init(tmem);
		p.show();
		p.set_page(settings::SettingPage.EDITOR);
		bool found = false;
		for (sz i = 0; i < p.rows.len(); i++)
		{
			if (p.rows[i].kind == RowKind.SETTING && p.rows[i].setting == settings::SettingId.EDITOR_AUTO_CLOSING_PAIRS)
			{
				found = true;
			}
		}
		assert(found);
		p.destroy();
	};
}

fn void test_keys_page_alias_display_and_conflict()
{
	@pool()
	{
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.set_sources(&km, &cfg);
		p.show();
		p.set_page(settings::SettingPage.KEYS);
		assert(p.key_chip_text(commands::CommandId.REDO, &km).compare_to("Ctrl+Y / Ctrl+Shift+Z") == 0);
		assert(!p.command_conflict(commands::CommandId.REDO));
		assert(!p.command_conflict(commands::CommandId.SAVE));

		cfg.set_key_binding("save", "Ctrl+Shift+Z", settings::SettingLayer.GLOBAL);
		km.build(&cfg);
		p.rebuild();
		assert(p.key_chip_text(commands::CommandId.REDO, &km).compare_to("Ctrl+Y / Ctrl+Shift+Z") == 0);
		assert(p.command_conflict(commands::CommandId.REDO));
		assert(p.command_conflict(commands::CommandId.SAVE));
	};
}
fn void test_ai_page_mapping_rows_and_global_only_scope()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "settings-ai-scope");
		defer test_support::temp_dir_cleanup(&tmp);
		Path project_root = tmp.path;
		Path xdg_root     = tmp.make_dir(tmem, "config");
		(void)env::clear_var("XDG_CONFIG_HOME");
		defer (void)env::clear_var("XDG_CONFIG_HOME");
		assert(env::set_var("XDG_CONFIG_HOME", (String)xdg_root));

		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.set_sources(&km, &cfg);
		p.show();
		p.set_page(settings::SettingPage.INTEGRATIONS);
		bool found_ai_header  = false;
		bool found_enabled    = false;
		bool found_endpoint   = false;
		bool found_permission = false;
		for (sz i = 0; i < p.rows.len(); i++)
		{
			if (p.rows[i].kind == RowKind.HEADER && p.rows[i].section.compare_to("AI") == 0)
			{
				found_ai_header = true;
			}
			if (p.rows[i].kind == RowKind.SETTING && p.rows[i].setting == settings::SettingId.AI_ENABLED)
			{
				found_enabled = true;
				assert(p.rows[i].section.compare_to("AI") == 0);
			}
			if (p.rows[i].kind == RowKind.SETTING && p.rows[i].setting == settings::SettingId.AI_ENDPOINT)
			{
				found_endpoint = true;
			}
			if (p.rows[i].kind == RowKind.SETTING && p.rows[i].setting == settings::SettingId.AI_AUTO_APPROVE_WRITES)
			{
				found_permission = true;
			}
		}
		assert(found_ai_header && found_enabled && found_endpoint && found_permission);
		p.scope = settings::SettingLayer.PROJECT;
		assert(p.setting_layer(settings::SettingId.AI_ENABLED) == settings::SettingLayer.GLOBAL);
		assert(p.setting_layer(settings::SettingId.AI_ENDPOINT) == settings::SettingLayer.GLOBAL);
		assert(p.setting_layer(settings::SettingId.GIT_BINARY) == settings::SettingLayer.PROJECT);

		int enabled_row = -1;
		for (sz i = 0; i < p.rows.len(); i++)
		{
			if (p.rows[i].kind == RowKind.SETTING && p.rows[i].setting == settings::SettingId.AI_ENABLED)
			{
				enabled_row = (int)i;
				break;
			}
		}
		assert(enabled_row >= 0);
		p.selected = enabled_row;
		p.change_selected(&cfg, 1, true, (String)project_root);
		assert(cfg.settings.get_bool(settings::SettingId.AI_ENABLED));
		assert(cfg.settings.source(settings::SettingId.AI_ENABLED) == settings::SettingLayer.GLOBAL);
		Path project_cfg = test_support::join_path(tmem, project_root, ".yun/config.json");
		assert(!path::exists(project_cfg));
		Path global_cfg = test_support::join_path(tmem, xdg_root, "yun/config.json");
		assert(path::exists(global_cfg));
		String global_raw = (String)test_support::read_file(tmem, global_cfg);
		assert(global_raw.contains("\"ai\""));
		assert(global_raw.contains("\"enabled\": true"));

		p.reset_setting(&cfg, true, (String)project_root, null);
		assert(!cfg.settings.get_bool(settings::SettingId.AI_ENABLED));
		assert(cfg.settings.source(settings::SettingId.AI_ENABLED) == settings::SettingLayer.DEFAULT);

		p.scope = settings::SettingLayer.PROJECT;
		int secret_row = -1;
		for (sz i = 0; i < p.rows.len(); i++)
		{
			if (p.rows[i].kind == RowKind.SETTING && p.rows[i].setting == settings::SettingId.AI_SECRET_ENV)
			{
				secret_row = (int)i;
				break;
			}
		}
		assert(secret_row >= 0);
		input::virtual_activate(false);
		defer input::virtual_activate(false);
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();

		p.selected = secret_row;
		p.start_edit(&cfg);
		assert(p.editing);
		InputState previous;
		previous.reset();
		InputState current;
		current.reset();
		assert(current.push_text_utf8("sk-editor-secret-571"));
		InputSnapshot text_input = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(text_input);
		p.update(&km, &cfg, true, (String)project_root, &notifier);
		assert(p.editing);
		assert(p.edit_view().compare_to("sk-editor-secret-571") == 0);
		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.ENTER, true));
		InputSnapshot enter_input = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(enter_input);
		p.update(&km, &cfg, true, (String)project_root, &notifier);
		assert(p.editing);
		assert(notifier.items.len() == 1);
		assert(notifier.items[0].text.contains("environment variable name"));
		assert(cfg.settings.get_string(settings::SettingId.AI_SECRET_ENV).len == 0);
		assert(cfg.settings.source(settings::SettingId.AI_SECRET_ENV) == settings::SettingLayer.DEFAULT);
		assert(cfg.settings.layer_index(&cfg.settings.global, settings::SettingId.AI_SECRET_ENV) < 0);
		assert(cfg.settings.layer_index(&cfg.settings.project, settings::SettingId.AI_SECRET_ENV) < 0);
		global_raw = (String)test_support::read_file(tmem, global_cfg);
		assert(!global_raw.contains("sk-editor-secret-571"));
		assert(!path::exists(project_cfg));

		p.start_edit(&cfg);
		assert(p.editing);
		previous.reset();
		current.reset();
		assert(current.push_text_utf8("YUN_AI_PANEL_KEY"));
		InputSnapshot valid_input = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(valid_input);
		p.update(&km, &cfg, true, (String)project_root, &notifier);
		assert(p.edit_view().compare_to("YUN_AI_PANEL_KEY") == 0);
		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.ENTER, true));
		InputSnapshot valid_enter = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(valid_enter);
		p.update(&km, &cfg, true, (String)project_root, &notifier);
		assert(!p.editing);
		assert(cfg.settings.get_string(settings::SettingId.AI_SECRET_ENV).compare_to("YUN_AI_PANEL_KEY") == 0);
		assert(cfg.settings.source(settings::SettingId.AI_SECRET_ENV) == settings::SettingLayer.GLOBAL);
		assert(cfg.settings.layer_index(&cfg.settings.project, settings::SettingId.AI_SECRET_ENV) < 0);
		global_raw = (String)test_support::read_file(tmem, global_cfg);
		assert(global_raw.contains("\"secret_env\": \"YUN_AI_PANEL_KEY\""));
		assert(!global_raw.contains("sk-editor-secret-571"));
		assert(notifier.items.len() == 1);
		assert(!path::exists(project_cfg));
	};
}
fn void test_theme_dropdown_opens_only_for_enum()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	@pool()
	{
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show_page(settings::SettingPage.APPEARANCE);
		int bool_row  = -1;
		int theme_row = -1;
		for (sz i = 0; i < p.rows.len(); i++)
		{
			if (p.rows[i].kind != RowKind.SETTING) continue;
			if (p.rows[i].setting == settings::SettingId.APP_THEME) theme_row = (int)i;
			if (settings::spec(p.rows[i].setting).kind == settings::SettingKind.BOOL && bool_row < 0)
			{
				bool_row = (int)i;
			}
		}
		assert(theme_row >= 0 && bool_row >= 0);
		p.open_dropdown(&cfg, bool_row);
		assert(!p.dropdown_open);
		p.open_dropdown(&cfg, theme_row);
		assert(p.dropdown_open);
		assert(p.dropdown_id == settings::SettingId.APP_THEME);
		assert(p.selected == theme_row);
		assert(p.dropdown_selected == 0);
		p.close();
		assert(!p.dropdown_open);
	};
}

fn void test_theme_dropdown_keyboard_accept_and_persist()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	@pool()
	{
		TempDir tmp = test_support::temp_dir(tmem, "settings-theme-dropdown");
		defer test_support::temp_dir_cleanup(&tmp);
		Path xdg_root = tmp.make_dir(tmem, "config");
		(void)env::clear_var("XDG_CONFIG_HOME");
		defer (void)env::clear_var("XDG_CONFIG_HOME");
		assert(env::set_var("XDG_CONFIG_HOME", (String)xdg_root));
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.set_sources(&km, &cfg);
		p.show_page(settings::SettingPage.APPEARANCE);
		p.open_theme_dropdown(&cfg);
		assert(p.dropdown_open);
		String[] options = settings::setting_options(settings::SettingId.APP_THEME);
		int count        = (int)options.len;
		assert(count > 2);
		assert(p.dropdown_selected == 0);
		input::virtual_activate(false);
		defer input::virtual_activate(false);
		InputState previous;
		InputState current;
		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.DOWN, true));
		InputSnapshot down = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(down);
		p.update(&km, &cfg, true, "", null);
		assert(p.dropdown_open && p.dropdown_selected == 1);
		assert(cfg.settings.get_string(settings::SettingId.APP_THEME).compare_to("dark") == 0);
		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.END, true));
		InputSnapshot end_key = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(end_key);
		p.update(&km, &cfg, true, "", null);
		assert(p.dropdown_selected == count - 1);
		assert(p.dropdown_scroll > 0);
		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.HOME, true));
		InputSnapshot home = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(home);
		p.update(&km, &cfg, true, "", null);
		assert(p.dropdown_selected == 0 && p.dropdown_scroll == 0);
		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.DOWN, true));
		InputSnapshot down2 = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(down2);
		p.update(&km, &cfg, true, "", null);
		assert(p.dropdown_selected == 1);
		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.ENTER, true));
		InputSnapshot enter = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(enter);
		p.update(&km, &cfg, true, "", null);
		assert(!p.dropdown_open);
		assert(cfg.settings.get_string(settings::SettingId.APP_THEME).compare_to(options[1]) == 0);
		assert(cfg.settings.source(settings::SettingId.APP_THEME) == settings::SettingLayer.GLOBAL);
		Path global_cfg = test_support::join_path(tmem, xdg_root, "yun/config.json");
		assert(path::exists(global_cfg));
		String raw = (String)test_support::read_file(tmem, global_cfg);
		assert(raw.contains(options[1]));
	};
}

fn void test_theme_dropdown_escape_wheel_and_mouse_select()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	@pool()
	{
		TempDir tmp = test_support::temp_dir(tmem, "settings-theme-dropdown-mouse");
		defer test_support::temp_dir_cleanup(&tmp);
		Path xdg_root = tmp.make_dir(tmem, "config");
		(void)env::clear_var("XDG_CONFIG_HOME");
		defer (void)env::clear_var("XDG_CONFIG_HOME");
		assert(env::set_var("XDG_CONFIG_HOME", (String)xdg_root));
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.set_sources(&km, &cfg);
		p.show_page(settings::SettingPage.APPEARANCE);
		p.open_theme_dropdown(&cfg);
		assert(p.dropdown_open);
		String[] options = settings::setting_options(settings::SettingId.APP_THEME);
		int count        = (int)options.len;
		input::virtual_activate(false);
		defer input::virtual_activate(false);
		InputState previous;
		InputState current;
		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.ESCAPE, true));
		InputSnapshot escape = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(escape);
		p.update(&km, &cfg, true, "", null);
		assert(!p.dropdown_open);
		assert(cfg.settings.get_string(settings::SettingId.APP_THEME).compare_to("dark") == 0);

		p.open_theme_dropdown(&cfg);
		assert(p.dropdown_open);
		Rect popup  = p.dropdown_popup_rect(count);
		float row_h = p.dropdown_row_height();
		float pad   = (float)ui::px(DROPDOWN_PADDING);
		float mx    = popup.x + popup.width * 0.5f;
		float my    = popup.y + pad + row_h * 0.5f;
		previous.reset();
		current.reset();
		assert(current.move_mouse(mx, my));
		assert(current.add_wheel(0.0f, -1.0f));
		InputSnapshot wheel = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(wheel);
		p.update(&km, &cfg, true, "", null);
		assert(p.dropdown_open);
		assert(p.dropdown_scroll == 3);
		assert(p.dropdown_selected == 3);

		float cy = popup.y + pad + row_h * 1.5f;
		previous.reset();
		current.reset();
		assert(current.move_mouse(mx, cy));
		assert(current.set_mouse_button(rl::RLMouseButton.LEFT, true));
		InputSnapshot click = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(click);
		p.update(&km, &cfg, true, "", null);
		assert(!p.dropdown_open);
		int expected = p.dropdown_scroll + 1;
		assert(expected > 0 && expected < count);
		assert(cfg.settings.get_string(settings::SettingId.APP_THEME).compare_to(options[(sz)expected]) == 0);
	};
}