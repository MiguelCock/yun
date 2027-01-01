module yun::console;

import std::math::geometry;
import yun::editor;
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
	bool leave_requested;
	bool consumed;
	ui::InteractionScope focus_capture;
	bool targets_registered;
	bool terminal_mode;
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
	self.leave_requested = false;
	self.consumed = false;
	self.focus_capture = 0;
	self.targets_registered = false;
	self.terminal_mode = false;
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

fn void console_reset_click_tracking()
{
	(void)ui::interaction_click_count(0, { 0.0f, 0.0f }, -1.0);
}

fn void ConsolePanel.open(&self)
{
	self.visible = true;
	self.focused = true;
	self.pinned = self.auto_scroll;
	self.resizing = false;
	self.exit_requested = false;
	self.leave_requested = false;
	self.consumed = false;
	console_reset_click_tracking();
	self.capture_focus();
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
	self.leave_requested = false;
	self.consumed = false;
	self.deactivate_interaction();
}

fn void ConsolePanel.destroy(&self)
{
	self.close();
}

fn void ConsolePanel.capture_focus(&self)
{
	if (!self.visible) return;
	if (self.focus_capture == 0)
	{
		self.focus_capture = ui::interaction_focus_capture_overlay();
	}
	self.sync_focus_widget();
}

fn void ConsolePanel.release_focus(&self)
{
	if (self.focus_capture == 0) return;
	ui::interaction_focus_release(self.focus_capture);
	self.focus_capture = 0;
}

fn void ConsolePanel.sync_focus_widget(&self)
{
	if (self.focus_capture == 0) return;
	if (ui::interaction_focus_scope() != self.focus_capture) return;
	if (self.path_editing)
	{
		ui::interaction_focus_set(console_path_widget());
	}
	else if (self.find_open)
	{
		ui::interaction_focus_set(console_find_widget());
	}
	else if (self.terminal_mode)
	{
		ui::interaction_focus_set(console_terminal_widget());
	}
	else
	{
		ui::interaction_focus_set(console_input_widget());
	}
}

fn void ConsolePanel.unregister_targets(&self)
{
	if (!self.targets_registered) return;
	ui::interaction_unregister_target_prefix("console");
	self.targets_registered = false;
}

fn void ConsolePanel.cancel_pointer_drag(&self)
{
	ui::WidgetId captured = ui::interaction_pointer_capture();
	if (captured != 0
		&& (captured == console_output_widget() || captured == console_terminal_widget()
			|| captured == console_resize_widget()))
	{
		ui::interaction_release_pointer_capture();
	}
	self.selecting = false;
	self.resizing = false;
}

fn void ConsolePanel.deactivate_interaction(&self)
{
	self.release_focus();
	self.cancel_pointer_drag();
	self.unregister_targets();
	self.focus_requested = false;
}

fn ui::WidgetId ConsolePanel.selection_widget(&self, Console* console)
{
	return console.terminal_active ? console_terminal_widget() : console_output_widget();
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