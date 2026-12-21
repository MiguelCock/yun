module yun::ai;

import std::collections::list;
import std::core::dstring;

struct AiSseEvent
{
	String event;
	String data;
	String id;
}

fn void AiSseEvent.destroy(&self, Allocator allocator)
{
	ai_str_clear(&self.event, allocator);
	ai_str_clear(&self.data, allocator);
	ai_str_clear(&self.id, allocator);
}

struct AiSseParser
{
	Allocator allocator;
	usz max_line_bytes;
	usz max_event_bytes;
	DString line;
	DString data;
	DString event_name;
	DString id;
	bool has_data;
	bool discarding_line;
	bool event_oversized;
	bool pending_lf;
	ulong malformed_lines;
	ulong oversized_lines;
	ulong oversized_events;
}

fn void AiSseParser.init(&self, Allocator allocator, usz max_line_bytes)
{
	self.allocator = allocator;
	self.max_line_bytes = max_line_bytes > 0 ? max_line_bytes : AI_DEFAULT_MAX_MESSAGE_BYTES;
	self.max_event_bytes = self.max_line_bytes;
	self.line.init(allocator);
	self.data.init(allocator);
	self.event_name.init(allocator);
	self.id.init(allocator);
	self.has_data = false;
	self.discarding_line = false;
	self.event_oversized = false;
	self.pending_lf = false;
	self.malformed_lines = 0;
	self.oversized_lines = 0;
	self.oversized_events = 0;
}

fn void AiSseParser.destroy(&self)
{
	self.line.free();
	self.data.free();
	self.event_name.free();
	self.id.free();
}

fn void AiSseParser.reset_event(&self)
{
	self.data.clear();
	self.event_name.clear();
	self.has_data = false;
	self.event_oversized = false;
}

fn void AiSseParser.dispatch_event(&self, Allocator allocator, List{AiSseEvent}* out)
{
	if (self.event_oversized)
	{
		self.reset_event();
		return;
	}
	if (!self.has_data)
	{
		self.reset_event();
		return;
	}
	String event = self.event_name.len() > 0 ? self.event_name.str_view().copy(allocator) : "message".copy(allocator);
	AiSseEvent item = {
		.event = event,
		.data = self.data.str_view()
		.copy(allocator), .id = self.id.len() > 0 ? self.id.str_view().copy(allocator) : "", };
	out.push(item);
	self.reset_event();
}

fn void AiSseParser.handle_line(&self, Allocator allocator, List{AiSseEvent}* out)
{
	if (self.discarding_line)
	{
		self.line.clear();
		self.discarding_line = false;
		return;
	}
	if (self.line.len() == 0)
	{
		self.dispatch_event(allocator, out);
		return;
	}
	String line = self.line.str_view();
	if (!ai_http_valid_utf8(line) || line.contains_char('\0'))
	{
		self.malformed_lines++;
		self.line.clear();
		return;
	}
	if (line[0] == ':')
	{
		self.line.clear();
		return;
	}
	sz colon = -1;
	for (usz i = 0; i < line.len; i++)
	{
		if (line[i] == ':')
		{
			colon = (sz)i;
			break;
		}
	}
	String field;
	String value;
	if (colon < 0)
	{
		field = line;
		value = "";
	}
	else
	{
		if (colon == 0)
		{
			self.malformed_lines++;
			self.line.clear();
			return;
		}
		field = line[0:(usz)colon];
		value = line[(usz)colon + 1:line.len - (usz)colon - 1];
		if (value.len > 0 && value[0] == ' ') value = value[1:value.len - 1];
	}
	if (field.compare_to("data") == 0)
	{
		if (!self.event_oversized)
		{
			usz extra = value.len + (self.has_data ? 1 : 0);
			if (self.data.len() + (sz)extra > (sz)self.max_event_bytes)
			{
				self.data.clear();
				self.has_data = false;
				self.event_oversized = true;
				self.oversized_events++;
			}
			else
			{
				if (self.has_data) self.data.append_char('\n');
				self.data.append_string(value);
				self.has_data = true;
			}
		}
	}
	else if (field.compare_to("event") == 0)
	{
		self.event_name.clear();
		self.event_name.append_string(value);
	}
	else if (field.compare_to("id") == 0)
	{
		self.id.clear();
		self.id.append_string(value);
	}
	self.line.clear();
}

fn void AiSseParser.finish_line(&self, Allocator allocator, List{AiSseEvent}* out)
{
	if (!self.discarding_line && self.line.len() > 0)
	{
		self.handle_line(allocator, out);
	}
	else if (self.discarding_line)
	{
		self.discarding_line = false;
		self.line.clear();
	}
}

fn void AiSseParser.feed(&self, Allocator allocator, char[] bytes, List{AiSseEvent}* out)
{
	usz i = 0;
	while (i < bytes.len)
	{
		char c = bytes[i];
		if (self.pending_lf && c == '\n')
		{
			self.pending_lf = false;
			i++;
			continue;
		}
		self.pending_lf = false;
		if (c == '\r' || c == '\n')
		{
			if (c == '\r') self.pending_lf = true;
			self.handle_line(allocator, out);
			i++;
			continue;
		}
		if (!self.discarding_line)
		{
			if ((usz)self.line.len() >= self.max_line_bytes)
			{
				self.line.clear();
				self.discarding_line = true;
				self.oversized_lines++;
			}
			else
			{
				self.line.append_char(c);
			}
		}
		i++;
	}
}

fn void AiSseParser.finish(&self, Allocator allocator, List{AiSseEvent}* out)
{
	self.pending_lf = false;
	if (self.discarding_line)
	{
		self.discarding_line = false;
		self.line.clear();
	}
	else if (self.line.len() > 0)
	{
		self.handle_line(allocator, out);
	}
	if (self.has_data || self.event_oversized)
	{
		self.dispatch_event(allocator, out);
	}
	else
	{
		self.reset_event();
	}
}