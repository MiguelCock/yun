module yun::console;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import std::core::mem::alloc;
import yun::theme;

const int DEFAULT_MAX_LINES = 2000;
const usz DEFAULT_MAX_BYTES = 1024 * 1024;
const usz MAX_LINE_BYTES    = 16 * 1024;
const sz COMPACT_THRESHOLD  = 512;
const int STREAM_OUT        = 0;
const int STREAM_ERR        = 1;
const uint SPAN_BOLD        = 1;
const uint SPAN_DIM         = 2;
const uint SPAN_UNDERLINE   = 4;

enum AnsiColorKind : int
{
	NONE,
	BASIC,
	INDEXED,
	RGB,
}

struct AnsiColor
{
	AnsiColorKind kind;
	int index;
	char r;
	char g;
	char b;
}

struct AnsiPalette
{
	bool light;
	RLColor panel_bg;
	RLColor panel_text;
	RLColor panel_dim;
	RLColor overlay;
	RLColor fg_subtle;
	RLColor palette_red;
	RLColor palette_green;
	RLColor palette_yellow;
	RLColor palette_blue;
	RLColor palette_purple;
	RLColor palette_cyan;
}

struct ConsoleSpan
{
	usz start;
	usz len;
	RLColor fg;
	RLColor bg;
	AnsiColor fg_token;
	AnsiColor bg_token;
	uint attrs;
}

struct ConsoleStyle
{
	RLColor fg;
	RLColor bg;
	AnsiColor fg_token;
	AnsiColor bg_token;
	bool fg_set;
	bool bg_set;
	uint attrs;
}

enum ConsoleStream : int
{
	COMMAND,
	STDOUT,
	STDERR,
}

struct ConsoleLine
{
	String text;
	ConsoleStream stream;
	ConsoleSpan* spans;
	int span_count;
}

enum ConsoleAnsiState : int
{
	TEXT,
	ESCAPE,
	CSI,
	OSC,
	OSC_ESCAPE,
}

struct ConsoleStreamState
{
	DString pending;
	int ansi_state;
	bool pending_cr;
	char[64] csi;
	int csi_len;
	List{ConsoleSpan} spans;
	ConsoleStyle style;
	usz span_start;
}

struct ConsoleBuffer
{
	Allocator allocator;
	List{ConsoleLine} lines;
	sz first;
	usz total_bytes;
	int max_lines;
	usz max_bytes;
	int revision;
	bool truncated;
	bool render_ansi;
	bool show_headers;
	ConsoleStreamState[2] streams;
	AnsiPalette ansi_palette;
}

fn void ConsoleBuffer.init(
	&self,
	Allocator allocator,
	int max_lines = DEFAULT_MAX_LINES,
	usz max_bytes = DEFAULT_MAX_BYTES
)
{
	self.allocator = allocator;
	self.lines.init(allocator);
	self.first = 0;
	self.total_bytes = 0;
	self.max_lines = max_lines > 0 ? max_lines : 1;
	self.max_bytes = max_bytes;
	self.revision = 0;
	self.truncated = false;
	self.render_ansi = true;
	self.show_headers = true;
	self.ansi_palette = ansi_palette_current();
	for (int i = 0; i < 2; i++)
	{
		self.streams[i].pending.init(allocator);
		self.streams[i].ansi_state = (int)ConsoleAnsiState.TEXT;
		self.streams[i].pending_cr = false;
		self.streams[i].csi_len = 0;
		self.streams[i].spans.init(allocator);
		self.streams[i].style = { };
		self.streams[i].span_start = 0;
	}
}

fn void ConsoleBuffer.set_render_ansi(&self, bool enabled)
{
	if (self.render_ansi == enabled) return;
	self.render_ansi = enabled;
	if (!enabled)
	{
		for (int i = 0; i < 2; i++)
		{
			self.streams[i].spans.clear();
			self.streams[i].style = { };
			self.streams[i].span_start = (usz)self.streams[i].pending.len();
		}
	}
}

fn void ConsoleBuffer.set_show_headers(&self, bool enabled)
{
	self.show_headers = enabled;
}

fn void ConsoleBuffer.set_limits(&self, int max_lines, usz max_bytes)
{
	int lines = max_lines > 0 ? max_lines : 1;
	if (self.max_lines == lines && self.max_bytes == max_bytes) return;
	self.max_lines = lines;
	self.max_bytes = max_bytes;
	self.trim();
}

fn sz ConsoleBuffer.line_count(&self)
{
	return self.lines.len() - self.first;
}

fn ConsoleLine* ConsoleBuffer.line_at(&self, sz index)
{
	self.sync_theme();
	if (index < 0 || index >= self.line_count()) return null;
	return &self.lines[self.first + index];
}

fn void ConsoleBuffer.sync_theme(&self)
{
	AnsiPalette pal = ansi_palette_current();
	if (ansi_palette_same(self.ansi_palette, pal)) return;
	self.ansi_palette = pal;
	for (sz li = self.first; li < self.lines.len(); li++)
	{
		ConsoleLine* line = &self.lines[li];
		if (!line.spans) continue;
		for (int i = 0; i < line.span_count; i++)
		{
			ConsoleSpan* span = &line.spans[i];
			if (span.fg_token.kind != AnsiColorKind.NONE) span.fg = ansi_color_rgb(span.fg_token);
			if (span.bg_token.kind != AnsiColorKind.NONE) span.bg = ansi_color_rgb(span.bg_token);
		}
	}
	for (int s = 0; s < 2; s++)
	{
		ConsoleStreamState* state = &self.streams[s];
		for (sz i = 0; i < state.spans.len(); i++)
		{
			ConsoleSpan* span = &state.spans[i];
			if (span.fg_token.kind != AnsiColorKind.NONE) span.fg = ansi_color_rgb(span.fg_token);
			if (span.bg_token.kind != AnsiColorKind.NONE) span.bg = ansi_color_rgb(span.bg_token);
		}
		if (state.style.fg_set && state.style.fg_token.kind != AnsiColorKind.NONE)
		{
			state.style.fg = ansi_color_rgb(state.style.fg_token);
		}
		if (state.style.bg_set && state.style.bg_token.kind != AnsiColorKind.NONE)
		{
			state.style.bg = ansi_color_rgb(state.style.bg_token);
		}
	}
}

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

fn void ConsoleBuffer.compact(&self)
{
	List{ConsoleLine} compacted;
	compacted.init(self.allocator, self.line_count());
	for (sz i = self.first; i < self.lines.len(); i++) compacted.push(self.lines[i]);
	self.lines.free();
	self.lines = compacted;
	self.first = 0;
}

fn void ConsoleBuffer.trim(&self)
{
	while (self.line_count() > (sz)self.max_lines
		|| (self.max_bytes > 0 && self.total_bytes > self.max_bytes && self.line_count() > 1))
	{
		ConsoleLine* line = &self.lines[self.first];
		usz length        = line.text.len;
		if (length > 0) line.text.free(self.allocator);
		if (line.spans) alloc::free(self.allocator, line.spans);
		line.text = "";
		line.spans = null;
		line.span_count = 0;
		if (length <= self.total_bytes)
		{
			self.total_bytes -= length;
		}
		else
		{
			self.total_bytes = 0;
		}
		self.first++;
		self.revision++;
		self.truncated = true;
	}
	if (self.first > 0 && self.first >= self.lines.len())
	{
		self.lines.clear();
		self.first = 0;
	}
	else if (self.first >= COMPACT_THRESHOLD && self.first * 2 >= self.lines.len())
	{
		self.compact();
	}
}

fn void ConsoleBuffer.push_line(&self, ConsoleStream stream, String text, ConsoleSpan* spans, int span_count)
{
	self.lines.push({ .text = text, .stream = stream, .spans = spans, .span_count = span_count });
	self.revision++;
	self.total_bytes += text.len;
	self.trim();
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

fn RLColor ansi_basic(int index, bool bright)
{
	Theme* t = theme::current();
	RLColor color;
	switch (index)
	{
		case 0:
			color = t.overlay;
		case 1:
			color = t.palette_red;
		case 2:
			color = t.palette_green;
		case 3:
			color = t.palette_yellow;
		case 4:
			color = t.palette_blue;
		case 5:
			color = t.palette_purple;
		case 6:
			color = t.palette_cyan;
		default:
			color = t.fg_subtle;
	}
	if (!bright) return color;
	if (index == 0) return t.panel_dim;
	if (index == 7) return t.panel_text;
	return theme::mix(color, t.panel_text, t.light ? 0.18f : 0.32f);
}

fn RLColor ansi_256(int index)
{
	if (index < 0) index = 0;
	if (index < 16) return ansi_basic(index & 7, index >= 8);
	if (index < 232)
	{
		int value = index - 16;
		int r     = value / 36;
		int g     = (value / 6) % 6;
		int b     = value % 6;
		return (RLColor) {
			(char)(r == 0 ? 0 : 55 + r * 40),
			(char)(g == 0 ? 0 : 55 + g * 40),
			(char)(b == 0 ? 0 : 55 + b * 40),
			255
		};
	}
	int gray = 8 + (index - 232) * 10;
	return (RLColor) { (char)gray, (char)gray, (char)gray, 255 };
}

fn RLColor ansi_truecolor(int r, int g, int b)
{
	if (r < 0) r = 0;
	if (g < 0) g = 0;
	if (b < 0) b = 0;
	if (r > 255) r = 255;
	if (g > 255) g = 255;
	if (b > 255) b = 255;
	return (RLColor) { (char)r, (char)g, (char)b, 255 };
}

fn AnsiColor ansi_basic_token(int index, bool bright)
{
	if (index < 0) index = 0;
	index &= 7;
	return { .kind = AnsiColorKind.BASIC, .index = index + (bright ? 8 : 0) };
}

fn AnsiColor ansi_indexed_token(int index)
{
	if (index < 0) index = 0;
	if (index > 255) index = 255;
	return { .kind = AnsiColorKind.INDEXED, .index = index };
}

fn AnsiColor ansi_rgb_token(int r, int g, int b)
{
	if (r < 0) r = 0;
	if (g < 0) g = 0;
	if (b < 0) b = 0;
	if (r > 255) r = 255;
	if (g > 255) g = 255;
	if (b > 255) b = 255;
	return { .kind = AnsiColorKind.RGB, .r = (char)r, .g = (char)g, .b = (char)b };
}

fn RLColor ansi_color_rgb(AnsiColor color)
{
	switch (color.kind)
	{
		case AnsiColorKind.BASIC:
			return ansi_basic(color.index & 7, color.index >= 8);
		case AnsiColorKind.INDEXED:
			return ansi_256(color.index);
		case AnsiColorKind.RGB:
			return ansi_truecolor((int)color.r & 0xFF, (int)color.g & 0xFF, (int)color.b & 0xFF);
		case AnsiColorKind.NONE:
			return { };
	}
}

fn bool ansi_same_color(RLColor a, RLColor b)
{
	return a[0] == b[0] && a[1] == b[1] && a[2] == b[2] && a[3] == b[3];
}

fn AnsiPalette ansi_palette_current()
{
	Theme* t = theme::current();
	return {
		.light = t.light,
		.panel_bg = t.panel_bg,
		.panel_text = t.panel_text,
		.panel_dim = t.panel_dim,
		.overlay = t.overlay,
		.fg_subtle = t.fg_subtle,
		.palette_red = t.palette_red,
		.palette_green = t.palette_green,
		.palette_yellow = t.palette_yellow,
		.palette_blue = t.palette_blue,
		.palette_purple = t.palette_purple,
		.palette_cyan = t.palette_cyan,
	};
}

fn bool ansi_palette_same(AnsiPalette a, AnsiPalette b)
{
	return a.light == b.light && ansi_same_color(
		a.panel_bg,
		b.panel_bg
	) && ansi_same_color(
		a.panel_text,
		b.panel_text
	) && ansi_same_color(
		a.panel_dim,
		b.panel_dim
	) && ansi_same_color(
		a.overlay,
		b.overlay
	) && ansi_same_color(
		a.fg_subtle,
		b.fg_subtle
	) && ansi_same_color(
		a.palette_red,
		b.palette_red
	) && ansi_same_color(
		a.palette_green,
		b.palette_green
	) && ansi_same_color(
		a.palette_yellow,
		b.palette_yellow
	) && ansi_same_color(
		a.palette_blue,
		b.palette_blue
	) && ansi_same_color(a.palette_purple, b.palette_purple) && ansi_same_color(a.palette_cyan, b.palette_cyan);
}

fn RLColor console_span_fg_color(ConsoleSpan* span)
{
	if (span.fg_token.kind != AnsiColorKind.NONE) return ansi_color_rgb(span.fg_token);
	return span.fg;
}

fn RLColor console_span_bg_color(ConsoleSpan* span)
{
	if (span.bg_token.kind != AnsiColorKind.NONE) return ansi_color_rgb(span.bg_token);
	return span.bg;
}

const float ANSI_MIN_CONTRAST = 4.5f;

fn RLColor ansi_readable_color(RLColor color, RLColor background, float min_ratio = ANSI_MIN_CONTRAST)
{
	if (((int)color[3] & 0xFF) == 0) return color;
	RLColor opaque = { color[0], color[1], color[2], 255 };
	return theme::ensure_contrast(opaque, background, min_ratio);
}

fn RLColor ansi_readable_background(RLColor color, RLColor panel_bg)
{
	if (((int)color[3] & 0xFF) == 0) return color;
	RLColor opaque = { color[0], color[1], color[2], 255 };
	if (theme::contrast(opaque, panel_bg) >= 1.2f) return opaque;
	RLColor target = theme::best_ink(panel_bg);
	for (int i = 1; i <= 8; i++)
	{
		RLColor mixed = theme::mix(opaque, target, (float)i / 12.0f);
		mixed[3] = 255;
		if (theme::contrast(mixed, panel_bg) >= 1.2f) return mixed;
	}
	return target;
}

fn void ConsoleBuffer.close_span(&self, int index)
{
	ConsoleStreamState* state = &self.streams[index];
	if ((usz)state.pending.len() <= state.span_start) return;
	bool styled = state.style.fg_set || state.style.bg_set || state.style.attrs != 0;
	if (!styled)
	{
		state.span_start = (usz)state.pending.len();
		return;
	}
	state.spans.push(
		{
			.start = state.span_start,
			.len = (usz)state.pending.len() - state.span_start,
			.fg = state.style.fg,
			.bg = state.style.bg,
			.fg_token = state.style.fg_token,
			.bg_token = state.style.bg_token,
			.attrs = state.style.attrs,
		}
	);
	state.span_start = (usz)state.pending.len();
}

fn void ConsoleBuffer.apply_sgr(&self, int index, String params)
{
	ConsoleStreamState* state = &self.streams[index];
	self.close_span(index);
	int[32] values;
	int count = 0;
	if (params.len == 0)
	{
		values[0] = 0;
		count = 1;
	}
	else
	{
		int value = 0;
		for (usz i = 0; i < params.len && count < 32; i++)
		{
			char c = params[i];
			if (c >= '0' && c <= '9')
			{
				value = value * 10 + (int)(c - '0');
			}
			else if (c == ';')
			{
				values[count] = value;
				count++;
				value = 0;
			}
		}
		if (count < 32)
		{
			values[count] = value;
			count++;
		}
	}
	for (int i = 0; i < count; i++)
	{
		int value = values[i];
		if (value == 0)
		{
			state.style = { };
		}
		else if (value == 1)
		{
			state.style.attrs |= SPAN_BOLD;
		}
		else if (value == 2)
		{
			state.style.attrs |= SPAN_DIM;
		}
		else if (value == 4)
		{
			state.style.attrs |= SPAN_UNDERLINE;
		}
		else if (value == 22)
		{
			state.style.attrs &= ~(SPAN_BOLD | SPAN_DIM);
		}
		else if (value == 24)
		{
			state.style.attrs &= ~SPAN_UNDERLINE;
		}
		else if (value >= 30 && value <= 37)
		{
			state.style.fg_token = ansi_basic_token(value - 30, false);
			state.style.fg = ansi_color_rgb(state.style.fg_token);
			state.style.fg_set = true;
		}
		else if (value == 39)
		{
			state.style.fg = { };
			state.style.fg_token = { };
			state.style.fg_set = false;
		}
		else if (value >= 40 && value <= 47)
		{
			state.style.bg_token = ansi_basic_token(value - 40, false);
			state.style.bg = ansi_color_rgb(state.style.bg_token);
			state.style.bg_set = true;
		}
		else if (value == 49)
		{
			state.style.bg = { };
			state.style.bg_token = { };
			state.style.bg_set = false;
		}
		else if (value >= 90 && value <= 97)
		{
			state.style.fg_token = ansi_basic_token(value - 90, true);
			state.style.fg = ansi_color_rgb(state.style.fg_token);
			state.style.fg_set = true;
		}
		else if (value >= 100 && value <= 107)
		{
			state.style.bg_token = ansi_basic_token(value - 100, true);
			state.style.bg = ansi_color_rgb(state.style.bg_token);
			state.style.bg_set = true;
		}
		else if ((value == 38 || value == 48) && i + 1 < count)
		{
			AnsiColor token = { };
			RLColor color   = { };
			bool have_color = false;
			if (values[i + 1] == 5 && i + 2 < count)
			{
				token = ansi_indexed_token(values[i + 2]);
				color = ansi_color_rgb(token);
				i += 2;
				have_color = true;
			}
			else if (values[i + 1] == 2 && i + 4 < count)
			{
				token = ansi_rgb_token(values[i + 2], values[i + 3], values[i + 4]);
				color = ansi_color_rgb(token);
				i += 4;
				have_color = true;
			}
			if (have_color)
			{
				if (value == 38)
				{
					state.style.fg = color;
					state.style.fg_token = token;
					state.style.fg_set = true;
				}
				else
				{
					state.style.bg = color;
					state.style.bg_token = token;
					state.style.bg_set = true;
				}
			}
		}
	}
	state.span_start = (usz)state.pending.len();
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

fn void ConsoleBuffer.clear(&self)
{
	for (sz i = self.first; i < self.lines.len(); i++)
	{
		if (self.lines[i].text.len > 0) self.lines[i].text.free(self.allocator);
		if (self.lines[i].spans) alloc::free(self.allocator, self.lines[i].spans);
		self.lines[i].spans = null;
		self.lines[i].span_count = 0;
	}
	self.lines.clear();
	self.first = 0;
	self.total_bytes = 0;
	self.revision++;
	self.truncated = false;
	for (int i = 0; i < 2; i++)
	{
		self.streams[i].pending.clear();
		self.streams[i].ansi_state = (int)ConsoleAnsiState.TEXT;
		self.streams[i].pending_cr = false;
		self.streams[i].csi_len = 0;
		self.streams[i].spans.clear();
		self.streams[i].style = { };
		self.streams[i].span_start = 0;
	}
}

fn void ConsoleBuffer.destroy(&self)
{
	self.clear();
	for (int i = 0; i < 2; i++)
	{
		self.streams[i].pending.free();
		self.streams[i].spans.free();
	}
	self.lines.free();
}