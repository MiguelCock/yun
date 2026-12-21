module yun::vim;

import std::collections::list;
import std::core::mem::alloc;
import yun::text;

const int MAX_COUNT       = 100000;
const int MAX_MACRO_DEPTH = 32;

alias ClipboardGetFn = fn String(Allocator allocator);
alias ClipboardSetFn = fn void(String text);

enum Mode : int
{
	NORMAL,
	INSERT,
	VISUAL,
	VISUAL_LINE,
	REPLACE,
}

enum Pending : int
{
	NONE,
	DELETE,
	CHANGE,
	YANK,
	ROT13,
	LOWER,
	UPPER,
	INDENT,
	DEDENT,
}

enum Request : int
{
	NONE,
	COMMAND,
	SEARCH_FORWARD,
	SEARCH_BACKWARD,
	SEARCH_NEXT,
	SEARCH_PREV,
}

enum KeyKind : int
{
	CHAR,
	ESC,
	BACKSPACE,
	DELETE,
	LEFT,
	RIGHT,
	UP,
	DOWN,
	HOME,
	END,
	ENTER,
	CTRL_R,
	CTRL_W,
	CTRL_U,
	CTRL_H,
	TAB,
	SELECT_ALL_CHAR,
	SELECT_ALL_LINE,
}

struct KeyEvent
{
	KeyKind kind;
	int codepoint;
}

enum AwaitKind : int
{
	NONE,
	FIND_FORWARD,
	FIND_BACKWARD,
	TILL_FORWARD,
	TILL_BACKWARD,
	REPLACE_CHAR,
	REGISTER,
	TEXT_OBJECT,
	MACRO_RECORD,
	MACRO_PLAY,
	INSERT_REGISTER,
}

struct Register
{
	String text;
	bool valid;
	bool linewise;
}

struct Macro
{
	List{KeyEvent} events;
	bool valid;
}

struct Range
{
	usz start;
	usz end;
	bool linewise;
	bool valid;
}

struct Motion
{
	bool valid;
	usz target;
	bool linewise;
	bool inclusive;
	bool empty;
}

struct ReplaceEdit
{
	usz offset;
	String text;
	usz inserted_len;
}

struct State
{
	Allocator allocator;
	Mode mode;
	Pending pending;
	bool pending_g;
	int count;
	int pending_count;
	int register_name;
	bool register_armed;
	AwaitKind awaiting;
	bool text_object_around;
	int await_count;
	int await_char;
	int last_find_char;
	bool last_find_forward;
	bool last_find_till;
	String register_text;
	bool register_valid;
	bool register_linewise;
	Register[26] named;
	String yank_text;
	bool yank_valid;
	bool yank_linewise;
	Register clipboard_plus;
	Register clipboard_star;
	Request request;
	String search_pattern;
	bool search_forward;
	bool search_word_mode;
	bool last_search_valid;
	usz last_visual_anchor;
	usz last_visual_cursor;
	Mode last_visual_mode;
	bool last_visual_valid;
	List{usz} undo_groups;
	List{usz} redo_groups;
	bool group_open;
	sz group_start_index;
	sz history_base;
	sz history_redo_base;
	usz table_identity;
	int replay_depth;
	List{KeyEvent} capture;
	bool capture_active;
	bool capture_changed;
	bool capture_repeatable;
	List{KeyEvent} repeat_events;
	bool repeat_valid;
	Macro[26] macros;
	int macro_record_index;
	int last_macro_index;
	bool macro_recording;
	ClipboardGetFn clipboard_get;
	ClipboardSetFn clipboard_set;
	bool skip_repeat;
	int insert_repeat_count;
	List{KeyEvent} insert_replay_events;
	bool insert_replaying;
	List{ReplaceEdit} replace_edits;
}

fn void State.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.mode = Mode.NORMAL;
	self.pending = Pending.NONE;
	self.pending_g = false;
	self.count = 0;
	self.pending_count = 0;
	self.register_name = 0;
	self.register_armed = false;
	self.awaiting = AwaitKind.NONE;
	self.text_object_around = false;
	self.await_count = 0;
	self.await_char = 0;
	self.last_find_char = 0;
	self.last_find_forward = true;
	self.last_find_till = false;
	self.register_text = "";
	self.register_valid = false;
	self.register_linewise = false;
	self.yank_text = "";
	self.yank_valid = false;
	self.yank_linewise = false;
	self.clipboard_plus = { };
	self.clipboard_star = { };
	self.request = Request.NONE;
	self.search_pattern = "";
	self.search_forward = true;
	self.search_word_mode = false;
	self.last_search_valid = false;
	self.last_visual_anchor = 0;
	self.last_visual_cursor = 0;
	self.last_visual_mode = Mode.VISUAL;
	self.last_visual_valid = false;
	self.undo_groups.init(allocator);
	self.redo_groups.init(allocator);
	self.group_open = false;
	self.group_start_index = 0;
	self.history_base = 0;
	self.history_redo_base = 0;
	self.table_identity = 0;
	self.replay_depth = 0;
	self.capture.init(allocator);
	self.capture_active = false;
	self.capture_changed = false;
	self.capture_repeatable = false;
	self.repeat_events.init(allocator);
	self.repeat_valid = false;
	for (int i = 0; i < 26; i++)
	{
		self.named[i] = { };
		self.macros[i].events.init(allocator);
		self.macros[i].valid = false;
	}
	self.macro_record_index = -1;
	self.last_macro_index = -1;
	self.macro_recording = false;
	self.clipboard_get = &clipboard_get_stub;
	self.clipboard_set = &clipboard_set_stub;
	self.skip_repeat = false;
	self.insert_repeat_count = 1;
	self.insert_replay_events.init(allocator);
	self.insert_replaying = false;
	self.replace_edits.init(allocator);
}

fn void State.destroy(&self)
{
	if (self.register_text.len) self.register_text.free(self.allocator);
	self.register_text = "";
	for (int i = 0; i < 26; i++)
	{
		if (self.named[i].text.len) self.named[i].text.free(self.allocator);
		self.named[i] = { };
		self.macros[i].events.free();
		self.macros[i].valid = false;
	}
	if (self.yank_text.len) self.yank_text.free(self.allocator);
	self.yank_text = "";
	if (self.clipboard_plus.text.len) self.clipboard_plus.text.free(self.allocator);
	self.clipboard_plus = { };
	if (self.clipboard_star.text.len) self.clipboard_star.text.free(self.allocator);
	self.clipboard_star = { };
	if (self.search_pattern.len) self.search_pattern.free(self.allocator);
	self.search_pattern = "";
	self.clear_replace_edits();
	self.replace_edits.free();
	self.insert_replay_events.free();
	self.undo_groups.free();
	self.redo_groups.free();
	self.capture.free();
	self.repeat_events.free();
}

fn void State.clear_insert_session(&self)
{
	self.insert_replay_events.clear();
	self.insert_repeat_count = 1;
	self.insert_replaying = false;
}

fn void State.clear_replace_edits(&self)
{
	for (sz i = 0; i < self.replace_edits.len(); i++)
	{
		if (self.replace_edits[i].text.len) self.replace_edits[i].text.free(self.allocator);
	}
	self.replace_edits.clear();
}

fn void State.reset_per_card(&self)
{
	self.mode = Mode.NORMAL;
	self.pending = Pending.NONE;
	self.pending_g = false;
	self.count = 0;
	self.pending_count = 0;
	self.register_name = 0;
	self.register_armed = false;
	self.awaiting = AwaitKind.NONE;
	self.text_object_around = false;
	self.await_count = 0;
	self.await_char = 0;
	self.request = Request.NONE;
	self.last_visual_valid = false;
	self.undo_groups.clear();
	self.redo_groups.clear();
	self.group_open = false;
	self.group_start_index = 0;
	self.history_base = 0;
	self.history_redo_base = 0;
	self.replay_depth = 0;
	self.capture.clear();
	self.capture_active = false;
	self.capture_changed = false;
	self.capture_repeatable = false;
	self.macro_record_index = -1;
	self.macro_recording = false;
	self.skip_repeat = false;
	self.clear_insert_session();
	self.clear_replace_edits();
}

fn void State.reset(&self)
{
	self.reset_per_card();
	self.table_identity = 0;
}

fn void State.attach_history(&self, usz table_identity, History* history)
{
	self.table_identity = table_identity;
	self.reset_per_card();
	self.history_base = history.index;
	self.history_redo_base = history.commands.len() - history.index;
}

fn Request State.take_request(&self)
{
	Request request = self.request;
	self.request = Request.NONE;
	return request;
}

fn void State.enter_normal(&self, usz* cursor, usz* anchor)
{
	self.mode = Mode.NORMAL;
	self.pending = Pending.NONE;
	self.pending_g = false;
	self.count = 0;
	self.pending_count = 0;
	self.register_name = 0;
	self.register_armed = false;
	self.awaiting = AwaitKind.NONE;
	self.text_object_around = false;
	self.await_count = 0;
	self.await_char = 0;
	self.clear_insert_session();
	self.clear_replace_edits();
	*anchor = *cursor;
}

fn void State.enter_insert(&self, usz* cursor, usz* anchor)
{
	self.mode = Mode.INSERT;
	self.pending = Pending.NONE;
	self.pending_g = false;
	self.count = 0;
	self.pending_count = 0;
	self.register_name = 0;
	self.register_armed = false;
	self.awaiting = AwaitKind.NONE;
	self.text_object_around = false;
	self.await_count = 0;
	self.await_char = 0;
	self.clear_insert_session();
	self.clear_replace_edits();
	*anchor = *cursor;
}

fn void State.enter_replace(&self, usz* cursor, usz* anchor)
{
	self.mode = Mode.REPLACE;
	self.pending = Pending.NONE;
	self.pending_g = false;
	self.count = 0;
	self.pending_count = 0;
	self.register_name = 0;
	self.register_armed = false;
	self.awaiting = AwaitKind.NONE;
	self.text_object_around = false;
	self.await_count = 0;
	self.await_char = 0;
	self.clear_insert_session();
	self.clear_replace_edits();
	*anchor = *cursor;
}

fn void State.enter_visual(&self, Mode mode, usz* cursor, usz* anchor)
{
	self.mode = mode;
	self.pending = Pending.NONE;
	self.pending_g = false;
	self.count = 0;
	self.pending_count = 0;
	self.register_name = 0;
	self.register_armed = false;
	self.awaiting = AwaitKind.NONE;
	self.text_object_around = false;
	self.await_count = 0;
	self.await_char = 0;
	*anchor = *cursor;
}

fn int State.take_register_selection(&self)
{
	int name = self.register_name;
	self.register_name = 0;
	self.register_armed = false;
	return name;
}

fn String mode_name(Mode mode)
{
	switch (mode)
	{
		case Mode.NORMAL:
			return "NORMAL";
		case Mode.INSERT:
			return "INSERT";
		case Mode.VISUAL:
			return "VISUAL";
		case Mode.VISUAL_LINE:
			return "VISUAL LINE";
		case Mode.REPLACE:
			return "REPLACE";
	}
}

fn int State.take_count_raw(&self)
{
	int count = self.count;
	self.count = 0;
	return count;
}

fn int State.take_count(&self)
{
	int count = self.count;
	self.count = 0;
	return count > 0 ? count : 1;
}

fn void State.set_register(&self, String text, bool linewise)
{
	if (self.register_text.len) self.register_text.free(self.allocator);
	self.register_text = text.len > 0 ? text.copy(self.allocator) : "";
	self.register_valid = true;
	self.register_linewise = linewise;
}

fn void State.add_digit(&self, int digit)
{
	if (self.count > MAX_COUNT / 10) return;
	int next = self.count * 10 + digit;
	if (next > MAX_COUNT) return;
	self.count = next;
}

fn bool State.is_idle_normal(&self)
{
	return self.mode == Mode.NORMAL && self.pending == Pending.NONE && !self.pending_g
		&& self.awaiting == AwaitKind.NONE
		&& self.count == 0
		&& !self.register_armed
		&& self.pending_count == 0;
}