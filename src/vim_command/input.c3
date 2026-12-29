module yun::vim_command;

import raylib6::rl;
import std::core::mem::alloc;
import std::io::path;
import yun::input;

fn bool ex_path_command(String command)
{
	return command.compare_to(
		"w"
	) == 0 || command.compare_to("write") == 0 || command.compare_to("e") == 0 || command.compare_to("edit") == 0;
}

fn void CommandLine.complete(&self)
{
	@pool()
	{
		int end = self.cursor;
		if (end < 0) end = 0;
		if (end > self.len) end = self.len;
		bool command_position = true;
		for (int i = 0; i < end; i++)
		{
			if (self.text[i] == ' ' || self.text[i] == '\t')
			{
				command_position = false;
				break;
			}
		}
		int token_start = end;
		while (token_start > 0 && self.text[token_start - 1] != ' ' && self.text[token_start - 1] != '\t')
		{
			token_start--;
		}
		bool handled = false;
		if (command_position)
		{
			String token = (String)self.text[token_start:end - token_start];
			if (token.len > 0)
			{
				for (usz i = 0; i < EX_COMMANDS.len; i++)
				{
					String command = EX_COMMANDS[i];
					if (command.len > token.len && command.starts_with(token))
					{
						self.replace_span(token_start, end, command);
						handled = true;
						break;
					}
				}
			}
		}
		if (!handled)
		{
			int command_start = 0;
			while (command_start < self.len && (self.text[command_start] == ' ' || self.text[command_start] == '\t'))
			{
				command_start++;
			}
			int command_end = command_start;
			while (command_end < self.len && self.text[command_end] != ' ' && self.text[command_end] != '\t')
			{
				command_end++;
			}
			String command = (String)self.text[command_start:command_end - command_start];
			if (ex_path_command(command))
			{
				String token =  (String)self.text[token_start:end - token_start];
				int slash    = -1;
				for (int i = (int)token.len - 1; i >= 0; i--)
				{
					if (token[i] == '/' || token[i] == '\\')
					{
						slash = i;
						break;
					}
				}
				String dir_part    = slash >= 0 ? token[0:slash + 1] : "";
				String base_part   = slash >= 0 ? token[(usz)(slash + 1):token.len - (usz)(slash + 1)] : token;
				bool absolute_path = token.len > 0
					&& (token[0] == '/' || token[0] == '~' || (token.len > 1 && token[1] == ':'));
				String dir_text    = dir_part.len > 0 ? dir_part : ".";
				Path list_dir      = (Path)dir_text;
				bool list_ok       = true;
				if (!absolute_path && self.root.len > 0)
				{
					if (dir_part.len == 0)
					{
						list_dir = (Path)self.root;
					}
					else
					{
						String rel_dir = dir_part;
						if (rel_dir.len > 0 && (rel_dir[rel_dir.len - 1] == '/' || rel_dir[rel_dir.len - 1] == '\\'))
						{
							rel_dir = rel_dir[0:rel_dir.len - 1];
						}
						Path? joined = ((Path)self.root).append(tmem, rel_dir);
						if (catch err = joined)
						{
							list_ok = false;
						}
						else
						{
							list_dir = joined;
						}
					}
				}
				if (!list_ok)
				{
					handled = true;
				}
				else
				{
					PathList? list_opt = path::ls(tmem, list_dir, no_dirs: false, recursive: false, relative: true);
					if (catch err = list_opt)
					{
						handled = true;
					}
					else
					{
						PathList entries = list_opt;
						String best      = "";
						for (sz i = 0; i < entries.len(); i++)
						{
							String name = (String)entries[i];
							if (!name.starts_with(base_part)) continue;
							if (best.len == 0 || name.compare_to(best) < 0) best = name;
						}
						if (best.len > 0)
						{
							String full      = string::format(tmem, "%s%s", dir_part, best);
							String full_path = full;
							if (!absolute_path && self.root.len > 0)
							{
								Path? joined = ((Path)self.root).append(tmem, full);
								if (try joined_path = joined) full_path = (String)joined_path;
							}
							String replacement = path::is_dir((Path)full_path)
								? string::format(tmem, "%s%s/", dir_part, best)
								: full;
							self.replace_span(token_start, end, replacement);
						}
						handled = true;
					}
				}
			}
		}
	};
}

fn void CommandLine.add_history(&self, String text)
{
	if (text.len == 0) return;
	if (self.history.len() > 0 && self.history[self.history.len() - 1].compare_to(text) == 0) return;
	if (self.history.len() >= HISTORY_MAX)
	{
		self.history[0].free(self.allocator);
		self.history.remove_at(0);
	}
	self.history.push(text.copy(self.allocator));
}

fn void CommandLine.history_prev(&self)
{
	if (self.history.len() == 0) return;
	if (self.history_index > (int)self.history.len() - 1)
	{
		self.history_index = (int)self.history.len() - 1;
	}
	else if (self.history_index > 0)
	{
		self.history_index--;
	}
	self.set_text(self.history[self.history_index]);
}

fn void CommandLine.history_next(&self)
{
	if (self.history_index >= (int)self.history.len() - 1)
	{
		self.history_index = (int)self.history.len();
		self.len = 0;
		self.cursor = 0;
		self.text[0] = 0;
		return;
	}
	self.history_index++;
	self.set_text(self.history[self.history_index]);
}

fn bool CommandLine.update(&self, bool* submitted)
{
	*submitted = false;
	if (!self.open) return false;

	if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		self.close();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.UP) || input::key_pressed_repeat(rl::RLKeyboardKey.UP))
	{
		self.history_prev();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.DOWN) || input::key_pressed_repeat(rl::RLKeyboardKey.DOWN))
	{
		self.history_next();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.LEFT) || input::key_pressed_repeat(rl::RLKeyboardKey.LEFT))
	{
		self.left();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.RIGHT) || input::key_pressed_repeat(rl::RLKeyboardKey.RIGHT))
	{
		self.right();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.HOME))
	{
		self.home();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.END))
	{
		self.end();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.BACKSPACE) || input::key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
	{
		self.backspace();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.DELETE) || input::key_pressed_repeat(rl::RLKeyboardKey.DELETE))
	{
		self.delete_forward();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.TAB))
	{
		self.complete();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
	{
		*submitted = true;
		return true;
	}

	bool ctrl = input::key_down(rl::RLKeyboardKey.LEFT_CONTROL) || input::key_down(rl::RLKeyboardKey.RIGHT_CONTROL);
	if (ctrl && input::key_pressed(rl::RLKeyboardKey.V))
	{
		ZString clip = rl::get_clipboard_text();
		if (clip) self.paste_text(clip.str_view());
		while (input::char_pressed() != 0)
		{
		}
		return true;
	}
	if (!ctrl)
	{
		int codepoint = input::char_pressed();
		while (codepoint != 0)
		{
			self.append(codepoint);
			codepoint = input::char_pressed();
		}
	}
	return true;
}