module yun::vim_command;

import std::collections::list;
import std::core::mem::alloc;
import yun::ui;
import yun::vim;

const int FIELD_MAX        = 256;
const int HISTORY_MAX      = 50;
const String[] EX_COMMANDS = { "write", "quit", "wq", "x", "edit", "substitute", "w", "q", "q!", "e", "s" };

enum Kind : int
{
	NONE,
	WRITE,
	QUIT,
	WRITE_QUIT,
	EDIT,
	UNKNOWN,
	QUIT_FORCE,
	SUBSTITUTE,
}

struct Command
{
	Kind kind;
	String arg;
	vim::ExRange range;
	String pattern;
	String replacement;
	bool global;
}

struct CommandLine
{
	Allocator allocator;
	bool open;
	char[FIELD_MAX + 1] text;
	int len;
	int cursor;
	List{String} history;
	int history_index;
	String root;
	String message;
	bool message_is_error;
}

fn void CommandLine.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.open = false;
	self.len = 0;
	self.cursor = 0;
	self.text[0] = 0;
	self.history.init(allocator);
	self.history_index = 0;
	self.root = "";
	self.message = "";
	self.message_is_error = false;
}

fn void CommandLine.destroy(&self)
{
	for (sz i = 0; i < self.history.len(); i++) self.history[i].free(self.allocator);
	self.history.free();
	if (self.root.len) self.root.free(self.allocator);
	self.root = "";
	if (self.message.len) self.message.free(self.allocator);
	self.message = "";
	self.message_is_error = false;
}

fn void CommandLine.set_root(&self, String root)
{
	if (self.root.len) self.root.free(self.allocator);
	self.root = root.len > 0 ? root.copy(self.allocator) : "";
}

fn void CommandLine.show(&self)
{
	self.open = true;
	self.len = 0;
	self.cursor = 0;
	self.text[0] = 0;
	self.history_index = (int)self.history.len();
	self.clear_message();
}

fn void CommandLine.close(&self)
{
	self.open = false;
}

fn void CommandLine.set_message(&self, String text, bool error = false)
{
	if (self.message.len) self.message.free(self.allocator);
	self.message = text.len > 0 ? text.copy(self.allocator) : "";
	self.message_is_error = error && self.message.len > 0;
}

fn void CommandLine.clear_message(&self)
{
	if (self.message.len) self.message.free(self.allocator);
	self.message = "";
	self.message_is_error = false;
}

fn String CommandLine.message_view(&self)
{
	return self.message;
}

fn String CommandLine.text_view(&self)
{
	return (String)self.text[0:self.len];
}

fn void CommandLine.set_text(&self, String text)
{
	usz count = ui::utf8_prefix_len(text, FIELD_MAX);
	for (usz i = 0; i < count; i++) self.text[i] = text[i];
	self.len = (int)count;
	self.cursor = (int)count;
	self.text[count] = 0;
}

fn void CommandLine.append(&self, int codepoint)
{
	if (codepoint < 32 || codepoint == 127 || !ui::utf8_codepoint_valid(codepoint)) return;
	char[4] encoded;
	int count = ui::encode_utf8(codepoint, &encoded[0]);
	if (count <= 0 || self.len + count > FIELD_MAX) return;
	if (self.cursor < 0) self.cursor = 0;
	if (self.cursor > self.len) self.cursor = self.len;
	for (int i = self.len - 1; i >= self.cursor; i--)
	{
		self.text[i + count] = self.text[i];
	}
	for (int i = 0; i < count; i++) self.text[self.cursor + i] = encoded[i];
	self.len += count;
	self.cursor += count;
	self.text[self.len] = 0;
}

fn void CommandLine.backspace(&self)
{
	if (self.cursor <= 0 || self.len == 0) return;
	if (self.cursor > self.len) self.cursor = self.len;
	int start = self.cursor - 1;
	while (start > 0 && (((int)self.text[start] & 0xC0) == 0x80)) start--;
	int removed = self.cursor - start;
	for (int i = self.cursor; i < self.len; i++)
	{
		self.text[i - removed] = self.text[i];
	}
	self.len -= removed;
	self.cursor = start;
	self.text[self.len] = 0;
}

fn void CommandLine.delete_forward(&self)
{
	if (self.cursor < 0 || self.cursor >= self.len) return;
	int end = self.cursor + 1;
	while (end < self.len && (((int)self.text[end] & 0xC0) == 0x80)) end++;
	int removed = end - self.cursor;
	for (int i = end; i < self.len; i++)
	{
		self.text[i - removed] = self.text[i];
	}
	self.len -= removed;
	self.text[self.len] = 0;
}

fn void CommandLine.left(&self)
{
	if (self.cursor <= 0) return;
	self.cursor--;
	while (self.cursor > 0 && (((int)self.text[self.cursor] & 0xC0) == 0x80)) self.cursor--;
}

fn void CommandLine.right(&self)
{
	if (self.cursor >= self.len) return;
	self.cursor++;
	while (self.cursor < self.len && (((int)self.text[self.cursor] & 0xC0) == 0x80)) self.cursor++;
}

fn void CommandLine.paste_text(&self, String text)
{
	usz index = 0;
	while (index < text.len)
	{
		int codepoint = 0;
		if (!ui::decode_utf8_next(text, &index, &codepoint)) break;
		self.append(codepoint);
	}
}

fn void CommandLine.home(&self)
{
	self.cursor = 0;
}

fn void CommandLine.end(&self)
{
	self.cursor = self.len;
}

fn void CommandLine.replace_span(&self, int start, int end, String replacement)
{
	if (start < 0) start = 0;
	if (end < start) end = start;
	if (end > self.len) end = self.len;
	int tail_len = self.len - end;
	int new_end  = start + (int)replacement.len;
	if (new_end + tail_len > FIELD_MAX) return;
	if (new_end > end)
	{
		for (int i = tail_len - 1; i >= 0; --i)
		{
			self.text[new_end + i] = self.text[end + i];
		}
	}
	else if (new_end < end)
	{
		for (int i = 0; i < tail_len; ++i)
		{
			self.text[new_end + i] = self.text[end + i];
		}
	}
	for (usz i = 0; i < replacement.len; i++)
	{
		self.text[start + (int)i] = replacement[i];
	}
	self.len = new_end + tail_len;
	self.cursor = new_end;
	self.text[self.len] = 0;
}