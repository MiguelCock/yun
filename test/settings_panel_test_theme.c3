module yun::settings_panel @test;

import raylib6::rl;
import std::io::path;
import std::os::env;
import std::math;
import yun::config;
import yun::input;
import yun::ui;
import yun::keymap;
import yun::settings;
import yun::test_support;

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
		ui::interaction_begin_frame_from_input(0.0);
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
		ui::interaction_begin_frame_from_input(1.0);
		p.update(&km, &cfg, true, "", null);
		assert(!p.dropdown_open);
		int expected = p.dropdown_scroll + 1;
		assert(expected > 0 && expected < count);
		assert(cfg.settings.get_string(settings::SettingId.APP_THEME).compare_to(options[(sz)expected]) == 0);
	};
}