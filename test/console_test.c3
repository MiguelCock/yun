module yun::console @test;

import std::io::file;
import std::io::path;
import std::os::env;
import std::thread;
import yun::console_test_helpers;
import yun::test_support;

fn void test_console_requires_root()
{
	Console console;
	console.init(mem);
	defer console.destroy();

	assert(!console.run("echo hi"));
	assert(console.buffer.line_count() == 2);
	console_test_helpers::expect_line(&console.buffer, 0, ConsoleStream.COMMAND, "$ echo hi");
	console_test_helpers::expect_line(&console.buffer, 1, ConsoleStream.STDERR, "No project open");
}

fn void test_console_settings_limits()
{
	ConsoleBuffer buffer;
	buffer.init(mem, 10, 1024 * 1024);
	defer buffer.destroy();
	buffer.append_stdout("1\n2\n3\n4\n5\n");
	buffer.set_limits(2, 1024 * 1024);
	assert(buffer.line_count() == 2);
	console_test_helpers::expect_line(&buffer, 0, ConsoleStream.STDOUT, "4");
	console_test_helpers::expect_line(&buffer, 1, ConsoleStream.STDOUT, "5");
	assert(buffer.truncated);

	ConsoleHistory history;
	history.init(mem, 5);
	defer history.destroy();
	history.add("a");
	history.add("b");
	history.add("c");
	history.set_max(2);
	assert(history.entries.len() == 2);
	assert(history.entries[0].compare_to("b") == 0);
	assert(history.entries[1].compare_to("c") == 0);
}

fn void test_console_manager_sessions()
{
	ConsoleManager manager;
	manager.init(mem);
	defer manager.destroy();

	assert(manager.sessions.len() == 1);
	assert(manager.active == 0);
	Console* first = manager.active_console();
	assert(first != null);
	first.buffer.append_stdout("one\n");

	int second = manager.add_session();
	assert(second == 1);
	Console* second_console = manager.active_console();
	assert(second_console != null);
	second_console.buffer.append_stdout("two\n");
	assert(first.buffer.line_count() == 1);
	assert(second_console.buffer.line_count() == 1);

	manager.select(0);
	assert(manager.active == 0);
	assert(manager.active_console() == first);
	assert(manager.active_console().buffer.line_count() == 1);

	manager.open();
	assert(manager.visible);
	assert(manager.active_panel().visible);
	manager.active_panel().height = 300.0f;
	manager.sync_height();
	assert(manager.height == 300.0f);

	assert(manager.close_session(0));
	assert(manager.sessions.len() == 1);
	assert(manager.active == 0);
	assert(manager.active_panel().height == 300.0f);
	manager.flush_pending();

	assert(manager.close_session(0));
	assert(manager.sessions.len() == 1);
	assert(!manager.visible);
	manager.flush_pending();
}

fn void test_console_manager_pump_flushes_pending()
{
	ConsoleManager manager;
	manager.init(mem);
	defer manager.destroy();

	(void)manager.add_session();
	assert(manager.sessions.len() == 2);
	assert(manager.close_session(0));
	assert(manager.sessions.len() == 1);
	assert(manager.pending_free.len() == 1);
	manager.pump();
	assert(manager.pending_free.len() == 0);
}

fn void test_console_manager_close_reaps_process()
{
	$if env::WIN32:
		test_support::skip("console close process test uses POSIX process teardown");
		return;
	$else
		@pool()
		{
			test_support::TempDir dir = test_support::temp_dir(tmem, "console-close");
			defer test_support::temp_dir_cleanup(&dir);
			Path marker = dir.child(tmem, "leaked.txt");

			ConsoleManager manager;
			manager.init(mem);
			defer manager.destroy();
			manager.set_root((String)dir.path);
			(void)manager.add_session();
			manager.select(0);
			Console* running = manager.active_console();
			assert(running != null);
			String quoted = shell_quote_posix(tmem, (String)marker);
			assert(running.run(string::format(tmem, "sleep 1; echo leaked > %s", quoted)));
			assert(running.running());
			assert(manager.close_session(0));
			assert(manager.pending_free.len() == 1);
			manager.pump();
			assert(manager.pending_free.len() == 0);
			(void)thread::sleep_ms(1500);
			assert(!file::exists(marker));
		};
	$endif
}

fn void test_console_manager_root()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "console-root");
		defer test_support::temp_dir_cleanup(&dir);
		Path project_path   = dir.child(tmem, "project");
		Path other_path     = dir.child(tmem, "other");
		String project_root = (String)project_path;
		String other_root   = (String)other_path;

		ConsoleManager manager;
		manager.init(mem);
		defer manager.destroy();

		manager.set_root(project_root);
		assert(manager.root.compare_to(project_root) == 0);
		assert(manager.active_console().root.compare_to(project_root) == 0);
		(void)manager.add_session();
		assert(manager.active_console().root.compare_to(project_root) == 0);

		manager.reset(other_root);
		assert(manager.sessions.len() == 1);
		assert(manager.root.compare_to(other_root) == 0);
		assert(manager.active_console().root.compare_to(other_root) == 0);
	};
}

fn void test_console_notify_policy()
{
	assert(!console_should_notify(ConsoleNotify.NEVER, ConsoleStatus.EXITED, 1));
	assert(!console_should_notify(ConsoleNotify.FAILURE, ConsoleStatus.EXITED, 0));
	assert(console_should_notify(ConsoleNotify.FAILURE, ConsoleStatus.EXITED, 1));
	assert(console_should_notify(ConsoleNotify.FAILURE, ConsoleStatus.FAILED, -1));
	assert(console_should_notify(ConsoleNotify.ALWAYS, ConsoleStatus.EXITED, 0));
	assert(console_should_notify(ConsoleNotify.ALWAYS, ConsoleStatus.KILLED, 1));
}

fn void test_console_kill_on_close()
{
	test_support::reset_console();
	defer test_support::reset_console();
	ConsoleManager manager;
	manager.init(mem);
	defer manager.destroy();

	ConsoleSettings settings = console::settings();
	settings.kill_on_close = true;
	console::set_settings(settings);

	manager.set_root(".");
	manager.open();
	Console* console = manager.active_console();
	$if env::WIN32:
		assert(console.run("ping -n 20 127.0.0.1 >nul"));
	$else
		assert(console.run("sleep 10"));
	$endif
	manager.close();
	assert(console.runner.status == ConsoleStatus.KILLING);
}