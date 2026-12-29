module yun::settings_panel @test;

import raylib6::rl;
import std::io::path;
import std::os::env;
import yun::config;
import yun::input;
import yun::notify;
import yun::keymap;
import yun::settings;
import yun::test_support;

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