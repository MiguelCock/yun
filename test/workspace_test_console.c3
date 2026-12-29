module yun::workspace @test;

import std::io::path;
import yun::canvas;
import yun::console;
import yun::project;
import yun::test_support;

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