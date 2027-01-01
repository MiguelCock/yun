module yun::console;

import raylib6::rl;
import std::math;
import yun::editor;
import yun::input;
import yun::topbar;
import yun::ui;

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
	if (self.has_selection && !console.terminal_active && console.buffer.first != self.sel_first_line)
	{
		self.clear_selection();
	}
	Rect panel  = self.rect();
	Rect header = self.header_rect();
	Rect output = console.terminal_active ? self.terminal_rect() : self.output_rect();

	if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
	{
		if (ui::pointer_in(self.path_rect(), mouse))
		{
			if (!self.path_editing) self.start_path_edit(console);
			self.focus_requested = true;
			return;
		}
		self.clear_path_edit();
		console.clear_cwd_error();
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
		if (input::mouse_button_down(rl::RLMouseButton.LEFT))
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
		if (input::mouse_button_down(rl::RLMouseButton.LEFT))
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
		float wheel = input::mouse_wheel_move();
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