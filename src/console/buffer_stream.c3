module yun::console;

import std::collections::list;
import std::core::dstring;
import std::core::mem::alloc;

fn int stream_index(ConsoleStream stream)
{
	return stream == ConsoleStream.STDERR ? STREAM_ERR : STREAM_OUT;
}

fn bool is_continuation(char c)
{
	int b = (int)c & 0xFF;
	return (b & 0xC0) == 0x80;
}

fn int utf8_sequence_length(String text, usz i)
{
	usz len = text.len;
	if (i >= len) return 0;
	int b = (int)text[i] & 0xFF;
	if (b < 0x80) return 1;
	if (b >= 0xC2 && b <= 0xDF)
	{
		return i + 1 < len && is_continuation(text[i + 1]) ? 2 : 0;
	}
	if (b == 0xE0)
	{
		if (i + 2 >= len) return 0;
		int b1 = (int)text[i + 1] & 0xFF;
		return b1 >= 0xA0 && b1 <= 0xBF && is_continuation(text[i + 2]) ? 3 : 0;
	}
	if (b >= 0xE1 && b <= 0xEC)
	{
		return i + 2 < len && is_continuation(text[i + 1]) && is_continuation(text[i + 2]) ? 3 : 0;
	}
	if (b == 0xED)
	{
		if (i + 2 >= len) return 0;
		int b1 = (int)text[i + 1] & 0xFF;
		return b1 >= 0x80 && b1 <= 0x9F && is_continuation(text[i + 2]) ? 3 : 0;
	}
	if (b >= 0xEE && b <= 0xEF)
	{
		return i + 2 < len && is_continuation(text[i + 1]) && is_continuation(text[i + 2]) ? 3 : 0;
	}
	if (b == 0xF0)
	{
		if (i + 3 >= len) return 0;
		int b1 = (int)text[i + 1] & 0xFF;
		return b1 >= 0x90 && b1 <= 0xBF && is_continuation(text[i + 2]) && is_continuation(text[i + 3]) ? 4 : 0;
	}
	if (b >= 0xF1 && b <= 0xF3)
	{
		return i + 3 < len && is_continuation(
			text[i + 1]
		) && is_continuation(text[i + 2]) && is_continuation(text[i + 3])
			? 4
			: 0;
	}
	if (b == 0xF4)
	{
		if (i + 3 >= len) return 0;
		int b1 = (int)text[i + 1] & 0xFF;
		return b1 >= 0x80 && b1 <= 0x8F && is_continuation(text[i + 2]) && is_continuation(text[i + 3]) ? 4 : 0;
	}
	return 0;
}

fn String sanitize_utf8(Allocator allocator, String text)
{
	if (text.len == 0) return "";
	DString out;
	out.init(allocator, text.len + 1);
	char[3] replacement = { (char)0xEF, (char)0xBF, (char)0xBD };
	usz i               = 0;
	while (i < text.len)
	{
		int length = utf8_sequence_length(text, i);
		if (length == 0)
		{
			out.append_bytes(replacement[0:3]);
			i++;
			continue;
		}
		out.append_bytes(text[i:(usz)length]);
		i += (usz)length;
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn void ConsoleBuffer.emit_pending(&self, int index, bool force)
{
	ConsoleStreamState* state = &self.streams[index];
	if (state.pending.len() == 0 && !force) return;
	self.close_span(index);
	String text;
	ConsoleSpan* clean_spans = null;
	int clean_count          = 0;
	if (state.spans.len() == 0)
	{
		text = sanitize_utf8(self.allocator, state.pending.str_view());
	}
	else
	{
		DString clean;
		clean.init(self.allocator, state.pending.len() + 1);
		ConsoleSpan[] mapped = alloc::new_array(self.allocator, ConsoleSpan, (usz)state.spans.len());
		usz raw              = 0;
		for (sz i = 0; i < state.spans.len(); i++)
		{
			ConsoleSpan span = state.spans[i];
			if (span.fg_token.kind != AnsiColorKind.NONE) span.fg = ansi_color_rgb(span.fg_token);
			if (span.bg_token.kind != AnsiColorKind.NONE) span.bg = ansi_color_rgb(span.bg_token);
			if (span.start > raw)
			{
				String plain = sanitize_utf8(self.allocator, state.pending.str_view()[raw:span.start - raw]);
				clean.append_string(plain);
				if (plain.len > 0) plain.free(self.allocator);
			}
			String segment = sanitize_utf8(self.allocator, state.pending.str_view()[span.start:span.len]);
			usz start      = (usz)clean.len();
			clean.append_string(segment);
			if (segment.len > 0) segment.free(self.allocator);
			if (clean.len() > (sz)start)
			{
				mapped[clean_count] = {
					.start = start,
					.len = (usz)clean.len() - start,
					.fg = span.fg,
					.bg = span.bg,
					.fg_token = span.fg_token,
					.bg_token = span.bg_token,
					.attrs = span.attrs,
				};
				clean_count++;
			}
			raw = span.start + span.len;
		}
		if (raw < (usz)state.pending.len())
		{
			String tail = sanitize_utf8(self.allocator, state.pending.str_view()[raw:(usz)state.pending.len() - raw]);
			clean.append_string(tail);
			if (tail.len > 0) tail.free(self.allocator);
		}
		text = clean.str_view().copy(self.allocator);
		clean.free();
		if (clean_count > 0)
		{
			clean_spans = mapped.ptr;
		}
		else
		{
			alloc::free(self.allocator, mapped.ptr);
		}
	}
	state.pending.clear();
	state.spans.clear();
	state.span_start = 0;
	self.push_line(index == STREAM_ERR ? ConsoleStream.STDERR : ConsoleStream.STDOUT, text, clean_spans, clean_count);
}

fn void ConsoleBuffer.flush_stream(&self, int index)
{
	ConsoleStreamState* state = &self.streams[index];
	if (state.pending_cr)
	{
		state.pending_cr = false;
		self.emit_pending(index, true);
	}
	else if (state.pending.len() > 0)
	{
		self.emit_pending(index, false);
	}
}

fn void ConsoleBuffer.flush(&self)
{
	self.flush_stream(STREAM_OUT);
	self.flush_stream(STREAM_ERR);
}

fn void ConsoleBuffer.append_stream(&self, int index, String chunk)
{
	ConsoleStreamState* state = &self.streams[index];
	for (usz i = 0; i < chunk.len; i++)
	{
		char c = chunk[i];
		int b  = (int)c & 0xFF;

		if (state.ansi_state == (int)ConsoleAnsiState.ESCAPE)
		{
			if (c == '[')
			{
				state.ansi_state = (int)ConsoleAnsiState.CSI;
				state.csi_len = 0;
			}
			else if (c == ']')
			{
				state.ansi_state = (int)ConsoleAnsiState.OSC;
			}
			else
			{
				state.ansi_state = (int)ConsoleAnsiState.TEXT;
			}
			continue;
		}
		if (state.ansi_state == (int)ConsoleAnsiState.CSI)
		{
			if (b == 0x1B)
			{
				state.ansi_state = (int)ConsoleAnsiState.ESCAPE;
				state.csi_len = 0;
				continue;
			}
			if (b >= 0x20 && b <= 0x3F)
			{
				if (state.csi_len < (int)state.csi.len - 1)
				{
					state.csi[state.csi_len] = c;
					state.csi_len++;
				}
				continue;
			}
			if (b >= 0x40 && b <= 0x7E)
			{
				if (c == 'm' && self.render_ansi) self.apply_sgr(index, (String)state.csi[0:state.csi_len]);
				state.csi_len = 0;
				state.ansi_state = (int)ConsoleAnsiState.TEXT;
				continue;
			}
			state.csi_len = 0;
			state.ansi_state = (int)ConsoleAnsiState.TEXT;
		}
		else if (state.ansi_state == (int)ConsoleAnsiState.OSC)
		{
			if (b == 0x07)
			{
				state.ansi_state = (int)ConsoleAnsiState.TEXT;
				continue;
			}
			if (b == 0x1B)
			{
				state.ansi_state = (int)ConsoleAnsiState.OSC_ESCAPE;
				continue;
			}
			continue;
		}
		else if (state.ansi_state == (int)ConsoleAnsiState.OSC_ESCAPE)
		{
			if (c == '\\')
			{
				state.ansi_state = (int)ConsoleAnsiState.TEXT;
			}
			else if (b != 0x1B)
			{
				state.ansi_state = (int)ConsoleAnsiState.OSC;
			}
			continue;
		}

		if (state.pending_cr)
		{
			if (b == '\n')
			{
				state.pending_cr = false;
				self.emit_pending(index, true);
				continue;
			}
			state.pending_cr = false;
			self.emit_pending(index, true);
		}

		if (b == 0x1B)
		{
			state.ansi_state = (int)ConsoleAnsiState.ESCAPE;
			continue;
		}
		if (b == '\r')
		{
			state.pending_cr = true;
			continue;
		}
		if (b == '\n')
		{
			self.emit_pending(index, true);
			continue;
		}
		if (b == '\t')
		{
			state.pending.append_char_repeat(' ', 4);
		}
		else if (b >= 0x20 && b != 0x7F)
		{
			state.pending.append_char(c);
		}
		if (state.pending.len() >= (sz)MAX_LINE_BYTES) self.emit_pending(index, false);
	}
}

fn void ConsoleBuffer.append_stdout(&self, String text)
{
	self.append_stream(STREAM_OUT, text);
}

fn void ConsoleBuffer.append_stderr(&self, String text)
{
	self.append_stream(STREAM_ERR, text);
}

fn void ConsoleBuffer.append_command(&self, String command)
{
	self.flush();
	if (!self.show_headers) return;
	String header = string::format(self.allocator, "$ %s", command);
	self.push_line(ConsoleStream.COMMAND, header, null, 0);
}