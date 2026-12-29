module yun::console;

import raylib6::rl;
import std::math::geometry;
import yun::editor;
import yun::topbar;
import yun::ui;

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
	return ui::pointer_in(self.rect(), point);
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
		if (ui::pointer_in(self.button_rect(button), point)) return i;
	}
	return -1;
}