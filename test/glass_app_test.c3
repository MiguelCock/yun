module yun @test;

import raylib6::rl;
import yun::canvas;
import yun::config;
import yun::console;
import yun::editor;
import yun::fonts;
import yun::notify;
import yun::project;
import yun::settings;
import yun::test_support;
import yun::ui;

fn void test_glass_config_default_options_and_apply_settings_mapping()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		assert(cfg.settings.get_string(settings::SettingId.APP_GLASS).compare_to("off") == 0);
		assert(settings::SETTINGS[(int)settings::SettingId.APP_GLASS].kind == settings::SettingKind.ENUM);
		assert(settings::page_for(settings::SettingId.APP_GLASS) == settings::SettingPage.APPEARANCE);
		String[] options = settings::setting_options(settings::SettingId.APP_GLASS);
		assert(options.len == 3);
		assert(options[0].compare_to("off") == 0);
		assert(options[1].compare_to("frosted") == 0);
		assert(options[2].compare_to("liquid") == 0);
		project::Project project;
		project.init(tmem);
		defer project.destroy();
		canvas::Canvas canvas;
		canvas.init();
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		console::ConsoleManager consoles;
		consoles.init(tmem);
		defer consoles.destroy();
		fonts::Fonts fonts;
		fonts.init(tmem);
		defer fonts.destroy();
		int font_size = 16;
		int ui_size   = 16;
		raylib6::rl::RLFont editor_font;
		raylib6::rl::RLFont ui_font;
		editor::EditorMetrics metrics;
		cfg.settings.set_string(settings::SettingId.APP_GLASS, "frosted", settings::SettingLayer.GLOBAL);
		apply_settings(
			&cfg,
			&fonts,
			&notifier,
			&project,
			&canvas,
			&font_size,
			&editor_font,
			&metrics,
			&ui_size,
			&ui_font,
			&consoles,
			null,
			null,
			null,
			0
		);
		assert(ui::glass_mode() == ui::GlassMode.FROSTED);
		cfg.settings.set_string(settings::SettingId.APP_GLASS, "liquid", settings::SettingLayer.GLOBAL);
		apply_settings(
			&cfg,
			&fonts,
			&notifier,
			&project,
			&canvas,
			&font_size,
			&editor_font,
			&metrics,
			&ui_size,
			&ui_font,
			&consoles,
			null,
			null,
			null,
			0
		);
		assert(ui::glass_mode() == ui::GlassMode.LIQUID);
		cfg.settings.set_string(settings::SettingId.APP_GLASS, "off", settings::SettingLayer.GLOBAL);
		apply_settings(
			&cfg,
			&fonts,
			&notifier,
			&project,
			&canvas,
			&font_size,
			&editor_font,
			&metrics,
			&ui_size,
			&ui_font,
			&consoles,
			null,
			null,
			null,
			0
		);
		assert(ui::glass_mode() == ui::GlassMode.OFF);
	};
}