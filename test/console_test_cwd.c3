module yun::console @test;

import std::core::dstring;
import std::io::path;
import std::os::env;
import yun::ui;
import yun::test_support;

fn void test_console_cwd_display_and_resolve()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "console-cwd");
		defer test_support::temp_dir_cleanup(&tmp);
		Path sub    = tmp.make_dir(tmem, "src");
		Path file   = tmp.write_text(tmem, "file.txt", "x");
		String root = (String)tmp.path;

		assert(console_display_cwd(tmem, root, root).compare_to(".") == 0);
		assert(console_display_cwd(tmem, string::format(tmem, "%s/", root), (String)sub).compare_to("src") == 0);
		assert(console_display_cwd(tmem, root, (String)sub).compare_to("src") == 0);
		assert(console_display_cwd(tmem, root, "/outside/path").compare_to("/outside/path") == 0);
		assert(console_display_cwd(tmem, root, "").compare_to(".") == 0);

		String? resolved = console_resolve_cwd(tmem, root, root, "src");
		if (catch err = resolved)
		{
			test_support::fail("relative cwd should resolve");
			return;
		}
		assert(((String)resolved).compare_to((String)sub) == 0);

		String? dot = console_resolve_cwd(tmem, root, (String)sub, ".");
		if (catch err = dot)
		{
			test_support::fail("dot cwd should resolve");
			return;
		}
		assert(((String)dot).compare_to(root) == 0);

		String? absolute = console_resolve_cwd(tmem, root, root, (String)sub);
		if (catch err = absolute)
		{
			test_support::fail("absolute cwd should resolve");
			return;
		}
		assert(((String)absolute).compare_to((String)sub) == 0);

		bool failed     = false;
		String? missing = console_resolve_cwd(tmem, root, root, "missing-dir");
		if (catch err = missing) failed = true;
		assert(failed);
		failed = false;
		String? not_dir = console_resolve_cwd(tmem, root, root, "file.txt");
		if (catch err = not_dir) failed = true;
		assert(failed);
		failed = false;
		String? blank = console_resolve_cwd(tmem, root, root, "   ");
		if (catch err = blank) failed = true;
		assert(failed);
	};
}

fn void test_console_change_cwd_and_path_edit()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "console-path-edit");
		defer test_support::temp_dir_cleanup(&tmp);
		Path sub    = tmp.make_dir(tmem, "src");
		String root = (String)tmp.path;

		Console console;
		console.init(mem);
		defer console.destroy();
		console.set_root(root);
		assert(console.cwd.compare_to(root) == 0);

		ConsolePanel panel;
		panel.init();
		panel.start_path_edit(&console);
		assert(panel.path_editing);
		assert(panel.path_view().compare_to(".") == 0);
		panel.path_home();
		panel.path_delete();
		panel.path_insert_string("src");
		assert(panel.path_view().compare_to("src") == 0);
		panel.clear_path_edit();
		panel.start_path_edit(&console);
		panel.path_home();
		panel.path_delete();
		panel.path_insert_string("src");
		assert(panel.commit_path(&console));
		assert(!panel.path_editing);
		assert(console.cwd.compare_to((String)sub) == 0);
		assert(console.cwd_error.len == 0);

		panel.start_path_edit(&console);
		panel.path_home();
		panel.path_delete();
		panel.path_delete();
		panel.path_delete();
		panel.path_insert_string("missing");
		assert(!panel.commit_path(&console));
		assert(panel.path_editing);
		assert(console.cwd.compare_to((String)sub) == 0);
		assert(console.cwd_error.contains("Not a directory"));
		panel.clear_path_edit();
		console.clear_cwd_error();
		assert(console.cwd_error.len == 0);

		panel.path_buf[0] = 's';
		panel.path_buf[1] = 'r';
		panel.path_buf[2] = 'c';
		panel.path_len = 3;
		panel.path_cursor = 2;
		panel.path_backspace();
		assert(panel.path_view().compare_to("sc") == 0);
		panel.path_cursor = 1;
		panel.path_insert_codepoint('x');
		assert(panel.path_view().compare_to("sxc") == 0);
		panel.path_move_left();
		panel.path_delete();
		assert(panel.path_view().compare_to("sc") == 0);
	};
}

fn void test_console_shell_detection_cd_and_profile_workdir()
{
	assert(console_shell_basename("/usr/bin/zsh").compare_to("zsh") == 0);
	assert(console_shell_basename("C:\\Windows\\System32\\cmd.exe").compare_to("cmd.exe") == 0);
	assert(console_shell_kind("bash") == ConsoleShellKind.POSIX);
	assert(console_shell_kind("/usr/bin/fish") == ConsoleShellKind.POSIX);
	assert(console_shell_kind("pwsh") == ConsoleShellKind.POWERSHELL);
	assert(console_shell_kind("/opt/powershell") == ConsoleShellKind.POWERSHELL);
	assert(console_shell_kind("cmd.exe") == ConsoleShellKind.CMD);
	assert(console_shell_supported_name("/bin/bash"));
	assert(console_shell_supported_name("zsh"));
	assert(!console_shell_supported_name("/bin/echo"));
	assert(!console_shell_supported_name(""));

	String quoted = console_cd_command_for_kind(tmem, ConsoleShellKind.POSIX, "/tmp/a b'c");
	assert(quoted.compare_to("cd '/tmp/a b'\\''c'\r") == 0);
	String powershell = console_cd_command_for_kind(tmem, ConsoleShellKind.POWERSHELL, "C:\\a b'c");
	assert(powershell.compare_to("Set-Location -LiteralPath 'C:\\a b''c'\r") == 0);
	String cmd = console_cd_command_for_kind(tmem, ConsoleShellKind.CMD, "C:\\a b");
	assert(cmd.compare_to("cd /D \"C:\\a b\"\r") == 0);

	assert(console_profile_workdir(tmem, "/proj", "/proj/src", ".").compare_to("/proj/src") == 0);
	assert(console_profile_workdir(tmem, "/proj", "/proj/src", "").compare_to("/proj/src") == 0);
	assert(console_profile_workdir(tmem, "/proj", "/proj/src", "sub").compare_to("/proj/sub") == 0);
	assert(console_profile_workdir(tmem, "/proj", "/proj/src", "/tmp/out").compare_to("/tmp/out") == 0);

	ConsoleEnvVar[1] env = { { .key = "MODE", .value = "debug" } };
	String ps_command    = console_profile_command_for_shell(tmem, "pwsh", "C:\\proj", env[0:1], "c3c build");
	assert(ps_command.compare_to("Set-Location -LiteralPath 'C:\\proj'; $env:MODE = 'debug'; c3c build") == 0);
	String cmd_command = console_profile_command_for_shell(tmem, "cmd.exe", "C:\\proj", env[0:1], "c3c build");
	assert(cmd_command.compare_to("cd /D \"C:\\proj\" && set \"MODE=debug\" && c3c build") == 0);
	String sh_command = console_profile_command_for_shell(tmem, "/bin/sh", "/proj/src", env[0:1], "c3c build");
	assert(sh_command.compare_to("cd '/proj/src' && export MODE='debug' && c3c build") == 0);

	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "console-shell");
		defer test_support::temp_dir_cleanup(&tmp);
		Path fake = tmp.write_text(tmem, "fake-shell", "#!/bin/sh\nexit 0\n");
		$if !env::WIN32:
			assert(test_support::chmod_path((String)fake, 0x1ED) == 0);
		$endif
		String chosen = console_resolve_shell(tmem, (String)fake);
		assert(chosen.compare_to((String)fake) == 0);
		String auto = console_resolve_shell(tmem, "");
		assert(auto.len > 0);
		String fallback = console_resolve_shell(tmem, "definitely-not-a-real-shell-xyz");
		assert(fallback.compare_to(auto) == 0);
	};

	Console no_project;
	no_project.init(mem);
	defer no_project.destroy();
	ConsoleSettings settings = console::settings();
	settings.pty = true;
	settings.shell = "";
	no_project.apply_settings(settings);
	assert(!no_project.start_terminal(80, 24));
	assert(no_project.pty_failed);
	assert(!no_project.should_use_terminal());
}

fn void test_console_change_cwd_rejects_cmd_metacharacters()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "console-cmd-cwd");
		defer test_support::temp_dir_cleanup(&tmp);
		Path bad_dir = tmp.make_dir(tmem, "bad&dir");
		(void)bad_dir;
		Console console;
		console.init(mem);
		defer console.destroy();
		console.set_root((String)tmp.path);
		console.shell = "cmd.exe".copy(mem);
		assert(!console.change_cwd("bad&dir"));
		assert(console.cwd.compare_to((String)tmp.path) == 0);
		assert(console.cwd_error.contains("unsafe"));
	};
}

fn void test_console_path_edit_selection_and_utf8_truncation()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "console-path-select");
		defer test_support::temp_dir_cleanup(&tmp);
		Path sub = tmp.make_dir(tmem, "src");
		Console console;
		console.init(mem);
		defer console.destroy();
		console.set_root((String)tmp.path);
		ConsolePanel panel;
		panel.init();
		panel.start_path_edit(&console);
		assert(panel.path_editing && panel.path_select_all);
		assert(panel.path_view().compare_to(".") == 0);
		panel.path_insert_string("missing-dir");
		assert(!panel.path_select_all);
		assert(panel.path_view().compare_to("missing-dir") == 0);

		panel.start_path_edit(&console);
		panel.path_insert_string("src");
		assert(panel.path_view().compare_to("src") == 0);
		assert(panel.commit_path(&console));
		assert(console.cwd.compare_to((String)sub) == 0);

		panel.start_path_edit(&console);
		panel.path_backspace();
		assert(panel.path_view().len == 0);
		assert(!panel.path_select_all);

		panel.start_path_edit(&console);
		panel.path_move_left();
		assert(!panel.path_select_all);
		assert(panel.path_cursor == 0);

		DString long_name;
		long_name.init(tmem, 700);
		for (int i = 0; i < 200; i++) long_name.append_string("中");
		String long_cwd = console_path_join(tmem, (String)tmp.path, long_name.str_view());
		console.set_cwd_internal(long_cwd);
		panel.start_path_edit(&console);
		assert(panel.path_editing && panel.path_select_all);
		assert(panel.path_len <= PATH_EDIT_MAX);
		assert(panel.path_len % 3 == 0);
		assert(panel.path_len == 510);
		assert(ui::utf8_count(panel.path_view()) == 170);
		panel.path_insert_codepoint('a');
		assert(panel.path_view().compare_to("a") == 0);
	};
}