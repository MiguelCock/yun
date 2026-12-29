module yun::console;

fn String console_profile_command(Allocator allocator, String cwd, ConsoleEnvVar[] env, String command)
{
	$if env::WIN32:
		return console_cmd_profile_command(allocator, cwd, env, command);
	$else
		DString out;
		out.init(allocator, command.len + 32);
		String quoted_cwd = shell_quote_posix(allocator, cwd);
		out.appendf("cd %s && ", quoted_cwd);
		quoted_cwd.free(allocator);
		for (usz i = 0; i < env.len; i++)
		{
			if (!console_cmd_env_key_safe(env[i].key))
			{
				out.free();
				return "";
			}
			String quoted_value = shell_quote_posix(allocator, env[i].value);
			out.appendf("export %s=%s && ", env[i].key, quoted_value);
			quoted_value.free(allocator);
		}
		out.append_string(command);
		String result = out.str_view().copy(allocator);
		out.free();
		return result;
	$endif
}

fn bool Console.run_display(&self, String display, String command)
{
	if (g_console_settings.clear_on_run) self.buffer.clear();
	if (self.root.len == 0)
	{
		self.buffer.append_command(display);
		self.buffer.append_stderr("No project open\n");
		self.buffer.flush();
		return false;
	}
	String cwd = self.cwd.len > 0 ? self.cwd : self.root;
	$if env::WIN32:
		if (!console_cmd_value_safe(cwd))
		{
			self.buffer.append_command(display);
			self.buffer.append_stderr("Working directory contains characters unsafe for cmd\n");
			self.buffer.flush();
			return false;
		}
	$endif
	return self.runner.start_display(&self.buffer, cwd, command, display);
}

fn bool Console.run(&self, String command)
{
	return self.run_display(command, command);
}

fn void Console.reset_runner_idle(&self)
{
	self.runner.status = ConsoleStatus.IDLE;
	self.runner.exit_code = 0;
	self.runner.kill_requested = false;
	self.runner.notify_pending = false;
	self.runner.notify_code = 0;
	self.runner.notify_status = ConsoleStatus.IDLE;
}

fn void Console.stop_runner(&self)
{
	if (self.runner.has_process)
	{
		self.runner.pump(&self.buffer, PUMP_BUDGET);
		if (self.runner.has_process) self.runner.stop(&self.buffer);
	}
	self.reset_runner_idle();
}

fn bool Console.start_terminal(&self, int cols, int rows)
{
	if (!self.should_use_terminal()) return false;
	if (self.pty.running)
	{
		self.terminal_active = true;
		return true;
	}
	if (self.root.len == 0)
	{
		self.pty_failed = true;
		self.terminal_active = false;
		return false;
	}
	cols = term_clamp_cols(cols);
	rows = term_clamp_rows(rows);
	self.stop_runner();
	String shell = console_resolve_shell(self.allocator, g_console_settings.shell);
	String cwd   = self.cwd.len > 0 ? self.cwd : self.root;
	self.terminal.hard_reset();
	self.buffer.clear();
	if (!self.pty.start_shell(cwd, shell, cols, rows))
	{
		shell.free(self.allocator);
		self.pty_failed = true;
		self.terminal_active = false;
		self.buffer.append_stderr(self.pty.error.len > 0 ? self.pty.error : "Could not start the terminal shell");
		self.buffer.append_stderr("\n");
		self.buffer.flush();
		return false;
	}
	if (self.shell.len > 0) self.shell.free(self.allocator);
	self.shell = shell;
	if (self.title.len > 0) self.title.free(self.allocator);
	self.title = "";
	self.terminal_active = true;
	self.terminal.resize(cols, rows);
	self.runner.status = ConsoleStatus.RUNNING;
	self.runner.exit_code = 0;
	self.runner.kill_requested = false;
	return true;
}

fn bool Console.submit(&self)
{
	String command = self.input.text_view().trim();
	if (command.len == 0) return false;
	if (self.runner.running()) return false;
	bool ok = self.run(command);
	self.history.add(command);
	self.input.clear();
	return ok;
}

fn void Console.apply_settings(&self, ConsoleSettings settings)
{
	bool next_pty = settings.pty && PTY_SUPPORTED;
	if (!self.pty_enabled && next_pty)
	{
		if (self.runner.has_process) self.stop_runner();
		self.pty_failed = false;
		self.pty_ended = false;
	}
	self.pty_enabled = next_pty;
	if (!self.pty_enabled)
	{
		bool had_terminal = self.terminal_active || self.pty.running;
		if (self.pty.running) self.pty.stop();
		self.terminal_active = false;
		self.pty_ended = false;
		if (had_terminal && !self.runner.has_process) self.reset_runner_idle();
	}
	self.buffer.set_limits(settings.max_lines, (usz)settings.max_output_kb * 1024);
	self.buffer.set_render_ansi(settings.ansi_colors);
	self.buffer.set_show_headers(settings.show_headers);
	self.history.set_max(settings.history_size);
}

fn bool console_should_notify(ConsoleNotify mode, ConsoleStatus status, int exit_code)
{
	if (mode == ConsoleNotify.NEVER) return false;
	bool failed = status == ConsoleStatus.FAILED || (status == ConsoleStatus.EXITED && exit_code != 0);
	if (mode == ConsoleNotify.FAILURE) return failed;
	return status == ConsoleStatus.EXITED || status == ConsoleStatus.FAILED || status == ConsoleStatus.KILLED;
}

fn bool Console.take_notify(&self, int* exit_code, ConsoleStatus* status)
{
	if (!self.runner.notify_pending) return false;
	self.runner.notify_pending = false;
	*exit_code = self.runner.notify_code;
	*status = self.runner.notify_status;
	return true;
}

fn void Console.sync_terminal_state(&self)
{
	if (self.terminal.cwd_changed)
	{
		self.terminal.cwd_changed = false;
		self.apply_shell_cwd(self.terminal.cwd);
	}
	if (self.terminal.title_changed)
	{
		self.terminal.title_changed = false;
		self.apply_shell_title(self.terminal.title);
	}
	if (self.terminal.has_response())
	{
		@pool()
		{
			String response = self.terminal.take_response(tmem);
			if (response.len > 0) self.pty.write(response);
		};
	}
	$if env::LINUX:
		@pool()
		{
			String proc_cwd = "";
			if (self.pty.child_cwd(tmem, &proc_cwd) && proc_cwd.len > 0)
			{
				if (self.cwd.len == 0 || self.cwd.compare_to(proc_cwd) != 0)
				{
					self.apply_shell_cwd(proc_cwd);
				}
			}
		};
	$endif
}

fn void Console.pump(&self)
{
	if (self.pty_enabled && self.pty.running)
	{
		self.pty.flush_pending();
		char[4096] buffer;
		int budget = PUMP_BUDGET;
		while (budget > 0)
		{
			usz want  = (usz)budget < buffer.len ? (usz)budget : buffer.len;
			usz count = self.pty.read(buffer[0:want]);
			if (count == 0) break;
			self.terminal.feed((String)buffer[0:count]);
			budget -= (int)count;
		}
		self.pty.flush_pending();
		self.sync_terminal_state();
		int exit_code = 0;
		if (self.pty.poll_exit(&exit_code))
		{
			self.runner.status = self.runner.kill_requested ? ConsoleStatus.KILLED : ConsoleStatus.EXITED;
			self.runner.exit_code = exit_code;
			self.runner.notify_pending = true;
			self.runner.notify_code = exit_code;
			self.runner.notify_status = self.runner.status;
			self.terminal_active = false;
			self.pty_ended = true;
			@pool()
			{
				String message = self.runner.status == ConsoleStatus.KILLED
					? "Shell stopped\n"
					: string::format(tmem, "Shell exited (%d)\n", (long)exit_code);
				self.buffer.append_stderr(message);
			};
			self.buffer.flush();
		}
		return;
	}
	self.runner.pump(&self.buffer, PUMP_BUDGET);
}

fn void Console.resize_terminal(&self, int cols, int rows)
{
	if (!self.pty_enabled) return;
	self.terminal.resize(cols, rows);
	if (self.pty.running) self.pty.resize(self.terminal.cols, self.terminal.rows);
}

fn bool Console.running(&self)
{
	return self.runner.running() || self.pty.running;
}

fn void Console.kill(&self)
{
	if (self.pty.running)
	{
		self.pty.stop();
		self.runner.status = ConsoleStatus.KILLED;
		self.runner.exit_code = -1;
		self.runner.kill_requested = true;
		self.runner.notify_pending = true;
		self.runner.notify_code = -1;
		self.runner.notify_status = ConsoleStatus.KILLED;
		self.terminal_active = false;
		return;
	}
	(void)self.runner.kill();
}