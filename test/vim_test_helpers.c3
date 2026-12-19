module yun::vim_test_helpers;

import raylib6::rl;
import std::core::mem::alloc;
import yun::card;
import yun::editor;
import yun::input;
import yun::project;
import yun::text;
import yun::vim;

struct Harness
{
	PieceTable table;
	History history;
	State state;
	usz cursor;
	usz anchor;
}

fn void Harness.init(&self, Allocator allocator, String text)
{
	self.table.init_from_buffer(allocator, text);
	self.history.init(allocator);
	self.state.init(allocator);
	self.cursor = 0;
	self.anchor = 0;
}

fn void Harness.destroy(&self)
{
	self.state.destroy();
	self.history.free();
	self.table.destroy();
}

fn bool Harness.press(&self, int codepoint)
{
	return self.state.handle(&self.table, &self.history, &self.cursor, &self.anchor, codepoint, 0);
}

fn bool Harness.key(&self, vim::KeyKind kind)
{
	vim::KeyEvent event = { .kind = kind, .codepoint = 0 };
	return self.state.handle_event(&self.table, &self.history, &self.cursor, &self.anchor, event, 0);
}

fn bool Harness.codepoint(&self, int codepoint)
{
	vim::KeyEvent event = { .kind = vim::KeyKind.CHAR, .codepoint = codepoint };
	return self.state.handle_event(&self.table, &self.history, &self.cursor, &self.anchor, event, 0);
}

fn bool Harness.send(&self, String keys)
{
	bool changed = false;
	for (usz i = 0; i < keys.len; i++)
	{
		if (self.press((int)keys[i])) changed = true;
	}
	return changed;
}

fn bool Harness.type_text(&self, String text)
{
	bool changed = false;
	for (usz i = 0; i < text.len; i++)
	{
		if (self.press((int)text[i])) changed = true;
	}
	return changed;
}

fn String Harness.text(&self, Allocator allocator)
{
	return self.table.slice(0, self.table.length(), allocator);
}

fn bool Harness.cursor_valid(&self)
{
	usz len = self.table.length();
	if (self.cursor > len || self.anchor > len) return false;
	if (self.state.mode == vim::Mode.NORMAL || self.state.mode == vim::Mode.VISUAL
		|| self.state.mode == vim::Mode.VISUAL_LINE)
	{
		usz line = self.table.line_of(self.cursor);
		if (self.cursor > vim::line_last(&self.table, line)) return false;
	}
	if (self.cursor < len && self.cursor > 0)
	{
		if ((((int)self.table.byte_at(self.cursor)) & 0xC0) == 0x80) return false;
	}
	return true;
}

char[512] g_test_clipboard;
int g_test_clipboard_len;

fn void test_clipboard_reset()
{
	g_test_clipboard_len = 0;
}

fn String test_clipboard_get(Allocator allocator)
{
	if (g_test_clipboard_len == 0) return "";
	return ((String)g_test_clipboard[0:(usz)g_test_clipboard_len]).copy(allocator);
}

fn void test_clipboard_set(String text)
{
	usz count = text.len > 511 ? 511 : text.len;
	for (usz i = 0; i < count; i++) g_test_clipboard[i] = text[i];
	g_test_clipboard_len = (int)count;
}

fn void test_clipboard_enable(vim::State* state)
{
	state.clipboard_get = &test_clipboard_get;
	state.clipboard_set = &test_clipboard_set;
}

fn String test_clipboard_view()
{
	return (String)g_test_clipboard[0:(usz)g_test_clipboard_len];
}

fn void vim_wiring_send_text(project::Project* p, FileCard* card, String text)
{
	input::InputState current;
	current.reset();
	assert(current.push_text_utf8(text));
	input::InputState previous;
	previous.reset();
	input::InputSnapshot snap = input::input_snapshot_from_state(&current, &previous);
	input::virtual_begin_frame(snap);
	defer input::virtual_activate(false);
	bool changed = false;
	p.handle_vim_keyboard(card, editor::default_metrics(), &changed);
}

fn void vim_wiring_send_key(project::Project* p, FileCard* card, rl::RLKeyboardKey key, bool ctrl = false)
{
	input::InputState current;
	current.reset();
	if (ctrl) assert(current.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true));
	assert(current.set_key(key, true));
	input::InputState previous;
	previous.reset();
	input::InputSnapshot snap = input::input_snapshot_from_state(&current, &previous);
	input::virtual_begin_frame(snap);
	defer input::virtual_activate(false);
	bool changed = false;
	p.handle_vim_keyboard(card, editor::default_metrics(), &changed);
}