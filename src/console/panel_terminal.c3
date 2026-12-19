module yun::console;

import raylib6::rl;
import std::math::geometry;
import yun::commands;
import yun::editor;
import yun::keymap;
import yun::ui;

fn Rect ConsolePanel.terminal_rect(&self)
{
	Rect panel   = self.rect();
	float header = ui::pxf(HEADER_HEIGHT);
	float path   = ui::pxf(PATH_HEIGHT);
	return {
		.x = panel.x + 1.0f,
		.y = panel.y + header + path,
		.width = panel.width - 2.0f,
		.height = panel.height - header - path - 1.0f,
	};
}

fn int terminal_cols(Rect area, EditorMetrics metrics)
{
	if (metrics.char_width <= 0.0f) return 80;
	int cols = (int)(area.width / metrics.char_width);
	return cols > 0 ? cols : 1;
}

fn int terminal_rows(Rect area, EditorMetrics metrics)
{
	if (metrics.line_height <= 0.0f) return 24;
	int rows = (int)(area.height / metrics.line_height);
	return rows > 0 ? rows : 1;
}

fn int terminal_encode(int codepoint, char[] buffer)
{
	if (codepoint < 0x80)
	{
		buffer[0] = (char)codepoint;
		return 1;
	}
	if (codepoint < 0x800)
	{
		buffer[0] = (char)(0xC0 | (codepoint >> 6));
		buffer[1] = (char)(0x80 | (codepoint & 0x3F));
		return 2;
	}
	if (codepoint < 0x10000)
	{
		buffer[0] = (char)(0xE0 | (codepoint >> 12));
		buffer[1] = (char)(0x80 | ((codepoint >> 6) & 0x3F));
		buffer[2] = (char)(0x80 | (codepoint & 0x3F));
		return 3;
	}
	buffer[0] = (char)(0xF0 | (codepoint >> 18));
	buffer[1] = (char)(0x80 | ((codepoint >> 12) & 0x3F));
	buffer[2] = (char)(0x80 | ((codepoint >> 6) & 0x3F));
	buffer[3] = (char)(0x80 | (codepoint & 0x3F));
	return 4;
}

fn bool alt_down()
{
	return rl::is_key_down(rl::RLKeyboardKey.LEFT_ALT) || rl::is_key_down(rl::RLKeyboardKey.RIGHT_ALT);
}

fn String terminal_key_sequence(ConsoleTerminal* terminal, rl::RLKeyboardKey key, bool shift, bool ctrl, bool super)
{
	if (ctrl || super) return "";
	bool app = terminal.application_cursor;
	switch (key)
	{
		case rl::RLKeyboardKey.ENTER:
		case rl::RLKeyboardKey.KP_ENTER:
			return "\r";
		case rl::RLKeyboardKey.BACKSPACE:
			return "\x7f";
		case rl::RLKeyboardKey.TAB:
			return shift ? "\x1b[Z" : "\t";
		case rl::RLKeyboardKey.DELETE:
			return "\x1b[3~";
		case rl::RLKeyboardKey.UP:
			return app ? "\x1bOA" : "\x1b[A";
		case rl::RLKeyboardKey.DOWN:
			return app ? "\x1bOB" : "\x1b[B";
		case rl::RLKeyboardKey.RIGHT:
			return app ? "\x1bOC" : "\x1b[C";
		case rl::RLKeyboardKey.LEFT:
			return app ? "\x1bOD" : "\x1b[D";
		case rl::RLKeyboardKey.HOME:
			return app ? "\x1bOH" : "\x1b[H";
		case rl::RLKeyboardKey.END:
			return app ? "\x1bOF" : "\x1b[F";
		case rl::RLKeyboardKey.PAGE_UP:
			return "\x1b[5~";
		case rl::RLKeyboardKey.PAGE_DOWN:
			return "\x1b[6~";
		case rl::RLKeyboardKey.INSERT:
			return "\x1b[2~";
		case rl::RLKeyboardKey.F1:
			return "\x1bOP";
		case rl::RLKeyboardKey.F2:
			return "\x1bOQ";
		case rl::RLKeyboardKey.F3:
			return "\x1bOR";
		case rl::RLKeyboardKey.F4:
			return "\x1bOS";
		case rl::RLKeyboardKey.F5:
			return "\x1b[15~";
		case rl::RLKeyboardKey.F6:
			return "\x1b[17~";
		case rl::RLKeyboardKey.F7:
			return "\x1b[18~";
		case rl::RLKeyboardKey.F8:
			return "\x1b[19~";
		case rl::RLKeyboardKey.F9:
			return "\x1b[20~";
		case rl::RLKeyboardKey.F10:
			return "\x1b[21~";
		case rl::RLKeyboardKey.F11:
			return "\x1b[23~";
		case rl::RLKeyboardKey.F12:
			return "\x1b[24~";
		default:
			return "";
	}
}

fn void ConsolePanel.paste_terminal(&self, Console* console)
{
	String clip = rl::get_clipboard_text().str_view();
	if (clip.len == 0) return;
	if (console.terminal.bracketed_paste)
	{
		console.pty.write("\x1b[200~");
		console.pty.write(clip);
		console.pty.write("\x1b[201~");
	}
	else
	{
		console.pty.write(clip);
	}
	self.pinned = self.auto_scroll;
}

fn bool ConsolePanel.update_terminal_input(&self, Console* console, keymap::Keymap* keymap, EditorMetrics metrics)
{
	Rect area = self.terminal_rect();
	int cols  = terminal_cols(area, metrics);
	int rows  = terminal_rows(area, metrics);
	if (!console.pty.running)
	{
		if (!console.start_terminal(cols, rows))
		{
			drain_chars();
			return false;
		}
	}
	console.resize_terminal(cols, rows);

	bool ctrl  = ctrl_down();
	bool shift = shift_down();
	bool super = super_down();
	bool alt   = alt_down();
	if (ctrl && rl::is_key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		self.exit_requested = true;
		drain_chars();
		return true;
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		console.pty.write("\x1b");
		drain_chars();
		return false;
	}
	if (ctrl && shift && keymap.pressed((int)commands::CommandId.CONSOLE_COPY, commands::CTX_CONSOLE))
	{
		self.copy_selection_or_all(console);
		drain_chars();
		return false;
	}
	if (ctrl && rl::is_key_pressed(rl::RLKeyboardKey.C))
	{
		console.pty.write("\x03");
		drain_chars();
		return false;
	}
	if (keymap.pressed((int)commands::CommandId.CONSOLE_PASTE, commands::CTX_CONSOLE))
	{
		self.paste_terminal(console);
		drain_chars();
		return false;
	}
	if (shift && (rl::is_key_pressed(
		rl::RLKeyboardKey.PAGE_UP
	) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.PAGE_UP)))
	{
		self.pinned = false;
		self.scroll_by(console, metrics, -self.visible_rows_for(console, metrics));
		drain_chars();
		return false;
	}
	if (shift && (rl::is_key_pressed(
		rl::RLKeyboardKey.PAGE_DOWN
	) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.PAGE_DOWN)))
	{
		self.scroll_by(console, metrics, self.visible_rows_for(console, metrics));
		drain_chars();
		return false;
	}
	if (ctrl && !super)
	{
		for (int i = 0; i < 26; i++)
		{
			if (!rl::is_key_pressed((rl::RLKeyboardKey)(65 + i))) continue;
			char[1] code = { (char)(i + 1) };
			console.pty.write((String)code[0:1]);
			self.pinned = self.auto_scroll;
		}
	}

	rl::RLKeyboardKey pressed = rl::RLKeyboardKey.NONE;
	rl::RLKeyboardKey[13] keys = {
		rl::RLKeyboardKey.ENTER,
		rl::RLKeyboardKey.KP_ENTER,
		rl::RLKeyboardKey.BACKSPACE,
		rl::RLKeyboardKey.TAB,
		rl::RLKeyboardKey.DELETE,
		rl::RLKeyboardKey.UP,
		rl::RLKeyboardKey.DOWN,
		rl::RLKeyboardKey.RIGHT,
		rl::RLKeyboardKey.LEFT,
		rl::RLKeyboardKey.HOME,
		rl::RLKeyboardKey.END,
		rl::RLKeyboardKey.PAGE_UP,
		rl::RLKeyboardKey.PAGE_DOWN,
	};
	foreach (key : keys)
	{
		if (rl::is_key_pressed(key) || rl::is_key_pressed_repeat(key))
		{
			pressed = key;
			break;
		}
	}
	if (pressed == rl::RLKeyboardKey.NONE)
	{
		if (rl::is_key_pressed(rl::RLKeyboardKey.INSERT)) pressed = rl::RLKeyboardKey.INSERT;
	}
	if (pressed == rl::RLKeyboardKey.NONE)
	{
		rl::RLKeyboardKey[12] funcs = {
			rl::RLKeyboardKey.F1,
			rl::RLKeyboardKey.F2,
			rl::RLKeyboardKey.F3,
			rl::RLKeyboardKey.F4,
			rl::RLKeyboardKey.F5,
			rl::RLKeyboardKey.F6,
			rl::RLKeyboardKey.F7,
			rl::RLKeyboardKey.F8,
			rl::RLKeyboardKey.F9,
			rl::RLKeyboardKey.F10,
			rl::RLKeyboardKey.F11,
			rl::RLKeyboardKey.F12,
		};
		foreach (key : funcs)
		{
			if (rl::is_key_pressed(key))
			{
				pressed = key;
				break;
			}
		}
	}
	if (pressed != rl::RLKeyboardKey.NONE)
	{
		String seq = terminal_key_sequence(&console.terminal, pressed, shift, ctrl, super);
		if (seq.len > 0)
		{
			console.pty.write(seq);
			self.pinned = self.auto_scroll;
		}
	}

	if (!ctrl && !super)
	{
		char[256] text;
		int len       = 0;
		int codepoint = rl::get_char_pressed();
		while (codepoint != 0)
		{
			char[4] encoded;
			int count = terminal_encode(codepoint, encoded[0:4]);
			if (len + count <= (int)text.len)
			{
				for (int i = 0; i < count; i++) text[len + i] = encoded[i];
				len += count;
			}
			codepoint = rl::get_char_pressed();
		}
		if (len > 0)
		{
			if (alt) console.pty.write("\x1b");
			console.pty.write((String)text[0:(usz)len]);
			self.pinned = self.auto_scroll;
		}
	}
	else
	{
		drain_chars();
	}
	return false;
}