module yun::palette;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::keymap;
import yun::topbar;
import yun::ui;

fn Rect Palette.panel_rect(&self)
{
	int rh   = ui::px(ROW_HEIGHT);
	int pad  = ui::px(PADDING);
	int rows = (int)self.results.len();
	if (rows > MAX_VISIBLE_ROWS) rows = MAX_VISIBLE_ROWS;
	if (rows == 0) rows = 1;
	int height   = pad * 2 + rh + ui::px(6) + rows * rh;
	Rect content = topbar::content_rect();
	int x        = (int)(content.x + (content.width - (float)ui::px(PANEL_WIDTH)) / 2.0f);
	int y        = (int)content.y + ui::px(TOP_MARGIN);
	return { .x = (float)x, .y = (float)y, .width = (float)ui::px(PANEL_WIDTH), .height = (float)height };
}

fn float Palette.motion_offset(&self)
{
	return self.motion.offset(ui::pxf(6.0f));
}

fn Rect Palette.field_rect(&self)
{
	Rect panel = self.panel_rect();
	return {
		.x = panel.x + (float)ui::px(PADDING),
		.y = panel.y + (float)ui::px(PADDING) - self.motion_offset(),
		.width = panel.width - (float)(ui::px(PADDING) * 2),
		.height = (float)ui::px(ROW_HEIGHT),
	};
}

fn float Palette.list_y(&self)
{
	return self.panel_rect().y + (float)ui::px(PADDING + ROW_HEIGHT + 6);
}

fn int Palette.row_at(&self, RLVector2 mouse)
{
	float list_y = self.list_y() - self.motion_offset();
	if (mouse[1] < list_y) return -1;
	int row = (int)((mouse[1] - list_y) / (float)ui::px(ROW_HEIGHT)) + self.scroll;
	if (row < 0 || row >= (int)self.results.len()) return -1;
	return row;
}

fn int Palette.update(&self, keymap::Keymap* keymap, bool has_project, bool has_buffer, double now)
{
	self.motion.update(self.open);
	if (!self.open) return -1;

	self.consumed = false;

	if (keymap.pressed((int)commands::CommandId.OVERLAY_CLOSE, commands::CTX_PALETTE))
	{
		self.consumed = true;
		self.open = false;
		self.hold.stop();
		return -1;
	}

	if (rl::is_key_pressed(rl::RLKeyboardKey.BACKSPACE) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
	{
		self.backspace();
	}
	bool ctrl = rl::is_key_down(rl::RLKeyboardKey.LEFT_CONTROL) || rl::is_key_down(rl::RLKeyboardKey.RIGHT_CONTROL);
	if (ctrl && rl::is_key_pressed(rl::RLKeyboardKey.V))
	{
		self.consumed = true;
		ZString clip = rl::get_clipboard_text();
		if (clip) (void)self.paste_text(clip.str_view());
		while (rl::get_char_pressed() != 0)
		{
		}
	}
	if (!ctrl)
	{
		int codepoint = rl::get_char_pressed();
		while (codepoint != 0)
		{
			self.append_codepoint(codepoint);
			codepoint = rl::get_char_pressed();
		}
	}
	self.filter();

	bool down_held = keymap.held((int)commands::CommandId.LIST_DOWN, commands::CTX_PALETTE);
	bool up_held   = keymap.held((int)commands::CommandId.LIST_UP, commands::CTX_PALETTE);
	if (keymap.pressed((int)commands::CommandId.LIST_DOWN, commands::CTX_PALETTE))
	{
		self.consumed = true;
		self.move_selection(1);
		self.hold.start(1, now);
	}
	else if (keymap.pressed((int)commands::CommandId.LIST_UP, commands::CTX_PALETTE))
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

	if (keymap.pressed((int)commands::CommandId.LIST_ACCEPT, commands::CTX_PALETTE))
	{
		self.consumed = true;
		self.hold.stop();
		int id = self.selected_command();
		if (id >= 0 && self.enabled_of(id, has_project, has_buffer))
		{
			self.open = false;
			return id;
		}
		if (id < 0 && self.enabled_of(id, has_project, has_buffer))
		{
			self.open = false;
			return id;
		}
	}

	Rect panel = self.panel_rect();
	panel.y -= self.motion_offset();
	RLVector2 mouse = rl::get_mouse_position();
	bool inside     = ui::pointer_in(panel, mouse);
	if (!inside)
	{
		if (rl::is_mouse_button_pressed(rl::RLMouseButton.LEFT))
		{
			self.open = false;
			self.hold.stop();
		}
		return -1;
	}

	int row = self.row_at(mouse);
	if (row >= 0)
	{
		self.selected = row;
		if (rl::is_mouse_button_pressed(rl::RLMouseButton.LEFT))
		{
			self.hold.stop();
			int id = self.selected_command();
			if (self.enabled_of(id, has_project, has_buffer))
			{
				self.open = false;
				return id;
			}
		}
	}
	return -1;
}