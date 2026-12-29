module yun::console;

const int PUMP_BUDGET = 64 * 1024;

struct ConsoleEnvVar
{
	String key;
	String value;
}

enum ConsoleNotify : int
{
	NEVER,
	FAILURE,
	ALWAYS,
}

struct ConsoleSettings
{
	int max_lines;
	int max_output_kb;
	int history_size;
	float panel_height;
	bool auto_scroll;
	bool autocomplete;
	int wheel_lines;
	bool ansi_colors;
	bool show_headers;
	bool clear_on_run;
	bool kill_on_close;
	ConsoleNotify notify;
	bool persist_history;
	bool restore_sessions;
	bool pty;
	String shell;
}

const ConsoleSettings DEFAULT_SETTINGS = {
	.max_lines = DEFAULT_MAX_LINES,
	.max_output_kb = (int)(DEFAULT_MAX_BYTES / 1024),
	.history_size = DEFAULT_HISTORY,
	.panel_height = DEFAULT_HEIGHT,
	.auto_scroll = true,
	.autocomplete = true,
	.wheel_lines = 3,
	.ansi_colors = true,
	.show_headers = true,
	.clear_on_run = false,
	.kill_on_close = false,
	.notify = ConsoleNotify.FAILURE,
	.persist_history = true,
	.restore_sessions = true,
	.pty = PTY_SUPPORTED,
	.shell = "",
};

ConsoleSettings g_console_settings = DEFAULT_SETTINGS;

fn void reset_settings()
{
	g_console_settings = DEFAULT_SETTINGS;
}

fn void set_settings(ConsoleSettings settings)
{
	if (settings.max_lines < 100) settings.max_lines = 100;
	if (settings.max_lines > 100000) settings.max_lines = 100000;
	if (settings.max_output_kb < 16) settings.max_output_kb = 16;
	if (settings.max_output_kb > 1024 * 1024) settings.max_output_kb = 1024 * 1024;
	if (settings.history_size < 1) settings.history_size = 1;
	if (settings.history_size > 10000) settings.history_size = 10000;
	if (settings.panel_height < MIN_HEIGHT) settings.panel_height = MIN_HEIGHT;
	if (settings.panel_height > 2000.0f) settings.panel_height = 2000.0f;
	if (settings.wheel_lines < 1) settings.wheel_lines = 1;
	if (settings.wheel_lines > 20) settings.wheel_lines = 20;
	settings.shell = settings.shell.trim(" \t\r\n");
	if (!PTY_SUPPORTED) settings.pty = false;
	g_console_settings = settings;
}

fn ConsoleSettings settings()
{
	return g_console_settings;
}

struct Console
{
	Allocator allocator;
	ConsoleBuffer buffer;
	ConsoleRunner runner;
	ConsoleInput input;
	ConsoleHistory history;
	ConsoleTerminal terminal;
	ConsolePty pty;
	bool pty_enabled;
	bool terminal_active;
	bool pty_failed;
	bool pty_ended;
	String root;
	String cwd;
	String title;
	String shell;
	String cwd_error;
}

fn void Console.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.buffer.init(allocator);
	self.runner.init(allocator);
	self.input.init(allocator);
	self.history.init(allocator);
	self.terminal.init(allocator);
	self.pty.init(allocator);
	self.pty_enabled = false;
	self.terminal_active = false;
	self.pty_failed = false;
	self.pty_ended = false;
	self.root = "";
	self.cwd = "";
	self.title = "";
	self.shell = "";
	self.cwd_error = "";
}

fn void Console.set_root(&self, String root)
{
	if (self.root.len > 0 && root.len > 0 && self.root.compare_to(root) == 0) return;
	self.runner.stop(&self.buffer);
	self.pty.stop();
	self.terminal_active = false;
	self.pty_failed = false;
	self.pty_ended = false;
	self.buffer.clear();
	self.history.clear();
	if (self.root.len > 0) self.root.free(self.allocator);
	self.root = root.len > 0 ? root.copy(self.allocator) : "";
	if (self.cwd.len > 0) self.cwd.free(self.allocator);
	self.cwd = self.root.len > 0 ? self.root.copy(self.allocator) : "";
	if (self.title.len > 0) self.title.free(self.allocator);
	self.title = "";
	self.clear_cwd_error();
}

fn void Console.clear_cwd_error(&self)
{
	if (self.cwd_error.len > 0) self.cwd_error.free(self.allocator);
	self.cwd_error = "";
}

fn void Console.set_cwd_error(&self, String message)
{
	if (self.cwd_error.len > 0) self.cwd_error.free(self.allocator);
	self.cwd_error = message.len > 0 ? message.copy(self.allocator) : "";
}

fn void Console.set_cwd_internal(&self, String path)
{
	if (self.cwd.len > 0 && self.cwd.compare_to(path) == 0) return;
	if (self.cwd.len > 0) self.cwd.free(self.allocator);
	self.cwd = path.len > 0 ? path.copy(self.allocator) : "";
}

fn void Console.restore_cwd(&self, String saved)
{
	String trimmed = saved.trim(" \t\r\n");
	if (trimmed.len > 0)
	{
		if (console_path_is_absolute(trimmed))
		{
			String? resolved = console_existing_cwd(tmem, trimmed);
			if (try value = resolved)
			{
				self.set_cwd_internal(value);
				return;
			}
		}
		else
		{
			String? resolved = console_resolve_cwd(tmem, self.root, self.root, trimmed);
			if (try value = resolved)
			{
				self.set_cwd_internal(value);
				return;
			}
		}
	}
	String fallback = self.root.len > 0 ? self.root : "";
	self.set_cwd_internal(fallback);
}

fn void Console.restore_title(&self, String saved)
{
	if (self.title.len > 0) self.title.free(self.allocator);
	self.title = saved.len > 0 ? saved.copy(self.allocator) : "";
}

fn void Console.apply_shell_cwd(&self, String path)
{
	String? resolved = console_existing_cwd(tmem, path);
	if (catch err = resolved) return;
	self.set_cwd_internal(resolved);
}

fn void Console.apply_shell_title(&self, String title)
{
	String trimmed = title.trim(" \t\r\n");
	if (self.title.len > 0 && self.title.compare_to(trimmed) == 0) return;
	if (self.title.len > 0) self.title.free(self.allocator);
	self.title = trimmed.len > 0 ? trimmed.copy(self.allocator) : "";
}

fn bool Console.change_cwd(&self, String input)
{
	String? resolved = console_resolve_cwd(tmem, self.root, self.cwd, input);
	if (catch err = resolved)
	{
		String shown = input.trim(" \t\r\n");
		self.set_cwd_error(shown.len > 0 ? string::format(tmem, "Not a directory: %s", shown) : "Path cannot be empty");
		return false;
	}
	String target = resolved;
	String shell  = self.shell.len > 0 ? self.shell : console_resolve_shell(tmem, g_console_settings.shell);
	if (console_shell_kind(shell) == ConsoleShellKind.CMD && !console_cmd_value_safe(target))
	{
		self.set_cwd_error("Path contains characters unsafe for cmd");
		return false;
	}
	self.set_cwd_internal(target);
	self.clear_cwd_error();
	if (self.pty.running && self.pty_enabled)
	{
		String command = console_cd_command(tmem, shell, target);
		if (command.len > 0) self.pty.write(command);
	}
	return true;
}

fn bool Console.should_use_terminal(&self)
{
	return self.pty_enabled && PTY_SUPPORTED && !self.pty_failed && !self.pty_ended;
}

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

fn void Console.clear(&self)
{
	self.buffer.clear();
	if (self.terminal_active)
	{
		self.terminal.clear_screen();
	}
}

fn void Console.destroy(&self)
{
	self.pty.stop();
	self.pty.destroy();
	self.terminal.destroy();
	self.runner.destroy(&self.buffer);
	self.buffer.destroy();
	self.input.destroy();
	self.history.destroy();
	if (self.root.len > 0) self.root.free(self.allocator);
	self.root = "";
	if (self.cwd.len > 0) self.cwd.free(self.allocator);
	self.cwd = "";
	if (self.title.len > 0) self.title.free(self.allocator);
	self.title = "";
	if (self.shell.len > 0) self.shell.free(self.allocator);
	self.shell = "";
	self.clear_cwd_error();
}