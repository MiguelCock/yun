module yun::workspace @test;

import std::io::path;
import std::math::geometry;
import yun::canvas;
import yun::card;
import yun::editor;
import yun::console;
import yun::project;
import yun::test_support;
import yun::ui;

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
fn void test_workspace_console_roundtrip()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::reset_console();
		defer test_support::reset_console();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "workspace-console");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;

		Project p;
		test_support::init_project(&p, tmem, dir);

		canvas::Canvas canvas = { };

		console::ConsoleManager manager;
		manager.init(mem);
		defer manager.destroy();
		manager.reset((String)dir);
		manager.visible = true;
		manager.height = 300.0f;
		Path sub = tmp.make_dir(tmem, "sub");
		assert(manager.active_console().change_cwd("sub"));
		assert(manager.active_console().cwd.compare_to((String)sub) == 0);
		manager.active_console().apply_shell_title("Build shell");
		manager.active_console().history.add("c3c build");
		manager.add_session_named("Build");
		manager.active_console().apply_shell_title("Test shell");
		manager.active_console().history.add("c3c test");
		manager.active = 1;

		assert(save(&p, &canvas, &manager));
		String saved_json = (String)test_support::read_file(tmem, tmp.child(tmem, ".yun/workspace.json"));
		assert(saved_json.contains("\"cwd\": \"sub\""));
		assert(saved_json.contains("\"cwd\": \".\""));
		assert(!saved_json.contains((String)dir));

		manager.reset((String)dir);
		assert(load(&p, &canvas, &manager));
		assert(manager.visible);
		assert(manager.height == 300.0f);
		assert(manager.sessions.len() == 2);
		assert(manager.active == 1);
		assert(manager.sessions[0].title.compare_to("Console 1") == 0);
		assert(manager.sessions[1].title.compare_to("Build") == 0);
		assert(manager.sessions[0].console.cwd.compare_to((String)sub) == 0);
		assert(manager.sessions[0].console.title.compare_to("Build shell") == 0);
		assert(manager.sessions[1].console.cwd.compare_to((String)dir) == 0);
		assert(manager.sessions[1].console.title.compare_to("Test shell") == 0);
		assert(manager.sessions[0].console.history.entries.len() == 1);
		assert(manager.sessions[0].console.history.entries[0].compare_to("c3c build") == 0);
		assert(manager.sessions[1].console.history.entries.len() == 1);
		assert(manager.sessions[1].console.history.entries[0].compare_to("c3c test") == 0);

		test_support::TempDir moved = test_support::temp_dir(tmem, "workspace-console-moved");
		defer test_support::temp_dir_cleanup(&moved);
		Path moved_sub = moved.make_dir(tmem, "sub");
		(void)moved.write_text(tmem, ".yun/workspace.json", saved_json);
		Project moved_project;
		test_support::init_project(&moved_project, tmem, moved.path);
		canvas::Canvas moved_canvas = { };
		console::ConsoleManager moved_manager;
		moved_manager.init(mem);
		defer moved_manager.destroy();
		moved_manager.reset((String)moved.path);
		assert(load(&moved_project, &moved_canvas, &moved_manager));
		assert(moved_manager.sessions.len() == 2);
		assert(moved_manager.sessions[0].console.cwd.compare_to((String)moved_sub) == 0);
		assert(moved_manager.sessions[1].console.cwd.compare_to((String)moved.path) == 0);
	};
}

fn void test_workspace_console_outside_cwd_stays_absolute()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::reset_console();
		defer test_support::reset_console();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "workspace-console-outside");
		defer test_support::temp_dir_cleanup(&tmp);
		test_support::TempDir outside = test_support::temp_dir(tmem, "workspace-console-outside-dir");
		defer test_support::temp_dir_cleanup(&outside);
		Path dir = tmp.path;
		Project p;
		test_support::init_project(&p, tmem, dir);
		canvas::Canvas canvas = { };
		console::ConsoleManager manager;
		manager.init(mem);
		defer manager.destroy();
		manager.reset((String)dir);
		assert(manager.active_console().change_cwd((String)outside.path));
		assert(save(&p, &canvas, &manager));
		String saved_json = (String)test_support::read_file(tmem, tmp.child(tmem, ".yun/workspace.json"));
		assert(saved_json.contains((String)outside.path));
		manager.reset((String)dir);
		assert(load(&p, &canvas, &manager));
		assert(manager.active_console().cwd.compare_to((String)outside.path) == 0);
	};
}
fn void test_console_persistence_toggles()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::reset_console();
		defer test_support::reset_console();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "workspace-console-toggles");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;

		Project p;
		test_support::init_project(&p, tmem, dir);
		canvas::Canvas canvas = { };

		console::ConsoleManager manager;
		manager.init(mem);
		defer manager.destroy();
		manager.reset((String)dir);
		manager.visible = true;
		manager.height = 300.0f;
		manager.add_session_named("Build");
		manager.active_console().history.add("c3c test");

		console::ConsoleSettings settings = console::settings();
		settings.restore_sessions = false;
		console::set_settings(settings);
		assert(save(&p, &canvas, &manager));
		manager.reset((String)dir);
		assert(load(&p, &canvas, &manager));
		assert(manager.sessions.len() == 1);
		assert(manager.visible);
		assert(manager.height == 300.0f);
		assert(manager.sessions[0].console.history.entries.len() == 0);

		settings.restore_sessions = true;
		settings.persist_history = false;
		console::set_settings(settings);
		manager.add_session_named("Build");
		manager.active_console().history.add("c3c test");
		assert(save(&p, &canvas, &manager));
		manager.reset((String)dir);
		assert(load(&p, &canvas, &manager));
		assert(manager.sessions.len() == 2);
		assert(manager.sessions[1].title.compare_to("Build") == 0);
		assert(manager.sessions[0].console.history.entries.len() == 0);
		assert(manager.sessions[1].console.history.entries.len() == 0);
	};
}
fn void test_workspace_v4_folder_body_migration()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "workspace-v4");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir    = tmp.path;
		String json = "{\"version\":\"4\",\"camera\":{\"target_x\":0.0,\"target_y\":0.0,\"zoom\":1.0},\"cards\":[],\"folders\":[{\"path\":\"sub\",\"collapsed\":true,\"x\":100.0,\"y\":200.0,\"w\":300.0,\"h\":150.0}]}";
		(void)tmp.write_text(tmem, ".yun/workspace.json", json);
		Path sub = tmp.child(tmem, "sub");

		Project p;
		test_support::init_project(&p, tmem, dir);
		int folder = p.add_folder((String)sub, project::ROOT_FOLDER);
		(void)folder;
		canvas::Canvas canvas = { };
		canvas.init();
		assert(load(&p, &canvas));
		assert(migrated());
		int index = p.folder_by_path((String)sub);
		assert(index >= 0);
		assert(p.folders[index].collapsed);
		assert(p.folders[index].body.x == 100.0f && p.folders[index].body.y == 200.0f);
		assert(p.folders[index].body.width == ui::pxf(project::CLUSTER_COLLAPSED_WIDTH));
		assert(p.folders[index].body.height == ui::pxf(project::CLUSTER_COLLAPSED_BODY));
	};
}
fn void test_workspace_rejects_invalid_camera_and_card_geometry()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "workspace-invalid-geometry");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir       = tmp.path;
		Path card_path = tmp.write_text(tmem, "a.c3", "x");
		String json    = "{\"version\":\"5\",\"camera\":{\"target_x\":0.0,\"target_y\":0.0,\"zoom\":-1.0},\"cards\":[{\"path\":\"a.c3\",\"x\":0.0,\"y\":0.0,\"w\":-10.0,\"h\":100.0}],\"folders\":[]}";
		(void)tmp.write_text(tmem, ".yun/workspace.json", json);

		Project p;
		test_support::init_project(&p, tmem, dir);
		int card = p.add_card((String)card_path, { 0.0f, 0.0f });
		assert(card >= 0);
		canvas::Canvas canvas = { };
		canvas.init();
		assert(load(&p, &canvas));
		assert(canvas.camera.zoom == 1.0f);
		assert(canvas.target.zoom == 1.0f);
		assert(!p.cards[card].restored);
	};
}
fn void test_workspace_restore_duplicate_path_first_and_grid_invalidation()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "workspace-dup-grid");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir    = tmp.path;
		Path sub    = tmp.make_dir(tmem, "src");
		Path file   = tmp.write_text(tmem, "src/a.c3", "x");
		String json = "{\"version\":\"5\",\"camera\":{\"target_x\":0.0,\"target_y\":0.0,\"zoom\":1.0},\"cards\":[{\"path\":\"src/a.c3\",\"x\":300.0,\"y\":200.0,\"w\":120.0,\"h\":80.0,\"open\":true,\"preview\":false},{\"path\":\"src/missing.c3\",\"x\":1.0,\"y\":2.0,\"w\":10.0,\"h\":10.0}],\"folders\":[{\"path\":\"src\",\"collapsed\":false,\"x\":10.0,\"y\":20.0,\"w\":200.0,\"h\":150.0}]}";
		(void)tmp.write_text(tmem, ".yun/workspace.json", json);

		Project p;
		test_support::init_project(&p, tmem, dir);
		int folder = p.add_folder((String)sub, project::ROOT_FOLDER);
		int first  = p.append_card((String)file, { 0.0f, 0.0f });
		int second = p.append_card((String)file, { 0.0f, 0.0f });
		p.cards[first].rect = { .x = 0.0f, .y = 0.0f, .width = 120.0f, .height = 80.0f };
		p.cards[second].rect = { .x = 500.0f, .y = 0.0f, .width = 120.0f, .height = 80.0f };
		assert(p.hit_test({ 10.0f, 10.0f }) == first);
		assert(p.hit_test({ 510.0f, 10.0f }) == second);
		p.folders[folder].bounds = { .x = 0.0f, .y = 0.0f, .width = 10.0f, .height = 10.0f };
		p.folders[folder].bounds_valid = true;

		canvas::Canvas canvas = { };
		assert(load(&p, &canvas));
		assert(migrated());
		assert(p.cards[first].color == card::ColorTag.NONE);
		assert(p.folders[folder].color == card::ColorTag.NONE);
		assert(p.cards[first].rect.x == 300.0f && p.cards[first].rect.y == 200.0f);
		assert(p.cards[first].rect.width == 120.0f && p.cards[first].rect.height == 80.0f);
		assert(p.cards[first].open);
		assert(p.cards[first].restored);
		assert(p.cards[second].rect.x == 500.0f && p.cards[second].rect.y == 0.0f);
		assert(!p.cards[second].restored);
		assert(!p.folders[folder].collapsed);
		assert(p.folders[folder].body.x == 10.0f && p.folders[folder].body.y == 20.0f);
		assert(p.folders[folder].body.width == 200.0f && p.folders[folder].body.height == 150.0f);
		assert(!p.folders[folder].bounds_valid);
		assert(p.hit_test({ 310.0f, 210.0f }) == first);
		assert(p.hit_test({ 10.0f, 10.0f }) == -1);
		assert(p.hit_test({ 510.0f, 10.0f }) == second);
		Rect bounds = p.cluster_bounds(folder);
		assert(bounds.x <= 300.0f && bounds.y <= 200.0f);
		assert(bounds.x + bounds.width >= 420.0f && bounds.y + bounds.height >= 280.0f);
	};
}

fn void test_workspace_restore_many_cards_roundtrip()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "workspace-many");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;

		Project p;
		test_support::init_project(&p, tmem, dir);
		int count = 300;
		for (int i = 0; i < count; i++)
		{
			String name = string::format(tmem, "f%d.c3", i);
			Path full   = tmp.child(tmem, name);
			p.cards.push(
				{
					.path = (Path)((String)full).copy(tmem),
					.name = name.copy(tmem),
					.rect = {
						.x = (float)i * 3.0f,
						.y = (float)(i % 17) * 7.0f,
						.width = 120.0f,
						.height = 80.0f,
					},
					.folder = project::ROOT_FOLDER,
				}
			);
		}
		canvas::Canvas canvas = { };
		assert(save(&p, &canvas));
		for (int i = 0; i < count; i++)
		{
			p.cards[i].rect = { .x = -1.0f, .y = -1.0f, .width = 1.0f, .height = 1.0f };
			p.cards[i].open = false;
		}
		assert(load(&p, &canvas));
		for (int i = 0; i < count; i++)
		{
			assert(p.cards[i].restored);
			assert(p.cards[i].rect.x == (float)i * 3.0f);
			assert(p.cards[i].rect.y == (float)(i % 17) * 7.0f);
			assert(p.cards[i].rect.width == 120.0f && p.cards[i].rect.height == 80.0f);
		}
	};
}
fn void test_workspace_console_legacy_without_cwd_title()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::reset_console();
		defer test_support::reset_console();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "workspace-console-legacy");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir    = tmp.path;
		String json = "{\"version\":\"5\",\"camera\":{\"target_x\":0.0,\"target_y\":0.0,\"zoom\":1.0},\"cards\":[],\"folders\":[],\"console\":{\"visible\":true,\"height\":240.0,\"active\":0,\"sessions\":[{\"title\":\"Legacy\",\"history\":[\"echo hi\"]}]}}";
		(void)tmp.write_text(tmem, ".yun/workspace.json", json);
		Project p;
		test_support::init_project(&p, tmem, dir);
		canvas::Canvas canvas = { };
		console::ConsoleManager manager;
		manager.init(mem);
		defer manager.destroy();
		manager.reset((String)dir);
		assert(load(&p, &canvas, &manager));
		assert(manager.visible);
		assert(manager.sessions.len() == 1);
		assert(manager.sessions[0].title.compare_to("Legacy") == 0);
		assert(manager.sessions[0].console.cwd.compare_to((String)dir) == 0);
		assert(manager.sessions[0].console.title.len == 0);
		assert(manager.sessions[0].console.history.entries.len() == 1);
		assert(manager.sessions[0].console.history.entries[0].compare_to("echo hi") == 0);
	};
}
fn void test_workspace_console_legacy_absolute_cwd()
{
	$if env::WIN32:
		test_support::skip("legacy absolute cwd JSON fixture uses POSIX paths");
		return;
	$endif
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::reset_console();
		defer test_support::reset_console();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "workspace-console-legacy-abs");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		Path sub = tmp.make_dir(tmem, "sub");
		String json = string::format(
			tmem,
			"{\"version\":\"5\",\"camera\":{\"target_x\":0.0,\"target_y\":0.0,\"zoom\":1.0},\"cards\":[],\"folders\":[],\"console\":{\"visible\":true,\"height\":240.0,\"active\":0,\"sessions\":[{\"title\":\"LegacyAbs\",\"cwd\":\"%s\",\"history\":[]}]}}",
			(String)sub
		);
		(void)tmp.write_text(tmem, ".yun/workspace.json", json);
		Project p;
		test_support::init_project(&p, tmem, dir);
		canvas::Canvas canvas = { };
		console::ConsoleManager manager;
		manager.init(mem);
		defer manager.destroy();
		manager.reset((String)dir);
		assert(load(&p, &canvas, &manager));
		assert(manager.sessions.len() == 1);
		assert(manager.sessions[0].console.cwd.compare_to((String)sub) == 0);
	};
}
fn void test_workspace_v6_color_and_explorer_roundtrip()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "workspace-v6-color-explorer");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir    = tmp.path;
		Path sub    = tmp.make_dir(tmem, "src");
		Path nested = tmp.make_dir(tmem, "src/nested");
		Path file   = tmp.write_text(tmem, "src/a.c3", "module a;\n\nfn void f()\n{\n\tint x = 1;\n}\n");
		Path rootf  = tmp.write_text(tmem, "main.c3", "x");

		Project p;
		test_support::init_project(&p, tmem, dir);
		int folder = p.add_folder((String)sub, project::ROOT_FOLDER);
		int inner  = p.add_folder((String)nested, folder);
		int card   = p.append_card((String)file, { 0.0f, 0.0f });
		int rootc  = p.append_card((String)rootf, { 0.0f, 0.0f });
		p.cards[card].folder = folder;
		p.cards[rootc].folder = project::ROOT_FOLDER;
		p.cards[card].color = card::ColorTag.BLUE;
		p.folders[folder].color = card::ColorTag.GREEN;
		p.folders[inner].color = card::ColorTag.PINK;
		p.set_explorer_collapsed((String)sub, true);
		p.set_explorer_collapsed((String)nested, true);
		editor::ensure_buffer(&p.cards[card], p.allocator);
		editor::fold_sync_card(&p.cards[card], p.allocator);
		assert(editor::fold_fold_all(&p.cards[card], p.allocator));
		assert(p.cards[card].folds.folded.len() > 0);

		canvas::Canvas canvas = { };
		assert(save(&p, &canvas));
		String saved_json = (String)test_support::read_file(tmem, tmp.child(tmem, ".yun/workspace.json"));
		assert(saved_json.contains("\"version\": \"6\""));
		assert(saved_json.contains("\"color\": \"blue\""));
		assert(saved_json.contains("\"color\": \"green\""));
		assert(saved_json.contains("\"color\": \"pink\""));
		assert(saved_json.contains("\"explorer\""));
		assert(saved_json.contains("\"folds\""));
		assert(saved_json.contains("\"src\""));
		assert(saved_json.contains("\"src/nested\""));
		assert(!saved_json.contains((String)dir));

		p.cards[card].color = card::ColorTag.NONE;
		p.folders[folder].color = card::ColorTag.NONE;
		p.folders[inner].color = card::ColorTag.NONE;
		p.clear_explorer_collapsed();
		editor::destroy_folds(&p.cards[card], p.allocator);
		assert(load(&p, &canvas));
		assert(!migrated());
		assert(p.cards[card].color == card::ColorTag.BLUE);
		assert(p.folders[folder].color == card::ColorTag.GREEN);
		assert(p.folders[inner].color == card::ColorTag.PINK);
		assert(p.explorer_folder_collapsed((String)sub));
		assert(p.explorer_folder_collapsed((String)nested));
		assert(p.cards[card].folds != null);
		editor::fold_sync_card(&p.cards[card], p.allocator);
		assert(p.cards[card].folds.folded.len() > 0);
		assert(p.cards[card].folds.is_folded_range(3, 5));
	};
}

fn void test_workspace_v6_invalid_color_and_legacy_explorer_defaults()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "workspace-v6-invalid-color");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir    = tmp.path;
		Path sub    = tmp.make_dir(tmem, "sub");
		Path file   = tmp.write_text(tmem, "a.c3", "x");
		String json = "{\"version\":\"6\",\"camera\":{\"target_x\":0.0,\"target_y\":0.0,\"zoom\":1.0},\"cards\":[{\"path\":\"a.c3\",\"x\":0.0,\"y\":0.0,\"w\":240.0,\"h\":160.0,\"color\":\"chartreuse\"}],\"folders\":[{\"path\":\"sub\",\"collapsed\":false,\"x\":0.0,\"y\":0.0,\"w\":300.0,\"h\":200.0,\"color\":\"\"}],\"explorer\":{\"collapsed\":[\"sub\",\"\",\"../outside\"]}}";
		(void)tmp.write_text(tmem, ".yun/workspace.json", json);

		Project p;
		test_support::init_project(&p, tmem, dir);
		int folder            = p.add_folder((String)sub, project::ROOT_FOLDER);
		int card              = p.append_card((String)file, { 0.0f, 0.0f });
		canvas::Canvas canvas = { };
		assert(load(&p, &canvas));
		assert(!migrated());
		assert(p.cards[card].color == card::ColorTag.NONE);
		assert(p.folders[folder].color == card::ColorTag.NONE);
		assert(p.explorer_folder_collapsed((String)sub));
		assert(p.explorer_collapsed.len() == 2);

		String legacy = "{\"version\":\"5\",\"camera\":{\"target_x\":0.0,\"target_y\":0.0,\"zoom\":1.0},\"cards\":[],\"folders\":[]}";
		(void)tmp.write_text(tmem, ".yun/workspace.json", legacy);
		assert(load(&p, &canvas));
		assert(migrated());
		assert(p.explorer_collapsed.len() == 0);
	};
}