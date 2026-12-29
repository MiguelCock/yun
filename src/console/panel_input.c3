module yun::console;

import raylib6::rl;
import std::core::ascii;
import yun::commands;
import yun::editor;
import yun::keymap;
import yun::ui;

fn bool ctrl_down()
{
	return rl::is_key_down(rl::RLKeyboardKey.LEFT_CONTROL) || rl::is_key_down(rl::RLKeyboardKey.RIGHT_CONTROL);
}

fn bool shift_down()
{
	return rl::is_key_down(rl::RLKeyboardKey.LEFT_SHIFT) || rl::is_key_down(rl::RLKeyboardKey.RIGHT_SHIFT);
}

fn bool super_down()
{
	return rl::is_key_down(rl::RLKeyboardKey.LEFT_SUPER) || rl::is_key_down(rl::RLKeyboardKey.RIGHT_SUPER);
}

fn void drain_chars()
{
	while (rl::get_char_pressed() != 0)
	{
	}
}

fn void ConsolePanel.paste(&self, Console* console)
{
	String clip = rl::get_clipboard_text().str_view();
	usz end     = 0;
	while (end < clip.len && clip[end] != '\n' && clip[end] != '\r') end++;
	console.input.insert_string(clip[0:end]);
}

fn bool console_prefix_match(String entry, String input, bool fold)
{
	if (entry.len <= input.len) return false;
	for (usz i = 0; i < input.len; i++)
	{
		char a = entry[i];
		char b = input[i];
		if (fold)
		{
			a = ascii::to_lower(a);
			b = ascii::to_lower(b);
		}
		if (a != b) return false;
	}
	return true;
}

fn void ConsolePanel.refresh_completion(&self, Console* console)
{
	self.completion_active = false;
	self.completion_index = -1;
	if (!self.completion_enabled || self.completion_dismissed || console.history.browsing) return;
	if (console.input.cursor != console.input.len() || console.input.len() == 0) return;
	String input =  console.input.text_view();
	int found    = -1;
	for (int pass = 0; pass < 2 && found < 0; pass++)
	{
		bool fold = pass == 1;
		for (sz i = console.history.entries.len() - 1; i >= 0; i--)
		{
			String entry = console.history.entries[i];
			if (console_prefix_match(entry, input, fold))
			{
				found = (int)i;
				break;
			}
		}
	}
	if (found < 0) return;
	self.completion_index = found;
	self.completion_active = true;
}

fn String ConsolePanel.completion_candidate(&self, Console* console)
{
	if (!self.completion_active || self.completion_index < 0
		|| self.completion_index >= (int)console.history.entries.len()) return "";
	return console.history.entries[self.completion_index];
}

fn String ConsolePanel.completion_suffix(&self, Console* console)
{
	if (!self.completion_active) return "";
	String candidate = self.completion_candidate(console);
	if (candidate.len <= console.input.len()) return "";
	return candidate[console.input.len():candidate.len - console.input.len()];
}

fn void ConsolePanel.accept_completion(&self, Console* console)
{
	String candidate = self.completion_candidate(console);
	if (candidate.len == 0) return;
	console.input.set(candidate);
	self.completion_active = false;
	self.completion_index = -1;
	self.completion_dismissed = false;
	self.completion_input_len = console.input.len();
}

fn void ConsolePanel.dismiss_completion(&self)
{
	self.completion_active = false;
	self.completion_index = -1;
	self.completion_dismissed = true;
}

fn void ConsolePanel.sync_completion_input(&self, Console* console)
{
	if (console.input.len() == self.completion_input_len) return;
	self.completion_input_len = console.input.len();
	self.completion_dismissed = false;
}

fn bool ConsolePanel.update_path_input(&self, Console* console, keymap::Keymap* keymap)
{
	bool ctrl  = ctrl_down();
	bool super = super_down();
	if (rl::is_key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		self.clear_path_edit();
		console.clear_cwd_error();
		drain_chars();
		return false;
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.ENTER) || rl::is_key_pressed(rl::RLKeyboardKey.KP_ENTER))
	{
		(void)self.commit_path(console);
		drain_chars();
		return false;
	}
	if (keymap.pressed((int)commands::CommandId.CONSOLE_PASTE, commands::CTX_CONSOLE))
	{
		String clip = rl::get_clipboard_text().str_view();
		usz end     = 0;
		while (end < clip.len && clip[end] != '\n' && clip[end] != '\r') end++;
		self.path_insert_string(clip[0:end]);
		drain_chars();
		return false;
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.BACKSPACE) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
	{
		self.path_backspace();
	}
	else if (rl::is_key_pressed(rl::RLKeyboardKey.DELETE))
	{
		self.path_delete();
	}
	else if (rl::is_key_pressed(rl::RLKeyboardKey.LEFT) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.LEFT))
	{
		self.path_move_left();
	}
	else if (rl::is_key_pressed(rl::RLKeyboardKey.RIGHT) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.RIGHT))
	{
		self.path_move_right();
	}
	else if (rl::is_key_pressed(rl::RLKeyboardKey.HOME))
	{
		self.path_home();
	}
	else if (rl::is_key_pressed(rl::RLKeyboardKey.END))
	{
		self.path_end();
	}
	else if (!ctrl && !super)
	{
		int codepoint = rl::get_char_pressed();
		while (codepoint != 0)
		{
			self.path_insert_codepoint(codepoint);
			codepoint = rl::get_char_pressed();
		}
		return false;
	}
	drain_chars();
	return false;
}

fn bool ConsolePanel.update_input(&self, Console* console, keymap::Keymap* keymap, EditorMetrics metrics)
{
	if (!self.visible) return false;
	self.exit_requested = false;
	if (self.path_editing) return self.update_path_input(console, keymap);
	bool ctrl  = ctrl_down();
	bool super = super_down();

	if (self.find_open)
	{
		if (keymap.pressed(
			(int)commands::CommandId.CONSOLE_FIND,
			commands::CTX_CONSOLE
		) || rl::is_key_pressed(rl::RLKeyboardKey.ESCAPE))
		{
			self.find_close();
			drain_chars();
			return false;
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.ENTER) || rl::is_key_pressed(rl::RLKeyboardKey.KP_ENTER))
		{
			self.find_next(console, metrics, shift_down() ? -1 : 1);
			drain_chars();
			return false;
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.UP))
		{
			self.find_next(console, metrics, -1);
			drain_chars();
			return false;
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.DOWN))
		{
			self.find_next(console, metrics, 1);
			drain_chars();
			return false;
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.BACKSPACE) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
		{
			self.find_backspace();
			self.find_dirty = true;
			self.find_refresh(console);
			drain_chars();
			return false;
		}
		if (ctrl && !super && rl::is_key_pressed(rl::RLKeyboardKey.V))
		{
			ZString clip = rl::get_clipboard_text();
			if (clip)
			{
				if (ui::field_text_paste(&self.find_query[0], &self.find_len, FIND_QUERY_MAX, clip.str_view()) > 0)
				{
					self.find_dirty = true;
				}
			}
			self.find_refresh(console);
			drain_chars();
		}
		else if (!ctrl && !super)
		{
			int codepoint = rl::get_char_pressed();
			while (codepoint != 0)
			{
				if (ui::field_text_append(
					&self.find_query[0],
					&self.find_len,
					FIND_QUERY_MAX,
					codepoint
				)) self.find_dirty = true;
				codepoint = rl::get_char_pressed();
			}
			self.find_refresh(console);
		}
		else
		{
			drain_chars();
		}
		return false;
	}

	if (keymap.pressed((int)commands::CommandId.CONSOLE_FIND, commands::CTX_CONSOLE))
	{
		self.find_open_panel();
		self.find_refresh(console);
		drain_chars();
		return false;
	}
	if (keymap.pressed((int)commands::CommandId.CONSOLE_FOCUS_PATH, commands::CTX_CONSOLE))
	{
		self.start_path_edit(console);
		drain_chars();
		return false;
	}
	if (console.should_use_terminal())
	{
		return self.update_terminal_input(console, keymap, metrics);
	}

	self.sync_completion_input(console);
	self.refresh_completion(console);

	if (keymap.pressed((int)commands::CommandId.CONSOLE_LEAVE_FOCUS, commands::CTX_CONSOLE))
	{
		drain_chars();
		if (self.completion_active)
		{
			self.dismiss_completion();
			return false;
		}
		self.exit_requested = true;
		return true;
	}
	if (self.completion_active && (rl::is_key_pressed(
		rl::RLKeyboardKey.RIGHT
	) || rl::is_key_pressed(rl::RLKeyboardKey.END) || rl::is_key_pressed(rl::RLKeyboardKey.TAB)))
	{
		self.accept_completion(console);
		drain_chars();
		return false;
	}
	if (keymap.pressed((int)commands::CommandId.CONSOLE_COPY, commands::CTX_CONSOLE))
	{
		self.copy_selection_or_all(console);
		drain_chars();
		return false;
	}
	if (keymap.pressed((int)commands::CommandId.CONSOLE_PASTE, commands::CTX_CONSOLE))
	{
		self.paste(console);
		self.sync_completion_input(console);
		drain_chars();
		return false;
	}
	if (keymap.pressed((int)commands::CommandId.CONSOLE_CLEAR, commands::CTX_CONSOLE))
	{
		console.clear();
		self.scroll = 0;
		self.output_scroll_x = 0.0f;
		self.pinned = self.auto_scroll;
		self.clear_selection();
		drain_chars();
		return false;
	}
	if (keymap.pressed((int)commands::CommandId.CONSOLE_KILL, commands::CTX_CONSOLE))
	{
		console.kill();
		drain_chars();
		return false;
	}

	if (keymap.pressed(
		(int)commands::CommandId.CONSOLE_RUN,
		commands::CTX_CONSOLE
	) || rl::is_key_pressed(rl::RLKeyboardKey.KP_ENTER))
	{
		(void)console.submit();
		self.pinned = self.auto_scroll;
		self.scroll = self.max_scroll(console, metrics);
		self.input_scroll = 0.0f;
	}
	if (keymap.pressed_repeat((int)commands::CommandId.CONSOLE_HISTORY_PREV, commands::CTX_CONSOLE))
	{
		(void)console.history.previous(&console.input);
		self.input_scroll = 0.0f;
	}
	if (keymap.pressed_repeat((int)commands::CommandId.CONSOLE_HISTORY_NEXT, commands::CTX_CONSOLE))
	{
		(void)console.history.next(&console.input);
		self.input_scroll = 0.0f;
	}
	if (keymap.pressed_repeat((int)commands::CommandId.CONSOLE_WORD_LEFT, commands::CTX_CONSOLE))
	{
		console.input.move_word_left();
		self.input_scroll = 0.0f;
	}
	if (keymap.pressed_repeat((int)commands::CommandId.CONSOLE_WORD_RIGHT, commands::CTX_CONSOLE))
	{
		console.input.move_word_right();
	}
	if (keymap.pressed_repeat((int)commands::CommandId.CONSOLE_DELETE_WORD_BACK, commands::CTX_CONSOLE))
	{
		console.input.delete_word_back();
	}
	if (keymap.pressed_repeat((int)commands::CommandId.CONSOLE_DELETE_WORD_FORWARD, commands::CTX_CONSOLE))
	{
		console.input.delete_word_forward();
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.LEFT) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.LEFT))
	{
		console.input.move_left();
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.RIGHT) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.RIGHT))
	{
		console.input.move_right();
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.HOME))
	{
		console.input.home();
		self.input_scroll = 0.0f;
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.END))
	{
		console.input.end();
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.DELETE))
	{
		console.input.delete_forward();
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.BACKSPACE) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
	{
		console.input.backspace();
	}
	if (keymap.pressed((int)commands::CommandId.CONSOLE_SCROLL_UP, commands::CTX_CONSOLE))
	{
		self.scroll_by(console, metrics, -self.visible_rows(metrics));
	}
	if (keymap.pressed((int)commands::CommandId.CONSOLE_SCROLL_DOWN, commands::CTX_CONSOLE))
	{
		self.scroll_by(console, metrics, self.visible_rows(metrics));
	}

	if (!ctrl && !super)
	{
		int codepoint = rl::get_char_pressed();
		while (codepoint != 0)
		{
			console.input.insert_codepoint(codepoint);
			codepoint = rl::get_char_pressed();
		}
	}
	else
	{
		drain_chars();
	}
	self.sync_completion_input(console);
	return false;
}