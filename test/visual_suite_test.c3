module yun @test;

import std::collections::object;
import std::encoding::json;
import std::io::path;
import yun::skin;
import yun::test_support;

fn void test_visual_manifest_metadata()
{
	@pool()
	{
		assert(VISUAL_STATE_COUNT == 47);
		assert(VISUAL_STATE_NAMES.len == 47);
		assert(VISUAL_STATE_NAMES[0].compare_to("canvas") == 0);
		assert(VISUAL_STATE_NAMES[22].compare_to("wallpaper") == 0);
		assert(VISUAL_STATE_NAMES[23].compare_to("grid-dots") == 0);
		assert(VISUAL_STATE_NAMES[24].compare_to("grid-crosses") == 0);
		assert(VISUAL_STATE_NAMES[25].compare_to("grid-diamonds") == 0);
		assert(VISUAL_STATE_NAMES[26].compare_to("style-paper") == 0);
		assert(VISUAL_STATE_NAMES[27].compare_to("style-glass") == 0);
		assert(VISUAL_STATE_NAMES[28].compare_to("style-blueprint") == 0);
		assert(VISUAL_STATE_NAMES[29].compare_to("panel-paper") == 0);
		assert(VISUAL_STATE_NAMES[30].compare_to("panel-glass") == 0);
		assert(VISUAL_STATE_NAMES[31].compare_to("panel-blueprint") == 0);
		assert(VISUAL_STATE_NAMES[32].compare_to("style-clay") == 0);
		assert(VISUAL_STATE_NAMES[33].compare_to("style-terminal") == 0);
		assert(VISUAL_STATE_NAMES[34].compare_to("panel-clay") == 0);
		assert(VISUAL_STATE_NAMES[35].compare_to("panel-terminal") == 0);
		assert(VISUAL_STATE_NAMES[36].compare_to("style-paper-light") == 0);
		assert(VISUAL_STATE_NAMES[37].compare_to("style-glass-light") == 0);
		assert(VISUAL_STATE_NAMES[38].compare_to("style-blueprint-light") == 0);
		assert(VISUAL_STATE_NAMES[39].compare_to("style-clay-light") == 0);
		assert(VISUAL_STATE_NAMES[40].compare_to("style-terminal-light") == 0);
		assert(VISUAL_STATE_NAMES[41].compare_to("panel-paper-light") == 0);
		assert(VISUAL_STATE_NAMES[42].compare_to("folder-far") == 0);
		assert(VISUAL_STATE_NAMES[43].compare_to("focus-backdrop") == 0);
		assert(VISUAL_STATE_NAMES[44].compare_to("menu-image") == 0);
		assert(VISUAL_STATE_NAMES[45].compare_to("palette-image") == 0);
		assert(VISUAL_STATE_NAMES[46].compare_to("card-surfaces") == 0);
		assert(VISUAL_WINDOW_WIDTH == 1280);
		assert(VISUAL_WINDOW_HEIGHT == 720);
		String manifest = visual_manifest_json(tmem);
		String again    = visual_manifest_json(tmem);
		assert(manifest.compare_to(again) == 0);
		Object*? parsed = json::parse(tmem, manifest);
		if (catch err = parsed)
		{
			test_support::fail("visual manifest is not valid JSON");
			return;
		}
		String? suite = parsed.get_string("suite");
		if (catch err = suite)
		{
			test_support::fail("visual manifest is missing suite");
			return;
		}
		assert(suite.compare_to("yun-visual") == 0);
		int? version = parsed.get_int("version");
		if (catch err = version)
		{
			test_support::fail("visual manifest is missing version");
			return;
		}
		assert(version == 1);
		Object*? window_opt = parsed.get("window");
		if (catch err = window_opt)
		{
			test_support::fail("visual manifest is missing window");
			return;
		}
		int? width  = window_opt.get_int("width");
		int? height = window_opt.get_int("height");
		if (catch err = width)
		{
			test_support::fail("visual manifest is missing window width");
			return;
		}
		if (catch err = height)
		{
			test_support::fail("visual manifest is missing window height");
			return;
		}
		assert(width == 1280 && height == 720);
		Object*? states_opt = parsed.get("states");
		if (catch err = states_opt)
		{
			test_support::fail("visual manifest is missing states");
			return;
		}
		Object* states = states_opt;
		assert(states.is_array());
		assert(states.get_len() == (sz)VISUAL_STATE_COUNT);
		for (usz i = 0; i < VISUAL_STATE_NAMES.len; i++)
		{
			Object* state = states.get_at((sz)i);
			assert(state.is_map());
			int? index = state.get_int("index");
			if (catch err = index)
			{
				test_support::fail("visual manifest state missing index");
				return;
			}
			assert(index == (int)i);
			String? name     = state.get_string("name");
			String? image    = state.get_string("image");
			String? snapshot = state.get_string("snapshot");
			if (catch err = name)
			{
				test_support::fail("visual manifest state missing name");
				return;
			}
			if (catch err = image)
			{
				test_support::fail("visual manifest state missing image");
				return;
			}
			if (catch err = snapshot)
			{
				test_support::fail("visual manifest state missing snapshot");
				return;
			}
			assert(name.compare_to(VISUAL_STATE_NAMES[i]) == 0);
			assert(image.compare_to(string::format(tmem, "%s.png", VISUAL_STATE_NAMES[i])) == 0);
			assert(snapshot.compare_to(string::format(tmem, "snapshots/%s.json", VISUAL_STATE_NAMES[i])) == 0);
		}
	};
}

fn void test_visual_snapshot_json_escapes_and_fields()
{
	@pool()
	{
		VisualSnapshot snap = {
			.name = "state \"quoted\" \\ line\n",
			.index = 4,
			.ui_mode = "move",
			.topbar_position = "left",
			.theme = "yun_dark",
			.cards = 9,
			.folders = 1,
			.selected = 2,
			.focused = 1,
			.selected_name = "src/a.c3",
			.focused_name = "src/b.c3",
			.zoom = 1.25f,
			.settings_open = true,
			.connections_open = false,
			.source_control_open = false,
			.console_open = false,
			.problems_open = false,
			.search_open = false,
			.symbols_open = false,
			.palette_open = false,
			.browser_open = false,
			.image_picker_open = false,
			.vim_command_open = false,
			.notifications = 2,
			.skin_image_scope = "all",
			.skin_app_image = true,
			.skin_card_image = false,
			.skin_card_opacity = skin::SURFACE_IMAGE_OPACITY,
		};
		String json     = visual_snapshot_json(tmem, &snap);
		Object*? parsed = json::parse(tmem, json);
		if (catch err = parsed)
		{
			test_support::fail("visual snapshot is not valid JSON");
			return;
		}
		String? name = parsed.get_string("name");
		if (catch err = name)
		{
			test_support::fail("visual snapshot missing name");
			return;
		}
		assert(name.compare_to("state \"quoted\" \\ line\n") == 0);
		int? index    = parsed.get_int("index");
		int? cards    = parsed.get_int("cards");
		int? folders  = parsed.get_int("folders");
		int? selected = parsed.get_int("selected");
		int? focused  = parsed.get_int("focused");
		if (catch err = index)
		{
			test_support::fail("visual snapshot missing index");
			return;
		}
		if (catch err = cards)
		{
			test_support::fail("visual snapshot missing cards");
			return;
		}
		if (catch err = folders)
		{
			test_support::fail("visual snapshot missing folders");
			return;
		}
		if (catch err = selected)
		{
			test_support::fail("visual snapshot missing selected");
			return;
		}
		if (catch err = focused)
		{
			test_support::fail("visual snapshot missing focused");
			return;
		}
		assert(index == 4 && cards == 9 && folders == 1 && selected == 2 && focused == 1);
		Object*? overlays_opt = parsed.get("overlays");
		if (catch err = overlays_opt)
		{
			test_support::fail("visual snapshot missing overlays");
			return;
		}
		Object* overlays   = overlays_opt;
		bool? settings     = overlays.get_bool("settings");
		bool? connections  = overlays.get_bool("connections");
		int? notifications = overlays.get_int("notifications");
		if (catch err = settings)
		{
			test_support::fail("visual snapshot missing settings overlay");
			return;
		}
		if (catch err = connections)
		{
			test_support::fail("visual snapshot missing connections overlay");
			return;
		}
		if (catch err = notifications)
		{
			test_support::fail("visual snapshot missing notifications count");
			return;
		}
		assert(settings && !connections && notifications == 2);
		Object*? skin_opt = parsed.get("skin");
		if (catch err = skin_opt)
		{
			test_support::fail("visual snapshot missing skin");
			return;
		}
		Object* skin    = skin_opt;
		String? scope   = skin.get_string("image_scope");
		bool? app_image = skin.get_bool("app_image");
		if (catch err = scope)
		{
			test_support::fail("visual snapshot missing skin scope");
			return;
		}
		if (catch err = app_image)
		{
			test_support::fail("visual snapshot missing app image flag");
			return;
		}
		assert(scope.compare_to("all") == 0 && app_image);
	};
}

fn void test_visual_clear_output_removes_stale_artifacts()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "visual-suite-output");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir            = tmp.path;
		Path stale_png      = tmp.write_text(tmem, "canvas.png", "stale");
		Path stale_manifest = tmp.write_text(tmem, "manifest.json", "{}");
		Path stale_snapshot = tmp.write_text(tmem, "snapshots/canvas.json", "{}");
		Path stale_extra    = tmp.write_text(tmem, "extra.txt", "x");
		assert(visual_clear_output((String)dir));
		assert(path::is_dir(dir));
		assert(!path::exists(stale_png));
		assert(!path::exists(stale_manifest));
		assert(!path::exists(stale_snapshot));
		assert(!path::exists(stale_extra));
		assert(!path::exists(tmp.child(tmem, "snapshots")));
		assert(visual_clear_output((String)tmp.child(tmem, "missing-output")));
		Path file = tmp.write_text(tmem, "not-a-dir", "x");
		assert(!visual_clear_output((String)file));
	};
}

fn void test_visual_helpers()
{
	@pool()
	{
		assert(visual_string_count("$ printf\nYun terminal ready\n$ ", "$") == 2);
		assert(visual_string_count("no prompt", "$") == 0);
		assert(visual_string_count("abc", "") == 0);
		assert(visual_join_path(tmem, "out", "manifest.json").compare_to("out/manifest.json") == 0);
		assert(visual_join_path(tmem, "out/", "manifest.json").compare_to("out/manifest.json") == 0);
		assert(visual_shot_path(tmem, "out", "canvas").compare_to("out/canvas.png") == 0);
		assert(visual_join_path(tmem, ".yun/visual-out", "x").ends_with("/x"));
	};
}