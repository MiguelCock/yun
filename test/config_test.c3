module yun::config @test;

import std::io::path;
import yun::commands;
import yun::settings;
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