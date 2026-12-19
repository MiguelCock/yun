module yun::console;

import raylib6::rl;
import std::math::geometry;
import yun::editor;
import yun::topbar;
import yun::ui;

const float DEFAULT_HEIGHT = 220.0f;
const float MIN_HEIGHT     = 120.0f;
const float HEADER_HEIGHT  = 30.0f;
const float INPUT_HEIGHT   = 34.0f;
const float PATH_HEIGHT    = 26.0f;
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
const int PATH_EDIT_MAX    = 512;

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
	bool path_editing;
	bool path_select_all;
	char[PATH_EDIT_MAX + 1] path_buf;
	int path_len;
	int path_cursor;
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
	self.path_editing = false;
	self.path_select_all = false;
	self.path_buf[0] = 0;
	self.path_len = 0;
	self.path_cursor = 0;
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
	self.path_editing = false;
	self.path_select_all = false;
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

fn Rect ConsolePanel.path_rect(&self)
{
	Rect panel   = self.rect();
	float header = ui::pxf(HEADER_HEIGHT);
	return {
		.x = panel.x + ui::pxf(PADDING),
		.y = panel.y + header,
		.width = panel.width - ui::pxf(PADDING) * 2.0f,
		.height = ui::pxf(PATH_HEIGHT),
	};
}

fn Rect ConsolePanel.output_rect(&self)
{
	Rect panel   = self.rect();
	float header = ui::pxf(HEADER_HEIGHT);
	float path   = ui::pxf(PATH_HEIGHT);
	float input  = ui::pxf(INPUT_HEIGHT);
	return {
		.x = panel.x,
		.y = panel.y + header + path,
		.width = panel.width,
		.height = panel.height - header - path - input,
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
	if (console.terminal_active) return false;
	switch (button)
	{
		case ConsoleButton.RUN:
			return !console.running() && console.input.len() > 0;
		case ConsoleButton.KILL:
			return console.running();
		case ConsoleButton.CLEAR:
		case ConsoleButton.COPY:
			return console.buffer.line_count() > 0 || console.terminal_active;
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

fn int ConsolePanel.view_line_count(&self, Console* console)
{
	if (console.terminal_active) return console.terminal.logical_line_count();
	return (int)console.buffer.line_count();
}

fn int ConsolePanel.visible_rows_for(&self, Console* console, EditorMetrics metrics)
{
	if (console.terminal_active) return terminal_rows(self.terminal_rect(), metrics);
	return self.visible_rows(metrics);
}

fn int ConsolePanel.max_scroll(&self, Console* console, EditorMetrics metrics)
{
	return console_max_scroll(self.view_line_count(console), self.visible_rows_for(console, metrics));
}

fn int ConsolePanel.scroll_for(&self, Console* console, EditorMetrics metrics)
{
	int lines           = self.view_line_count(console);
	int visible         = self.visible_rows_for(console, metrics);
	ui::ScrollList list = console_scroll_state(lines, visible, self.scroll);
	if (self.pinned) return list.max_scroll();
	list.clamp();
	return list.scroll;
}

fn void ConsolePanel.scroll_by(&self, Console* console, EditorMetrics metrics, int delta)
{
	int lines   = self.view_line_count(console);
	int visible = self.visible_rows_for(console, metrics);
	ui::ScrollList list = console_scroll_state(
		lines,
		visible,
		self.pinned ? console_max_scroll(lines, visible) : self.scroll
	);
	list.scroll_by(delta);
	self.scroll = list.scroll;
	self.pinned = self.scroll >= list.max_scroll();
}

fn void ConsolePanel.clear_path_edit(&self)
{
	self.path_editing = false;
	self.path_select_all = false;
	self.path_len = 0;
	self.path_cursor = 0;
	self.path_buf[0] = 0;
}

fn void ConsolePanel.path_drop_selection(&self)
{
	if (!self.path_select_all) return;
	self.path_select_all = false;
	self.path_len = 0;
	self.path_cursor = 0;
	self.path_buf[0] = 0;
}

fn void ConsolePanel.start_path_edit(&self, Console* console)
{
	self.path_len = 0;
	self.path_cursor = 0;
	self.path_select_all = false;
	@pool()
	{
		String display = console_display_cwd(tmem, console.root, console.cwd);
		usz count      = display.len;
		if (count > (usz)PATH_EDIT_MAX)
		{
			count = (usz)PATH_EDIT_MAX;
			while (count > 0 && (((int)display[count] & 0xC0) == 0x80)) count--;
		}
		for (usz i = 0; i < count; i++) self.path_buf[i] = display[i];
		self.path_len = (int)count;
		self.path_buf[self.path_len] = 0;
		self.path_cursor = self.path_len;
	};
	self.path_editing = true;
	self.path_select_all = true;
	console.clear_cwd_error();
}

fn String ConsolePanel.path_view(&self)
{
	return (String)self.path_buf[0:self.path_len];
}

fn void ConsolePanel.path_insert_codepoint(&self, int codepoint)
{
	if (codepoint < 32 || codepoint > 0x10FFFF) return;
	self.path_drop_selection();
	if (self.path_cursor < 0) self.path_cursor = 0;
	if (self.path_cursor > self.path_len) self.path_cursor = self.path_len;
	char[4] encoded;
	int count = encode_utf8(codepoint, &encoded[0]);
	if (self.path_len + count > PATH_EDIT_MAX) return;
	for (int i = self.path_len; i > self.path_cursor; i--)
	{
		self.path_buf[i - 1 + count] = self.path_buf[i - 1];
	}
	for (int i = 0; i < count; i++) self.path_buf[self.path_cursor + i] = encoded[i];
	self.path_len += count;
	self.path_cursor += count;
	self.path_buf[self.path_len] = 0;
}

fn void ConsolePanel.path_insert_string(&self, String text)
{
	for (usz i = 0; i < text.len;)
	{
		int b   = (int)text[i] & 0xFF;
		int len = 1;
		int cp  = b;
		if (b >= 0xC2 && b <= 0xDF)
		{
			len = 2;
			cp = b & 0x1F;
		}
		else if (b >= 0xE0 && b <= 0xEF)
		{
			len = 3;
			cp = b & 0x0F;
		}
		else if (b >= 0xF0 && b <= 0xF4)
		{
			len = 4;
			cp = b & 0x07;
		}
		if (i + (usz)len > text.len) len = 1;
		for (int k = 1; k < len; k++) cp = (cp << 6) | ((int)text[i + (usz)k] & 0x3F);
		self.path_insert_codepoint(cp);
		i += (usz)len;
	}
}

fn void ConsolePanel.path_backspace(&self)
{
	if (self.path_select_all)
	{
		self.path_drop_selection();
		return;
	}
	if (self.path_cursor <= 0) return;
	sz start = (sz)self.path_cursor - 1;
	while (start > 0 && (((int)self.path_buf[start] & 0xC0) == 0x80)) start--;
	int count = self.path_cursor - (int)start;
	for (int i = self.path_cursor; i <= self.path_len; i++) self.path_buf[i - count] = self.path_buf[i];
	self.path_len -= count;
	self.path_cursor -= count;
}

fn void ConsolePanel.path_delete(&self)
{
	if (self.path_select_all)
	{
		self.path_drop_selection();
		return;
	}
	if (self.path_cursor >= self.path_len) return;
	int end = self.path_cursor + 1;
	while (end < self.path_len && (((int)self.path_buf[end] & 0xC0) == 0x80)) end++;
	int count = end - self.path_cursor;
	for (int i = end; i <= self.path_len; i++) self.path_buf[i - count] = self.path_buf[i];
	self.path_len -= count;
}

fn void ConsolePanel.path_move_left(&self)
{
	if (self.path_select_all)
	{
		self.path_select_all = false;
		self.path_cursor = 0;
		return;
	}
	if (self.path_cursor <= 0) return;
	self.path_cursor--;
	while (self.path_cursor > 0 && (((int)self.path_buf[self.path_cursor] & 0xC0) == 0x80)) self.path_cursor--;
}

fn void ConsolePanel.path_move_right(&self)
{
	if (self.path_select_all)
	{
		self.path_select_all = false;
		self.path_cursor = self.path_len;
		return;
	}
	if (self.path_cursor >= self.path_len) return;
	self.path_cursor++;
	while (self.path_cursor < self.path_len && (((int)self.path_buf[self.path_cursor] & 0xC0) == 0x80))
	{
		self.path_cursor++;
	}
}

fn void ConsolePanel.path_home(&self)
{
	self.path_select_all = false;
	self.path_cursor = 0;
}

fn void ConsolePanel.path_end(&self)
{
	self.path_select_all = false;
	self.path_cursor = self.path_len;
}

fn bool ConsolePanel.commit_path(&self, Console* console)
{
	if (console.change_cwd(self.path_view()))
	{
		self.clear_path_edit();
		return true;
	}
	return false;
}