module yun::workspace @test;

import std::io::path;
import yun::canvas;
import yun::project;
import yun::test_support;

fn void test_relative_path_roundtrip()
{
	@pool()
	{
		String root = "/root/proj";
		String abs  = "/root/proj/src/a.c3";
		String rel  = relative_path(tmem, root, abs);
		assert(rel.compare_to("src/a.c3") == 0);

		Path? back = absolute_path(tmem, root, rel);
		if (catch err = back)
		{
			test_support::fail("absolute_path failed for workspace relative path");
			return;
		}
		assert(((String)back).compare_to(abs) == 0);
	};
}

fn void test_relative_path_with_trailing_root_separator()
{
	@pool()
	{
		String root = "/root/proj/";
		String abs  = "/root/proj/src/a.c3";
		String rel  = relative_path(tmem, root, abs);
		assert(rel.compare_to("src/a.c3") == 0);
		assert(relative_path(tmem, root, "/root/proj").len == 0);
		assert(relative_path(tmem, root, "/root/proj/").len == 0);

		Path? back = absolute_path(tmem, root, rel);
		if (catch err = back)
		{
			test_support::fail("absolute_path failed with trailing root separator");
			return;
		}
		assert(((String)back).compare_to(abs) == 0);

		Path? root_only = absolute_path(tmem, root, "");
		if (catch err = root_only)
		{
			test_support::fail("absolute_path failed for empty relative path");
			return;
		}
		assert(((String)root_only).compare_to("/root/proj") == 0);

		String win_root = "C:\\proj\\";
		String win_rel  = relative_path(tmem, win_root, "C:\\proj\\src\\a.c3");
		assert(win_rel.compare_to("src\\a.c3") == 0);
		assert(relative_path(tmem, win_root, "C:\\proj\\").len == 0);
	};
}

fn void test_workspace_save_load_roundtrip()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "workspace-roundtrip");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		Path f   = tmp.write_text(tmem, "a.c3", "x");
		Path sub = tmp.make_dir(tmem, "sub");

		Project p;
		test_support::init_project(&p, tmem, dir);
		int card = p.append_card((String)f, { 0.0f, 0.0f });
		p.cards[card].rect = { .x = 10.0f, .y = 20.0f, .width = 240.0f, .height = 160.0f };
		p.cards[card].open = true;
		p.cards[card].preview = true;
		int folder = p.add_folder((String)sub, project::ROOT_FOLDER);
		p.folders[folder].collapsed = false;
		p.folders[folder].body = { .x = 100.0f, .y = 200.0f, .width = 300.0f, .height = 150.0f };
		p.folders[folder].bounds = { .x = 100.0f, .y = 200.0f, .width = 300.0f, .height = 150.0f };
		p.folders[folder].bounds_valid = true;

		canvas::Canvas canvas = { };
		canvas.camera.target = { 5.0f, -3.0f };
		canvas.camera.zoom = 2.0f;
		canvas.target = canvas.camera;

		assert(save(&p, &canvas));

		// scramble the in-memory state, then load it back
		p.cards[card].rect = { .x = 0.0f, .y = 0.0f, .width = 1.0f, .height = 1.0f };
		p.cards[card].open = false;
		p.cards[card].preview = false;
		p.folders[folder].collapsed = true;
		p.folders[folder].body = { .x = 0.0f, .y = 0.0f, .width = 1.0f, .height = 1.0f };
		canvas.camera.target = { 0.0f, 0.0f };
		canvas.camera.zoom = 1.0f;

		assert(load(&p, &canvas));
		assert(!migrated());
		assert(p.cards[card].rect.x == 10.0f && p.cards[card].rect.y == 20.0f);
		assert(p.cards[card].rect.width == 240.0f && p.cards[card].rect.height == 160.0f);
		assert(p.cards[card].open);
		assert(p.cards[card].preview);
		assert(!p.folders[folder].collapsed);
		assert(p.folders[folder].body.x == 100.0f && p.folders[folder].body.y == 200.0f);
		assert(p.folders[folder].body.width == 300.0f && p.folders[folder].body.height == 150.0f);
		assert(canvas.camera.zoom == 2.0f);
		assert(canvas.camera.target[0] == 5.0f && canvas.camera.target[1] == -3.0f);
	};
}

fn void test_workspace_save_load_roundtrip_with_trailing_root_separator()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "workspace-roundtrip-trailing-root");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir             = tmp.path;
		Path f               = tmp.write_text(tmem, "a.c3", "x");
		Path sub             = tmp.make_dir(tmem, "sub");
		String root_trailing = string::format(tmem, "%s/", (String)dir);

		Project p;
		test_support::init_project(&p, tmem, (Path)root_trailing);
		int card = p.append_card((String)f, { 0.0f, 0.0f });
		p.cards[card].rect = { .x = 10.0f, .y = 20.0f, .width = 240.0f, .height = 160.0f };
		int folder = p.add_folder((String)sub, project::ROOT_FOLDER);
		p.folders[folder].body = { .x = 100.0f, .y = 200.0f, .width = 300.0f, .height = 150.0f };
		p.folders[folder].bounds = { .x = 100.0f, .y = 200.0f, .width = 300.0f, .height = 150.0f };
		p.folders[folder].bounds_valid = true;

		canvas::Canvas canvas = { };
		assert(save(&p, &canvas));
		p.cards[card].rect = { .x = 0.0f, .y = 0.0f, .width = 1.0f, .height = 1.0f };
		p.folders[folder].body = { .x = 0.0f, .y = 0.0f, .width = 1.0f, .height = 1.0f };
		assert(load(&p, &canvas));
		assert(p.cards[card].rect.x == 10.0f && p.cards[card].rect.y == 20.0f);
		assert(p.cards[card].rect.width == 240.0f && p.cards[card].rect.height == 160.0f);
		assert(p.folders[folder].body.x == 100.0f && p.folders[folder].body.y == 200.0f);
		assert(p.folders[folder].body.width == 300.0f && p.folders[folder].body.height == 150.0f);
	};
}

fn void test_workspace_version_mismatch()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "workspace-version");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir    = tmp.path;
		String json = "{\"version\":\"999\",\"camera\":{\"target_x\":0.0,\"target_y\":0.0,\"zoom\":1.0},\"cards\":[],\"folders\":[]}";
		(void)tmp.write_text(tmem, ".yun/workspace.json", json);

		Project p;
		test_support::init_project(&p, tmem, dir);
		canvas::Canvas canvas = { };
		assert(!load(&p, &canvas));
	};
}

fn void test_workspace_drops_unknown_cards()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "workspace-drop");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		Path f   = tmp.write_text(tmem, "a.c3", "x");

		Project p;
		test_support::init_project(&p, tmem, dir);
		p.append_card((String)f, { 0.0f, 0.0f });

		canvas::Canvas canvas = { };
		assert(save(&p, &canvas));

		// drop all cards, then load: the saved entry has no match and is skipped
		p.reset();
		assert(load(&p, &canvas));
		assert(p.cards.len() == 0);
	};
}