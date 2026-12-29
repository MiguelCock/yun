module yun::config @test;

import std::io::file;
import std::io::path;
import std::math;
import yun::commands;
import yun::settings;
import yun::skin;
import yun::test_support;

fn void test_defaults()
{
	@pool()
	{
		Config c;
		c.init(tmem);
		c.reset();
		assert(c.settings.get_string(settings::SettingId.APP_THEME).compare_to("dark") == 0);
		assert(c.settings.get_int(settings::SettingId.EDITOR_FONT_SIZE) == 16);
		assert(c.settings.source(settings::SettingId.APP_THEME) == settings::SettingLayer.DEFAULT);
		assert(c.warnings.len() == 0);
		assert(c.keymap_global.len() == 0);
		assert(c.keymap_project.len() == 0);
		assert(c.lsp.len() == 0);
	};
}

fn void test_apply_and_layering()
{
	@pool()
	{
		Config c;
		c.init(tmem);
		c.reset();

		assert(c.apply_json(
			"{\"app\":{\"theme\":\"light\"},\"editor\":{\"font_size\":14}}",
			"",
			settings::SettingLayer.GLOBAL
		));
		assert(c.settings.get_string(settings::SettingId.APP_THEME).compare_to("light") == 0);
		assert(c.settings.get_int(settings::SettingId.EDITOR_FONT_SIZE) == 14);

		assert(c.apply_json("{\"app\":{\"theme\":\"dark\"}}", "", settings::SettingLayer.GLOBAL));
		assert(c.settings.get_string(settings::SettingId.APP_THEME).compare_to("dark") == 0);
		assert(c.settings.get_int(settings::SettingId.EDITOR_FONT_SIZE) == 14);
	};
}

fn void test_unknown_key_warns()
{
	@pool()
	{
		Config c;
		c.init(tmem);
		c.reset();
		assert(c.apply_json("{\"nope\":1,\"editor\":{\"font_size\":12}}", "", settings::SettingLayer.GLOBAL));
		assert(c.settings.get_int(settings::SettingId.EDITOR_FONT_SIZE) == 12);
		assert(c.warnings.len() == 1);
		assert(c.warnings[0].compare_to("Unknown config key: nope") == 0);
	};
}

fn void test_type_mismatch_warns()
{
	@pool()
	{
		Config c;
		c.init(tmem);
		c.reset();
		assert(c.apply_json(
			"{\"app\":{\"theme\":42},\"editor\":{\"font_size\":\"big\"}}",
			"",
			settings::SettingLayer.GLOBAL
		));
		assert(c.settings.get_string(settings::SettingId.APP_THEME).compare_to("dark") == 0);
		assert(c.settings.get_int(settings::SettingId.EDITOR_FONT_SIZE) == 16);
		assert(c.warnings.len() == 2);
	};
}

fn void test_keymap_and_lsp_accessors()
{
	@pool()
	{
		Config c;
		c.init(tmem);
		c.reset();
		assert(c.apply_json(
			"{\"keymap\":{\"save\":\"Ctrl+Shift+S\"},\"lsp\":{\"c3\":\"c3-lsp\"}}",
			"",
			settings::SettingLayer.GLOBAL
		));

		assert(c.key_binding(commands::CommandId.SAVE).compare_to("Ctrl+Shift+S") == 0);
		assert(c.key_binding(commands::CommandId.OPEN).len == 0);
		assert(c.lsp_command("c3").compare_to("c3-lsp") == 0);
		assert(c.lsp_command("python").len == 0);

		assert(c.apply_json("{\"keymap\":{\"save\":\"Ctrl+Alt+S\"}}", "", settings::SettingLayer.GLOBAL));
		assert(c.key_binding(commands::CommandId.SAVE).compare_to("Ctrl+Alt+S") == 0);
		assert(c.keymap_global.len() == 1);
	};
}

fn void test_malformed_file_warns()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "config-bad");
		defer test_support::temp_dir_cleanup(&tmp);
		Path f = tmp.write_text(tmem, "config.json", "{ not json");

		Config c;
		c.init(tmem);
		c.reset();
		assert(!c.load_path(f, "", settings::SettingLayer.GLOBAL));
		assert(c.warnings.len() == 1);
	};
}

fn void test_project_overrides_global()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "config-project");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root = tmp.path;
		(void)tmp.write_text(tmem, ".yun/config.json", "{\"app\":{\"theme\":\"light\"},\"editor\":{\"font_size\":20}}");

		Config c;
		c.init(tmem);
		c.reset();
		assert(c.apply_json(
			"{\"app\":{\"theme\":\"dark\"},\"editor\":{\"font_size\":14}}",
			"",
			settings::SettingLayer.GLOBAL
		));
		c.load_project((String)root);
		assert(c.settings.get_string(settings::SettingId.APP_THEME).compare_to("light") == 0);
		assert(c.settings.get_int(settings::SettingId.EDITOR_FONT_SIZE) == 20);
		assert(c.settings.source(settings::SettingId.APP_THEME) == settings::SettingLayer.PROJECT);
	};
}

fn void test_ensure_defaults_creates_valid_file()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "config-defaults");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		Path f   = tmp.child(tmem, "config.json");

		Config c;
		c.init(tmem);
		c.reset();
		assert(c.ensure_defaults(dir, f));
		assert(path::exists(f));
		assert(c.load_path(f, "", settings::SettingLayer.GLOBAL));
		assert(c.settings.get_string(settings::SettingId.APP_THEME).compare_to("dark") == 0);
		assert(c.settings.get_int(settings::SettingId.EDITOR_FONT_SIZE) == 16);
		assert(c.warnings.len() == 0);
	};
}

fn void test_save_load_roundtrip()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "config-save");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file = tmp.child(tmem, "config.json");

		Config c;
		c.init(tmem);
		c.settings.set_string(settings::SettingId.APP_THEME, "dracula", settings::SettingLayer.GLOBAL);
		c.settings.set_int(settings::SettingId.EDITOR_FONT_SIZE, 20, settings::SettingLayer.GLOBAL);
		c.set_key_binding("find", "Ctrl+Shift+F", settings::SettingLayer.GLOBAL);
		c.set_lsp_command("c3", "c3-lsp");
		assert(c.save_path(file, settings::SettingLayer.GLOBAL));

		Config loaded;
		loaded.init(tmem);
		assert(loaded.load_path(file, "", settings::SettingLayer.GLOBAL));
		assert(loaded.settings.get_string(settings::SettingId.APP_THEME).compare_to("dracula") == 0);
		assert(loaded.settings.get_int(settings::SettingId.EDITOR_FONT_SIZE) == 20);
		assert(loaded.key_binding(commands::CommandId.FIND).compare_to("Ctrl+Shift+F") == 0);
		assert(loaded.lsp_command("c3").compare_to("c3-lsp") == 0);
		assert(loaded.warnings.len() == 0);

		c.destroy();
		loaded.destroy();
	};
}

fn void test_update_state_roundtrip()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "config-updates");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file = tmp.child(tmem, "config.json");

		Config c;
		c.init(tmem);
		c.reset();
		c.settings.set_bool(settings::SettingId.APP_UPDATES_ENABLED, true, settings::SettingLayer.GLOBAL);
		c.update_last_check = 1735689600;
		c.update_failures = 2;
		c.set_update_available("v0.8.0", "https://github.com/MiguelCock/yun/releases/tag/v0.8.0");
		c.set_update_dismissed("v0.7.0");
		assert(c.save_path(file, settings::SettingLayer.GLOBAL));
		assert(c.warnings.len() == 0);

		Config loaded;
		loaded.init(tmem);
		assert(loaded.load_path(file, "", settings::SettingLayer.GLOBAL));
		assert(loaded.warnings.len() == 0);
		assert(loaded.settings.get_bool(settings::SettingId.APP_UPDATES_ENABLED));
		assert(loaded.update_last_check == 1735689600);
		assert(loaded.update_failures == 2);
		assert(loaded.update_available_version.compare_to("v0.8.0") == 0);
		assert(loaded.update_release_url.compare_to("https://github.com/MiguelCock/yun/releases/tag/v0.8.0") == 0);
		assert(loaded.update_dismissed_version.compare_to("v0.7.0") == 0);

		c.destroy();
		loaded.destroy();
	};
}

fn void test_update_state_project_save_omitted()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "config-updates-project");
		defer test_support::temp_dir_cleanup(&tmp);
		Path path = tmp.child(tmem, "config.json");

		Config c;
		c.init(tmem);
		c.reset();
		c.update_last_check = 1735689600;
		c.set_update_available("v0.8.0", "https://github.com/MiguelCock/yun/releases/tag/v0.8.0");
		assert(c.save_path(path, settings::SettingLayer.PROJECT));
		char[]? data = file::load(tmem, path);
		if (catch err = data)
		{
			assert(false);
		}
		else
		{
			String text = (String)data;
			assert(!text.contains("updates"));
			assert(!text.contains("v0.8.0"));
		}

		c.destroy();
	};
}

fn void test_empty_chord_roundtrip()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "config-empty-chord");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file = tmp.child(tmem, "config.json");

		Config c;
		c.init(tmem);
		c.set_key_binding("save", "", settings::SettingLayer.GLOBAL);
		c.save_path(file, settings::SettingLayer.GLOBAL);

		Config loaded;
		loaded.init(tmem);
		assert(loaded.load_path(file, "", settings::SettingLayer.GLOBAL));
		assert(loaded.keymap_global.len() == 1);
		assert(loaded.keymap_global[0].chord.len == 0);
		assert(loaded.key_binding(commands::CommandId.SAVE).len == 0);

		c.destroy();
		loaded.destroy();
	};
}

fn void test_keymap_layers()
{
	@pool()
	{
		Config c;
		c.init(tmem);
		c.set_key_binding("save", "Ctrl+Alt+S", settings::SettingLayer.GLOBAL);
		assert(c.key_binding(commands::CommandId.SAVE).compare_to("Ctrl+Alt+S") == 0);
		assert(c.keymap_global.len() == 1 && c.keymap_project.len() == 0);

		c.set_key_binding("save", "Ctrl+Shift+S", settings::SettingLayer.PROJECT);
		assert(c.key_binding(commands::CommandId.SAVE).compare_to("Ctrl+Shift+S") == 0);

		c.remove_key_binding("save", settings::SettingLayer.PROJECT);
		assert(c.key_binding(commands::CommandId.SAVE).compare_to("Ctrl+Alt+S") == 0);
		c.destroy();
	};
}

fn void test_keymap_scope_save()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "config-keymap-layers");
		defer test_support::temp_dir_cleanup(&tmp);
		Path gf = tmp.child(tmem, "global.json");
		Path pf = tmp.child(tmem, "project.json");

		Config c;
		c.init(tmem);
		c.set_key_binding("save", "Ctrl+Alt+S", settings::SettingLayer.GLOBAL);
		c.set_key_binding("open", "Ctrl+Alt+O", settings::SettingLayer.PROJECT);
		c.save_path(gf, settings::SettingLayer.GLOBAL);
		c.save_path(pf, settings::SettingLayer.PROJECT);

		Config loaded;
		loaded.init(tmem);
		assert(loaded.load_path(gf, "", settings::SettingLayer.GLOBAL));
		assert(loaded.load_path(pf, "", settings::SettingLayer.PROJECT));
		assert(loaded.key_binding(commands::CommandId.SAVE).compare_to("Ctrl+Alt+S") == 0);
		assert(loaded.key_binding(commands::CommandId.OPEN).compare_to("Ctrl+Alt+O") == 0);
		assert(loaded.keymap_global.len() == 1);
		assert(loaded.keymap_project.len() == 1);

		c.destroy();
		loaded.destroy();
	};
}
fn void test_run_profiles()
{
	@pool()
	{
		Config c;
		c.init(tmem);
		c.reset();
		assert(c.apply_json(
			"{\"run\":{\"build\":{\"command\":\"c3c build\",\"cwd\":\"src\",\"env\":{\"MODE\":\"debug\"}}}}",
			"",
			settings::SettingLayer.GLOBAL
		));
		assert(c.run_profiles.len() == 1);
		assert(c.run_profiles[0].name.compare_to("build") == 0);
		assert(c.run_profiles[0].command.compare_to("c3c build") == 0);
		assert(c.run_profiles[0].cwd.compare_to("src") == 0);
		assert(c.run_profiles[0].env.len() == 1);
		assert(c.run_profiles[0].env[0].key.compare_to("MODE") == 0);
		assert(c.run_profiles[0].env[0].value.compare_to("debug") == 0);
		assert(c.warnings.len() == 0);

		assert(c.apply_json("{\"run\":{\"build\":{\"command\":\"c3c test\"}}}", "", settings::SettingLayer.PROJECT));
		assert(c.run_profiles.len() == 1);
		assert(c.run_profiles[0].command.compare_to("c3c test") == 0);
		assert(c.run_profiles[0].cwd.compare_to(".") == 0);

		assert(c.apply_json("{\"run\":{\"bad\":{}}}", "", settings::SettingLayer.GLOBAL));
		assert(c.warnings.len() == 1);
	};
}
fn void test_save_serializes_skin_overrides()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "skin-save");
		defer test_support::temp_dir_cleanup(&tmp);
		String skin_json = "{\n  \"app\": {\"theme\": \"dark\"},\n  \"skin\": {\"surfaces\": {\"card\": {\"image\": \"paper.png\", \"opacity\": 0.6, \"fps\": 18}}, \"legacy\": true},\n  \"keymap\": {}\n}";
		Path input       = tmp.write_text(tmem, "config.json", skin_json);
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		Config c;
		c.init(tmem);
		assert(c.load_path(input, (String)tmp.path, settings::SettingLayer.GLOBAL));
		assert(c.warnings.len() == 0);
		assert(math::abs(skin::surface(skin::SurfaceId.CARD).opacity - 0.6f) < 0.0001f);
		assert(math::abs(skin::surface(skin::SurfaceId.CARD).fps - 18.0f) < 0.0001f);
		skin::set_surface_fit(skin::SurfaceId.CARD, skin::SurfaceFit.TILE, settings::SettingLayer.GLOBAL);
		c.save_path(input, settings::SettingLayer.GLOBAL);
		String raw = (String)test_support::read_file(tmem, input);
		assert(raw.contains("\"skin\""));
		assert(raw.contains("\"image\":\"paper.png\""));
		assert(raw.contains("\"fit\":\"tile\""));
		assert(raw.contains("\"opacity\":0.600"));
		assert(raw.contains("\"fps\":18.000"));
		assert(!raw.contains("legacy"));
		c.destroy();
	};
}

fn void test_save_omits_empty_skin()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "skin-empty");
		defer test_support::temp_dir_cleanup(&tmp);
		Path input = tmp.child(tmem, "config.json");
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		Config c;
		c.init(tmem);
		c.save_path(input, settings::SettingLayer.GLOBAL);
		String saved = (String)test_support::read_file(tmem, input);
		assert(!saved.contains("\"skin\""));
		c.destroy();
	};
}

fn void test_project_save_contains_only_project_skin()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "skin-layers");
		defer test_support::temp_dir_cleanup(&tmp);
		Path gf = tmp.child(tmem, "global.json");
		Path pf = tmp.child(tmem, "project.json");

		test_support::reset_skin(tmem);
		defer skin::shutdown();
		Config c;
		c.init(tmem);
		skin::set_preset("paper", settings::SettingLayer.GLOBAL);
		skin::set_surface_opacity(skin::SurfaceId.APP, 0.4f, settings::SettingLayer.GLOBAL);
		skin::set_surface_fps(skin::SurfaceId.APP, 20.0f, settings::SettingLayer.GLOBAL);
		skin::set_card_style(skin::CardStyle.FLAT, settings::SettingLayer.PROJECT);
		skin::set_surface_opacity(skin::SurfaceId.CARD, 0.7f, settings::SettingLayer.PROJECT);
		skin::set_surface_fps(skin::SurfaceId.CARD, 30.0f, settings::SettingLayer.PROJECT);
		c.save_path(gf, settings::SettingLayer.GLOBAL);
		c.save_path(pf, settings::SettingLayer.PROJECT);

		String global_raw = (String)test_support::read_file(tmem, gf);
		assert(global_raw.contains("\"skin\""));
		assert(global_raw.contains("\"preset\":\"paper\""));
		assert(global_raw.contains("\"opacity\":0.400"));
		assert(global_raw.contains("\"fps\":20.000"));
		assert(!global_raw.contains("\"cards\""));

		String project_raw = (String)test_support::read_file(tmem, pf);
		assert(project_raw.contains("\"skin\""));
		assert(project_raw.contains("\"cards\":{\"style\":\"flat\"}"));
		assert(project_raw.contains("\"opacity\":0.700"));
		assert(project_raw.contains("\"fps\":30.000"));
		assert(!project_raw.contains("\"preset\""));

		c.destroy();
	};
}

fn void test_reload_skin()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "skin-reload");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root           = tmp.path;
		Path expected_image = tmp.child(tmem, ".yun/card.png");
		(void)tmp.write_text(
			tmem,
			".yun/config.json",
			"{\"app\":{\"theme\":\"light\"},\"skin\":{\"preset\":\"glass\",\"surfaces\":{\"card\":{\"image\":\"card.png\",\"opacity\":0.6,\"fps\":18}}}}"
		);

		test_support::reset_skin(tmem);
		defer skin::shutdown();
		Config c;
		c.init(tmem);
		c.reset();
		c.settings.set_string(settings::SettingId.APP_THEME, "dracula", settings::SettingLayer.GLOBAL);
		c.set_key_binding("save", "Ctrl+Alt+S", settings::SettingLayer.GLOBAL);
		c.set_lsp_command("c3", "c3-lsp");
		c.reload_skin((String)root);

		assert(skin::preset().compare_to("classic") == 0);
		assert(skin::surface(skin::SurfaceId.CARD).image.compare_to("card.png") == 0);
		assert(skin::surface(skin::SurfaceId.CARD).path.compare_to((String)expected_image) == 0);
		assert(math::abs(skin::surface(skin::SurfaceId.CARD).opacity - 0.6f) < 0.0001f);
		assert(math::abs(skin::surface(skin::SurfaceId.CARD).fps - 18.0f) < 0.0001f);
		assert(c.settings.get_string(settings::SettingId.APP_THEME).compare_to("dracula") == 0);
		assert(c.key_binding(commands::CommandId.SAVE).compare_to("Ctrl+Alt+S") == 0);
		assert(c.lsp_command("c3").compare_to("c3-lsp") == 0);

		c.destroy();
	};
}
fn void test_run_profiles_survive_save_and_control_characters()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "config-run-roundtrip");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file = tmp.child(tmem, "config.json");

		Config c;
		c.init(tmem);
		c.reset();
		assert(c.apply_json(
			"{\"run\":{\"build\":{\"command\":\"printf \\\"a\\\\nb\\\"\",\"cwd\":\"src\",\"env\":{\"MODE\":\"debug\"}}}}",
			"",
			settings::SettingLayer.GLOBAL
		));
		assert(c.run_profiles.len() == 1);
		assert(c.save_path(file, settings::SettingLayer.GLOBAL));

		Config loaded;
		loaded.init(tmem);
		assert(loaded.load_path(file, "", settings::SettingLayer.GLOBAL));
		assert(loaded.warnings.len() == 0);
		assert(loaded.run_profiles.len() == 1);
		assert(loaded.run_profiles[0].name.compare_to("build") == 0);
		assert(loaded.run_profiles[0].command.compare_to("printf \"a\\nb\"") == 0);
		assert(loaded.run_profiles[0].cwd.compare_to("src") == 0);
		assert(loaded.run_profiles[0].env.len() == 1);
		assert(loaded.run_profiles[0].env[0].key.compare_to("MODE") == 0);

		c.destroy();
		loaded.destroy();
	};
}

fn void test_save_path_failure_reports_error()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "config-save-failure");
		defer test_support::temp_dir_cleanup(&tmp);
		Path target = tmp.make_dir(tmem, "config.json");

		Config c;
		c.init(tmem);
		c.reset();
		c.settings.set_string(settings::SettingId.APP_THEME, "dracula", settings::SettingLayer.GLOBAL);
		assert(!c.save_path(target, settings::SettingLayer.GLOBAL));
		assert(c.warnings.len() == 1);
		assert(c.warnings[0].contains("Could not save config"));
		assert(c.warnings[0].contains("config.json"));
		assert(path::is_dir(target));
		c.destroy();
	};
}

fn void test_save_project_writes_config()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "config-project-save");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root = tmp.path;
		Path file = tmp.child(tmem, ".yun/config.json");

		Config c;
		c.init(tmem);
		c.reset();
		c.settings.set_string(settings::SettingId.APP_THEME, "dracula", settings::SettingLayer.PROJECT);
		assert(c.save_project((String)root));
		assert(path::exists(file));
		assert(c.warnings.len() == 0);

		Config loaded;
		loaded.init(tmem);
		assert(loaded.load_path(file, "", settings::SettingLayer.PROJECT));
		assert(loaded.settings.get_string(settings::SettingId.APP_THEME).compare_to("dracula") == 0);
		c.destroy();
		loaded.destroy();
	};
}

fn void test_save_project_failure_reports_error()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "config-project-save-failure");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root   = tmp.path;
		Path target = tmp.make_dir(tmem, ".yun/config.json");

		Config c;
		c.init(tmem);
		c.reset();
		assert(!c.save_project((String)root));
		assert(c.warnings.len() == 1);
		assert(c.warnings[0].contains("Could not save config"));
		assert(c.warnings[0].contains("config.json"));
		assert(path::is_dir(target));
		c.destroy();
	};
}

fn void test_ensure_defaults_failure_reports_error()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "config-defaults-failure");
		defer test_support::temp_dir_cleanup(&tmp);
		Path blocker = tmp.write_text(tmem, "not-a-dir", "x");
		Path file    = tmp.child(tmem, "not-a-dir/config.json");

		Config c;
		c.init(tmem);
		c.reset();
		assert(!c.ensure_defaults(blocker, file));
		assert(c.warnings.len() == 1);
		assert(c.warnings[0].contains("Could not create config directory"));
		assert(!path::exists(file));
		c.destroy();
	};
}

fn void test_ensure_defaults_save_failure_reports_error()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "config-defaults-save-failure");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir  = tmp.path;
		Path file = tmp.child(tmem, "missing/config.json");

		Config c;
		c.init(tmem);
		c.reset();
		assert(!c.ensure_defaults(dir, file));
		assert(c.warnings.len() == 1);
		assert(c.warnings[0].contains("Could not save config"));
		assert(!path::exists(file));
		c.destroy();
	};
}