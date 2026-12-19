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
	return {
		.x = panel.x + 1.0f,
		.y = panel.y + header,
		.width = panel.width - 2.0f,
		.height = panel.height - header - 1.0f,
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

fn bool ConsolePanel.update_terminal_input(&self, Console* console, keymap::Keymap* keymap, EditorMetrics metrics)
{
	Rect area = self.terminal_rect();
	int cols  = terminal_cols(area, metrics);
	int rows  = terminal_rows(area, metrics);
	if (!console.pty.running)
	{
		if (!console.start_terminal(cols, rows))
		{
			console.buffer.append_stderr(console.pty.error);
			console.buffer.append_stderr("\n");
			console.buffer.flush();
			return false;
		}
	}
	console.resize_terminal(cols, rows);

	bool ctrl  = ctrl_down();
	bool super = super_down();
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
	if (ctrl && shift_down() && keymap.pressed((int)commands::CommandId.CONSOLE_COPY, commands::CTX_CONSOLE))
	{
		@pool()
		{
			String text = console.terminal.copy_text(tmem);
			rl::set_clipboard_text(text.zstr_tcopy());
		};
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
		String clip = rl::get_clipboard_text().str_view();
		if (clip.len > 0) console.pty.write(clip);
		drain_chars();
		return false;
	}
	if (ctrl)
	{
		for (int i = 0; i < 26; i++)
		{
			if (i == 2 || i == 21) continue;
			if (!rl::is_key_pressed((rl::RLKeyboardKey)(65 + i))) continue;
			char[1] code = { (char)(i + 1) };
			console.pty.write((String)code[0:1]);
		}
	}

	if (rl::is_key_pressed(rl::RLKeyboardKey.ENTER) || rl::is_key_pressed(rl::RLKeyboardKey.KP_ENTER))
	{
		console.pty.write("\r");
	}
	else if (rl::is_key_pressed(rl::RLKeyboardKey.BACKSPACE) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
	{
		console.pty.write("\x7f");
	}
	else if (rl::is_key_pressed(rl::RLKeyboardKey.TAB) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.TAB))
	{
		console.pty.write(shift_down() ? "\x1b[Z" : "\t");
	}
	else if (rl::is_key_pressed(rl::RLKeyboardKey.DELETE))
	{
		console.pty.write("\x1b[3~");
	}
	else if (rl::is_key_pressed(rl::RLKeyboardKey.UP) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.UP))
	{
		console.pty.write("\x1b[A");
	}
	else if (rl::is_key_pressed(rl::RLKeyboardKey.DOWN) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.DOWN))
	{
		console.pty.write("\x1b[B");
	}
	else if (rl::is_key_pressed(rl::RLKeyboardKey.RIGHT) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.RIGHT))
	{
		console.pty.write("\x1b[C");
	}
	else if (rl::is_key_pressed(rl::RLKeyboardKey.LEFT) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.LEFT))
	{
		console.pty.write("\x1b[D");
	}
	else if (rl::is_key_pressed(rl::RLKeyboardKey.HOME))
	{
		console.pty.write("\x1b[H");
	}
	else if (rl::is_key_pressed(rl::RLKeyboardKey.END))
	{
		console.pty.write("\x1b[F");
	}
	else if (rl::is_key_pressed(rl::RLKeyboardKey.PAGE_UP))
	{
		console.pty.write("\x1b[5~");
	}
	else if (rl::is_key_pressed(rl::RLKeyboardKey.PAGE_DOWN))
	{
		console.pty.write("\x1b[6~");
	}
	else if (rl::is_key_pressed(rl::RLKeyboardKey.INSERT))
	{
		console.pty.write("\x1b[2~");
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
		if (len > 0) console.pty.write((String)text[0:(usz)len]);
	}
	else
	{
		drain_chars();
	}
	return false;
}