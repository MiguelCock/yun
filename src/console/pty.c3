module yun::console;

import std::core::dstring;
import std::os::env;

struct ConsolePty
{
	Allocator allocator;
	bool running;
	int master;
	int child;
	int cols;
	int rows;
	String error;
	void* win_hpc;
	void* win_input;
	void* win_output;
	void* win_process;
	void* win_thread;
	DString write_pending;
	usz write_pending_offset;
}

struct ConsoleWinsize
{
	ushort rows;
	ushort cols;
	ushort xpixel;
	ushort ypixel;
}

struct ConsoleWinCoord
{
	short x;
	short y;
}

struct ConsoleWinSecurity
{
	uint length;
	void* descriptor;
	int inherit;
}

struct ConsoleWinStartup
{
	uint cb;
	void* reserved;
	void* desktop;
	void* title;
	uint x;
	uint y;
	uint x_size;
	uint y_size;
	uint x_chars;
	uint y_chars;
	uint fill;
	uint flags;
	ushort show;
	ushort reserved2_len;
	void* reserved2;
	void* std_input;
	void* std_output;
	void* std_error;
}

struct ConsoleWinStartupEx
{
	inline ConsoleWinStartup startup;
	void* attribute_list;
}

struct ConsoleWinProcess
{
	void* process;
	void* thread;
	uint process_id;
	uint thread_id;
}

extern fn CInt posix_openpt(CInt flags) @cname("posix_openpt") @feat(LINUX, MACOS);
extern fn CInt grantpt(CInt fd) @cname("grantpt") @feat(LINUX, MACOS);
extern fn CInt unlockpt(CInt fd) @cname("unlockpt") @feat(LINUX, MACOS);
extern fn CInt ptsname_r(CInt fd, char* buffer, usz length) @cname("ptsname_r") @feat(LINUX, MACOS);
extern fn CInt open(char* path, CInt flags, ...) @cname("open") @feat(LINUX, MACOS);
extern fn CInt close(CInt fd) @cname("close") @feat(LINUX, MACOS);
extern fn CInt read(CInt fd, void* buffer, usz count) @cname("read") @feat(LINUX, MACOS);
extern fn CInt write(CInt fd, void* buffer, usz count) @cname("write") @feat(LINUX, MACOS);
extern fn CInt fork() @cname("fork") @feat(LINUX, MACOS);
extern fn CInt setsid() @cname("setsid") @feat(LINUX, MACOS);
extern fn CInt chdir(char* path) @cname("chdir") @feat(LINUX, MACOS);
extern fn CInt dup2(CInt oldfd, CInt newfd) @cname("dup2") @feat(LINUX, MACOS);
extern fn CInt execvp(char* file, char** argv) @cname("execvp") @feat(LINUX, MACOS);
extern fn CInt fcntl(CInt fd, CInt cmd, ...) @cname("fcntl") @feat(LINUX, MACOS);
extern fn CInt ioctl(CInt fd, ulong request, ...) @cname("ioctl") @feat(LINUX, MACOS);
extern fn CInt kill(CInt pid, CInt sig) @cname("kill") @feat(LINUX, MACOS);
extern fn CInt waitpid(CInt pid, CInt* status, CInt options) @cname("waitpid") @feat(LINUX, MACOS);
extern fn CInt readlink(char* path, char* buffer, usz size) @cname("readlink") @feat(LINUX, MACOS);
extern fn void _exit(CInt code) @cname("_exit") @noreturn @feat(LINUX, MACOS);

extern fn int createPseudoConsole(
	ConsoleWinCoord size,
	void* input,
	void* output,
	uint flags,
	void** console
) @cname("CreatePseudoConsole") @feat(WIN32);
extern fn int resizePseudoConsole(void* console, ConsoleWinCoord size) @cname("ResizePseudoConsole") @feat(WIN32);
extern fn void closePseudoConsole(void* console) @cname("ClosePseudoConsole") @feat(WIN32);
extern fn int createPipe(
	void** read,
	void** write,
	ConsoleWinSecurity* attributes,
	uint size
) @cname("CreatePipe") @feat(WIN32);
extern fn int setHandleInformation(void* handle, uint mask, uint flags) @cname("SetHandleInformation") @feat(WIN32);
extern fn int closeHandle(void* handle) @cname("CloseHandle") @feat(WIN32);
extern fn int initializeProcThreadAttributeList(
	void* list,
	uint count,
	uint flags,
	usz* size
) @cname("InitializeProcThreadAttributeList") @feat(WIN32);
extern fn int updateProcThreadAttribute(
	void* list,
	uint flags,
	usz attribute,
	void* value,
	usz size,
	void* previous,
	usz* returned
) @cname("UpdateProcThreadAttribute") @feat(WIN32);
extern fn void deleteProcThreadAttributeList(void* list) @cname("DeleteProcThreadAttributeList") @feat(WIN32);
extern fn int createProcessW(
	Char16* application,
	Char16* command,
	void* process_attributes,
	void* thread_attributes,
	int inherit,
	uint flags,
	void* environment,
	Char16* directory,
	void* startup,
	ConsoleWinProcess* process
) @cname("CreateProcessW") @feat(WIN32);
extern fn int readFile(
	void* file,
	void* buffer,
	uint size,
	uint* read,
	void* overlapped
) @cname("ReadFile") @feat(WIN32);
extern fn int writeFile(
	void* file,
	void* buffer,
	uint size,
	uint* written,
	void* overlapped
) @cname("WriteFile") @feat(WIN32);
extern fn int peekNamedPipe(
	void* pipe,
	void* buffer,
	uint size,
	uint* read,
	uint* available,
	uint* left
) @cname("PeekNamedPipe") @feat(WIN32);
extern fn int getExitCodeProcess(void* process, uint* code) @cname("GetExitCodeProcess") @feat(WIN32);
extern fn uint waitForSingleObject(void* handle, uint ms) @cname("WaitForSingleObject") @feat(WIN32);
extern fn int terminateProcess(void* process, uint code) @cname("TerminateProcess") @feat(WIN32);

const CInt PTY_O_NOCTTY    = env::LINUX ? 0x100 : 0x20000;
const CInt PTY_O_NONBLOCK  = env::LINUX ? 0x800 : 0x4;
const ulong PTY_TIOCSCTTY  = env::LINUX ? 0x540E : 0x20007461;
const ulong PTY_TIOCSWINSZ = env::LINUX ? 0x5414 : 0x80087467;
const usz PTY_WRITE_MAX    = 2 * 1024 * 1024;

fn void ConsolePty.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.running = false;
	self.master = -1;
	self.child = -1;
	self.cols = 80;
	self.rows = 24;
	self.error = "";
	self.win_hpc = null;
	self.win_input = null;
	self.win_output = null;
	self.win_process = null;
	self.win_thread = null;
	self.write_pending.init(allocator);
	self.write_pending_offset = 0;
}

fn void ConsolePty.destroy(&self)
{
	self.stop();
	self.close_win_handles();
	self.write_pending.free();
	self.write_pending_offset = 0;
	if (self.error.len) self.error.free(self.allocator);
	self.error = "";
}

fn void ConsolePty.set_error(&self, String message)
{
	if (self.error.len) self.error.free(self.allocator);
	self.error = message.copy(self.allocator);
}

fn void ConsolePty.close_win_handles(&self)
{
	$if env::WIN32:
		if (self.win_process)
		{
			(void)closeHandle(self.win_process);
			self.win_process = null;
		}
		if (self.win_thread)
		{
			(void)closeHandle(self.win_thread);
			self.win_thread = null;
		}
		if (self.win_hpc)
		{
			closePseudoConsole(self.win_hpc);
			self.win_hpc = null;
		}
		if (self.win_input)
		{
			(void)closeHandle(self.win_input);
			self.win_input = null;
		}
		if (self.win_output)
		{
			(void)closeHandle(self.win_output);
			self.win_output = null;
		}
	$endif
}

fn void ConsolePty.update_winsize(&self) @feat(LINUX, MACOS)
{
	if (self.master < 0) return;
	ConsoleWinsize size = {
		.rows = (ushort)(self.rows > 0 ? self.rows : 1),
		.cols = (ushort)(self.cols > 0 ? self.cols : 1),
		.xpixel = 0,
		.ypixel = 0,
	};
	(void)ioctl(self.master, PTY_TIOCSWINSZ, &size);
}

fn void ConsolePty.resize(&self, int cols, int rows)
{
	cols = term_clamp_cols(cols);
	rows = term_clamp_rows(rows);
	if (self.cols == cols && self.rows == rows) return;
	self.cols = cols;
	self.rows = rows;
	$if env::WIN32:
		if (self.win_hpc)
		{
			ConsoleWinCoord size = { .x = (short)cols, .y = (short)rows };
			(void)resizePseudoConsole(self.win_hpc, size);
		}
	$else
		self.update_winsize();
	$endif
}

fn bool ConsolePty.poll_exit(&self, int* exit_code)
{
	if (!self.running)
	{
		self.close_win_handles();
		return true;
	}
	$if env::WIN32:
		if (!self.win_process) return false;
		if (waitForSingleObject(self.win_process, 0) != 0) return false;
		uint code = 0;
		(void)getExitCodeProcess(self.win_process, &code);
		*exit_code = (int)code;
		self.running = false;
		self.clear_pending_write();
		self.close_win_handles();
		return true;
	$else
		CInt status = 0;
		CInt result = waitpid(self.child, &status, 1);
		if (result != self.child) return false;
		*exit_code = ((status & 0x7F) == 0) ? ((status >> 8) & 0xFF) : -1;
		self.running = false;
		self.clear_pending_write();
		self.child = -1;
		if (self.master >= 0)
		{
			(void)close(self.master);
			self.master = -1;
		}
		return true;
	$endif
}

fn void ConsolePty.stop(&self)
{
	self.clear_pending_write();
	$if env::WIN32:
		if (self.running && self.win_process)
		{
			(void)terminateProcess(self.win_process, 0);
			(void)waitForSingleObject(self.win_process, 0xFFFFFFFF);
		}
		self.close_win_handles();
		self.running = false;
	$else
		if (self.child > 0)
		{
			(void)kill(-self.child, 1);
			(void)kill(-self.child, 9);
			CInt status;
			(void)waitpid(self.child, &status, 0);
			self.child = -1;
		}
		if (self.master >= 0)
		{
			(void)close(self.master);
			self.master = -1;
		}
		self.running = false;
	$endif
}