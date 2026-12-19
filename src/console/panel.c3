module yun::console;

import raylib6::rl;
import std::core::dstring;
import std::math;
import yun::commands;
import yun::editor;
import yun::keymap;
import yun::topbar;
import yun::ui;

const float DEFAULT_HEIGHT = 220.0f;
const float MIN_HEIGHT     = 120.0f;
const float HEADER_HEIGHT  = 30.0f;
const float INPUT_HEIGHT   = 34.0f;
const float PADDING        = 8.0f;
const float RESIZE_GRAB    = 5.0f;
const float BUTTON_WIDTH   = 54.0f;
const float BUTTON_HEIGHT  = 22.0f;
const float BUTTON_GAP     = 6.0f;
const int BUTTON_COUNT     = 4;
const int SCROLL_LINES     = 3;
const int FIND_QUERY_MAX   = 128;
const float TAB_WIDTH      = 112.0f;
const float TAB_GAP        = 4.0f;
const float NEW_TAB_WIDTH  = 26.0f;
const int FIND_MAX_MATCHES = 1000;

struct ConsoleFindMatch
{
	sz line;
	usz start;
	usz len;
}

enum ConsoleButton : int
{
	RUN,
	KILL,
	CLEAR,
	COPY,
	COUNT,
}

struct ConsolePanel
{
	bool visible;
	bool focused;
	float height;
	float setting_height;
	bool auto_scroll;
	int scroll;
	bool pinned;
	bool resizing;
	bool focus_requested;
	bool exit_requested;
	float input_scroll;
	float output_scroll_x;
	float output_max_width;
	int output_width_revision;
	bool selecting;
	bool has_selection;
	sz sel_anchor_line;
	usz sel_anchor_offset;
	sz sel_cursor_line;
	usz sel_cursor_offset;
	sz sel_first_line;
	double last_click_time;
	RLVector2 last_click_pos;
	int wheel_lines;
	bool completion_enabled;
	bool completion_active;
	bool completion_dismissed;
	int completion_index;
	sz completion_input_len;
	bool find_open;
	char[FIND_QUERY_MAX + 1] find_query;
	int find_len;
	ConsoleFindMatch[FIND_MAX_MATCHES] find_matches;
	int find_count;
	int find_index;
	int find_revision;
	bool find_dirty;
}

fn void ConsolePanel.init(&self)
{
	self.visible = false;
	self.focused = false;
	self.height = DEFAULT_HEIGHT;
	self.setting_height = DEFAULT_HEIGHT;
	self.auto_scroll = true;
	self.scroll = 0;
	self.pinned = true;
	self.resizing = false;
	self.focus_requested = false;
	self.exit_requested = false;
	self.input_scroll = 0.0f;
	self.output_scroll_x = 0.0f;
	self.output_max_width = 0.0f;
	self.output_width_revision = -1;
	self.selecting = false;
	self.has_selection = false;
	self.sel_anchor_line = 0;
	self.sel_anchor_offset = 0;
	self.sel_cursor_line = 0;
	self.sel_cursor_offset = 0;
	self.sel_first_line = 0;
	self.last_click_time = -1.0;
	self.last_click_pos = { 0.0f, 0.0f };
	self.wheel_lines = 3;
	self.completion_enabled = true;
	self.completion_active = false;
	self.completion_dismissed = false;
	self.completion_index = -1;
	self.completion_input_len = 0;
	self.find_open = false;
	self.find_query[0] = 0;
	self.find_len = 0;
	self.find_count = 0;
	self.find_index = 0;
	self.find_revision = -1;
	self.find_dirty = false;
}

fn void ConsolePanel.open(&self)
{
	self.visible = true;
	self.focused = true;
	self.pinned = self.auto_scroll;
	self.resizing = false;
	self.exit_requested = false;
}

fn void ConsolePanel.close(&self)
{
	self.visible = false;
	self.focused = false;
	self.resizing = false;
	self.clear_selection();
	self.find_open = false;
	self.find_count = 0;
	self.find_dirty = false;
}

fn void ConsolePanel.apply_settings(&self, ConsoleSettings settings)
{
	if (self.setting_height != settings.panel_height)
	{
		self.setting_height = settings.panel_height;
		if (!self.resizing) self.height = settings.panel_height;
	}
	if (!self.auto_scroll && settings.auto_scroll) self.pinned = true;
	self.auto_scroll = settings.auto_scroll;
	self.wheel_lines = settings.wheel_lines > 0 ? settings.wheel_lines : 1;
	self.completion_enabled = settings.autocomplete;
	if (!self.completion_enabled)
	{
		self.completion_active = false;
		self.completion_index = -1;
	}
}

fn Rect console_panel_rect(
	float height,
	int screen_w,
	int screen_h,
	float left_inset = 0.0f,
	float right_inset = 0.0f,
	float bottom_inset = 0.0f
)
{
	float h     = ui::pxf(height);
	float min_h = ui::pxf(MIN_HEIGHT);
	float max_h = (float)screen_h - bottom_inset - ui::pxf(MIN_HEIGHT);
	if (max_h < min_h) max_h = min_h;
	if (h < min_h) h = min_h;
	if (h > max_h) h = max_h;
	float width = (float)screen_w - left_inset - right_inset;
	if (width < 1.0f) width = 1.0f;
	return {
		.x = left_inset,
		.y = (float)screen_h - bottom_inset - h,
		.width = width,
		.height = h,
	};
}

fn ui::ScrollList console_scroll_state(int lines, int visible, int scroll)
{
	return {
		.bounds = { .x = 0.0f, .y = 0.0f, .width = 1.0f, .height = (float)visible },
		.row_height = 1.0f,
		.row_count = lines,
		.scroll = scroll,
	};
}

fn int console_max_scroll(int lines, int visible)
{
	return console_scroll_state(lines, visible, 0).max_scroll();
}

fn int console_clamp_scroll(int scroll, int lines, int visible)
{
	ui::ScrollList list = console_scroll_state(lines, visible, scroll);
	list.clamp();
	return list.scroll;
}

fn float console_clamp_hscroll(float offset, float content_width, float view_width)
{
	float max = content_width - view_width;
	if (max <= 0.0f) return 0.0f;
	if (offset < 0.0f) return 0.0f;
	if (offset > max) return max;
	return offset;
}

fn usz console_offset_at_x(String text, float x, float char_width)
{
	if (x <= 0.0f || char_width <= 0.0f) return 0;
	float col = 0.0f;
	usz i     = 0;
	while (i < text.len)
	{
		usz next = i + 1;
		while (next < text.len && (((int)text[next] & 0xC0) == 0x80)) next++;
		if (col + char_width * 0.5f >= x) return i;
		col += char_width;
		i = next;
	}
	return text.len;
}

fn sz console_columns_before(String text, usz offset)
{
	if (offset > text.len) offset = text.len;
	sz columns = 0;
	usz i      = 0;
	while (i < offset)
	{
		i++;
		while (i < offset && (((int)text[i] & 0xC0) == 0x80)) i++;
		columns++;
	}
	return columns;
}

fn bool console_word_byte(int b)
{
	return (b >= 'a' && b <= 'z') || (b >= 'A' && b <= 'Z') || (b >= '0' && b <= '9') || b == '_';
}

fn void console_word_range(String text, usz offset, usz* start, usz* end)
{
	*start = 0;
	*end = 0;
	if (text.len == 0) return;
	if (offset > text.len) offset = text.len;
	if (offset == text.len) offset--;
	int b = (int)text[offset] & 0xFF;
	if (!console_word_byte(b)) return;
	usz s = offset;
	while (s > 0)
	{
		int prev = (int)text[s - 1] & 0xFF;
		if (!console_word_byte(prev)) break;
		s--;
	}
	usz e = offset;
	while (e < text.len && console_word_byte((int)text[e] & 0xFF)) e++;
	*start = s;
	*end = e;
}

fn Rect ConsolePanel.rect(&self)
{
	Rect content       = topbar::content_rect();
	float screen_w     = (float)rl::get_screen_width();
	float bottom_inset = topbar::position() == topbar::TopBarPosition.BOTTOM
		? topbar::thickness_for(topbar::TopBarPosition.BOTTOM)
		: 0.0f;
	return console_panel_rect(
		self.height,
		rl::get_screen_width(),
		rl::get_screen_height(),
		content.x,
		screen_w - content.x - content.width,
		bottom_inset
	);
}

fn bool ConsolePanel.contains_screen(&self, RLVector2 point)
{
	if (!self.visible) return false;
	Rect panel = self.rect();
	return point[0] >= panel.x && point[0] <= panel.x + panel.width && point[1] >= panel.y
		&& point[1] <= panel.y + panel.height;
}

fn Rect ConsolePanel.header_rect(&self)
{
	Rect panel = self.rect();
	return {
		.x = panel.x + ui::pxf(PADDING),
		.y = panel.y + ui::pxf(2.0f),
		.width = panel.width - ui::pxf(PADDING) * 2.0f,
		.height = ui::pxf(HEADER_HEIGHT),
	};
}

fn Rect console_tab_rect(Rect header, int index)
{
	return {
		.x = header.x + (float)index * (ui::pxf(TAB_WIDTH) + ui::pxf(TAB_GAP)),
		.y = header.y + ui::pxf(2.0f),
		.width = ui::pxf(TAB_WIDTH),
		.height = header.height - ui::pxf(4.0f),
	};
}

fn Rect console_new_tab_rect(ConsoleManager* manager, Rect header)
{
	return {
		.x = header.x + (float)manager.sessions.len() * (ui::pxf(TAB_WIDTH) + ui::pxf(TAB_GAP)),
		.y = header.y + ui::pxf(2.0f),
		.width = ui::pxf(NEW_TAB_WIDTH),
		.height = header.height - ui::pxf(4.0f),
	};
}

fn int console_tab_at(ConsoleManager* manager, Rect header, RLVector2 mouse)
{
	for (int i = 0; i < (int)manager.sessions.len(); i++)
	{
		if (ui::pointer_in(console_tab_rect(header, i), mouse)) return i;
	}
	return -1;
}

fn bool console_tab_close_at(ConsoleManager* manager, Rect header, RLVector2 mouse)
{
	int index = console_tab_at(manager, header, mouse);
	if (index < 0) return false;
	Rect tab    = console_tab_rect(header, index);
	float close = ui::pxf(16.0f);
	return mouse[0] >= tab.x + tab.width - close - ui::pxf(4.0f);
}

fn Rect ConsolePanel.output_rect(&self)
{
	Rect panel   = self.rect();
	float header = ui::pxf(HEADER_HEIGHT);
	float input  = ui::pxf(INPUT_HEIGHT);
	return {
		.x = panel.x,
		.y = panel.y + header,
		.width = panel.width,
		.height = panel.height - header - input,
	};
}

fn Rect ConsolePanel.input_rect(&self)
{
	Rect panel  = self.rect();
	float input = ui::pxf(INPUT_HEIGHT);
	return {
		.x = panel.x + ui::pxf(PADDING),
		.y = panel.y + panel.height - input,
		.width = panel.width - ui::pxf(PADDING) * 2.0f,
		.height = input - ui::pxf(PADDING) * 0.5f,
	};
}

fn Rect ConsolePanel.button_rect(&self, ConsoleButton button)
{
	Rect panel = self.rect();
	Rect input = self.input_rect();
	float bw   = ui::pxf(BUTTON_WIDTH);
	float bh   = ui::pxf(BUTTON_HEIGHT);
	float gap  = ui::pxf(BUTTON_GAP);
	float pad  = ui::pxf(PADDING);
	int index  = (int)button;
	return {
		.x = panel.x + panel.width - pad - bw - (float)index * (bw + gap),
		.y = input.y + (input.height - bh) / 2.0f,
		.width = bw,
		.height = bh,
	};
}

fn bool ConsolePanel.button_enabled(&self, ConsoleButton button, Console* console)
{
	switch (button)
	{
		case ConsoleButton.RUN:
			return !console.running() && console.input.len() > 0;
		case ConsoleButton.KILL:
			return console.running();
		case ConsoleButton.CLEAR:
		case ConsoleButton.COPY:
			return console.buffer.line_count() > 0;
		case ConsoleButton.COUNT:
			return false;
	}
}

fn int ConsolePanel.button_at(&self, RLVector2 point, Console* console)
{
	for (int i = 0; i < BUTTON_COUNT; i++)
	{
		ConsoleButton button = (ConsoleButton)i;
		if (!self.button_enabled(button, console)) continue;
		Rect r = self.button_rect(button);
		if (point[0] >= r.x && point[0] <= r.x + r.width && point[1] >= r.y && point[1] <= r.y + r.height) return i;
	}
	return -1;
}

fn int ConsolePanel.visible_rows(&self, EditorMetrics metrics)
{
	Rect output = self.output_rect();
	if (metrics.line_height <= 0.0f) return 1;
	int rows = (int)(output.height / metrics.line_height);
	return rows > 0 ? rows : 1;
}

fn float ConsolePanel.output_width(&self, Console* console, EditorMetrics metrics)
{
	if (self.output_width_revision == console.buffer.revision) return self.output_max_width;
	float max = 0.0f;
	for (sz i = 0; i < console.buffer.line_count(); i++)
	{
		ConsoleLine* line = console.buffer.line_at(i);
		float width       = (float)line.text.len * metrics.char_width;
		if (width > max) max = width;
	}
	self.output_max_width = max;
	self.output_width_revision = console.buffer.revision;
	return max;
}

fn void ConsolePanel.scroll_horizontal(&self, Console* console, EditorMetrics metrics, float delta)
{
	Rect output   = self.output_rect();
	float view    = output.width - ui::pxf(PADDING) * 2.0f;
	float content = self.output_width(console, metrics);
	self.output_scroll_x = console_clamp_hscroll(self.output_scroll_x + delta, content, view);
}

fn void ConsolePanel.clear_selection(&self)
{
	self.selecting = false;
	self.has_selection = false;
	self.sel_anchor_line = 0;
	self.sel_anchor_offset = 0;
	self.sel_cursor_line = 0;
	self.sel_cursor_offset = 0;
}

fn bool ConsolePanel.selection_range(
	&self,
	Console* console,
	sz* start_line,
	usz* start_offset,
	sz* end_line,
	usz* end_offset
)
{
	if (!self.has_selection) return false;
	if (console.buffer.first != self.sel_first_line)
	{
		self.clear_selection();
		return false;
	}
	bool forward = self.sel_anchor_line < self.sel_cursor_line
		|| (self.sel_anchor_line == self.sel_cursor_line && self.sel_anchor_offset <= self.sel_cursor_offset);
	if (forward)
	{
		*start_line = self.sel_anchor_line;
		*start_offset = self.sel_anchor_offset;
		*end_line = self.sel_cursor_line;
		*end_offset = self.sel_cursor_offset;
	}
	else
	{
		*start_line = self.sel_cursor_line;
		*start_offset = self.sel_cursor_offset;
		*end_line = self.sel_anchor_line;
		*end_offset = self.sel_anchor_offset;
	}
	if (*start_line == *end_line && *start_offset == *end_offset) return false;
	ConsoleLine* line = console.buffer.line_at(*start_line);
	if (!line) return false;
	if (*start_offset > line.text.len) *start_offset = line.text.len;
	line = console.buffer.line_at(*end_line);
	if (!line) return false;
	if (*end_offset > line.text.len) *end_offset = line.text.len;
	return true;
}

fn int ConsolePanel.line_at_mouse(&self, Console* console, EditorMetrics metrics, RLVector2 mouse, Rect output)
{
	int count = (int)console.buffer.line_count();
	if (count == 0) return -1;
	int scroll = self.scroll_for(console, metrics);
	float rel  = (mouse[1] - output.y) / metrics.line_height;
	int line   = scroll + (int)rel;
	if (rel < 0.0f) line = scroll;
	if (line < 0) line = 0;
	if (line >= count) line = count - 1;
	return line;
}

fn void ConsolePanel.begin_selection(&self, Console* console, EditorMetrics metrics, RLVector2 mouse, bool double_click)
{
	Rect output = self.output_rect();
	int line    = self.line_at_mouse(console, metrics, mouse, output);
	if (line < 0) return;
	ConsoleLine* text_line = console.buffer.line_at(line);
	if (!text_line) return;
	float x    = mouse[0] - (output.x + ui::pxf(PADDING) - self.output_scroll_x);
	usz offset = console_offset_at_x(text_line.text, x, metrics.char_width);
	self.sel_first_line = console.buffer.first;
	self.sel_anchor_line = line;
	self.sel_anchor_offset = offset;
	self.sel_cursor_line = line;
	self.sel_cursor_offset = offset;
	if (double_click)
	{
		usz start = 0;
		usz end   = 0;
		console_word_range(text_line.text, offset, &start, &end);
		self.sel_anchor_offset = start;
		self.sel_cursor_offset = end;
		self.has_selection = start != end;
		self.selecting = false;
	}
	else
	{
		self.has_selection = false;
		self.selecting = true;
	}
}

fn void ConsolePanel.update_selection(&self, Console* console, EditorMetrics metrics, RLVector2 mouse)
{
	Rect output = self.output_rect();
	int line    = self.line_at_mouse(console, metrics, mouse, output);
	if (line < 0) return;
	ConsoleLine* text_line = console.buffer.line_at(line);
	if (!text_line) return;
	float x = mouse[0] - (output.x + ui::pxf(PADDING) - self.output_scroll_x);
	self.sel_cursor_line = line;
	self.sel_cursor_offset = console_offset_at_x(text_line.text, x, metrics.char_width);
	self.has_selection = self.sel_anchor_line != self.sel_cursor_line
		|| self.sel_anchor_offset != self.sel_cursor_offset;
}

fn String ConsolePanel.selection_text(&self, Console* console, Allocator allocator)
{
	sz start_line;
	usz start_offset;
	sz end_line;
	usz end_offset;
	if (!self.selection_range(console, &start_line, &start_offset, &end_line, &end_offset)) return "";
	DString out;
	out.init(allocator);
	for (sz i = start_line; i <= end_line; i++)
	{
		ConsoleLine* line = console.buffer.line_at(i);
		if (!line) break;
		usz a = i == start_line ? start_offset : 0;
		usz b = i == end_line ? end_offset : line.text.len;
		if (b > a) out.append_string(line.text[a:b - a]);
		if (i != end_line) out.append_char('\n');
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn void ConsolePanel.copy_selection_or_all(&self, Console* console)
{
	@pool()
	{
		String selected = self.selection_text(console, tmem);
		if (selected.len > 0)
		{
			rl::set_clipboard_text(selected.zstr_tcopy());
			return;
		}
	};
	self.copy_output(console);
}

fn int ConsolePanel.max_scroll(&self, Console* console, EditorMetrics metrics)
{
	return console_max_scroll((int)console.buffer.line_count(), self.visible_rows(metrics));
}

fn int ConsolePanel.scroll_for(&self, Console* console, EditorMetrics metrics)
{
	int lines           = (int)console.buffer.line_count();
	int visible         = self.visible_rows(metrics);
	ui::ScrollList list = console_scroll_state(lines, visible, self.scroll);
	if (self.pinned) return list.max_scroll();
	list.clamp();
	return list.scroll;
}

fn void ConsolePanel.scroll_by(&self, Console* console, EditorMetrics metrics, int delta)
{
	int lines   = (int)console.buffer.line_count();
	int visible = self.visible_rows(metrics);
	ui::ScrollList list = console_scroll_state(
		lines,
		visible,
		self.pinned ? console_max_scroll(lines, visible) : self.scroll
	);
	list.scroll_by(delta);
	self.scroll = list.scroll;
	self.pinned = self.scroll >= list.max_scroll();
}

fn void ConsolePanel.copy_output(&self, Console* console)
{
	DString out;
	out.init(mem);
	for (sz i = 0; i < console.buffer.line_count(); i++)
	{
		ConsoleLine* line = console.buffer.line_at(i);
		out.append_string(line.text);
		out.append_char('\n');
	}
	rl::set_clipboard_text(out.zstr_view());
	out.free();
}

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
		int a = (int)entry[i] & 0xFF;
		int b = (int)input[i] & 0xFF;
		if (fold)
		{
			a = lower_ascii(a);
			b = lower_ascii(b);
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

fn String ConsolePanel.find_query_view(&self)
{
	return (String)self.find_query[0:self.find_len];
}

fn void ConsolePanel.find_close(&self)
{
	self.find_open = false;
	self.find_count = 0;
	self.find_dirty = false;
}

fn void ConsolePanel.find_open_panel(&self)
{
	self.find_open = true;
	self.find_dirty = true;
	self.find_index = 0;
}

fn void ConsolePanel.find_set(&self, String query)
{
	usz count = ui::utf8_prefix_len(query, FIND_QUERY_MAX);
	for (usz i = 0; i < count; i++)
	{
		self.find_query[i] = query[i];
	}
	self.find_len = (int)count;
	self.find_query[self.find_len] = 0;
	self.find_dirty = true;
}

fn void ConsolePanel.find_backspace(&self)
{
	ui::field_text_backspace(&self.find_query[0], &self.find_len);
}

fn int lower_ascii(int c)
{
	if (c >= 'A' && c <= 'Z') return c + ('a' - 'A');
	return c;
}

fn void ConsolePanel.find_refresh(&self, Console* console)
{
	if (!self.find_open) return;
	if (!self.find_dirty && self.find_revision == console.buffer.revision) return;
	self.find_revision = console.buffer.revision;
	self.find_dirty = false;
	self.find_count = 0;
	if (self.find_len == 0) return;
	String query = self.find_query_view();
	for (sz line_index = 0; line_index < console.buffer.line_count(); line_index++)
	{
		ConsoleLine* line = console.buffer.line_at(line_index);
		if (line.text.len < query.len) continue;
		usz limit = line.text.len - query.len;
		for (usz i = 0; i <= limit; i++)
		{
			bool match = true;
			for (usz j = 0; j < query.len; j++)
			{
				if (lower_ascii((int)line.text[i + j] & 0xFF) != lower_ascii((int)query[j] & 0xFF))
				{
					match = false;
					break;
				}
			}
			if (!match) continue;
			if (self.find_count < FIND_MAX_MATCHES)
			{
				self.find_matches[self.find_count] = { .line = line_index, .start = i, .len = query.len };
				self.find_count++;
			}
		}
	}
	if (self.find_count == 0)
	{
		self.find_index = 0;
	}
	else if (self.find_index >= self.find_count)
	{
		self.find_index = self.find_count - 1;
	}
}

fn void ConsolePanel.find_next(&self, Console* console, EditorMetrics metrics, int dir)
{
	self.find_refresh(console);
	if (self.find_count == 0) return;
	int next = self.find_index + dir;
	next = (next % self.find_count + self.find_count) % self.find_count;
	self.find_index = next;
	ConsoleFindMatch match = self.find_matches[next];
	int visible            = self.visible_rows(metrics);
	int target             = (int)match.line - visible / 2;
	int max                = self.max_scroll(console, metrics);
	if (target < 0) target = 0;
	if (target > max) target = max;
	self.scroll = target;
	self.pinned = false;
}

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

fn bool ConsolePanel.update_input(&self, Console* console, keymap::Keymap* keymap, EditorMetrics metrics)
{
	if (!self.visible) return false;
	self.exit_requested = false;
	if (console.pty_enabled && console.terminal_active)
	{
		return self.update_terminal_input(console, keymap, metrics);
	}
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

fn void ConsolePanel.update_mouse(
	&self,
	ConsoleManager* manager,
	Console* console,
	EditorMetrics metrics,
	RLVector2 mouse
)
{
	self.focus_requested = false;
	if (!self.visible) return;
	if (self.has_selection && console.buffer.first != self.sel_first_line) self.clear_selection();
	Rect panel  = self.rect();
	Rect header = self.header_rect();
	Rect input  = self.input_rect();
	Rect output = self.output_rect();

	if (rl::is_mouse_button_pressed(rl::RLMouseButton.LEFT))
	{
		int tab = console_tab_at(manager, header, mouse);
		if (tab >= 0)
		{
			if (console_tab_close_at(manager, header, mouse))
			{
				(void)manager.close_session(tab);
			}
			else
			{
				manager.select(tab);
			}
			if (manager.visible)
			{
				ConsolePanel* active = manager.active_panel();
				if (active) active.focus_requested = true;
			}
			return;
		}
		if (ui::pointer_in(console_new_tab_rect(manager, header), mouse))
		{
			(void)manager.add_session();
			ConsolePanel* active = manager.active_panel();
			if (active) active.focus_requested = true;
			return;
		}
		if (mouse[1] >= panel.y && mouse[1] <= panel.y + ui::pxf(RESIZE_GRAB))
		{
			self.resizing = true;
		}
		else
		{
			int button = self.button_at(mouse, console);
			if (button >= 0)
			{
				switch ((ConsoleButton)button)
				{
					case ConsoleButton.RUN:
						(void)console.submit();
						self.pinned = self.auto_scroll;
						self.input_scroll = 0.0f;
						break;
					case ConsoleButton.KILL:
						console.kill();
						self.clear_selection();
						break;
					case ConsoleButton.CLEAR:
						console.clear();
						self.scroll = 0;
						self.output_scroll_x = 0.0f;
						self.pinned = true;
						self.clear_selection();
						break;
					case ConsoleButton.COPY:
						self.copy_selection_or_all(console);
						break;
					case ConsoleButton.COUNT:
						break;
				}
				self.focus_requested = true;
			}
			else if (mouse[0] >= output.x && mouse[0] <= output.x + output.width && mouse[1] >= output.y
				&& mouse[1] <= output.y + output.height)
			{
				double now        = rl::get_time();
				bool double_click = now - self.last_click_time < 0.4 && math::abs(
					mouse[0] - self.last_click_pos[0]
				) < 5.0f && math::abs(mouse[1] - self.last_click_pos[1]) < 5.0f;
				self.last_click_time = now;
				self.last_click_pos = mouse;
				self.begin_selection(console, metrics, mouse, double_click);
				self.focus_requested = true;
			}
			else if (mouse[0] >= panel.x && mouse[0] <= panel.x + panel.width && mouse[1] >= panel.y
				&& mouse[1] <= panel.y + panel.height)
			{
				self.clear_selection();
				self.focus_requested = true;
			}
		}
	}

	if (self.selecting)
	{
		if (rl::is_mouse_button_down(rl::RLMouseButton.LEFT))
		{
			self.update_selection(console, metrics, mouse);
		}
		else
		{
			self.selecting = false;
		}
	}

	if (self.resizing)
	{
		if (rl::is_mouse_button_down(rl::RLMouseButton.LEFT))
		{
			Rect content       = topbar::content_rect();
			float bottom_inset = topbar::position() == topbar::TopBarPosition.BOTTOM
				? topbar::thickness_for(topbar::TopBarPosition.BOTTOM)
				: 0.0f;
			float height       = ((float)rl::get_screen_height() - bottom_inset - mouse[1]) / ui::scale();
			float max          = content.height / ui::scale() - MIN_HEIGHT;
			if (max < MIN_HEIGHT) max = MIN_HEIGHT;
			self.height = math::clamp(height, MIN_HEIGHT, max);
		}
		else
		{
			self.resizing = false;
		}
	}

	if (mouse[0] >= output.x && mouse[0] <= output.x + output.width && mouse[1] >= output.y
		&& mouse[1] <= output.y + output.height)
	{
		float wheel = rl::get_mouse_wheel_move();
		if (wheel != 0.0f)
		{
			if (shift_down())
			{
				self.scroll_horizontal(console, metrics, -wheel * metrics.char_width * 8.0f);
			}
			else
			{
				self.scroll_by(console, metrics, -(int)(wheel * (float)self.wheel_lines));
			}
		}
	}
	if (mouse[1] >= panel.y && mouse[1] <= panel.y + ui::pxf(
		RESIZE_GRAB
	) && mouse[0] >= panel.x && mouse[0] <= panel.x + panel.width)
	{
		ui::request_cursor(rl::RLMouseCursor.RESIZE_NS, 4);
	}
}