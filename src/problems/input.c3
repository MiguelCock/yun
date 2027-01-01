module yun::problems;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::input;
import yun::keymap;

fn int Problems.update(&self, keymap::Keymap* keymap, double now)
{
	if (!self.open) return -1;
	self.consumed = false;

	if (keymap.pressed((int)commands::CommandId.OVERLAY_CLOSE, commands::CTX_PROBLEMS))
	{
		self.consumed = true;
		self.open = false;
		self.hold.stop();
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
		self.move_selection(MAX_VISIBLE_ROWS);
	}
	if (keymap.pressed((int)commands::CommandId.LIST_PAGE_UP, commands::CTX_PROBLEMS))
	{
		self.consumed = true;
		self.move_selection(-MAX_VISIBLE_ROWS);
	}
	if (keymap.pressed((int)commands::CommandId.LIST_ACCEPT, commands::CTX_PROBLEMS))
	{
		self.consumed = true;
		self.hold.stop();
		int entry = self.selected_entry();
		if (entry >= 0)
		{
			self.open = false;
			return entry;
		}
	}

	Rect panel      = self.panel_rect();
	RLVector2 mouse = input::mouse_position();
	bool inside     = mouse[0] >= panel.x && mouse[0] <= panel.x + panel.width && mouse[1] >= panel.y
		&& mouse[1] <= panel.y + panel.height;
	if (!inside)
	{
		if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
		{
			self.open = false;
			self.hold.stop();
		}
		return -1;
	}
	int row = self.row_at(mouse);
	if (row >= 0 && !self.rows[row].header)
	{
		self.selected = row;
		if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
		{
			self.hold.stop();
			int entry = self.rows[row].entry;
			self.open = false;
			return entry;
		}
	}
	return -1;
}