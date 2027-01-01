module yun::console;

import raylib6::rl;
import std::math::geometry;
import yun::editor;
import yun::topbar;
import yun::ui;

const int CONSOLE_FALLBACK_SCREEN_W = 1280;
const int CONSOLE_FALLBACK_SCREEN_H = 720;

const uint CONSOLE_PANEL_WIDGET       = 15000;
const uint CONSOLE_HEADER_WIDGET      = 15001;
const uint CONSOLE_TAB_WIDGET_BASE    = 15010;
const uint CONSOLE_NEW_TAB_WIDGET     = 15300;
const uint CONSOLE_PATH_WIDGET        = 15310;
const uint CONSOLE_FIND_WIDGET        = 15320;
const uint CONSOLE_BUTTON_WIDGET_BASE = 15400;
const uint CONSOLE_OUTPUT_WIDGET      = 15500;
const uint CONSOLE_TERMINAL_WIDGET    = 15501;
const uint CONSOLE_INPUT_WIDGET       = 15600;
const uint CONSOLE_RESIZE_WIDGET      = 15700;
const uint CONSOLE_ROW_WIDGET_BASE    = 40000;
const int CONSOLE_MAX_TAB_TARGETS     = 16;

fn bool console_target_room(int needed)
{
	return ui::interaction_target_count() + needed <= ui::INTERACTION_MAX_TARGETS;
}

fn ui::WidgetId console_panel_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, CONSOLE_PANEL_WIDGET);
}

fn ui::WidgetId console_header_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, CONSOLE_HEADER_WIDGET);
}

fn ui::WidgetId console_tab_widget(int index)
{
	if (index < 0) return 0;
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, CONSOLE_TAB_WIDGET_BASE + (uint)index * 2u);
}

fn ui::WidgetId console_tab_close_widget(int index)
{
	if (index < 0) return 0;
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, CONSOLE_TAB_WIDGET_BASE + (uint)index * 2u + 1u);
}

fn ui::WidgetId console_new_tab_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, CONSOLE_NEW_TAB_WIDGET);
}

fn ui::WidgetId console_path_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, CONSOLE_PATH_WIDGET);
}

fn ui::WidgetId console_find_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, CONSOLE_FIND_WIDGET);
}

fn ui::WidgetId console_button_widget(int button)
{
	if (button < 0 || button >= BUTTON_COUNT) return 0;
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, CONSOLE_BUTTON_WIDGET_BASE + (uint)button);
}

fn ui::WidgetId console_output_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, CONSOLE_OUTPUT_WIDGET);
}

fn ui::WidgetId console_terminal_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, CONSOLE_TERMINAL_WIDGET);
}

fn ui::WidgetId console_input_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, CONSOLE_INPUT_WIDGET);
}

fn ui::WidgetId console_resize_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, CONSOLE_RESIZE_WIDGET);
}

fn ui::WidgetId console_row_widget(int line)
{
	if (line < 0) return 0;
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, CONSOLE_ROW_WIDGET_BASE + (uint)line);
}

fn int console_screen_w()
{
	int width = rl::get_screen_width();
	return width > 0 ? width : CONSOLE_FALLBACK_SCREEN_W;
}

fn int console_screen_h()
{
	int height = rl::get_screen_height();
	return height > 0 ? height : CONSOLE_FALLBACK_SCREEN_H;
}

fn Rect console_content_rect()
{
	Rect content = topbar::content_rect();
	if (content.width <= 0.0f || content.height <= 0.0f)
	{
		content = topbar::content_rect_for(topbar::position(), (float)console_screen_w(), (float)console_screen_h());
	}
	return content;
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

fn Rect ConsolePanel.rect(&self)
{
	Rect content       = console_content_rect();
	float screen_w     = (float)console_screen_w();
	float bottom_inset = topbar::position() == topbar::TopBarPosition.BOTTOM
		? topbar::thickness_for(topbar::TopBarPosition.BOTTOM)
		: 0.0f;
	return console_panel_rect(
		self.height,
		console_screen_w(),
		console_screen_h(),
		content.x,
		screen_w - content.x - content.width,
		bottom_inset
	);
}

fn bool ConsolePanel.contains_screen(&self, RLVector2 point)
{
	if (!self.visible) return false;
	return ui::interaction_point_in_rect(self.rect(), point);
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

fn bool console_tab_fits(Rect header, Rect tab)
{
	return tab.x + tab.width <= header.x + header.width - ui::pxf(130.0f);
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

fn Rect console_tab_close_rect(Rect tab)
{
	float close = ui::pxf(16.0f);
	return {
		.x = tab.x + tab.width - close - ui::pxf(4.0f),
		.y = tab.y,
		.width = close + ui::pxf(4.0f),
		.height = tab.height,
	};
}

fn int console_tab_at(ConsoleManager* manager, Rect header, RLVector2 mouse)
{
	for (int i = 0; i < (int)manager.sessions.len(); i++)
	{
		Rect tab = console_tab_rect(header, i);
		if (!console_tab_fits(header, tab)) break;
		if (ui::interaction_point_in_rect(tab, mouse)) return i;
	}
	return -1;
}

fn bool console_tab_close_at(ConsoleManager* manager, Rect header, RLVector2 mouse)
{
	int index = console_tab_at(manager, header, mouse);
	if (index < 0) return false;
	Rect tab = console_tab_rect(header, index);
	return ui::interaction_point_in_rect(console_tab_close_rect(tab), mouse);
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

fn Rect ConsolePanel.path_field_rect(&self)
{
	Rect bar = self.path_rect();
	return {
		.x = bar.x,
		.y = bar.y + ui::pxf(2.0f),
		.width = bar.width,
		.height = bar.height - ui::pxf(4.0f),
	};
}

fn Rect ConsolePanel.find_rect(&self)
{
	Rect header  = self.header_rect();
	float find_w = ui::pxf(260.0f);
	float max_w  = header.width - ui::pxf(170.0f);
	if (find_w > max_w) find_w = max_w;
	if (find_w < ui::pxf(120.0f)) find_w = ui::pxf(120.0f);
	return {
		.x = header.x + ui::pxf(86.0f),
		.y = header.y + ui::pxf(3.0f),
		.width = find_w,
		.height = header.height - ui::pxf(6.0f),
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

fn Rect ConsolePanel.input_text_rect(&self)
{
	Rect input         = self.input_rect();
	float button_space = (float)BUTTON_COUNT * ui::pxf(BUTTON_WIDTH) + (float)(BUTTON_COUNT - 1) * ui::pxf(BUTTON_GAP);
	Rect text_rect = {
		.x = input.x + ui::pxf(PADDING) + ui::pxf(14.0f),
		.y = input.y,
		.width = input.width - ui::pxf(PADDING) * 2.0f - ui::pxf(14.0f) - button_space,
		.height = input.height,
	};
	if (text_rect.width < ui::pxf(40.0f)) text_rect.width = ui::pxf(40.0f);
	return text_rect;
}

fn Rect ConsolePanel.resize_rect(&self)
{
	Rect panel = self.rect();
	return {
		.x = panel.x,
		.y = panel.y,
		.width = panel.width,
		.height = ui::pxf(RESIZE_GRAB),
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
		if (ui::interaction_point_in_rect(self.button_rect(button), point)) return i;
	}
	return -1;
}

fn ui::ScrollList console_scroll_list_for(Rect bounds, float row_height, int row_count, int visible_rows, int scroll)
{
	if (visible_rows < 1) visible_rows = 1;
	if (row_height <= 0.0f) row_height = 1.0f;
	return {
		.bounds = {
			.x = bounds.x,
			.y = bounds.y,
			.width = bounds.width,
			.height = (float)visible_rows * row_height + 0.001f,
		},
		.row_height = row_height,
		.row_count = row_count > 0 ? row_count : 0,
		.scroll = scroll,
	};
}

fn ui::ScrollList ConsolePanel.output_scroll_list(&self, Console* console, EditorMetrics metrics)
{
	float row_height = metrics.line_height > 0.0f ? metrics.line_height : 1.0f;
	return console_scroll_list_for(
		self.output_rect(),
		row_height,
		(int)console.buffer.line_count(),
		self.visible_rows(metrics),
		self.scroll_for(console, metrics)
	);
}

fn ui::ScrollList ConsolePanel.terminal_scroll_list(&self, Console* console, EditorMetrics metrics)
{
	Rect area        = self.terminal_rect();
	float row_height = metrics.line_height > 0.0f ? metrics.line_height : 1.0f;
	return console_scroll_list_for(
		area,
		row_height,
		console.terminal.logical_line_count(),
		terminal_rows(area, metrics),
		self.scroll_for(console, metrics)
	);
}

fn ui::ScrollList ConsolePanel.active_scroll_list(&self, Console* console, EditorMetrics metrics)
{
	if (console.terminal_active) return self.terminal_scroll_list(console, metrics);
	return self.output_scroll_list(console, metrics);
}