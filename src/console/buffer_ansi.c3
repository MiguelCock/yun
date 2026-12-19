module yun::console;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import yun::theme;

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