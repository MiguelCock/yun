module yun::vim;

import std::core::mem::alloc;

const int MAX_COUNT = 100000;

enum Mode : int
{
	NORMAL,
	INSERT,
	VISUAL,
}

enum Pending : int
{
	NONE,
	DELETE,
	CHANGE,
	YANK,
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

struct State
{
	Allocator allocator;
	Mode mode;
	Pending pending;
	bool pending_g;
	int count;
	String register_text;
	bool register_valid;
	bool register_linewise;
	Request request;
}

fn void State.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.mode = Mode.NORMAL;
	self.pending = Pending.NONE;
	self.pending_g = false;
	self.count = 0;
	self.register_text = "";
	self.register_valid = false;
	self.register_linewise = false;
	self.request = Request.NONE;
}

fn void State.destroy(&self)
{
	if (self.register_text.len) self.register_text.free(self.allocator);
	self.register_text = "";
}

fn void State.reset(&self)
{
	self.mode = Mode.NORMAL;
	self.pending = Pending.NONE;
	self.pending_g = false;
	self.count = 0;
	self.request = Request.NONE;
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
	*anchor = *cursor;
}

fn void State.enter_insert(&self, usz* cursor, usz* anchor)
{
	self.mode = Mode.INSERT;
	self.pending = Pending.NONE;
	self.pending_g = false;
	self.count = 0;
	*anchor = *cursor;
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
	}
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
	self.register_text = text.copy(self.allocator);
	self.register_valid = true;
	self.register_linewise = linewise;
}

fn void State.add_digit(&self, int digit)
{
	if (self.count > MAX_COUNT / 10) return;
	self.count = self.count * 10 + digit;
}