module yun::malformed_input @test;

import std::collections::list;
import std::collections::object;
import std::encoding::json;
import std::io::path;
import yun::config;
import yun::settings;
import yun::test_support;

fn void test_config_rejects_truncated_and_non_object_json()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "malformed-config-json");
		defer test_support::temp_dir_cleanup(&tmp);
		Path truncated = tmp.write_text(tmem, "truncated.json", "{\"app\":{\"theme\":\"light\"}");

		Config c;
		c.init(tmem);
		c.reset();
		assert(!c.apply_json("{\"app\":{\"theme\":", "", settings::SettingLayer.GLOBAL));
		assert(c.settings.get_string(settings::SettingId.APP_THEME).compare_to("dark") == 0);
		assert(c.warnings.len() == 0);

		assert(!c.load_path(truncated, "", settings::SettingLayer.GLOBAL));
		assert(c.warnings.len() == 1);
		assert(c.warnings[0].contains("Malformed config"));
		assert(c.keymap_global.len() == 0);
		assert(c.lsp.len() == 0);
		assert(c.run_profiles.len() == 0);

		String[] roots = { "[]", "42", "\"text\"", "null", "true" };
		foreach (String root : roots)
		{
			assert(c.apply_json(root, "", settings::SettingLayer.GLOBAL));
			assert(c.warnings[c.warnings.len() - 1].contains("Config root must be an object"));
		}
		assert(c.warnings.len() == 6);
		assert(c.settings.get_string(settings::SettingId.APP_THEME).compare_to("dark") == 0);
		assert(c.settings.get_int(settings::SettingId.EDITOR_FONT_SIZE) == 16);
		c.destroy();
	};
}

fn void test_config_invalid_nested_types_warn_without_mutation()
{
	@pool()
	{
		Config c;
		c.init(tmem);
		c.reset();
		assert(c.apply_json(
			"{\"app\":[],\"editor\":{\"font_size\":true},\"keymap\":[],\"lsp\":42,\"run\":[]}",
			"",
			settings::SettingLayer.GLOBAL
		));
		assert(c.warnings.len() == 5);
		bool app_bad    = false;
		bool editor_bad = false;
		bool keymap_bad = false;
		bool lsp_bad    = false;
		bool run_bad    = false;
		foreach (String warning : c.warnings)
		{
			if (warning.contains("Config \"app\" must be an object")) app_bad = true;
			if (warning.contains("editor.font_size")) editor_bad = true;
			if (warning.contains("Config \"keymap\" must be an object")) keymap_bad = true;
			if (warning.contains("Config \"lsp\" must be an object")) lsp_bad = true;
			if (warning.contains("Config \"run\" must be an object")) run_bad = true;
		}
		assert(app_bad && editor_bad && keymap_bad && lsp_bad && run_bad);
		assert(c.settings.get_string(settings::SettingId.APP_THEME).compare_to("dark") == 0);
		assert(c.settings.get_int(settings::SettingId.EDITOR_FONT_SIZE) == 16);
		assert(c.keymap_global.len() == 0);
		assert(c.lsp.len() == 0);
		assert(c.run_profiles.len() == 0);

		assert(c.apply_json("{\"run\":{\"bad\":42}}", "", settings::SettingLayer.GLOBAL));
		assert(c.warnings.len() == 6);
		assert(c.warnings[5].contains("run profile \"bad\" must be an object"));
		assert(c.run_profiles.len() == 0);

		assert(c.apply_json("{\"keymap\":{\"save\":42},\"lsp\":{\"c3\":false}}", "", settings::SettingLayer.GLOBAL));
		assert(c.warnings.len() == 8);
		assert(c.warnings[6].contains("keymap entry \"save\" must be a string"));
		assert(c.warnings[7].contains("lsp entry \"c3\" must be a string"));
		assert(c.keymap_global.len() == 0);
		assert(c.lsp.len() == 0);
		c.destroy();
	};
}

fn void test_config_control_characters_roundtrip()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "malformed-config-controls");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file          = tmp.child(tmem, "config.json");
		String weird       = "quote\" back\\ newline\n tab\t return\r backspace\b formfeed\f ctl\x01\x1f";
		String command     = "cmd\n\t\x01\"";
		String raw_control = "{\"keymap\":{\"save\":\"Ctrl+\x01S\"}}";

		Config c;
		c.init(tmem);
		c.reset();
		c.set_key_binding(command, weird, settings::SettingLayer.GLOBAL);
		c.set_lsp_command("c3\n\x02", weird);
		List{RunEnv} env;
		env.init(tmem);
		env.push({ .key = "A_B".copy(tmem), .value = weird.copy(tmem) });
		c.set_run_profile(
			{
				.name = "run\nprofile".copy(tmem),
				.command = weird.copy(tmem),
				.cwd = weird.copy(tmem),
				.env = env,
			}
		);

		assert(c.save_path(file, settings::SettingLayer.GLOBAL));
		String raw = (String)test_support::read_file(tmem, file);
		assert(!raw.contains("\x01"));
		assert(!raw.contains("\x02"));
		assert(!raw.contains("\x1f"));
		Object*? parsed = json::parse(tmem, raw);
		if (catch err = parsed)
		{
			test_support::fail("saved config with control characters is not valid JSON");
			return;
		}
		Object* saved = parsed;
		saved.free();

		Config loaded;
		loaded.init(tmem);
		assert(loaded.load_path(file, "", settings::SettingLayer.GLOBAL));
		assert(loaded.warnings.len() == 0);
		assert(loaded.keymap_global.len() == 1);
		assert(loaded.keymap_global[0].command.compare_to(command) == 0);
		assert(loaded.keymap_global[0].chord.compare_to(weird) == 0);
		assert(loaded.lsp.len() == 1);
		assert(loaded.lsp[0].language.compare_to("c3\n\x02") == 0);
		assert(loaded.lsp[0].command.compare_to(weird) == 0);
		assert(loaded.run_profiles.len() == 1);
		assert(loaded.run_profiles[0].name.compare_to("run\nprofile") == 0);
		assert(loaded.run_profiles[0].command.compare_to(weird) == 0);
		assert(loaded.run_profiles[0].cwd.compare_to(weird) == 0);
		assert(loaded.run_profiles[0].env.len() == 1);
		assert(loaded.run_profiles[0].env[0].value.compare_to(weird) == 0);

		Path raw_file = tmp.write_text(tmem, "raw-control.json", raw_control);
		Config rejected;
		rejected.init(tmem);
		rejected.reset();
		assert(!rejected.load_path(raw_file, "", settings::SettingLayer.GLOBAL));
		assert(rejected.warnings.len() == 1);
		assert(rejected.warnings[0].contains("Malformed config"));
		assert(rejected.keymap_global.len() == 0);
		assert(rejected.settings.get_string(settings::SettingId.APP_THEME).compare_to("dark") == 0);
		c.destroy();
		loaded.destroy();
		rejected.destroy();
	};
}

fn void test_config_missing_and_unwritable_paths()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "malformed-config-paths");
		defer test_support::temp_dir_cleanup(&tmp);
		Config c;
		c.init(tmem);
		c.reset();
		Path missing = tmp.child(tmem, "missing.json");
		assert(!c.load_path(missing, "", settings::SettingLayer.GLOBAL));
		assert(c.warnings.len() == 0);
		assert(c.settings.get_string(settings::SettingId.APP_THEME).compare_to("dark") == 0);

		Path target = tmp.child(tmem, "missing/config.json");
		assert(!c.save_path(target, settings::SettingLayer.GLOBAL));
		assert(c.warnings.len() == 1);
		assert(c.warnings[0].contains("Could not save config"));
		assert(!path::exists(target));
		c.destroy();
	};
}

fn void test_config_unreadable_path_rejected()
{
	$if env::WIN32:
		test_support::skip("unreadable config file test requires POSIX permissions");
		return;
	$endif
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "malformed-config-unreadable");
		defer test_support::temp_dir_cleanup(&tmp);
		Path unreadable = tmp.write_text(tmem, "unreadable.json", "{\"app\":{\"theme\":\"light\"}}");
		assert(test_support::chmod_path((String)unreadable, 0) == 0);
		Config c;
		c.init(tmem);
		c.reset();
		assert(!c.load_path(unreadable, "", settings::SettingLayer.GLOBAL));
		assert(c.warnings.len() == 1);
		assert(c.warnings[0].contains("Malformed config"));
		assert(c.settings.get_string(settings::SettingId.APP_THEME).compare_to("dark") == 0);
		(void)test_support::chmod_path((String)unreadable, 0o600);
		c.destroy();
	};
}