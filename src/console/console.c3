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