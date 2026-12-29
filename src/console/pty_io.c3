module yun::console;

import libc;
import std::os::env;

fn usz ConsolePty.read(&self, char[] buffer)
{
	if (!self.running || self.master < 0 || buffer.len == 0) return 0;
	$if env::WIN32:
		if (!self.win_output) return 0;
		uint available = 0;
		if (!peekNamedPipe(self.win_output, null, 0, null, &available, null) || available == 0) return 0;
		uint want       = available < buffer.len ? available : (uint)buffer.len;
		uint read_count = 0;
		if (!readFile(self.win_output, &buffer[0], want, &read_count, null)) return 0;
		return read_count;
	$else
		CInt count = read(self.master, &buffer[0], buffer.len);
		return count > 0 ? (usz)count : 0;
	$endif
}

fn void ConsolePty.clear_pending_write(&self)
{
	self.write_pending.clear();
	self.write_pending_offset = 0;
}

fn void ConsolePty.queue_pending_write(&self, String text)
{
	if (self.write_pending_offset > 0)
	{
		if (self.write_pending_offset >= (usz)self.write_pending.len())
		{
			self.clear_pending_write();
		}
		else
		{
			self.write_pending.delete(0, (sz)self.write_pending_offset);
			self.write_pending_offset = 0;
		}
	}
	usz room = self.write_pending.len() < (sz)PTY_WRITE_MAX ? PTY_WRITE_MAX - (usz)self.write_pending.len() : 0;
	if (room == 0) return;
	usz count = text.len < room ? text.len : room;
	if (count > 0) self.write_pending.append_string(text[0:count]);
}

fn void ConsolePty.flush_pending_write(&self)
{
	$if env::WIN32:
		return;
	$else
		if (self.master < 0) return;
		while (self.write_pending_offset < (usz)self.write_pending.len())
		{
			String pending = self.write_pending.str_view();
			CInt count = write(
				self.master,
				(void*)&pending[self.write_pending_offset],
				(usz)self.write_pending.len() - self.write_pending_offset
			);
			if (count > 0)
			{
				self.write_pending_offset += (usz)count;
				continue;
			}
			if (count < 0)
			{
				if (libc::errno() == libc::Errno.EINTR) continue;
				if (libc::errno() == libc::Errno.EAGAIN || libc::errno() == libc::Errno.EWOULDBLOCK) break;
				self.clear_pending_write();
				return;
			}
			break;
		}
		if (self.write_pending_offset >= (usz)self.write_pending.len()) self.clear_pending_write();
	$endif
}

fn void ConsolePty.flush_pending(&self)
{
	if (!self.running || self.master < 0) return;
	self.flush_pending_write();
}

fn void ConsolePty.write(&self, String text)
{
	if (!self.running) return;
	$if env::WIN32:
		if (text.len == 0 || !self.win_input) return;
		usz count    = text.len > PTY_WRITE_MAX ? PTY_WRITE_MAX : text.len;
		uint written = 0;
		(void)writeFile(self.win_input, (void*)&text[0], (uint)count, &written, null);
	$else
		if (self.master < 0) return;
		if (text.len > 0) self.queue_pending_write(text);
		self.flush_pending_write();
	$endif
}

fn bool ConsolePty.child_cwd(&self, Allocator allocator, String* out)
{
	$if env::LINUX:
		if (self.child <= 0) return false;
		@pool()
		{
			String proc = string::format(tmem, "/proc/%d/cwd", (long)self.child);
			char[4096] buffer;
			CInt count  = readlink(proc.zstr_tcopy(), &buffer[0], buffer.len);
			if (count <= 0) return false;
			*out = ((String)buffer[0:(usz)count]).copy(allocator);
			return true;
		};
	$else
		(void)allocator;
		(void)out;
		return false;
	$endif
}