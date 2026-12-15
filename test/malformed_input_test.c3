module yun::malformed_input @test;

import raylib6::rl;
import std::collections::list;
import std::collections::object;
import std::encoding::json;
import std::io::path;
import yun::canvas;
import yun::config;
import yun::image;
import yun::lsp;
import yun::lsp::fake;
import yun::project;
import yun::settings;
import yun::test_support;
import yun::ui;
import yun::workspace;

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

fn void test_workspace_rejects_malformed_json_and_wrong_types()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "malformed-workspace-json");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir       = tmp.path;
		Path card_path = tmp.write_text(tmem, "a.c3", "x");

		Project p;
		test_support::init_project(&p, tmem, dir);
		int card = p.add_card((String)card_path, { 0.0f, 0.0f });
		assert(card >= 0);
		p.cards[card].rect = { .x = 1.0f, .y = 2.0f, .width = 3.0f, .height = 4.0f };
		p.cards[card].restored = false;

		canvas::Canvas canvas = { };
		canvas.init();
		canvas.camera.target = { 5.0f, 6.0f };
		canvas.camera.zoom = 2.0f;
		canvas.target = canvas.camera;

		String[] malformed = {
			"",
			"{",
			"not json",
			"[]",
			"null",
			"42",
			"{\"version\":\"5\",\"camera\":[]}",
			"{\"version\":\"5\",\"camera\":{\"zoom\":\"1.0\"}}",
			"{\"version\":\"5\",\"camera\":{\"zoom\":1e400}}",
			"{\"version\":\"5\",\"camera\":{\"zoom\":NaN}}",
			"{\"version\":\"5\",\"camera\":{\"zoom\":Infinity}}",
			"{\"version\":\"5\",\"cards\":{},\"folders\":[]}",
			"{\"version\":\"5\",\"cards\":[42],\"folders\":[]}",
			"{\"version\":\"5\",\"cards\":[{\"path\":42,\"x\":0,\"y\":0,\"w\":240,\"h\":160}],\"folders\":[]}",
			"{\"version\":\"5\",\"cards\":[{\"path\":\"a.c3\",\"x\":0,\"y\":0,\"w\":240,\"h\":160,\"open\":\"yes\"}],\"folders\":[]}",
			"{\"version\":\"5\",\"folders\":[42]}",
			"{\"version\":\"5\",\"console\":[]}"
		};
		foreach (String json : malformed)
		{
			(void)tmp.write_text(tmem, ".yun/workspace.json", json);
			assert(!workspace::load(&p, &canvas), "malformed workspace JSON was accepted: %s", json);
			assert(canvas.camera.target[0] == 5.0f && canvas.camera.target[1] == 6.0f);
			assert(canvas.camera.zoom == 2.0f);
			assert(canvas.target.zoom == 2.0f);
			assert(p.cards[card].rect.x == 1.0f && p.cards[card].rect.y == 2.0f);
			assert(p.cards[card].rect.width == 3.0f && p.cards[card].rect.height == 4.0f);
			assert(!p.cards[card].restored);
		}
	};
}

fn void test_workspace_sanitizes_extreme_geometry()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "malformed-workspace-geometry");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir       = tmp.path;
		Path card_path = tmp.write_text(tmem, "a.c3", "x");
		Path sub       = tmp.make_dir(tmem, "sub");

		Project p;
		test_support::init_project(&p, tmem, dir);
		int card = p.add_card((String)card_path, { 0.0f, 0.0f });
		assert(card >= 0);
		int folder = p.add_folder((String)sub, project::ROOT_FOLDER);
		assert(folder >= 0);

		canvas::Canvas canvas = { };
		canvas.init();

		(void)tmp.write_text(tmem, ".yun/workspace.json", "{\"version\":\"5\"}");
		p.cards[card].rect = { .x = 1.0f, .y = 2.0f, .width = 3.0f, .height = 4.0f };
		p.cards[card].restored = false;
		assert(workspace::load(&p, &canvas));
		assert(canvas.camera.zoom == 1.0f);
		assert(canvas.target.zoom == 1.0f);
		assert(canvas.camera.target[0] == 0.0f && canvas.camera.target[1] == 0.0f);
		assert(p.cards[card].rect.width == 3.0f && p.cards[card].rect.height == 4.0f);

		(void)tmp.write_text(
			tmem,
			".yun/workspace.json",
			"{\"version\":\"5\",\"camera\":{\"zoom\":0.0},\"cards\":[],\"folders\":[]}"
		);
		assert(workspace::load(&p, &canvas));
		assert(canvas.camera.zoom == 1.0f && canvas.target.zoom == 1.0f);

		(void)tmp.write_text(
			tmem,
			".yun/workspace.json",
			"{\"version\":\"5\",\"camera\":{\"zoom\":-1.0},\"cards\":[],\"folders\":[]}"
		);
		assert(workspace::load(&p, &canvas));
		assert(canvas.camera.zoom == 1.0f && canvas.target.zoom == 1.0f);

		(void)tmp.write_text(
			tmem,
			".yun/workspace.json",
			"{\"version\":\"5\",\"camera\":{\"zoom\":1e39},\"cards\":[],\"folders\":[]}"
		);
		assert(workspace::load(&p, &canvas));
		assert(canvas.camera.zoom == 1.0f && canvas.target.zoom == 1.0f);

		(void)tmp.write_text(
			tmem,
			".yun/workspace.json",
			"{\"version\":\"5\",\"camera\":{\"zoom\":-1e39},\"cards\":[],\"folders\":[]}"
		);
		assert(workspace::load(&p, &canvas));
		assert(canvas.camera.zoom == 1.0f && canvas.target.zoom == 1.0f);

		(void)tmp.write_text(
			tmem,
			".yun/workspace.json",
			"{\"version\":\"5\",\"camera\":{\"zoom\":1e30},\"cards\":[],\"folders\":[]}"
		);
		assert(workspace::load(&p, &canvas));
		assert(canvas.camera.zoom == canvas::settings().max_zoom);
		assert(canvas.target.zoom == canvas::settings().max_zoom);

		(void)tmp.write_text(
			tmem,
			".yun/workspace.json",
			"{\"version\":\"5\",\"camera\":{\"zoom\":1e-30},\"cards\":[],\"folders\":[]}"
		);
		assert(workspace::load(&p, &canvas));
		assert(canvas.camera.zoom == canvas::settings().min_zoom);
		assert(canvas.target.zoom == canvas::settings().min_zoom);

		(void)tmp.write_text(
			tmem,
			".yun/workspace.json",
			"{\"version\":\"5\",\"camera\":{\"target_x\":1e39,\"target_y\":-1e39,\"zoom\":1.0},\"cards\":[],\"folders\":[]}"
		);
		assert(workspace::load(&p, &canvas));
		assert(canvas.camera.target[0] == 0.0f && canvas.camera.target[1] == 0.0f);
		assert(canvas.camera.zoom == 1.0f);

		String[] bad_cards = {
			"{\"version\":\"5\",\"camera\":{\"zoom\":1.0},\"cards\":[{\"path\":\"a.c3\",\"x\":0.0,\"y\":0.0,\"w\":0.0,\"h\":160.0}],\"folders\":[]}",
			"{\"version\":\"5\",\"camera\":{\"zoom\":1.0},\"cards\":[{\"path\":\"a.c3\",\"x\":0.0,\"y\":0.0,\"w\":-10.0,\"h\":160.0}],\"folders\":[]}",
			"{\"version\":\"5\",\"camera\":{\"zoom\":1.0},\"cards\":[{\"path\":\"a.c3\",\"x\":0.0,\"y\":0.0,\"w\":240.0,\"h\":0.0}],\"folders\":[]}",
			"{\"version\":\"5\",\"camera\":{\"zoom\":1.0},\"cards\":[{\"path\":\"a.c3\",\"x\":0.0,\"y\":0.0,\"w\":240.0,\"h\":-1.0}],\"folders\":[]}",
			"{\"version\":\"5\",\"camera\":{\"zoom\":1.0},\"cards\":[{\"path\":\"a.c3\",\"x\":0.0,\"y\":0.0,\"w\":1e39,\"h\":160.0}],\"folders\":[]}",
			"{\"version\":\"5\",\"camera\":{\"zoom\":1.0},\"cards\":[{\"path\":\"a.c3\",\"x\":0.0,\"y\":0.0,\"w\":240.0,\"h\":1e39}],\"folders\":[]}",
			"{\"version\":\"5\",\"camera\":{\"zoom\":1.0},\"cards\":[{\"path\":\"a.c3\",\"x\":1e39,\"y\":0.0,\"w\":240.0,\"h\":160.0}],\"folders\":[]}",
			"{\"version\":\"5\",\"camera\":{\"zoom\":1.0},\"cards\":[{\"path\":\"a.c3\",\"x\":0.0,\"y\":-1e39,\"w\":240.0,\"h\":160.0}],\"folders\":[]}"
		};
		foreach (String json : bad_cards)
		{
			p.cards[card].rect = { .x = 1.0f, .y = 2.0f, .width = 3.0f, .height = 4.0f };
			p.cards[card].restored = false;
			(void)tmp.write_text(tmem, ".yun/workspace.json", json);
			assert(workspace::load(&p, &canvas), "invalid card geometry broke workspace load: %s", json);
			assert(!p.cards[card].restored, "invalid card geometry was restored: %s", json);
			assert(p.cards[card].rect.x == 1.0f && p.cards[card].rect.y == 2.0f);
			assert(p.cards[card].rect.width == 3.0f && p.cards[card].rect.height == 4.0f);
		}

		p.folders[folder].body = { .x = 1.0f, .y = 2.0f, .width = 3.0f, .height = 4.0f };
		p.folders[folder].collapsed = false;
		(void)tmp.write_text(
			tmem,
			".yun/workspace.json",
			"{\"version\":\"5\",\"camera\":{\"zoom\":1.0},\"cards\":[],\"folders\":[{\"path\":\"sub\",\"collapsed\":true,\"x\":10.0,\"y\":20.0,\"w\":0.0,\"h\":-1.0}]}"
		);
		assert(workspace::load(&p, &canvas));
		assert(p.folders[folder].collapsed);
		assert(p.folders[folder].body.x == 10.0f && p.folders[folder].body.y == 20.0f);
		assert(p.folders[folder].body.width == ui::pxf(project::CLUSTER_COLLAPSED_WIDTH));
		assert(p.folders[folder].body.height == ui::pxf(project::CLUSTER_COLLAPSED_BODY));
		assert(!p.folders[folder].bounds_valid);

		p.folders[folder].body = { .x = 1.0f, .y = 2.0f, .width = 3.0f, .height = 4.0f };
		(void)tmp.write_text(
			tmem,
			".yun/workspace.json",
			"{\"version\":\"5\",\"camera\":{\"zoom\":1.0},\"cards\":[],\"folders\":[{\"path\":\"sub\",\"collapsed\":false,\"x\":1e39,\"y\":20.0,\"w\":300.0,\"h\":150.0}]}"
		);
		assert(workspace::load(&p, &canvas));
		assert(p.folders[folder].body.x == 0.0f && p.folders[folder].body.y == 20.0f);
		assert(p.folders[folder].body.width == 300.0f && p.folders[folder].body.height == 150.0f);

		canvas.camera.target = { 1e30f, -1e30f };
		canvas.camera.zoom = 1e30f;
		canvas.target = canvas.camera;
		assert(workspace::save(&p, &canvas));
		canvas.camera.zoom = 1.0f;
		canvas.target.zoom = 1.0f;
		assert(workspace::load(&p, &canvas));
		assert(canvas.camera.zoom == canvas::settings().max_zoom);
		assert(canvas.target.zoom == canvas::settings().max_zoom);
		assert(canvas.camera.target[0] == 1e30f && canvas.camera.target[1] == -1e30f);
	};
}

fn void test_image_rejects_corrupt_and_truncated_files()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "malformed-images");
		defer test_support::temp_dir_cleanup(&tmp);
		Path png           = tmp.write_small_png(tmem, "valid.png");
		Path jpg           = tmp.write_small_jpeg(tmem, "valid.jpg");
		char[] png_bytes   = test_support::read_file(tmem, png);
		char[] jpg_bytes   = test_support::read_file(tmem, jpg);
		char[] empty_bytes = { };

		Path truncated_png = tmp.write_bytes(tmem, "truncated.png", png_bytes[0:8]);
		Path truncated_jpg = tmp.write_bytes(tmem, "truncated.jpg", jpg_bytes[0:16]);
		Path corrupt_png   = tmp.write_text(tmem, "corrupt.png", "not a png");
		Path corrupt_jpg   = tmp.write_text(tmem, "corrupt.jpg", "not a jpeg");
		Path corrupt_gif   = tmp.write_text(tmem, "corrupt.gif", "GIF89a");
		Path unknown       = tmp.write_text(tmem, "payload.bin", "not an image");
		Path empty_png     = tmp.write_bytes(tmem, "empty.png", empty_bytes);
		Path empty_jpg     = tmp.write_bytes(tmem, "empty.jpg", empty_bytes);
		Path missing       = tmp.child(tmem, "missing.png");

		String[] broken = {
			(String)truncated_png,
			(String)truncated_jpg,
			(String)corrupt_png,
			(String)corrupt_jpg,
			(String)corrupt_gif,
			(String)unknown,
			(String)empty_png,
			(String)empty_jpg,
			(String)missing
		};
		foreach (String path : broken)
		{
			image::DecodedImage? loaded = image::load_still(path);
			bool failed                 = false;
			if (catch err = loaded)
			{
				failed = true;
			}
			else
			{
				image::DecodedImage decoded = loaded;
				decoded.free();
			}
			assert(failed, "image loader accepted malformed input: %s", path);
		}
	};
}

fn void test_image_thumbnail_rejects_corrupt_file()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "malformed-image-thumb");
		defer test_support::temp_dir_cleanup(&tmp);
		Path corrupt             = tmp.write_text(tmem, "corrupt.png", "not a png");
		image::Thumbnail? loaded = image::load_thumbnail((String)corrupt, 64);
		bool failed              = false;
		if (catch err = loaded)
		{
			failed = true;
		}
		else
		{
			image::Thumbnail thumbnail = loaded;
			rl::unload_texture(thumbnail.texture);
		}
		assert(failed, "thumbnail loader accepted a corrupt image");
	};
}

fn void test_jsonrpc_rejects_malformed_headers_and_lengths()
{
	@pool()
	{
		char[] empty = { };
		usz consumed = 123;
		String? none = lsp::jsonrpc_try_parse(empty, &consumed);
		bool failed  = false;
		if (catch err = none) failed = true;
		assert(failed);
		assert(consumed == 0);

		String partial_header = "Content-Length: 7\r\n";
		consumed = 0;
		String? partial = lsp::jsonrpc_try_parse(partial_header.ptr[0:partial_header.len], &consumed);
		failed = false;
		if (catch err = partial) failed = true;
		assert(failed);
		assert(consumed == 0);

		String header_only = "Content-Length: 7\r\n\r\n";
		consumed = 0;
		String? no_body = lsp::jsonrpc_try_parse(header_only.ptr[0:header_only.len], &consumed);
		failed = false;
		if (catch err = no_body) failed = true;
		assert(failed);
		assert(consumed == 0);

		String partial_body = "Content-Length: 7\r\n\r\n{\"a\":";
		consumed = 0;
		String? short_body = lsp::jsonrpc_try_parse(partial_body.ptr[0:partial_body.len], &consumed);
		failed = false;
		if (catch err = short_body) failed = true;
		assert(failed);
		assert(consumed == 0);

		String lf_only = "Content-Length: 7\n\n{\"a\":1}";
		consumed = 0;
		String? lf_frame = lsp::jsonrpc_try_parse(lf_only.ptr[0:lf_only.len], &consumed);
		failed = false;
		if (catch err = lf_frame) failed = true;
		assert(failed);
		assert(consumed == 0);

		String valid_header = "Content-Type: application/vscode-jsonrpc\r\nContent-Length: 7\r\n\r\n";
		String valid        = string::format(tmem, "%s{\"a\":1}", valid_header);
		consumed = 0;
		String? valid_body = lsp::jsonrpc_try_parse(valid.ptr[0:valid.len], &consumed);
		failed = false;
		if (catch err = valid_body)
		{
			failed = true;
		}
		else
		{
			String body = valid_body;
			assert(body.compare_to("{\"a\":1}") == 0);
		}
		assert(!failed);
		assert(consumed == valid.len);

		String zero_header = "Content-Length: 0\r\n\r\n";
		consumed = 0;
		String? zero_body = lsp::jsonrpc_try_parse(zero_header.ptr[0:zero_header.len], &consumed);
		failed = false;
		if (catch err = zero_body)
		{
			failed = true;
		}
		else
		{
			String body = zero_body;
			assert(body.len == 0);
		}
		assert(!failed);
		assert(consumed == zero_header.len);

		String max_header = "Content-Length: 134217728\r\n\r\n";
		consumed = 0;
		String? max_frame = lsp::jsonrpc_try_parse(max_header.ptr[0:max_header.len], &consumed);
		failed = false;
		if (catch err = max_frame) failed = true;
		assert(failed);
		assert(consumed == 0);

		String[] malformed_headers = {
			"content-length: 2\r\n\r\n",
			"X-Test: 1\r\n\r\n",
			"Content-Length: abc\r\n\r\n",
			"Content-Length: -1\r\n\r\n",
			"Content-Length: 134217729\r\n\r\n",
			"Content-Length: 18446744073709551616\r\n\r\n",
			"Content-Length: 99999999999999999999999999999\r\n\r\n"
		};
		foreach (String header : malformed_headers)
		{
			String frame = string::format(tmem, "%s{}", header);
			consumed = 0;
			String? bad = lsp::jsonrpc_try_parse(frame.ptr[0:frame.len], &consumed);
			failed = false;
			if (catch err = bad) failed = true;
			assert(failed, "malformed JSON-RPC header was accepted: %s", header);
			assert(consumed == header.len, "unexpected consumed length for header: %s", header);
		}
	};
}

fn void test_lsp_client_ignores_non_object_messages()
{
	@pool()
	{
		LspClient client;
		client.init(tmem, "c", "file:///root");
		client.pending.push({ .id = 1, .method = "textDocument/hover".copy(tmem) });
		String[] messages = { "", "{", "[]", "\"text\"", "42", "true", "null", "{\"id\":1,\"result\":}" };
		foreach (String message : messages)
		{
			client.handle_message(message);
			assert(client.pending.len() == 1, "non-object message changed pending state: %s", message);
			assert(client.responses.len() == 0);
			assert(client.notifications.len() == 0);
			assert(client.last_error.len == 0);
		}
		client.destroy();
	};
}

fn void test_lsp_client_handles_invalid_utf8_payloads()
{
	@pool()
	{
		LspClient client;
		client.init(tmem, "c", "file:///root");
		String body    = "{\"method\":\"textDocument/publishDiagnostics\",\"params\":{\"uri\":\"file:///a\xFF.c\",\"diagnostics\":[]}}";
		String frame   = lsp::jsonrpc_encode(tmem, body);
		usz consumed   = 0;
		String? parsed = lsp::jsonrpc_try_parse(frame.ptr[0:frame.len], &consumed);
		bool failed    = false;
		if (catch err = parsed)
		{
			failed = true;
		}
		else
		{
			String parsed_body = parsed;
			assert(parsed_body.compare_to(body) == 0);
		}
		assert(!failed);
		assert(consumed == frame.len);

		client.handle_message(body);
		assert(client.notifications.len() == 1);
		assert(client.notifications[0].method.compare_to("textDocument/publishDiagnostics") == 0);
		client.clear_notifications();

		client.handle_message("{\xFF}");
		assert(client.notifications.len() == 0);
		assert(client.responses.len() == 0);
		assert(client.pending.len() == 0);
		client.destroy();
	};
}

fn void test_lsp_client_ignores_non_string_methods()
{
	@pool()
	{
		FakeTransport fake_ctx;
		fake::fake_init(&fake_ctx, tmem);
		LspClient client;
		client.init(tmem, "c", "file:///root");
		client.transport = fake::fake_transport(&fake_ctx);
		client.pending.push({ .id = 1, .method = "textDocument/hover".copy(tmem) });
		String[] messages = {
			"{\"method\":42}",
			"{\"method\":null}",
			"{\"method\":[]}",
			"{\"method\":{}}",
			"{\"id\":7,\"method\":42,\"params\":{}}",
			"{\"id\":7,\"method\":[],\"params\":[]}"
		};
		foreach (String message : messages)
		{
			client.handle_message(message);
			assert(client.pending.len() == 1, "non-string method changed pending state: %s", message);
			assert(client.responses.len() == 0);
			assert(client.notifications.len() == 0);
			assert(fake_ctx.written.len() == 0);
		}
		client.destroy();
		fake::fake_free(&fake_ctx);
	};
}

fn void test_lsp_client_handles_unknown_result_shapes()
{
	@pool()
	{
		LspClient client;
		client.init(tmem, "c", "file:///root");
		client.pending.push({ .id = 1, .method = "textDocument/hover".copy(tmem) });
		client.handle_message("{\"id\":1,\"result\":[]}");
		assert(client.pending.len() == 0);
		assert(client.responses.len() == 1);
		assert(!client.responses[0].is_error);

		client.pending.push({ .id = 2, .method = "textDocument/hover".copy(tmem) });
		client.handle_message("{\"id\":2}");
		assert(client.pending.len() == 0);
		assert(client.responses.len() == 2);
		assert(!client.responses[1].is_error);

		client.pending.push({ .id = 3, .method = "textDocument/completion".copy(tmem) });
		client.handle_message("{\"id\":3,\"result\":null}");
		assert(client.pending.len() == 0);
		assert(client.responses.len() == 3);
		assert(!client.responses[2].is_error);

		client.pending.push({ .id = 4, .method = "textDocument/hover".copy(tmem) });
		client.handle_message("{\"id\":4,\"error\":null}");
		assert(client.pending.len() == 0);
		assert(client.responses.len() == 4);
		assert(client.responses[3].is_error);
		assert(client.last_error.contains("textDocument/hover"));
		client.destroy();
	};
}

fn void test_lsp_client_handles_malformed_error_shapes()
{
	@pool()
	{
		LspClient client;
		client.init(tmem, "c", "file:///root");

		client.pending.push({ .id = 1, .method = "textDocument/hover".copy(tmem) });
		client.handle_message("{\"id\":1,\"error\":\"boom\"}");
		assert(client.pending.len() == 0);
		assert(client.responses.len() == 1);
		assert(client.responses[0].is_error);
		assert(client.responses[0].id == 1);
		assert(client.last_error.contains("textDocument/hover"));

		client.pending.push({ .id = 2, .method = "textDocument/completion".copy(tmem) });
		client.handle_message("{\"id\":2,\"error\":42}");
		assert(client.pending.len() == 0);
		assert(client.responses.len() == 2);
		assert(client.responses[1].is_error);
		assert(client.last_error.contains("textDocument/completion"));

		client.pending.push({ .id = 3, .method = "textDocument/definition".copy(tmem) });
		client.handle_message("{\"id\":3,\"error\":{\"code\":\"bad\",\"message\":false}}");
		assert(client.pending.len() == 0);
		assert(client.responses.len() == 3);
		assert(client.responses[2].is_error);
		assert(client.last_error.contains("textDocument/definition"));

		client.pending.push({ .id = 4, .method = "initialize".copy(tmem) });
		client.handle_message("{\"id\":4,\"error\":[]}");
		assert(client.pending.len() == 0);
		assert(client.responses.len() == 3);
		assert(client.status == LspStatus.ERROR);
		assert(client.init_failures == 1);
		assert(client.last_error.contains("initialize"));
		client.destroy();
	};
}

fn void test_lsp_client_handles_malformed_capabilities()
{
	@pool()
	{
		LspClient client;
		client.init(tmem, "c", "file:///root");

		client.pending.push({ .id = 1, .method = "initialize".copy(tmem) });
		client.handle_message("{\"id\":1,\"result\":{\"capabilities\":\"bad\"}}");
		assert(client.pending.len() == 0);
		assert(client.handshake_done);
		assert(!client.caps.hover && !client.caps.definition && !client.caps.completion);
		assert(client.caps.trigger_characters.len() == 0);
		assert(client.caps.semantic_token_types.len() == 0);

		client.pending.push({ .id = 2, .method = "initialize".copy(tmem) });
		client.handle_message("{\"id\":2,\"result\":[]}");
		assert(client.pending.len() == 0);
		assert(client.handshake_done);
		assert(!client.caps.hover && !client.caps.definition && !client.caps.completion);

		client.pending.push({ .id = 3, .method = "initialize".copy(tmem) });
		client.handle_message(
			"{\"id\":3,\"result\":{\"capabilities\":{\"completionProvider\":42,\"renameProvider\":\"bad\",\"semanticTokensProvider\":[]}}}"
		);
		assert(client.pending.len() == 0);
		assert(client.handshake_done);
		assert(client.caps.trigger_characters.len() == 0);
		assert(client.caps.semantic_token_types.len() == 0);

		client.pending.push({ .id = 4, .method = "initialize".copy(tmem) });
		client.handle_message(
			"{\"id\":4,\"result\":{\"capabilities\":{\"completionProvider\":{\"triggerCharacters\":42},\"semanticTokensProvider\":{\"legend\":42}}}}"
		);
		assert(client.pending.len() == 0);
		assert(client.handshake_done);
		assert(client.caps.trigger_characters.len() == 0);
		assert(client.caps.semantic_token_types.len() == 0);
		client.destroy();
	};
}

fn void test_lsp_client_handles_malformed_server_requests()
{
	@pool()
	{
		FakeTransport fake_ctx;
		fake::fake_init(&fake_ctx, tmem);
		LspClient client;
		client.init(tmem, "c", "file:///root");
		client.transport = fake::fake_transport(&fake_ctx);

		client.handle_message("{\"id\":1,\"method\":\"workspace/configuration\",\"params\":42}");
		assert(fake_ctx.written.len() == 1);
		assert(fake_ctx.written[0].contains("\"id\":1"));
		assert(fake_ctx.written[0].contains("\"result\":[]"));

		client.handle_message("{\"id\":2,\"method\":\"workspace/configuration\",\"params\":[]}");
		assert(fake_ctx.written.len() == 2);
		assert(fake_ctx.written[1].contains("\"result\":[]"));

		client.handle_message("{\"id\":3,\"method\":\"workspace/configuration\",\"params\":{\"items\":{}}}");
		assert(fake_ctx.written.len() == 3);
		assert(fake_ctx.written[2].contains("\"result\":[]"));

		client.handle_message("{\"id\":4,\"method\":\"workspace/configuration\",\"params\":{\"items\":[{},{}]}}");
		assert(fake_ctx.written.len() == 4);
		assert(fake_ctx.written[3].contains("\"result\":[{},{}]"));

		client.handle_message("{\"id\":2147483648,\"method\":\"client/registerCapability\",\"params\":{}}");
		assert(fake_ctx.written.len() == 5);
		assert(fake_ctx.written[4].contains("\"id\":2147483648"));
		assert(fake_ctx.written[4].contains("\"result\":null"));
		client.destroy();
		fake::fake_free(&fake_ctx);
	};
}

fn void test_lsp_client_rejects_malformed_response_ids()
{
	@pool()
	{
		LspClient client;
		client.init(tmem, "c", "file:///root");
		client.pending.push({ .id = 1, .method = "textDocument/hover".copy(tmem) });
		String[] messages = {
			"{\"id\":\"1\",\"result\":{}}",
			"{\"id\":1.5,\"result\":{}}",
			"{\"id\":true,\"result\":{}}",
			"{\"id\":null,\"result\":{}}",
			"{\"id\":[],\"result\":{}}",
			"{\"id\":2147483648,\"result\":{}}",
			"{\"id\":-2147483649,\"result\":{}}",
			"{\"id\":999,\"result\":{}}"
		};
		foreach (String message : messages)
		{
			client.handle_message(message);
			assert(client.pending.len() == 1, "malformed response id changed pending state: %s", message);
			assert(client.responses.len() == 0);
			assert(client.notifications.len() == 0);
		}
		client.pending.push({ .id = -2147483648, .method = "textDocument/definition".copy(tmem) });
		client.handle_message("{\"id\":2147483648,\"result\":{}}");
		assert(client.pending.len() == 2);
		assert(client.responses.len() == 0);
		client.destroy();
	};
}

fn void test_lsp_diagnostics_ignore_malformed_payloads()
{
	test_support::reset_lsp();
	defer test_support::reset_lsp();
	@pool()
	{
		Lsp lsp;
		lsp.init(tmem, null);

		Object*? array_params = json::parse(tmem, "[]");
		if (catch err = array_params)
		{
			test_support::fail("test setup: could not parse malformed diagnostics parameters");
			return;
		}
		Object* first = array_params;
		lsp.handle_notification("textDocument/publishDiagnostics", first);
		first.free();
		assert(lsp.diag_files.len() == 0);

		Object*? range_params = json::parse(
			tmem,
			"{\"uri\":\"file:///a.c\",\"diagnostics\":[{\"range\":42,\"message\":\"x\"}]}"
		);
		if (catch err = range_params)
		{
			test_support::fail("test setup: could not parse malformed diagnostic range");
			return;
		}
		Object* second = range_params;
		lsp.handle_notification("textDocument/publishDiagnostics", second);
		second.free();
		assert(lsp.diag_files.len() == 1);
		assert(lsp.diag_files[0].diags.len() == 1);
		assert(lsp.diag_files[0].diags[0].message.compare_to("x") == 0);
		assert(lsp.diag_files[0].diags[0].start_line == 0);
		assert(lsp.diag_files[0].diags[0].end_line == 0);

		Object*? edge_params = json::parse(
			tmem,
			"{\"uri\":\"file:///a.c\",\"diagnostics\":[{\"range\":{\"start\":42,\"end\":\"bad\"},\"message\":\"y\"}]}"
		);
		if (catch err = edge_params)
		{
			test_support::fail("test setup: could not parse malformed diagnostic endpoints");
			return;
		}
		Object* third = edge_params;
		lsp.handle_notification("textDocument/publishDiagnostics", third);
		third.free();
		assert(lsp.diag_files.len() == 1);
		assert(lsp.diag_files[0].diags.len() == 1);
		assert(lsp.diag_files[0].diags[0].message.compare_to("y") == 0);
		assert(lsp.diag_files[0].diags[0].start_line == 0);
		assert(lsp.diag_files[0].diags[0].end_line == 0);

		Object*? uri_params = json::parse(tmem, "{\"uri\":42,\"diagnostics\":[]}");
		if (catch err = uri_params)
		{
			test_support::fail("test setup: could not parse invalid diagnostic uri");
			return;
		}
		Object* fourth = uri_params;
		lsp.handle_notification("textDocument/publishDiagnostics", fourth);
		fourth.free();
		assert(lsp.diag_files.len() == 1);
		lsp.destroy();
	};
}