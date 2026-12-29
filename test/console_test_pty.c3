module yun::console @test;

import libc;
import std::core::dstring;
import std::io::path;
import std::os::env;
import std::os::posix;
import std::thread;
import yun::console_test_helpers;
import yun::test_support;

fn void test_pty_lifecycle()
{
	$if env::WIN32:
		test_support::skip("PTY lifecycle test is POSIX-only");
		return;
	$else
		@pool()
		{
			ConsolePty pty;
			pty.init(mem);
			assert(pty.start("", 80, 24));
			assert(pty.running);
			pty.write("printf 'pty-ok\\n'\n");
			char[4096] buffer;
			bool found = false;
			for (int attempt = 0; attempt < 40 && !found; attempt++)
			{
				thread::sleep_ms(25);
				usz count = pty.read(buffer[0:buffer.len]);
				if (count == 0) continue;
				String output = (String)buffer[0:count];
				if (output.contains("pty-ok")) found = true;
			}
			assert(found);
			pty.resize(100, 30);
			pty.stop();
			assert(!pty.running);
			pty.destroy();
		};
	$endif
}

fn void test_pty_write_retries_eagain()
{
	$if env::WIN32:
		test_support::skip("PTY EAGAIN write test uses a POSIX nonblocking pipe");
		return;
	$else
		@pool()
		{
			CInt[2] fds;
			assert(posix::pipe(&fds) == 0);
			int read_flags = test_support::fcntl_fd(fds[0], 3, 0);
			assert(read_flags >= 0);
			assert(test_support::fcntl_fd(fds[0], 4, read_flags | PTY_O_NONBLOCK) >= 0);
			int write_flags = test_support::fcntl_fd(fds[1], 3, 0);
			assert(write_flags >= 0);
			assert(test_support::fcntl_fd(fds[1], 4, write_flags | PTY_O_NONBLOCK) >= 0);

			char[4096] filler;
			for (int i = 0; i < (int)filler.len; i++) filler[i] = 'f';
			usz filled = 0;
			while (true)
			{
				sz count = libc::write(fds[1], &filler[0], filler.len);
				if (count > 0)
				{
					filled += (usz)count;
					continue;
				}
				assert(count < 0);
				assert(libc::errno() == libc::Errno.EAGAIN);
				break;
			}
			assert(filled > 0);

			ConsolePty pty;
			pty.init(mem);
			pty.running = true;
			pty.master = fds[1];

			usz payload_len = filled + 128;
			DString payload;
			payload.init(tmem, (sz)payload_len);
			for (usz i = 0; i < payload_len; i++)
			{
				payload.append_char((char)('a' + (int)(i % 26)));
			}
			String payload_text = payload.str_view();
			DString expected;
			expected.init(tmem, (sz)payload_len + 7);
			expected.append_string(payload_text);
			expected.append_string("tail");
			expected.append_string("mid");

			pty.write(payload_text);
			pty.write("tail");

			usz drained = 0;
			char[4096] buffer;
			while (drained < filled)
			{
				usz want = filled - drained;
				if (want > buffer.len) want = buffer.len;
				sz count = libc::read(fds[0], &buffer[0], want);
				assert(count > 0);
				drained += (usz)count;
			}

			DString received;
			received.init(tmem, 4096);
			pty.write("");
			pty.write("mid");
			for (int step = 0; step < 100 && received.len() < expected.len(); step++)
			{
				if (step > 0) pty.write("");
				while (true)
				{
					sz count = libc::read(fds[0], &buffer[0], buffer.len);
					if (count > 0)
					{
						received.append_bytes(buffer[0:(usz)count]);
						continue;
					}
					assert(count < 0);
					assert(libc::errno() == libc::Errno.EAGAIN);
					break;
				}
			}
			assert(received.str_view().compare_to(expected.str_view()) == 0);

			pty.running = false;
			pty.master = -1;
			pty.destroy();
			assert(libc::close(fds[0]) == 0);
			assert(libc::close(fds[1]) == 0);
		};
	$endif
}

fn void test_pty_shell_selection_and_cwd()
{
	$if env::WIN32:
		test_support::skip("PTY shell selection test is POSIX-only");
		return;
	$else
		@pool()
		{
			test_support::TempDir tmp = test_support::temp_dir(tmem, "console-pty-shell");
			defer test_support::temp_dir_cleanup(&tmp);
			Path sub  = tmp.make_dir(tmem, "sub");
			Path fake = tmp.write_text(tmem, "fake-shell", "#!/bin/sh\nprintf 'fake-shell:%s:%s\\n' \"$PWD\" \"$1\"\n");
			assert(test_support::chmod_path((String)fake, 0x1ED) == 0);
			ConsolePty pty;
			pty.init(mem);
			assert(pty.start_shell((String)sub, (String)fake, 80, 24));
			char[4096] output;
			int total  = 0;
			bool found = false;
			for (int attempt = 0; attempt < 80 && !found; attempt++)
			{
				thread::sleep_ms(10);
				if (total < (int)output.len)
				{
					usz want  = (usz)((int)output.len - total);
					usz count = pty.read(output[(usz)total:(usz)total + want]);
					total += (int)count;
				}
				String seen = (String)output[0:(usz)total];
				if (seen.contains("fake-shell:"))
				{
					assert(seen.contains((String)sub));
					assert(seen.contains(":-i"));
					found = true;
				}
			}
			assert(found);
			pty.stop();
			pty.destroy();

			Console console;
			console.init(mem);
			defer console.destroy();
			console.set_root((String)tmp.path);
			ConsoleSettings settings = console::settings();
			settings.pty = true;
			settings.shell = (String)fake;
			console::set_settings(settings);
			console.apply_settings(settings);
			assert(console.change_cwd("sub"));
			assert(console.cwd.compare_to((String)sub) == 0);
			assert(console.start_terminal(40, 4));
			assert(console.pty.running);
			bool started = false;
			for (int attempt = 0; attempt < 80 && !started; attempt++)
			{
				thread::sleep_ms(10);
				console.pump();
				@pool()
				{
					String text = console.terminal.copy_text(tmem);
					if (text.contains("fake-shell:")) started = true;
				};
			}
			assert(started);
			console.kill();
			assert(!console.pty.running);
			console::reset_settings();
		};
	$endif
}

fn void test_pty_child_cwd_linux()
{
	$if env::LINUX:
		@pool()
		{
			test_support::TempDir tmp = test_support::temp_dir(tmem, "console-pty-proc-cwd");
			defer test_support::temp_dir_cleanup(&tmp);
			Path sub = tmp.make_dir(tmem, "sub");
			ConsolePty pty;
			pty.init(mem);
			if (!pty.start_shell((String)sub, "/bin/sh", 80, 24))
			{
				test_support::fail("could not start /bin/sh PTY");
				return;
			}
			bool found = false;
			for (int attempt = 0; attempt < 80 && !found; attempt++)
			{
				thread::sleep_ms(10);
				String cwd = "";
				if (pty.child_cwd(tmem, &cwd) && cwd.compare_to((String)sub) == 0) found = true;
			}
			pty.stop();
			pty.destroy();
			assert(found);
		};
	$else
		test_support::skip("Linux /proc child cwd test is Linux-only");
		return;
	$endif
}

fn void test_console_pty_setting_toggle_runner_lifecycle()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "console-toggle");
		defer test_support::temp_dir_cleanup(&tmp);
		ConsoleSettings settings = console::settings();
		settings.pty = false;
		settings.shell = "";
		console::set_settings(settings);
		defer console::reset_settings();

		Console console;
		console.init(mem);
		defer console.destroy();
		console.set_root((String)tmp.path);
		console.apply_settings(settings);
		assert(console.run_display("long", console_test_helpers::test_command(true)));
		assert(console.runner.running());
		assert(console.runner.has_process);
		ConsoleSettings on = settings;
		on.pty = true;
		console.apply_settings(on);
		assert(!console.runner.running());
		assert(!console.runner.has_process);
		assert(console.runner.status == ConsoleStatus.IDLE);
		assert(console.runner.exit_code == 0);
		assert(!console.terminal_active);

		Console terminal;
		terminal.init(mem);
		defer terminal.destroy();
		terminal.set_root((String)tmp.path);
		terminal.apply_settings(on);
		terminal.pty.running = true;
		terminal.terminal_active = true;
		terminal.runner.status = ConsoleStatus.RUNNING;
		terminal.runner.exit_code = 7;
		ConsoleSettings off = on;
		off.pty = false;
		terminal.apply_settings(off);
		assert(!terminal.pty.running);
		assert(!terminal.terminal_active);
		assert(terminal.runner.status == ConsoleStatus.IDLE);
		assert(terminal.runner.exit_code == 0);
		assert(!terminal.runner.running());
	};
}

fn void test_console_pty_resize_clamps_shared_dims()
{
	ConsolePty pty;
	pty.init(mem);
	defer pty.destroy();
	pty.resize(10000, 5000);
	assert(pty.cols == TERM_MAX_COLS);
	assert(pty.rows == TERM_MAX_ROWS);

	Console console;
	console.init(mem);
	defer console.destroy();
	console.pty_enabled = true;
	console.terminal.resize(10, 10);
	console.pty.running = true;
	console.resize_terminal(1000, 500);
	assert(console.terminal.cols == TERM_MAX_COLS);
	assert(console.terminal.rows == TERM_MAX_ROWS);
	assert(console.pty.cols == TERM_MAX_COLS);
	assert(console.pty.rows == TERM_MAX_ROWS);
	console.pty.running = false;
}