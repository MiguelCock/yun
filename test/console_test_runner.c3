module yun::console @test;

import std::io::file;
import std::io::path;
import std::os::env;
import std::thread;
import yun::console_test_helpers;
import yun::test_support;

fn void test_shell_quoting()
{
	assert(shell_quote_posix(tmem, "/work/proj").compare_to("'/work/proj'") == 0);
	assert(shell_quote_posix(tmem, "a b").compare_to("'a b'") == 0);
	assert(shell_quote_posix(tmem, "it's").compare_to("'it'\\''s'") == 0);
	assert(console_posix_command(tmem, "/work/proj", "echo hi").compare_to("cd '/work/proj' && echo hi") == 0);
	assert(console_windows_command(tmem, "C:\\proj", "echo hi")
		.compare_to("chcp 65001 >nul & cd /D \"C:\\proj\" && echo hi") == 0);
	assert(console_windows_command(tmem, "C:\\proj\\ni\xC3\xB1o", "echo hi")
		.compare_to("chcp 65001 >nul & cd /D \"C:\\proj\\ni\xC3\xB1o\" && echo hi") == 0);
	assert(console_windows_command(tmem, "C:\\bad&whoami", "echo hi").len == 0);
}

fn void test_console_cmd_quoting_validation()
{
	assert(console_cmd_value_safe("C:\\Users\\dev\\proj"));
	assert(console_cmd_value_safe("C:\\Program Files (x86)\\proj"));
	assert(console_cmd_value_safe("C:\\proj\\ni\xC3\xB1o"));
	assert(!console_cmd_value_safe("C:\\bad\"&whoami"));
	assert(!console_cmd_value_safe("C:\\bad%PATH%"));
	assert(!console_cmd_value_safe("C:\\bad!PATH!"));
	assert(!console_cmd_value_safe("C:\\bad^name"));
	assert(!console_cmd_value_safe("C:\\bad&whoami"));
	assert(!console_cmd_value_safe("C:\\bad\x01path"));
	assert(!console_cmd_value_safe("C:\\bad\x7Fpath"));
	assert(!console_cmd_value_safe("C:\\bad|whoami"));
	assert(!console_cmd_value_safe("C:\\bad<in"));
	assert(!console_cmd_value_safe("C:\\bad>out"));
	assert(!console_cmd_value_safe("C:\\bad\nnewline"));
	assert(!console_cmd_env_key_safe("BAD KEY"));
	assert(!console_cmd_env_key_safe("1MODE"));
	assert(console_cmd_env_key_safe("MODE_1"));
	assert(console_cd_command_for_kind(tmem, ConsoleShellKind.CMD, "C:\\bad&whoami").len == 0);
	assert(console_cd_command_for_kind(tmem, ConsoleShellKind.CMD, "C:\\bad%PATH%").len == 0);
	assert(console_cd_command_for_kind(tmem, ConsoleShellKind.CMD, "C:\\bad\"quoted").len == 0);
	assert(console_cd_command(tmem, "/bin/sh", "a&b").compare_to("cd 'a&b'\r") == 0);
	assert(console_cd_command(tmem, "pwsh", "C:\\a&b").compare_to("Set-Location -LiteralPath 'C:\\a&b'\r") == 0);

	ConsoleEnvVar[] bad_env = { { .key = "MODE", .value = "x&whoami" } };
	assert(console_cmd_profile_command(tmem, "C:\\proj", bad_env, "echo hi").len == 0);
	ConsoleEnvVar[] bad_key = { { .key = "BAD KEY", .value = "x" } };
	assert(console_cmd_profile_command(tmem, "C:\\proj", bad_key, "echo hi").len == 0);
	assert(console_cmd_profile_command(tmem, "C:\\bad\"x", bad_env[0:0], "echo hi").len == 0);
	assert(console_cmd_profile_command(tmem, "C:\\proj", bad_env[0:0], "echo hi")
		.compare_to("cd /D \"C:\\proj\" && echo hi") == 0);
	ConsoleEnvVar[] good_env = { { .key = "MODE", .value = "debug" } };
	assert(console_cmd_profile_command(tmem, "C:\\proj", good_env, "c3c build")
		.compare_to("cd /D \"C:\\proj\" && set \"MODE=debug\" && c3c build") == 0);
	assert(console_profile_command_for_shell(tmem, "cmd.exe", "C:\\bad%PATH%", good_env, "echo hi").len == 0);
	ConsoleEnvVar[] bad_key_env = { { .key = "BAD;KEY", .value = "x" } };
	assert(console_profile_command_for_shell(tmem, "/bin/sh", "/proj", bad_key_env, "echo hi").len == 0);
	assert(console_profile_command_for_shell(tmem, "pwsh", "C:\\proj", bad_key_env, "echo hi").len == 0);

	String win_cmd = console_windows_shell_command(tmem, "C:\\Windows\\System32\\cmd.exe");
	assert(win_cmd.compare_to("\"C:\\Windows\\System32\\cmd.exe\" /Q /K \"chcp 65001 >nul\"") == 0);
	String win_ps = console_windows_shell_command(tmem, "C:\\Program Files\\PowerShell\\7\\pwsh.exe");
	assert(win_ps.compare_to("\"C:\\Program Files\\PowerShell\\7\\pwsh.exe\" -NoLogo") == 0);
	String win_bash = console_windows_shell_command(tmem, "C:\\Program Files\\Git\\bin\\bash.exe");
	assert(win_bash.compare_to("\"C:\\Program Files\\Git\\bin\\bash.exe\" -i") == 0);
	String win_quoted = console_quote_windows_arg(tmem, "C:\\a\"b");
	assert(win_quoted.starts_with("\"") && win_quoted[^1] == '"' && win_quoted.contains("\\\""));

	$if env::WIN32:
		ConsoleBuffer buffer;
		buffer.init(mem);
		defer buffer.destroy();
		ConsoleRunner runner;
		runner.init(mem);
		defer runner.destroy(&buffer);
		assert(!runner.start_display(&buffer, "C:\\bad&whoami", "echo hi", "echo hi"));
		assert(runner.status == ConsoleStatus.FAILED);
		assert(runner.exit_code == -1);
		assert(!runner.running());
		assert(runner.error.contains("unsafe"));
		assert(buffer.line_count() >= 2);
	$endif
}

fn void test_console_profile_command()
{
	ConsoleEnvVar[1] env = { { .key = "MODE", .value = "debug" } };
	String posix         = console_profile_command(tmem, "src", env[0:1], "c3c build");
	assert(posix.compare_to("cd 'src' && export MODE='debug' && c3c build") == 0);
	String windows = console_profile_command(tmem, "src", env[0:1], "c3c build");
	// Same function on this platform; Windows formatting is compile-time.
	$if env::WIN32:
		assert(windows.compare_to("cd /D \"src\" && set \"MODE=debug\" && c3c build") == 0);
	$else
		assert(windows.compare_to(posix) == 0);
	$endif
}

fn void test_console_profile_run()
{
	Console console;
	console.init(mem);
	defer console.destroy();
	console.set_root(".");

	ConsoleEnvVar[] env = { };
	String wrapped      = console_profile_command(tmem, ".", env[0:0], "printf 'profile\\n'");
	assert(console.run_display("build", wrapped));
	for (int i = 0; i < 500 && console.running(); i++)
	{
		console.pump();
		(void)thread::sleep_ms(10);
	}
	console.pump();
	assert(!console.running());
	assert(console.buffer.line_count() >= 2);
	ConsoleLine* header = console.buffer.line_at(0);
	assert(header.text.compare_to("$ build") == 0);
	bool found = false;
	for (sz i = 0; i < console.buffer.line_count(); i++)
	{
		if (console.buffer.line_at(i).text.compare_to("profile") == 0) found = true;
	}
	assert(found);
}

fn void test_runner_stdout_stderr_exit()
{
	ConsoleBuffer buffer;
	buffer.init(mem);
	defer buffer.destroy();

	ConsoleRunner runner;
	runner.init(mem);
	defer runner.destroy(&buffer);

	String command = console_test_helpers::test_command(false);
	assert(runner.start(&buffer, ".", command));
	assert(console_test_helpers::wait_runner(&runner, &buffer, 500));
	assert(runner.status == ConsoleStatus.EXITED);
	assert(runner.exit_code == 3);
	assert(console_test_helpers::has_line(&buffer, "out"));
	assert(console_test_helpers::has_line(&buffer, "err"));
}

fn void test_runner_rejects_concurrent()
{
	ConsoleBuffer buffer;
	buffer.init(mem);
	defer buffer.destroy();

	ConsoleRunner runner;
	runner.init(mem);
	defer runner.destroy(&buffer);

	assert(runner.start(&buffer, ".", console_test_helpers::test_command(true)));
	(void)thread::sleep_ms(50);
	assert(runner.running());
	assert(!runner.start(&buffer, ".", "echo second"));
	assert(runner.kill());
	assert(console_test_helpers::wait_runner(&runner, &buffer, 500));
	assert(runner.status == ConsoleStatus.KILLED);
	assert(runner.exit_code != 0);
}

fn void test_runner_empty_output()
{
	ConsoleBuffer buffer;
	buffer.init(mem);
	defer buffer.destroy();

	ConsoleRunner runner;
	runner.init(mem);
	defer runner.destroy(&buffer);

	$if env::WIN32:
		String command = "ver >nul";
	$else
		String command = "true";
	$endif
	assert(runner.start(&buffer, ".", command));
	assert(console_test_helpers::wait_runner(&runner, &buffer, 500));
	assert(runner.status == ConsoleStatus.EXITED);
	assert(runner.exit_code == 0);
	assert(buffer.line_count() == 1);
	console_test_helpers::expect_line(&buffer, 0, ConsoleStream.COMMAND, string::format(tmem, "$ %s", command));
}

fn void test_runner_kills_process_tree()
{
	$if env::WIN32:
		test_support::skip("process-tree kill test requires POSIX process groups");
		return;
	$endif
	$if env::DARWIN:
		test_support::skip("process-tree kill test requires POSIX process groups");
		return;
	$endif
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "console-tree");
		defer test_support::temp_dir_cleanup(&dir);
		Path leaked = dir.child(tmem, "leaked.txt");

		ConsoleBuffer buffer;
		buffer.init(mem);
		defer buffer.destroy();

		ConsoleRunner runner;
		runner.init(mem);
		defer runner.destroy(&buffer);

		String command = string::format(tmem, "sh -c 'sleep 1; echo leaked > %s' & wait", (String)leaked);
		assert(runner.start(&buffer, (String)dir.path, command));
		(void)thread::sleep_ms(100);
		assert(runner.kill());
		assert(console_test_helpers::wait_runner(&runner, &buffer, 500));
		assert(runner.status == ConsoleStatus.KILLED);
		(void)thread::sleep_ms(1500);
		assert(!file::exists(leaked));
	};
}