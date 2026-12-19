module yun::console;

import std::core::mem::alloc;

fn bool ConsoleTerminal.has_response(&self)
{
	return self.response.len() > 0;
}

fn String ConsoleTerminal.take_response(&self, Allocator allocator)
{
	String result = self.response.str_view().copy(allocator);
	self.response.clear();
	return result;
}

fn void ConsoleTerminal.queue_response(&self, String text)
{
	if (text.len == 0) return;
	if (self.response.len() + (sz)text.len > TERM_RESPONSE_MAX) return;
	self.response.append_string(text);
}

fn void ConsoleTerminal.set_title(&self, String value)
{
	char[TERM_TITLE_MAX + 1] buffer;
	int length = 0;
	for (usz i = 0; i < value.len && length < TERM_TITLE_MAX; i++)
	{
		int b = (int)value[i] & 0xFF;
		if (b < 0x20 || b == 0x7F) b = ' ';
		buffer[length] = (char)b;
		length++;
	}
	buffer[length] = 0;
	String candidate = (String)buffer[0:(usz)length];
	usz start        = 0;
	usz end          = candidate.len;
	while (start < end && candidate[start] == ' ') start++;
	while (end > start && candidate[end - 1] == ' ') end--;
	String trimmed = candidate[start:end - start];
	if (self.title.len > 0 && self.title.compare_to(trimmed) == 0) return;
	if (self.title.len > 0) self.title.free(self.allocator);
	self.title = trimmed.len > 0 ? trimmed.copy(self.allocator) : "";
	self.title_changed = true;
	if (self.title_callback) self.title_callback(self.callback_context, self.title);
}

fn void ConsoleTerminal.set_cwd(&self, String value)
{
	String trimmed = console_trim(value);
	if (trimmed.len > TERM_CWD_MAX) trimmed = trimmed[0:TERM_CWD_MAX];
	if (self.cwd.len > 0 && self.cwd.compare_to(trimmed) == 0) return;
	if (self.cwd.len > 0) self.cwd.free(self.allocator);
	self.cwd = trimmed.len > 0 ? trimmed.copy(self.allocator) : "";
	self.cwd_changed = true;
	if (self.cwd_callback) self.cwd_callback(self.callback_context, self.cwd);
}

fn void ConsoleTerminal.handle_osc(&self, String seq)
{
	if (seq.len == 0) return;
	usz semi = 0;
	while (semi < seq.len && seq[semi] != ';') semi++;
	if (semi >= seq.len) return;
	String code    = seq[0:semi];
	String payload = seq[semi + 1..];
	if (code.compare_to("0") == 0 || code.compare_to("1") == 0 || code.compare_to("2") == 0)
	{
		self.set_title(payload);
	}
	else if (code.compare_to("7") == 0)
	{
		@pool()
		{
			String path_text = console_parse_osc7_cwd(tmem, payload);
			if (path_text.len > 0) self.set_cwd(path_text);
		};
	}
	else if (code.compare_to("633") == 0)
	{
		@pool()
		{
			String cwd_value = console_parse_osc633_payload(tmem, payload, "Cwd");
			if (cwd_value.len > 0) self.set_cwd(cwd_value);
			String title_value = console_parse_osc633_payload(tmem, payload, "Title");
			if (title_value.len > 0) self.set_title(title_value);
		};
	}
}