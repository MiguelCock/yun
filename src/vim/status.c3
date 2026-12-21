module yun::vim;

import std::core::dstring;
import std::core::mem::alloc;

fn String mode_badge(Mode mode)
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
			return "VISUAL-LINE";
		case Mode.REPLACE:
			return "REPLACE";
	}
}

fn void State.append_decimal(&self, DString* out, int value)
{
	(void)self;
	if (value <= 0) return;
	(void)out.appendf("%d", (long)value);
}

fn void State.append_awaiting(&self, DString* out)
{
	switch (self.awaiting)
	{
		case AwaitKind.NONE:
			return;
		case AwaitKind.FIND_FORWARD:
		case AwaitKind.FIND_BACKWARD:
		case AwaitKind.TILL_FORWARD:
		case AwaitKind.TILL_BACKWARD:
			if (self.await_count > 1) self.append_decimal(out, self.await_count);
			char key = self.awaiting == AwaitKind.FIND_FORWARD
				? 'f'
				: (self.awaiting == AwaitKind.FIND_BACKWARD
					? 'F'
					: (self.awaiting == AwaitKind.TILL_FORWARD ? 't' : 'T'));
			out.append_char(key);
			return;
		case AwaitKind.REPLACE_CHAR:
			if (self.await_count > 1) self.append_decimal(out, self.await_count);
			out.append_char('r');
			return;
		case AwaitKind.REGISTER:
			out.append_char('"');
			return;
		case AwaitKind.TEXT_OBJECT:
			out.append_char(self.text_object_around ? 'a' : 'i');
			return;
		case AwaitKind.MACRO_RECORD:
			out.append_char('q');
			return;
		case AwaitKind.MACRO_PLAY:
			if (self.await_count > 1) self.append_decimal(out, self.await_count);
			out.append_char('@');
			return;
		case AwaitKind.INSERT_REGISTER:
			out.append_char('C');
			out.append_char('-');
			out.append_char('r');
			return;
	}
}

fn void State.append_pending_text(&self, DString* out)
{
	if (self.register_armed)
	{
		out.append_char('"');
		if (self.register_name != 0)
		{
			out.append_char((char)self.register_name);
		}
	}
	if (self.pending != Pending.NONE)
	{
		if (self.pending_count > 1) self.append_decimal(out, self.pending_count);
		switch (self.pending)
		{
			case Pending.NONE:
				break;
			case Pending.DELETE:
				out.append_char('d');
				break;
			case Pending.CHANGE:
				out.append_char('c');
				break;
			case Pending.YANK:
				out.append_char('y');
				break;
			case Pending.ROT13:
				out.append_char('g');
				out.append_char('~');
				break;
			case Pending.LOWER:
				out.append_char('g');
				out.append_char('u');
				break;
			case Pending.UPPER:
				out.append_char('g');
				out.append_char('U');
				break;
			case Pending.INDENT:
				out.append_char('>');
				break;
			case Pending.DEDENT:
				out.append_char('<');
				break;
		}
		if (self.count > 0) self.append_decimal(out, self.count);
		if (self.pending_g) out.append_char('g');
		self.append_awaiting(out);
		return;
	}
	if (self.count > 0) self.append_decimal(out, self.count);
	if (self.pending_g) out.append_char('g');
	self.append_awaiting(out);
}

fn String State.pending_text(&self, Allocator allocator)
{
	DString out;
	out.init(allocator, 16);
	self.append_pending_text(&out);
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn String State.status_text(&self, Allocator allocator)
{
	DString out;
	out.init(allocator, 32);
	out.append_string(mode_badge(self.mode));
	bool has_pending = self.register_armed || self.pending != Pending.NONE || self.count > 0 || self.pending_g
		|| self.awaiting != AwaitKind.NONE;
	if (has_pending)
	{
		out.append_char(' ');
		self.append_pending_text(&out);
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}