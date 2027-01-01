module yun::console;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::editor;
import yun::topbar;
import yun::ui;

fn String console_button_target_name(ConsoleButton button)
{
	switch (button)
	{
		case ConsoleButton.RUN:
			return "console.run";
		case ConsoleButton.KILL:
			return "console.kill";
		case ConsoleButton.CLEAR:
			return "console.clear";
		case ConsoleButton.COPY:
			return "console.copy";
		case ConsoleButton.COUNT:
			return "";
	}
}

fn void ConsolePanel.register_targets(&self, ConsoleManager* manager, Console* console, EditorMetrics metrics)
{
	ui::interaction_unregister_target_prefix("console");
	self.targets_registered = true;
	self.terminal_mode = console.terminal_active;
	Rect panel = self.rect();
	ui::interaction_register_target(console_panel_widget(), "console", panel);
	ui::interaction_register_target(console_header_widget(), "console.header", self.header_rect());
	if (self.find_open)
	{
		ui::interaction_register_target(console_find_widget(), "console.find", self.find_rect());
	}
	ui::interaction_register_target(console_path_widget(), "console.path", self.path_rect());
	ui::interaction_register_target(console_resize_widget(), "console.resize", self.resize_rect());
	if (!console.terminal_active)
	{
		ui::interaction_register_target(console_input_widget(), "console.input", self.input_rect());
		for (int i = 0; i < BUTTON_COUNT; i++)
		{
			ConsoleButton button = (ConsoleButton)i;
			ui::interaction_register_target(
				console_button_widget(i),
				console_button_target_name(button),
				self.button_rect(button)
			);
		}
		ui::interaction_register_target(console_output_widget(), "console.output", self.output_rect());
	}
	else
	{
		ui::interaction_register_target(console_terminal_widget(), "console.terminal", self.terminal_rect());
	}
	if (manager.sessions.len() > 1)
	{
		Rect header = self.header_rect();
		for (int i = 0; i < (int)manager.sessions.len() && i < CONSOLE_MAX_TAB_TARGETS; i++)
		{
			Rect tab = console_tab_rect(header, i);
			if (!console_tab_fits(header, tab) || !console_target_room(2)) break;
			ui::interaction_register_target_indexed(console_tab_widget(i), "console.tab.", i, tab);
			ui::interaction_register_target_indexed(
				console_tab_close_widget(i),
				"console.tab.close.",
				i,
				console_tab_close_rect(tab)
			);
		}
		Rect new_tab = console_new_tab_rect(manager, header);
		if (console_tab_fits(header, new_tab) && console_target_room(1))
		{
			ui::interaction_register_target(console_new_tab_widget(), "console.new-tab", new_tab);
		}
	}
	if (console.terminal_active)
	{
		Rect area           = self.terminal_rect();
		ui::ScrollList list = self.terminal_scroll_list(console, metrics);
		int visible         = list.visible_rows();
		for (int slot = 0; slot < visible; slot++)
		{
			if (!console_target_room(1)) break;
			int line = list.scroll + slot;
			if (line < 0 || line >= list.row_count) break;
			Rect row_rect = list.row_rect(line);
			if (row_rect.y >= area.y + area.height) break;
			ui::interaction_register_target_indexed(console_row_widget(line), "console.row.", line, row_rect);
		}
		return;
	}
	Rect output         = self.output_rect();
	ui::ScrollList list = self.output_scroll_list(console, metrics);
	int visible         = list.visible_rows();
	for (int slot = 0; slot < visible; slot++)
	{
		if (!console_target_room(1)) break;
		int line = list.scroll + slot;
		if (line < 0 || line >= list.row_count) break;
		Rect row_rect = list.row_rect(line);
		if (row_rect.y >= output.y + output.height) break;
		ui::interaction_register_target_indexed(console_row_widget(line), "console.row.", line, row_rect);
	}
}

fn void ConsolePanel.update_resize_height(&self, RLVector2 point)
{
	Rect content       = console_content_rect();
	float bottom_inset = topbar::position() == topbar::TopBarPosition.BOTTOM
		? topbar::thickness_for(topbar::TopBarPosition.BOTTOM)
		: 0.0f;
	float height       = ((float)console_screen_h() - bottom_inset - point[1]) / ui::scale();
	float max          = content.height / ui::scale() - MIN_HEIGHT;
	if (max < MIN_HEIGHT) max = MIN_HEIGHT;
	self.height = math::clamp(height, MIN_HEIGHT, max);
}

fn void ConsolePanel.perform_button(&self, ConsoleButton button, Console* console)
{
	switch (button)
	{
		case ConsoleButton.RUN:
			(void)console.submit();
			self.pinned = self.auto_scroll;
			self.input_scroll = 0.0f;
		case ConsoleButton.KILL:
			console.kill();
			self.clear_selection();
		case ConsoleButton.CLEAR:
			console.clear();
			self.scroll = 0;
			self.output_scroll_x = 0.0f;
			self.pinned = true;
			self.clear_selection();
		case ConsoleButton.COPY:
			self.copy_selection_or_all(console);
		case ConsoleButton.COUNT:
			break;
	}
}

fn void ConsolePanel.update_hover(
	&self,
	ConsoleManager* manager,
	Console* console,
	EditorMetrics metrics,
	RLVector2 mouse,
	Rect header,
	Rect output
)
{
	if (self.find_open)
	{
		(void)ui::interaction_hover_cursor(console_find_widget(), self.find_rect(), rl::RLMouseCursor.IBEAM, 4);
	}
	if (ui::interaction_hover_cursor(
		console_path_widget(),
		self.path_field_rect(),
		rl::RLMouseCursor.IBEAM,
		4
	) && !self.path_editing)
	{
		ui::tooltip_shortcut(
			"Change Working Directory",
			commands::command_def(commands::CommandId.CONSOLE_FOCUS_PATH).shortcut
		);
	}
	if (manager.sessions.len() > 1)
	{
		for (int i = 0; i < (int)manager.sessions.len(); i++)
		{
			Rect tab = console_tab_rect(header, i);
			if (!console_tab_fits(header, tab)) break;
			if (ui::interaction_hover_cursor(console_tab_widget(i), tab, rl::RLMouseCursor.POINTING_HAND, 5))
			{
				if (ui::interaction_point_in_rect(console_tab_close_rect(tab), mouse))
				{
					ui::tooltip_shortcut(
						"Close Console Session",
						commands::command_def(commands::CommandId.CONSOLE_CLOSE_SESSION).shortcut
					);
				}
				else
				{
					ui::tooltip_shortcut("Console Session", "");
				}
			}
		}
		Rect new_tab = console_new_tab_rect(manager, header);
		if (console_tab_fits(
			header,
			new_tab
		) && ui::interaction_hover_cursor(console_new_tab_widget(), new_tab, rl::RLMouseCursor.POINTING_HAND, 5))
		{
			ui::tooltip_shortcut(
				"New Console Session",
				commands::command_def(commands::CommandId.CONSOLE_NEW_SESSION).shortcut
			);
		}
	}
	for (int i = 0; i < BUTTON_COUNT; i++)
	{
		ConsoleButton button = (ConsoleButton)i;
		if (!self.button_enabled(button, console)) continue;
		(void)ui::interaction_hover_cursor(
			console_button_widget(i),
			self.button_rect(button),
			rl::RLMouseCursor.POINTING_HAND,
			5
		);
	}
	ui::interaction_push_clip(output);
	if (console.terminal_active)
	{
		int line = -1;
		int col  =  0;
		if (self.terminal_cell_at_point(console, metrics, mouse, &line, &col))
		{
			Rect row_rect = self.terminal_scroll_list(console, metrics).row_rect(line);
			(void)ui::interaction_hover(console_row_widget(line), row_rect);
		}
		else if (ui::interaction_pointer_over(output))
		{
			(void)ui::interaction_hover(console_terminal_widget(), output);
		}
	}
	else
	{
		int line = self.output_row_at_point(console, metrics, mouse);
		if (line >= 0)
		{
			Rect row_rect = self.output_scroll_list(console, metrics).row_rect(line);
			(void)ui::interaction_hover(console_row_widget(line), row_rect);
		}
		else if (ui::interaction_pointer_over(output))
		{
			(void)ui::interaction_hover(console_output_widget(), output);
		}
	}
	ui::interaction_pop_clip();
	(void)ui::interaction_hover_cursor(console_input_widget(), self.input_text_rect(), rl::RLMouseCursor.IBEAM, 4);
	(void)ui::interaction_hover_cursor(console_resize_widget(), self.resize_rect(), rl::RLMouseCursor.RESIZE_NS, 4);
}

fn void ConsolePanel.keep_pointer_drag(&self, Console* console, EditorMetrics metrics, RLVector2 mouse)
{
	if (self.selecting)
	{
		ui::WidgetId select = self.selection_widget(console);
		if (ui::interaction_pointer_captured_by(select))
		{
			if (ui::interaction_pointer_down(rl::RLMouseButton.LEFT))
			{
				self.update_selection(console, metrics, mouse);
				ui::interaction_consume_pointer();
				self.consumed = true;
				return;
			}
			ui::interaction_release_pointer_capture();
		}
		self.selecting = false;
	}
	if (self.resizing)
	{
		if (ui::interaction_pointer_captured_by(console_resize_widget()))
		{
			if (ui::interaction_pointer_down(rl::RLMouseButton.LEFT))
			{
				self.update_resize_height(mouse);
				ui::interaction_consume_pointer();
				self.consumed = true;
				return;
			}
			ui::interaction_release_pointer_capture();
		}
		self.resizing = false;
	}
}

fn void ConsolePanel.update_mouse(
	&self,
	ConsoleManager* manager,
	Console* console,
	EditorMetrics metrics,
	double now = 0.0
)
{
	self.focus_requested = false;
	self.leave_requested = false;
	self.consumed = false;
	if (!self.visible) return;
	if (self.has_selection && !console.terminal_active && console.buffer.first != self.sel_first_line)
	{
		self.clear_selection();
	}
	ui::interaction_push_layer(console_panel_widget(), (int)ui::InteractionLayer.PANEL);
	defer ui::interaction_pop_layer();
	self.register_targets(manager, console, metrics);
	if (!ui::interaction_pointer_valid())
	{
		self.cancel_pointer_drag();
		self.sync_focus_widget();
		return;
	}
	if (ui::interaction_pointer_consumed()) return;

	RLVector2 mouse = ui::interaction_pointer();
	Rect panel      = self.rect();
	Rect header     = self.header_rect();
	Rect output     = console.terminal_active ? self.terminal_rect() : self.output_rect();
	bool inside     = ui::interaction_point_in_rect(panel, mouse);
	bool pressed    = ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT);
	self.keep_pointer_drag(console, metrics, mouse);
	if (self.consumed) return;

	bool scrolled = false;
	if (output.contains_point_inclusive(mouse) && ui::interaction_point_in_clip(mouse))
	{
		float wheel = ui::interaction_wheel_move();
		if (wheel != 0.0f)
		{
			scrolled = true;
			if (shift_down())
			{
				self.scroll_horizontal(console, metrics, -wheel * metrics.char_width * 8.0f);
			}
			else
			{
				self.scroll_by(console, metrics, -(int)(wheel * (float)self.wheel_lines));
			}
			self.register_targets(manager, console, metrics);
		}
	}

	self.update_hover(manager, console, metrics, mouse, header, output);

	if (pressed)
	{
		if (ui::interaction_pointer_in(self.path_rect()))
		{
			self.focus_requested = true;
			self.capture_focus();
			if (ui::interaction_press(console_path_widget(), self.path_rect()))
			{
				if (!self.path_editing) self.start_path_edit(console);
				self.sync_focus_widget();
				ui::interaction_consume_pointer();
				self.consumed = true;
				return;
			}
		}
		self.clear_path_edit();
		console.clear_cwd_error();
		self.sync_focus_widget();
		if (!inside)
		{
			if (self.focused)
			{
				self.leave_requested = true;
				self.focused = false;
				self.release_focus();
				ui::interaction_consume_pointer();
				self.consumed = true;
			}
			return;
		}
		if (self.find_open && ui::interaction_pointer_in(self.find_rect()))
		{
			self.focus_requested = true;
			self.capture_focus();
			if (ui::interaction_press(console_find_widget(), self.find_rect()))
			{
				self.sync_focus_widget();
				ui::interaction_consume_pointer();
				self.consumed = true;
				return;
			}
		}
		if (manager.sessions.len() > 1)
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
				ConsolePanel* active = manager.active_panel();
				if (active)
				{
					if (manager.visible)
					{
						active.focus_requested = true;
						active.capture_focus();
						active.sync_focus_widget();
						active.register_targets(manager, manager.active_console(), metrics);
					}
					else
					{
						active.focused = false;
						active.release_focus();
					}
					active.consumed = true;
				}
				ui::interaction_consume_pointer();
				self.consumed = true;
				return;
			}
			Rect new_tab = console_new_tab_rect(manager, header);
			if (console_tab_fits(header, new_tab) && ui::interaction_press(console_new_tab_widget(), new_tab))
			{
				(void)manager.add_session();
				ConsolePanel* active = manager.active_panel();
				if (active)
				{
					active.focus_requested = true;
					active.capture_focus();
					active.sync_focus_widget();
					active.register_targets(manager, manager.active_console(), metrics);
					active.consumed = true;
				}
				ui::interaction_consume_pointer();
				self.consumed = true;
				return;
			}
		}
		if (ui::interaction_press(console_resize_widget(), self.resize_rect()))
		{
			self.resizing = true;
			ui::interaction_capture_pointer(console_resize_widget(), rl::RLMouseButton.LEFT);
			self.update_resize_height(mouse);
			ui::interaction_consume_pointer();
			self.consumed = true;
			return;
		}
		for (int i = 0; i < BUTTON_COUNT; i++)
		{
			ConsoleButton button = (ConsoleButton)i;
			if (!self.button_enabled(button, console)) continue;
			Rect button_rect = self.button_rect(button);
			if (!ui::interaction_pointer_in(button_rect)) continue;
			self.focus_requested = true;
			self.capture_focus();
			if (ui::interaction_press(console_button_widget(i), button_rect))
			{
				self.perform_button(button, console);
				self.sync_focus_widget();
				self.register_targets(manager, console, metrics);
				ui::interaction_consume_pointer();
				self.consumed = true;
				return;
			}
		}
		if (output.contains_point_inclusive(mouse) && ui::interaction_pointer_in(output))
		{
			ui::WidgetId select = self.selection_widget(console);
			self.focus_requested = true;
			self.capture_focus();
			if (ui::interaction_press(select, output))
			{
				int clicks = ui::interaction_click_count(select, mouse, now);
				self.begin_selection(console, metrics, mouse, clicks >= 2);
				if (self.selecting)
				{
					ui::interaction_capture_pointer(select, rl::RLMouseButton.LEFT);
				}
				else if (ui::interaction_pointer_captured_by(select))
				{
					ui::interaction_release_pointer_capture();
				}
				self.sync_focus_widget();
				ui::interaction_consume_pointer();
				self.consumed = true;
				return;
			}
		}
		self.clear_selection();
		self.focus_requested = true;
		self.capture_focus();
		self.sync_focus_widget();
		ui::interaction_consume_pointer();
		self.consumed = true;
		return;
	}
	if (scrolled)
	{
		ui::interaction_consume_pointer();
		self.consumed = true;
	}
	self.sync_focus_widget();
}