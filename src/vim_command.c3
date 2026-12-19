module yun::vim_command;

import raylib6::rl;
import std::collections::list;
import std::io::path;
import std::math;
import std::math::geometry;
import std::core::mem::alloc;
import yun::theme;
import yun::topbar;
import yun::ui;
import yun::vim;

const int FIELD_MAX        = 256;
const int HISTORY_MAX      = 50;
const int LINE_HEIGHT      = 34;
const String[] EX_COMMANDS = { "write", "quit", "wq", "x", "edit", "substitute", "w", "q", "q!", "e", "s" };

enum Kind : int
{
	NONE,
	WRITE,
	QUIT,
	WRITE_QUIT,
	EDIT,
	UNKNOWN,
	QUIT_FORCE,
	SUBSTITUTE,
}

struct Command
{
	Kind kind;
	String arg;
	vim::ExRange range;
	String pattern;
	String replacement;
	bool global;
}

struct CommandLine
{
	Allocator allocator;
	bool open;
	char[FIELD_MAX + 1] text;
	int len;
	int cursor;
	List{String} history;
	int history_index;
	String root;
}

fn void CommandLine.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.open = false;
	self.len = 0;
	self.cursor = 0;
	self.text[0] = 0;
	self.history.init(allocator);
	self.history_index = 0;
	self.root = "";
}

fn void CommandLine.destroy(&self)
{
	for (sz i = 0; i < self.history.len(); i++) self.history[i].free(self.allocator);
	self.history.free();
	if (self.root.len) self.root.free(self.allocator);
	self.root = "";
}

fn void CommandLine.set_root(&self, String root)
{
	if (self.root.len) self.root.free(self.allocator);
	self.root = root.len > 0 ? root.copy(self.allocator) : "";
}

fn void CommandLine.show(&self)
{
	self.open = true;
	self.len = 0;
	self.cursor = 0;
	self.text[0] = 0;
	self.history_index = (int)self.history.len();
}

fn void CommandLine.close(&self)
{
	self.open = false;
}

fn String CommandLine.text_view(&self)
{
	return (String)self.text[0:self.len];
}

fn void CommandLine.set_text(&self, String text)
{
	usz count = ui::utf8_prefix_len(text, FIELD_MAX);
	for (usz i = 0; i < count; i++) self.text[i] = text[i];
	self.len = (int)count;
	self.cursor = (int)count;
	self.text[count] = 0;
}

fn void CommandLine.append(&self, int codepoint)
{
	if (codepoint < 32 || codepoint == 127 || !ui::utf8_codepoint_valid(codepoint)) return;
	char[4] encoded;
	int count = ui::encode_utf8(codepoint, &encoded[0]);
	if (count <= 0 || self.len + count > FIELD_MAX) return;
	if (self.cursor < 0) self.cursor = 0;
	if (self.cursor > self.len) self.cursor = self.len;
	for (int i = self.len - 1; i >= self.cursor; i--)
	{
		self.text[i + count] = self.text[i];
	}
	for (int i = 0; i < count; i++) self.text[self.cursor + i] = encoded[i];
	self.len += count;
	self.cursor += count;
	self.text[self.len] = 0;
}

fn void CommandLine.backspace(&self)
{
	if (self.cursor <= 0 || self.len == 0) return;
	if (self.cursor > self.len) self.cursor = self.len;
	int start = self.cursor - 1;
	while (start > 0 && (((int)self.text[start] & 0xC0) == 0x80)) start--;
	int removed = self.cursor - start;
	for (int i = self.cursor; i < self.len; i++)
	{
		self.text[i - removed] = self.text[i];
	}
	self.len -= removed;
	self.cursor = start;
	self.text[self.len] = 0;
}

fn void CommandLine.delete_forward(&self)
{
	if (self.cursor < 0 || self.cursor >= self.len) return;
	int end = self.cursor + 1;
	while (end < self.len && (((int)self.text[end] & 0xC0) == 0x80)) end++;
	int removed = end - self.cursor;
	for (int i = end; i < self.len; i++)
	{
		self.text[i - removed] = self.text[i];
	}
	self.len -= removed;
	self.text[self.len] = 0;
}

fn void CommandLine.left(&self)
{
	if (self.cursor <= 0) return;
	self.cursor--;
	while (self.cursor > 0 && (((int)self.text[self.cursor] & 0xC0) == 0x80)) self.cursor--;
}

fn void CommandLine.right(&self)
{
	if (self.cursor >= self.len) return;
	self.cursor++;
	while (self.cursor < self.len && (((int)self.text[self.cursor] & 0xC0) == 0x80)) self.cursor++;
}

fn void CommandLine.paste_text(&self, String text)
{
	usz index = 0;
	while (index < text.len)
	{
		int codepoint = 0;
		if (!ui::decode_utf8_next(text, &index, &codepoint)) break;
		self.append(codepoint);
	}
}

fn void CommandLine.home(&self)
{
	self.cursor = 0;
}

fn void CommandLine.end(&self)
{
	self.cursor = self.len;
}

fn void CommandLine.replace_span(&self, int start, int end, String replacement)
{
	if (start < 0) start = 0;
	if (end < start) end = start;
	if (end > self.len) end = self.len;
	int tail_len = self.len - end;
	int new_end  = start + (int)replacement.len;
	if (new_end + tail_len > FIELD_MAX) return;
	if (new_end > end)
	{
		for (int i = tail_len - 1; i >= 0; --i)
		{
			self.text[new_end + i] = self.text[end + i];
		}
	}
	else if (new_end < end)
	{
		for (int i = 0; i < tail_len; ++i)
		{
			self.text[new_end + i] = self.text[end + i];
		}
	}
	for (usz i = 0; i < replacement.len; i++)
	{
		self.text[start + (int)i] = replacement[i];
	}
	self.len = new_end + tail_len;
	self.cursor = new_end;
	self.text[self.len] = 0;
}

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

	if (rl::is_key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		self.close();
		return true;
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.UP) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.UP))
	{
		self.history_prev();
		return true;
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.DOWN) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.DOWN))
	{
		self.history_next();
		return true;
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.LEFT) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.LEFT))
	{
		self.left();
		return true;
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.RIGHT) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.RIGHT))
	{
		self.right();
		return true;
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.HOME))
	{
		self.home();
		return true;
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.END))
	{
		self.end();
		return true;
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.BACKSPACE) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
	{
		self.backspace();
		return true;
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.DELETE) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.DELETE))
	{
		self.delete_forward();
		return true;
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.TAB))
	{
		self.complete();
		return true;
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.ENTER) || rl::is_key_pressed(rl::RLKeyboardKey.KP_ENTER))
	{
		*submitted = true;
		return true;
	}

	bool ctrl = rl::is_key_down(rl::RLKeyboardKey.LEFT_CONTROL) || rl::is_key_down(rl::RLKeyboardKey.RIGHT_CONTROL);
	if (ctrl && rl::is_key_pressed(rl::RLKeyboardKey.V))
	{
		ZString clip = rl::get_clipboard_text();
		if (clip) self.paste_text(clip.str_view());
		while (rl::get_char_pressed() != 0)
		{
		}
		return true;
	}
	if (!ctrl)
	{
		int codepoint = rl::get_char_pressed();
		while (codepoint != 0)
		{
			self.append(codepoint);
			codepoint = rl::get_char_pressed();
		}
	}
	return true;
}

fn Rect CommandLine.panel_rect(&self)
{
	Rect content = topbar::content_rect();
	float height = (float)ui::px(LINE_HEIGHT);
	return {
		.x = content.x + (float)ui::px(12),
		.y = content.y + content.height - height - (float)ui::px(12),
		.width = content.width - (float)ui::px(24),
		.height = height,
	};
}

fn void CommandLine.draw(&self, RLFont font, String prefix)
{
	if (!self.open) return;
	Rect rect            = self.panel_rect();
	Theme* t             = theme::current();
	ui::PanelStyle style = ui::modal_style();
	style.fill = t.panel_bg;
	ui::panel_draw(rect, style);
	float pad    = (float)ui::px(10);
	float size   = (float)ui::tpx(16);
	float text_y = rect.y + (rect.height - size) * 0.5f;
	Rect clip = {
		.x = rect.x + pad,
		.y = rect.y,
		.width = math::max(0.0f, rect.width - pad * 2.0f),
		.height = rect.height,
	};
	float prefix_w = ui::measure_text(font, prefix, size);
	usz caret_at   = self.cursor < 0 ? 0 : (usz)self.cursor;
	float caret_x  = prefix_w + ui::measure_text_prefix(font, self.text_view(), size, caret_at);
	float scroll   = ui::text_scroll_to_caret(caret_x, clip.width - (float)ui::px(2), 0.0f);
	@pool()
	{
		String line = string::format(tmem, "%s%s", prefix, self.text_view());
		ui::text_draw_in_rect(font, line, clip, clip.x - scroll, text_y, size, t.panel_text);
	};
	caret_x = clip.x - scroll + caret_x;
	if (caret_x > clip.x + clip.width - 2.0f) caret_x = clip.x + clip.width - 2.0f;
	if (caret_x < clip.x) caret_x = clip.x;
	if (ui::caret_visible(rl::get_time(), 1000))
	{
		rl::draw_rectangle((int)caret_x, (int)text_y, 2, (int)size, t.panel_caret);
	}
}

fn String trim_spaces(String text)
{
	usz start = 0;
	usz end   = text.len;
	while (start < end && (text[start] == ' ' || text[start] == '\t')) start++;
	while (end > start && (text[end - 1] == ' ' || text[end - 1] == '\t')) end--;
	return text[start:end - start];
}

fn Command parse_command(String line, Allocator allocator)
{
	Command result = {
		.kind = Kind.NONE,
		.arg = "",
		.range = { },
		.pattern = "",
		.replacement = "",
		.global = false,
	};
	String text = trim_spaces(line);
	if (text.len == 0) return result;

	usz pos = 0;
	vim::ExRange range;
	if (!vim::ex_parse_range(text, &pos, &range))
	{
		result.kind = Kind.UNKNOWN;
		return result;
	}
	result.range = range;
	while (pos < text.len && (text[pos] == ' ' || text[pos] == '\t')) pos++;
	if (pos >= text.len)
	{
		result.kind = range.present ? Kind.UNKNOWN : Kind.NONE;
		return result;
	}
	String rest  = text[pos:text.len - pos];
	usz name_end = 0;
	while (name_end < rest.len && rest[name_end] >= 'a' && rest[name_end] <= 'z') name_end++;
	if (name_end < rest.len && rest[name_end] == '!') name_end++;
	String name = rest[0:name_end];
	if (name.len == 0)
	{
		result.kind = Kind.UNKNOWN;
		return result;
	}
	String tail = name_end < rest.len ? rest[name_end:rest.len - name_end] : "";
	String arg  = "";
	if (tail.len > 0)
	{
		if (tail[0] == ' ' || tail[0] == '\t')
		{
			arg = trim_spaces(tail);
		}
		else if (name.compare_to("s") == 0 || name.compare_to("substitute") == 0)
		{
			arg = tail;
		}
		else
		{
			arg = trim_spaces(tail);
		}
	}
	if (name.compare_to("w") == 0 || name.compare_to("write") == 0)
	{
		result.kind = Kind.WRITE;
		result.arg = arg.copy(allocator);
	}
	else if (name.compare_to("q") == 0 || name.compare_to("quit") == 0)
	{
		result.kind = Kind.QUIT;
		result.arg = arg.copy(allocator);
	}
	else if (name.compare_to("q!") == 0)
	{
		result.kind = Kind.QUIT_FORCE;
		result.arg = arg.copy(allocator);
	}
	else if (name.compare_to("wq") == 0 || name.compare_to("x") == 0 || name.compare_to("wq!") == 0)
	{
		result.kind = Kind.WRITE_QUIT;
		result.arg = arg.copy(allocator);
	}
	else if (name.compare_to("e") == 0 || name.compare_to("edit") == 0)
	{
		result.kind = Kind.EDIT;
		result.arg = arg.copy(allocator);
	}
	else if (name.compare_to("s") == 0 || name.compare_to("substitute") == 0)
	{
		vim::ExSubstitution sub;
		if (!vim::ex_parse_substitute(arg, allocator, &sub))
		{
			result.kind = Kind.UNKNOWN;
			result.arg = arg.copy(allocator);
			return result;
		}
		result.kind = Kind.SUBSTITUTE;
		result.pattern = sub.pattern;
		result.replacement = sub.replacement;
		result.global = sub.global;
		result.arg = arg.copy(allocator);
	}
	else
	{
		result.kind = Kind.UNKNOWN;
		result.arg = arg.copy(allocator);
	}
	return result;
}