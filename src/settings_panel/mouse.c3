module yun::settings_panel;

import raylib6::rl;
import std::math::geometry;
import yun::commands;
import yun::config;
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
	Rect panel = self.panel_rect();
	Rect outer = self.outer_rect();
	if (!ui::interaction_pointer_valid()) return;
	if (ui::interaction_pointer_consumed()) return;
	RLVector2 mouse = ui::interaction_pointer();
	if (!ui::interaction_pointer_over(outer))
	{
		if (ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT))
		{
			ui::interaction_consume_pointer();
			self.close();
		}
		return;
	}

	bool pressed       = ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT);
	Rect global_scope  = self.scope_rect(false);
	Rect project_scope = self.scope_rect(true);
	int hover_page     = self.page_at(mouse);
	if (hover_page >= 0)
	{
		(void)ui::interaction_hover_cursor(
			self.page_widget(hover_page),
			self.page_rect(hover_page),
			rl::RLMouseCursor.POINTING_HAND,
			5
		);
	}
	(void)ui::interaction_hover_cursor(self.scope_widget(false), global_scope, rl::RLMouseCursor.POINTING_HAND, 5);
	if (project_open)
	{
		(void)ui::interaction_hover_cursor(self.scope_widget(true), project_scope, rl::RLMouseCursor.POINTING_HAND, 5);
	}
	int hover_filter = -1;
	if (keys_page)
	{
		hover_filter = self.filter_at(mouse);
		if (hover_filter >= 0)
		{
			(void)ui::interaction_hover_cursor(
				self.filter_widget(hover_filter),
				self.filter_rect(hover_filter),
				rl::RLMouseCursor.POINTING_HAND,
				5
			);
		}
	}
	(void)ui::interaction_hover_cursor(self.field_widget(), self.field_rect(), rl::RLMouseCursor.IBEAM, 4);

	if (pressed)
	{
		if (hover_page >= 0 && ui::interaction_press(self.page_widget(hover_page), self.page_rect(hover_page)))
		{
			ui::interaction_consume_pointer();
			self.consumed = true;
			self.set_page((settings::SettingPage)hover_page);
			return;
		}
		if (ui::interaction_press(self.scope_widget(false), global_scope))
		{
			ui::interaction_consume_pointer();
			self.scope = settings::SettingLayer.GLOBAL;
			return;
		}
		if (project_open && ui::interaction_press(self.scope_widget(true), project_scope))
		{
			ui::interaction_consume_pointer();
			self.scope = settings::SettingLayer.PROJECT;
			return;
		}
		if (keys_page && hover_filter >= 0 && ui::interaction_press(
			self.filter_widget(hover_filter),
			self.filter_rect(hover_filter)
		))
		{
			ui::interaction_consume_pointer();
			self.consumed = true;
			self.set_key_filter((KeyFilter)hover_filter);
			return;
		}
	}

	if (mouse[0] < panel.x)
	{
		if (pressed) ui::interaction_consume_pointer();
		return;
	}

	float wheel   = ui::interaction_wheel_move();
	bool scrolled = wheel > 0.0f || wheel < 0.0f;
	if (scrolled)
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

	ui::interaction_push_clip(self.list_bounds());
	int row = self.row_at(mouse);
	Rect row_bounds;
	if (row >= 0 && self.rows[row].kind != RowKind.HEADER)
	{
		row_bounds = self.row_hit_rect(row);
		(void)ui::interaction_hover_cursor(self.row_widget(row), row_bounds, rl::RLMouseCursor.POINTING_HAND, 5);
		if (row != self.selected)
		{
			self.selected = row;
			self.clamp_scroll();
		}
		if (pressed && ui::interaction_press(self.row_widget(row), row_bounds))
		{
			ui::interaction_consume_pointer();
			if (keys_page)
			{
				switch (self.rows[row].kind)
				{
					case RowKind.COMMAND:
						if (ui::interaction_pointer_over(self.key_chip_rect(row, keymap)))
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
	ui::interaction_pop_clip();
	if ((pressed || scrolled) && !ui::interaction_pointer_consumed()) ui::interaction_consume_pointer();
}