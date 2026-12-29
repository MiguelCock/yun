module yun::console;

import std::core::mem::alloc;
import std::os::env;

fn bool ConsolePty.start(&self, String root, int cols, int rows)
{
	String shell = console_resolve_shell(tmem, g_console_settings.shell);
	return self.start_shell(root, shell, cols, rows);
}

fn bool ConsolePty.start_shell(&self, String cwd, String shell, int cols, int rows)
{
	if (self.running) return true;
	self.close_win_handles();
	self.clear_pending_write();
	self.cols = cols > 0 ? term_clamp_cols(cols) : 80;
	self.rows = rows > 0 ? term_clamp_rows(rows) : 24;
	String shell_path = shell.len > 0 ? shell : console_resolve_shell(tmem, g_console_settings.shell);
	$if env::WIN32:
		@pool()
		{
			ConsoleWinSecurity security = { .length = 24, .descriptor = null, .inherit = 1 };
			void* input_read            = null;
			void* input_write           = null;
			void* output_read           = null;
			void* output_write          = null;
			if (!createPipe(&input_read, &input_write, &security, 0))
			{
				self.set_error("Could not create terminal pipes");
				return false;
			}
			if (!createPipe(&output_read, &output_write, &security, 0))
			{
				if (input_read) (void)closeHandle(input_read);
				if (input_write) (void)closeHandle(input_write);
				self.set_error("Could not create terminal pipes");
				return false;
			}
			ConsoleWinCoord size = { .x = (short)self.cols, .y = (short)self.rows };
			void* console        = null;
			if (createPseudoConsole(size, input_read, output_write, 0, &console) < 0)
			{
				(void)closeHandle(input_read);
				(void)closeHandle(input_write);
				(void)closeHandle(output_read);
				(void)closeHandle(output_write);
				self.set_error("Could not create a pseudoconsole");
				return false;
			}
			usz attr_size = 0;
			(void)initializeProcThreadAttributeList(null, 1, 0, &attr_size);
			if (attr_size == 0)
			{
				(void)closePseudoConsole(console);
				(void)closeHandle(input_read);
				(void)closeHandle(input_write);
				(void)closeHandle(output_read);
				(void)closeHandle(output_write);
				self.set_error("Could not bind the pseudoconsole");
				return false;
			}
			char[] attr_buffer     = alloc::new_array(tmem, char, (sz)attr_size);
			void* attrs            = &attr_buffer[0];
			bool attrs_initialized = initializeProcThreadAttributeList(attrs, 1, 0, &attr_size) != 0;
			if (!attrs_initialized || !updateProcThreadAttribute(
				attrs,
				0,
				0x00020016,
				&console,
				(usz)@sizeof(console),
				null,
				null
			))
			{
				if (attrs_initialized) (void)deleteProcThreadAttributeList(attrs);
				(void)closePseudoConsole(console);
				(void)closeHandle(input_read);
				(void)closeHandle(input_write);
				(void)closeHandle(output_read);
				(void)closeHandle(output_write);
				self.set_error("Could not bind the pseudoconsole");
				return false;
			}
			ConsoleWinStartupEx startup = { };
			startup.startup.cb = (uint)@sizeof(startup);
			startup.attribute_list = attrs;
			ConsoleWinProcess process;
			String command_text = console_windows_shell_command(tmem, shell_path);
			Char16[]? command   = command_text.to_temp_utf16();
			if (catch err = command)
			{
				(void)deleteProcThreadAttributeList(attrs);
				(void)closePseudoConsole(console);
				(void)closeHandle(input_read);
				(void)closeHandle(input_write);
				(void)closeHandle(output_read);
				(void)closeHandle(output_write);
				return false;
			}
			Char16[] cwd_value = { };
			if (cwd.len > 0)
			{
				Char16[]? converted = cwd.to_temp_utf16();
				if (catch err = converted)
				{
				}
				else
				{
					cwd_value = converted;
				}
			}
			Char16* cwd_ptr = cwd_value.len > 0 ? &cwd_value[0] : null;
			int created = createProcessW(
				null,
				&command[0],
				null,
				null,
				1,
				0x00080000 | 0x00000400,
				null,
				cwd_ptr,
				&startup,
				&process
			);
			(void)deleteProcThreadAttributeList(attrs);
			if (!created)
			{
				(void)closePseudoConsole(console);
				(void)closeHandle(input_read);
				(void)closeHandle(input_write);
				(void)closeHandle(output_read);
				(void)closeHandle(output_write);
				self.set_error("Could not start the terminal shell");
				return false;
			}
			self.win_hpc = console;
			self.win_input = input_write;
			self.win_output = output_read;
			self.win_process = process.process;
			self.win_thread = process.thread;
			(void)closeHandle(input_read);
			(void)closeHandle(output_write);
		};
		self.running = true;
		return true;
	$else
		self.master = posix_openpt(0x0002 | PTY_O_NOCTTY);
		if (self.master < 0)
		{
			self.set_error("Could not allocate a pseudo-terminal");
			return false;
		}
		if (grantpt(self.master) != 0 || unlockpt(self.master) != 0)
		{
			(void)close(self.master);
			self.master = -1;
			self.set_error("Could not unlock the pseudo-terminal");
			return false;
		}
		char[256] slave_name;
		if (ptsname_r(self.master, &slave_name[0], slave_name.len) != 0)
		{
			(void)close(self.master);
			self.master = -1;
			self.set_error("Could not resolve the pseudo-terminal");
			return false;
		}
		int slave = open(&slave_name[0], 0x0002 | PTY_O_NOCTTY);
		if (slave < 0)
		{
			(void)close(self.master);
			self.master = -1;
			self.set_error("Could not open the pseudo-terminal");
			return false;
		}
		self.update_winsize();

		@pool()
		{
			ZString cwd_z   = cwd.zstr_tcopy();
			ZString shell_z = shell_path.zstr_tcopy();
			ZString[] argv  = alloc::new_array(tmem, ZString, 3);
			argv[0] = shell_z;
			argv[1] = "-i";
			argv[2] = (ZString)null;
			int pid = fork();
			if (pid == 0)
			{
				(void)setsid();
				(void)ioctl(slave, PTY_TIOCSCTTY, (void*)null);
				(void)dup2(slave, 0);
				(void)dup2(slave, 1);
				(void)dup2(slave, 2);
				if (slave > 2) (void)close(slave);
				(void)close(self.master);
				if (cwd.len > 0) (void)chdir(cwd_z);
				(void)execvp(shell_z, (char**)argv.ptr);
				_exit(127);
			}
			if (pid < 0)
			{
				(void)close(slave);
				(void)close(self.master);
				self.master = -1;
				self.set_error("Could not start the terminal shell");
				return false;
			}
			self.child = pid;
		};
		(void)close(slave);
		int flags = fcntl(self.master, 3, 0);
		if (flags >= 0) (void)fcntl(self.master, 4, flags | PTY_O_NONBLOCK);
		self.running = true;
		if (self.error.len)
		{
			self.error.free(self.allocator);
			self.error = "";
		}
		return true;
	$endif
}