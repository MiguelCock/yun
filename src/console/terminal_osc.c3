module yun::console;

import std::core::ascii;
import std::core::dstring;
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
	String trimmed = ((String)buffer[0:(usz)length]).trim(" ");
	if (self.title.len > 0 && self.title.compare_to(trimmed) == 0) return;
	if (self.title.len > 0) self.title.free(self.allocator);
	self.title = trimmed.len > 0 ? trimmed.copy(self.allocator) : "";
	self.title_changed = true;
	if (self.title_callback) self.title_callback(self.callback_context, self.title);
}

fn void ConsoleTerminal.set_cwd(&self, String value)
{
	String trimmed = value.trim(" \t\r\n");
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

fn bool console_starts_with_ci(String text, String prefix)
{
	if (text.len < prefix.len) return false;
	return text[0:prefix.len].compare_to_ignore_case(prefix) == 0;
}

fn int console_hex_digit(char c)
{
	if (!ascii::is_xdigit(c)) return -1;
	return (int)c.from_hex();
}

fn String console_percent_decode(Allocator allocator, String text)
{
	if (!text.contains("%")) return text.copy(allocator);
	DString out;
	out.init(allocator, text.len + 1);
	for (usz i = 0; i < text.len; i++)
	{
		if (text[i] == '%' && i + 2 < text.len)
		{
			int hi = console_hex_digit(text[i + 1]);
			int lo = console_hex_digit(text[i + 2]);
			if (hi >= 0 && lo >= 0)
			{
				out.append_char((char)((hi << 4) | lo));
				i += 2;
				continue;
			}
		}
		out.append_char(text[i]);
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn String console_parse_osc7_cwd(Allocator allocator, String payload)
{
	String trimmed = payload.trim(" \t\r\n");
	if (trimmed.len == 0) return "";
	String path_text = "";
	if (console_starts_with_ci(trimmed, "file://"))
	{
		String rest = trimmed[7..];
		if (rest.len == 0) return "";
		if (console_path_separator(rest[0]))
		{
			path_text = rest;
		}
		else
		{
			usz slash = 0;
			while (slash < rest.len && !console_path_separator(rest[slash])) slash++;
			if (slash >= rest.len) return "";
			path_text = rest[slash..];
		}
	}
	else if (console_path_is_absolute(trimmed))
	{
		path_text = trimmed;
	}
	else
	{
		return "";
	}
	String decoded = console_percent_decode(allocator, path_text);
	if (decoded.len >= 3 && decoded[0] == '/' && decoded[2] == ':')
	{
		String stripped = decoded[1..].copy(allocator);
		decoded.free(allocator);
		decoded = stripped;
	}
	return decoded;
}

fn String console_parse_osc633_payload(Allocator allocator, String payload, String key)
{
	String trimmed = payload.trim(" \t\r\n");
	if (!console_starts_with_ci(trimmed, "P;")) return "";
	String rest = trimmed[2..];
	usz start   = 0;
	while (start <= rest.len)
	{
		usz end = start;
		while (end < rest.len && rest[end] != ';') end++;
		String item = rest[start:end - start];
		usz eq      = 0;
		while (eq < item.len && item[eq] != '=') eq++;
		if (eq < item.len)
		{
			String item_key = item[0:eq];
			if (item_key.trim(" \t\r\n").compare_to_ignore_case(key) == 0)
			{
				return item[eq + 1..].copy(allocator);
			}
		}
		if (end >= rest.len) break;
		start = end + 1;
	}
	return "";
}