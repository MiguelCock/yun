module yun::vim_command;

import raylib6::rl;
import std::collections::list;
import std::math::geometry;
import std::core::mem::alloc;
import yun::theme;
import yun::topbar;
import yun::ui;
import yun::vim;

const int FIELD_MAX   = 256;
const int HISTORY_MAX = 50;
const int LINE_HEIGHT = 34;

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
}

fn void CommandLine.destroy(&self)
{
	for (sz i = 0; i < self.history.len(); i++) self.history[i].free(self.allocator);
	self.history.free();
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
	usz count = text.len > FIELD_MAX ? FIELD_MAX : text.len;
	for (usz i = 0; i < count; i++) self.text[i] = text[i];
	self.len = (int)count;
	self.cursor = (int)count;
	self.text[count] = 0;
}

fn void CommandLine.append(&self, int codepoint)
{
	if (codepoint < 32 || codepoint > 126 || self.len >= FIELD_MAX) return;
	if (self.cursor < 0) self.cursor = 0;
	if (self.cursor > self.len) self.cursor = self.len;
	for (int i = self.len; i > self.cursor; i--)
	{
		self.text[i] = self.text[i - 1];
	}
	self.text[self.cursor] = (char)codepoint;
	self.len++;
	self.cursor++;
	self.text[self.len] = 0;
}

fn void CommandLine.backspace(&self)
{
	if (self.cursor <= 0 || self.len == 0) return;
	for (int i = self.cursor - 1; i < self.len - 1; i++)
	{
		self.text[i] = self.text[i + 1];
	}
	self.len--;
	self.cursor--;
	self.text[self.len] = 0;
}

fn void CommandLine.delete_forward(&self)
{
	if (self.cursor < 0 || self.cursor >= self.len) return;
	for (int i = self.cursor; i < self.len - 1; i++)
	{
		self.text[i] = self.text[i + 1];
	}
	self.len--;
	self.text[self.len] = 0;
}

fn void CommandLine.left(&self)
{
	if (self.cursor > 0) self.cursor--;
}

fn void CommandLine.right(&self)
{
	if (self.cursor < self.len) self.cursor++;
}

fn void CommandLine.home(&self)
{
	self.cursor = 0;
}

fn void CommandLine.end(&self)
{
	self.cursor = self.len;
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
	if (rl::is_key_pressed(rl::RLKeyboardKey.ENTER) || rl::is_key_pressed(rl::RLKeyboardKey.KP_ENTER))
	{
		*submitted = true;
		return true;
	}

	int codepoint = rl::get_char_pressed();
	while (codepoint != 0)
	{
		self.append(codepoint);
		codepoint = rl::get_char_pressed();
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
	float pad          = (float)ui::px(10);
	float caret_offset = 0.0f;
	@pool()
	{
		String line = string::format(tmem, "%s%s", prefix, self.text_view());
		rl::draw_text_ex(
			font,
			line.zstr_tcopy(),
			{ rect.x + pad, rect.y + (rect.height - (float)ui::tpx(16)) * 0.5f },
			(float)ui::tpx(16),
			0.0f,
			t.panel_text
		);
		String before = string::format(tmem, "%s%s", prefix, (String)self.text[0:self.cursor]);
		caret_offset = rl::measure_text_ex(font, before.zstr_tcopy(), (float)ui::tpx(16), 0.0f)[0];
	};
	float caret_x = rect.x + pad + caret_offset;
	if (ui::caret_visible(rl::get_time(), 1000))
	{
		rl::draw_rectangle(
			(int)caret_x,
			(int)(rect.y + (rect.height - (float)ui::tpx(16)) * 0.5f),
			2,
			(int)ui::tpx(16),
			t.panel_caret
		);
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