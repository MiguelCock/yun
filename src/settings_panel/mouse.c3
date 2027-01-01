module yun::settings_panel;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::config;
import yun::input;
import yun::keymap;
import yun::notify;
import yun::settings;
import yun::ui;

fn void Panel.update_mouse(
	&self,
	keymap::Keymap* keymap,
	config::Config* config,
	bool project_open,
	String project_root,
	notify::Notifier* notifier,
	bool keys_page,
	bool skin_page
)
{
	Rect panel      = self.panel_rect();
	Rect outer      = self.outer_rect();
	RLVector2 mouse = input::mouse_position();
	if (!ui::pointer_in(outer, mouse))
	{
		if (input::mouse_button_pressed(rl::RLMouseButton.LEFT)) self.open = false;
		return;
	}

	Rect global_scope  = self.scope_rect(false);
	Rect project_scope = self.scope_rect(true);
	int hover_page     = self.page_at(mouse);
	if (hover_page >= 0) ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	if (ui::pointer_in(global_scope, mouse)) ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	if (project_open && ui::pointer_in(project_scope, mouse))
	{
		ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	}
	if (keys_page && self.filter_at(mouse) >= 0) ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	if (ui::pointer_in(self.field_rect(), mouse)) ui::request_cursor(rl::RLMouseCursor.IBEAM, 4);

	if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
	{
		if (hover_page >= 0)
		{
			self.consumed = true;
			self.set_page((settings::SettingPage)hover_page);
			return;
		}
		if (ui::pointer_in(global_scope, mouse))
		{
			self.scope = settings::SettingLayer.GLOBAL;
			return;
		}
		if (project_open && ui::pointer_in(project_scope, mouse))
		{
			self.scope = settings::SettingLayer.PROJECT;
			return;
		}
		if (keys_page)
		{
			int filter = self.filter_at(mouse);
			if (filter >= 0)
			{
				self.consumed = true;
				self.set_key_filter((KeyFilter)filter);
				return;
			}
		}
	}

	if (mouse[0] < panel.x)
	{
		return;
	}

	float wheel = input::mouse_wheel_move();
	if (wheel > 0.0f || wheel < 0.0f)
	{
		self.scroll_px = scroll_list_by(
			self.scroll_px,
			wheel,
			(float)ui::px(ROW_HEIGHT * SCROLL_WHEEL_ROWS),
			self.content_height,
			self.view_height()
		);
		self.consumed = true;
	}

	int row = self.row_at(mouse);
	if (row >= 0 && self.rows[row].kind != RowKind.HEADER)
	{
		ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
		if (row != self.selected)
		{
			self.selected = row;
			self.clamp_scroll();
		}
		if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
		{
			if (keys_page)
			{
				switch (self.rows[row].kind)
				{
					case RowKind.COMMAND:
						if (ui::pointer_in(self.key_chip_rect(row, keymap), mouse))
						{
							self.start_capture(self.rows[row].command);
						}
					case RowKind.ACTION:
						self.reset_all(keymap, config, project_open, project_root, notifier);
					default:
						break;
				}
			}
			else if (skin_page)
			{
				float value_x = self.value_x(panel);
				if (mouse[0] >= value_x && self.rows[row].kind == RowKind.SKIN)
				{
					self.activate_skin(config, project_open, project_root, notifier);
				}
				else
				{
					self.selected = row;
				}
			}
			else
			{
				float value_x = self.value_x(panel);
				if (mouse[0] >= value_x)
				{
					switch (self.rows[row].kind)
					{
						case RowKind.SETTING:
							if (settings::spec(self.rows[row].setting).kind == settings::SettingKind.ENUM)
							{
								self.open_dropdown(config, row);
							}
							else
							{
								self.change_selected(config, 1, project_open, project_root);
							}
						case RowKind.COMMAND:
							self.start_capture(self.rows[row].command);
						case RowKind.ACTION:
							self.reset_all(keymap, config, project_open, project_root, notifier);
						case RowKind.PAGE_RESET:
							self.reset_page(keymap, config, project_open, project_root, notifier);
						default:
							break;
					}
				}
				else
				{
					self.selected = row;
				}
			}
		}
	}
}