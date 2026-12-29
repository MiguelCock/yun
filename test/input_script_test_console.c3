module yun @test;

import raylib6::rl;
import std::collections::list;
import std::io::path;
import std::os::env;
import std::thread;
import yun::config;
import yun::console;
import yun::input;
import yun::notify;
import yun::project;
import yun::test_support;

fn void test_input_script_console_asset_parses()
{
	@pool()
	{
		InputScriptParseResult parsed = input_script_load(tmem, "test/input/console.input");
		if (!parsed.ok)
		{
			test_support::fail(parsed.error);
			return;
		}
		defer parsed.script.destroy();
		bool saw_console     = false;
		bool saw_snapshot    = false;
		bool saw_focus_path  = false;
		bool saw_replacement = false;
		for (sz i = 0; i < parsed.script.commands.len(); i++)
		{
			InputScriptCommand cmd = parsed.script.commands[i];
			if (cmd.kind == InputScriptCommandKind.ASSERT_OVERLAY && cmd.name.compare_to(
				"console"
			) == 0) saw_console = true;
			if (cmd.kind == InputScriptCommandKind.SNAPSHOT) saw_snapshot = true;
			if (cmd.kind == InputScriptCommandKind.KEY_DOWN && cmd.key == rl::RLKeyboardKey.L
				&& cmd.mods == (input::INPUT_MOD_CTRL | input::INPUT_MOD_SHIFT))
			{
				saw_focus_path = true;
			}
			if (cmd.kind == InputScriptCommandKind.TYPE && cmd.text.compare_to("missing-dir") == 0)
			{
				saw_replacement = true;
			}
		}
		assert(saw_console && saw_snapshot && saw_focus_path && saw_replacement);
	};
}

fn void test_run_profile_fresh_pty_terminal()
{
	$if env::WIN32:
		test_support::skip("run_profile fresh PTY test uses a POSIX fake shell");
		return;
	$endif
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "run-profile-fresh-pty");
		defer test_support::temp_dir_cleanup(&tmp);
		Path fake = tmp.write_text(
			tmem,
			"fake-shell",
			"#!/bin/sh\nprintf 'shell-ready\\n'\nIFS= read -r line\nprintf 'PROFILE:%s\\n' \"$line\"\nsleep 5\n"
		);
		assert(test_support::chmod_path((String)fake, 0x1ED) == 0);
		console::ConsoleSettings settings = console::settings();
		settings.pty = true;
		settings.shell = (String)fake;
		console::set_settings(settings);
		defer console::reset_settings();

		Project project;
		test_support::init_project(&project, tmem, tmp.path);
		defer project.destroy();
		bool project_open = true;
		UiMode mode       = UiMode.MOVE;
		UiMode saved      = UiMode.MOVE;
		console::ConsoleManager manager;
		manager.init(mem);
		defer manager.destroy();
		manager.reset((String)tmp.path);
		manager.apply_settings(console::settings());
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		App app = {
			.project = &project,
			.console_manager = &manager,
			.notifier = &notifier,
			.project_open = &project_open,
			.ui_mode = &mode,
			.console_saved_mode = &saved,
		};
		console::Console* console = manager.active_console();
		assert(console != null);
		assert(console.should_use_terminal());
		assert(!console.pty.running);
		assert(!console.terminal_active);
		List{config::RunEnv} env;
		env.init(tmem);
		defer env.free();
		config::RunProfile profile = {
			.name = "fresh",
			.command = "printf 'ok\\n'",
			.cwd = ".",
			.env = env,
		};
		run_profile(&app, &profile);
		assert(mode == UiMode.CONSOLE);
		assert(manager.visible);
		assert(console.pty.running);
		assert(console.terminal_active);
		assert(!console.runner.has_process);
		assert(!console.runner.running());
		bool found = false;
		for (int attempt = 0; attempt < 150 && !found; attempt++)
		{
			manager.pump();
			@pool()
			{
				String text = console.terminal.copy_text(tmem);
				if (text.contains("PROFILE:cd ")) found = true;
			};
			if (!found) (void)thread::sleep_ms(10);
		}
		assert(found);
		assert(console.pty.running);
		assert(console.terminal_active);
		assert(!console.runner.has_process);
	};
}