module yun::vim_command;

import raylib6::rl;
import std::collections::list;
import std::math;
import std::math::geometry;
import std::core::mem::alloc;
import yun::theme;
import yun::topbar;
import yun::ui;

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
}

struct Command
{
	Kind kind;
	String arg;
}

struct CommandLine
{
	Allocator allocator;
	bool open;
	char[FIELD_MAX + 1] text;
	int len;
	List{String} history;
	int history_index;
}

fn void CommandLine.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.open = false;
	self.len = 0;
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
	self.text[count] = 0;
}

fn void CommandLine.append(&self, int codepoint)
{
	(void)ui::field_text_append(&self.text[0], &self.len, FIELD_MAX, codepoint);
}

fn void CommandLine.backspace(&self)
{
	ui::field_text_backspace(&self.text[0], &self.len);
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
	if (rl::is_key_pressed(rl::RLKeyboardKey.BACKSPACE) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
	{
		self.backspace();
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
		if (clip) (void)ui::field_text_paste(&self.text[0], &self.len, FIELD_MAX, clip.str_view());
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
	float text_width = ui::measure_text(font, self.text_view(), size);
	float prefix_w   = ui::measure_text(font, prefix, size);
	float caret_x    = prefix_w + text_width;
	float scroll     = ui::text_scroll_to_caret(caret_x, clip.width - (float)ui::px(2), 0.0f);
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
	String text = trim_spaces(line);
	if (text.len == 0) return { .kind = Kind.NONE, .arg = "" };

	usz split = text.len;
	for (usz i = 0; i < text.len; i++)
	{
		if (text[i] == ' ' || text[i] == '\t')
		{
			split = i;
			break;
		}
	}
	String name = text[0:split];
	String arg  = split < text.len ? trim_spaces(text[split:text.len - split]) : "";
	Kind kind   = Kind.UNKNOWN;
	if (name.compare_to("w") == 0 || name.compare_to("write") == 0)
	{
		kind = Kind.WRITE;
	}
	else if (name.compare_to("q") == 0 || name.compare_to("quit") == 0)
	{
		kind = Kind.QUIT;
	}
	else if (name.compare_to("wq") == 0 || name.compare_to("x") == 0)
	{
		kind = Kind.WRITE_QUIT;
	}
	else if (name.compare_to("e") == 0 || name.compare_to("edit") == 0)
	{
		kind = Kind.EDIT;
	}
	return { .kind = kind, .arg = arg.copy(allocator) };
}