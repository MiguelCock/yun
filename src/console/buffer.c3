module yun::console;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import std::core::mem::alloc;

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