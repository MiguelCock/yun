module yun::problems;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::keymap;
import yun::ui;

fn int Problems.update(&self, keymap::Keymap* keymap, double now)
{
	if (!self.open) return -1;
	self.consumed = false;
	ui::interaction_push_layer(self.widget, (int)ui::InteractionLayer.OVERLAY);
	defer ui::interaction_pop_layer();

	if (keymap.pressed((int)commands::CommandId.OVERLAY_CLOSE, commands::CTX_PROBLEMS))
	{
		self.consumed = true;
		self.close();
		return -1;
	}
	bool down_held = keymap.held((int)commands::CommandId.LIST_DOWN, commands::CTX_PROBLEMS);
	bool up_held   = keymap.held((int)commands::CommandId.LIST_UP, commands::CTX_PROBLEMS);
	if (keymap.pressed((int)commands::CommandId.LIST_DOWN, commands::CTX_PROBLEMS))
	{
		self.consumed = true;
		self.move_selection(1);
		self.hold.start(1, now);
	}
	else if (keymap.pressed((int)commands::CommandId.LIST_UP, commands::CTX_PROBLEMS))
	{
		self.consumed = true;
		self.move_selection(-1);
		self.hold.start(-1, now);
	}
	else
	{
		int held = 0;
		if (self.hold.direction > 0 && down_held)
		{
			held = 1;
		}
		else if (self.hold.direction < 0 && up_held)
		{
			held = -1;
		}
		int dir = self.hold.tick(held, now);
		if (dir != 0)
		{
			self.move_selection(dir);
			self.consumed = true;
		}
		if (self.hold.direction != 0) self.consumed = true;
	}
	if (keymap.pressed((int)commands::CommandId.LIST_PAGE_DOWN, commands::CTX_PROBLEMS))
	{
		self.consumed = true;
		self.move_selection(self.max_visible_rows());
	}
	if (keymap.pressed((int)commands::CommandId.LIST_PAGE_UP, commands::CTX_PROBLEMS))
	{
		self.consumed = true;
		self.move_selection(-self.max_visible_rows());
	}
	if (keymap.pressed((int)commands::CommandId.LIST_ACCEPT, commands::CTX_PROBLEMS))
	{
		self.consumed = true;
		self.hold.stop();
		int entry = self.selected_entry();
		if (entry >= 0)
		{
			self.close();
			return entry;
		}
	}

	self.register_targets();
	if (!ui::interaction_pointer_valid()) return -1;
	if (ui::interaction_pointer_consumed()) return -1;
	Rect panel      = self.panel_rect();
	RLVector2 mouse = ui::interaction_pointer();
	bool inside     = ui::interaction_point_in_rect(panel, mouse);
	bool pressed    = ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT);
	if (!inside)
	{
		if (pressed)
		{
			self.consumed = true;
			ui::interaction_consume_pointer();
			self.close();
		}
		return -1;
	}

	bool scrolled = false;
	if (ui::interaction_point_in_rect(self.list_bounds(), mouse) && ui::interaction_point_in_clip(mouse))
	{
		int notches = (int)ui::interaction_wheel_move();
		if (notches != 0)
		{
			ui::ScrollList list = self.scroll_list();
			list.scroll_by(-notches * 3);
			self.scroll = list.scroll;
			self.consumed = true;
			scrolled = true;
			self.register_targets();
		}
	}

	ui::interaction_push_clip(self.list_bounds());
	int row       = self.row_at(mouse);
	Rect row_rect = { };
	if (row >= 0) row_rect = self.row_hit_rect(row);
	bool selectable = row >= 0 && !self.rows[row].header;
	if (selectable)
	{
		(void)ui::interaction_hover_cursor(self.row_widget(row), row_rect, rl::RLMouseCursor.POINTING_HAND, 5);
		self.selected = row;
	}
	if (pressed)
	{
		self.consumed = true;
		if (selectable && ui::interaction_press(self.row_widget(row), row_rect))
		{
			ui::interaction_pop_clip();
			ui::interaction_consume_pointer();
			self.hold.stop();
			int entry = self.rows[row].entry;
			self.close();
			return entry;
		}
		ui::interaction_pop_clip();
		ui::interaction_consume_pointer();
		return -1;
	}
	ui::interaction_pop_clip();
	if (scrolled) ui::interaction_consume_pointer();
	return -1;
}