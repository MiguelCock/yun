module yun::console;

import raylib6::rl;

struct TermSgrOp
{
	int[8] sub;
	int count;
}

fn void ConsoleTerminal.apply_sgr_code(&self, int code)
{
	if (code == 0)
	{
		self.fg_token = { };
		self.bg_token = { };
		self.fg = self.default_fg;
		self.bg = self.default_bg;
		self.attrs = 0;
	}
	else if (code == 1)
	{
		self.attrs |= TERM_BOLD;
	}
	else if (code == 2)
	{
		self.attrs |= TERM_DIM;
	}
	else if (code == 4)
	{
		self.attrs |= TERM_UNDERLINE;
	}
	else if (code == 7)
	{
		self.attrs |= TERM_INVERSE;
	}
	else if (code == 22)
	{
		self.attrs &= ~(TERM_BOLD | TERM_DIM);
	}
	else if (code == 24)
	{
		self.attrs &= ~TERM_UNDERLINE;
	}
	else if (code == 27)
	{
		self.attrs &= ~TERM_INVERSE;
	}
	else if (code >= 30 && code <= 37)
	{
		self.fg_token = ansi_basic_token(code - 30, false);
		self.fg = ansi_color_rgb(self.fg_token);
	}
	else if (code == 39)
	{
		self.fg_token = { };
		self.fg = self.default_fg;
	}
	else if (code >= 40 && code <= 47)
	{
		self.bg_token = ansi_basic_token(code - 40, false);
		self.bg = ansi_color_rgb(self.bg_token);
	}
	else if (code == 49)
	{
		self.bg_token = { };
		self.bg = self.default_bg;
	}
	else if (code >= 90 && code <= 97)
	{
		self.fg_token = ansi_basic_token(code - 90, true);
		self.fg = ansi_color_rgb(self.fg_token);
	}
	else if (code >= 100 && code <= 107)
	{
		self.bg_token = ansi_basic_token(code - 100, true);
		self.bg = ansi_color_rgb(self.bg_token);
	}
}

fn void ConsoleTerminal.set_sgr_color(&self, bool foreground, AnsiColor token)
{
	RLColor color = ansi_color_rgb(token);
	if (foreground)
	{
		self.fg_token = token;
		self.fg = color;
	}
	else
	{
		self.bg_token = token;
		self.bg = color;
	}
}

fn void ConsoleTerminal.sgr(&self, String seq)
{
	if (seq.len == 0)
	{
		self.apply_sgr_code(0);
		return;
	}
	TermSgrOp[16] ops;
	int op_count = 0;
	usz start    = 0;
	while (start <= seq.len && op_count < 16)
	{
		usz end = start;
		while (end < seq.len && seq[end] != ';') end++;
		TermSgrOp op = { };
		String chunk = seq[start:end - start];
		if (chunk.len == 0)
		{
			op.sub[0] = 0;
			op.count = 1;
		}
		else
		{
			usz part_start = 0;
			while (part_start <= chunk.len && op.count < 8)
			{
				usz part_end = part_start;
				while (part_end < chunk.len && chunk[part_end] != ':') part_end++;
				int value = 0;
				for (usz k = part_start; k < part_end; k++)
				{
					char c = chunk[k];
					if (c < '0' || c > '9') continue;
					value = value * 10 + (int)(c - '0');
					if (value > 99999) value = 99999;
				}
				op.sub[op.count] = value;
				op.count++;
				if (part_end >= chunk.len) break;
				part_start = part_end + 1;
				if (part_start == chunk.len && op.count < 8)
				{
					op.sub[op.count] = 0;
					op.count++;
					break;
				}
			}
		}
		ops[op_count] = op;
		op_count++;
		if (end >= seq.len) break;
		start = end + 1;
	}
	int index = 0;
	while (index < op_count)
	{
		TermSgrOp op = ops[index];
		if (op.count == 0)
		{
			self.apply_sgr_code(0);
			index++;
			continue;
		}
		int code = op.sub[0];
		if ((code == 38 || code == 48) && op.count >= 2)
		{
			bool foreground = code == 38;
			int mode        = op.sub[1];
			if (mode == 5 && op.count >= 3)
			{
				self.set_sgr_color(foreground, ansi_indexed_token(op.sub[2]));
			}
			else if (mode == 2)
			{
				int r         = 0;
				int g         = 0;
				int b         = 0;
				bool complete = false;
				if (op.count >= 6)
				{
					r = op.sub[3];
					g = op.sub[4];
					b = op.sub[5];
					complete = true;
				}
				else if (op.count >= 5)
				{
					r = op.sub[2];
					g = op.sub[3];
					b = op.sub[4];
					complete = true;
				}
				if (complete) self.set_sgr_color(foreground, ansi_rgb_token(r, g, b));
			}
			index++;
			continue;
		}
		if ((code == 38 || code == 48) && op.count == 1)
		{
			bool foreground = code == 38;
			bool handled    = false;
			if (index + 1 < op_count && ops[index + 1].count == 1)
			{
				int mode = ops[index + 1].sub[0];
				if (mode == 5 && index + 2 < op_count && ops[index + 2].count == 1)
				{
					self.set_sgr_color(foreground, ansi_indexed_token(ops[index + 2].sub[0]));
					index += 3;
					handled = true;
				}
				else if (mode == 2 && index + 4 < op_count && ops[index + 2].count == 1 && ops[index + 3].count == 1
					&& ops[index + 4].count == 1)
				{
					self.set_sgr_color(
						foreground,
						ansi_rgb_token(ops[index + 2].sub[0], ops[index + 3].sub[0], ops[index + 4].sub[0])
					);
					index += 5;
					handled = true;
				}
			}
			if (handled) continue;
			index++;
			continue;
		}
		self.apply_sgr_code(code);
		index++;
	}
}