module yun::malformed_input @test;

import std::io::path;
import yun::canvas;
import yun::project;
import yun::test_support;
import yun::ui;
import yun::workspace;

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