module yun::palette;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::input;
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

fn Rect Palette.list_bounds(&self, Rect panel)
{
	float row_h = (float)ui::px(ROW_HEIGHT);
	float y     = panel.y + (float)ui::px(PADDING + ROW_HEIGHT + 6);
	int rows    = (int)self.results.len();
	if (rows > MAX_VISIBLE_ROWS) rows = MAX_VISIBLE_ROWS;
	if (rows < 1) rows = 1;
	return {
		.x = panel.x + 2.0f,
		.y = y,
		.width = panel.width - 4.0f,
		.height = (float)rows * row_h,
	};
}

fn int Palette.row_at(&self, Rect panel, RLVector2 mouse)
{
	Rect bounds = self.list_bounds(panel);
	if (!ui::interaction_point_in_rect(bounds, mouse) || !ui::interaction_point_in_clip(mouse)) return -1;
	int row = (int)((mouse[1] - bounds.y) / (float)ui::px(ROW_HEIGHT)) + self.scroll;
	if (row < 0 || row >= (int)self.results.len()) return -1;
	return row;
}

fn Rect Palette.row_bounds(&self, Rect panel, int row)
{
	Rect list   = self.list_bounds(panel);
	float row_h = (float)ui::px(ROW_HEIGHT);
	return {
		.x = list.x,
		.y = list.y + (float)(row - self.scroll) * row_h,
		.width = list.width,
		.height = row_h,
	};
}

fn void Palette.register_targets(&self)
{
	Rect panel = self.panel_rect();
	panel.y -= self.motion_offset();
	ui::interaction_unregister_target_prefix("palette.row.");
	ui::interaction_register_target(self.widget, "palette", panel);
	ui::interaction_register_target(palette_field_widget(), "palette.field", self.field_rect());
	ui::interaction_register_target(self.widget, "palette.list", self.list_bounds(panel));
	int count = (int)self.results.len() - self.scroll;
	if (count > MAX_VISIBLE_ROWS) count = MAX_VISIBLE_ROWS;
	if (count < 0) count = 0;
	ui::interaction_register_panel_rows(
		(uint)ui::InteractionLayer.OVERLAY,
		2000,
		"palette.row.",
		panel,
		2.0f,
		(float)ui::px(PADDING + ROW_HEIGHT + 6),
		(float)ui::px(ROW_HEIGHT),
		self.scroll,
		count
	);
}

fn int Palette.update(&self, keymap::Keymap* keymap, bool has_project, bool has_buffer, double now)
{
	self.motion.update(self.open);
	if (!self.open) return -1;
	self.consumed = false;
	ui::interaction_push_layer(self.widget, (int)ui::InteractionLayer.OVERLAY);
	defer ui::interaction_pop_layer();
	ui::interaction_focus_set(palette_field_widget());

	if (keymap.pressed((int)commands::CommandId.OVERLAY_CLOSE, commands::CTX_PALETTE))
	{
		self.consumed = true;
		self.close();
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
		String clip = input::clipboard_view();
		if (clip.len > 0) (void)self.paste_text(clip);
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
			self.close();
			return id;
		}
		if (id < 0 && self.enabled_of(id, has_project, has_buffer))
		{
			self.close();
			return id;
		}
	}

	self.register_targets();
	if (!ui::interaction_pointer_valid()) return -1;
	if (ui::interaction_pointer_consumed()) return -1;
	Rect panel = self.panel_rect();
	panel.y -= self.motion_offset();
	RLVector2 mouse = ui::interaction_pointer();
	bool pressed    = ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT);
	if (!ui::interaction_pointer_over(panel))
	{
		if (pressed)
		{
			ui::interaction_consume_pointer();
			self.close();
		}
		return -1;
	}
	Rect field = self.field_rect();
	if (pressed && ui::interaction_pointer_over(field))
	{
		(void)ui::interaction_press(palette_field_widget(), field);
	}
	ui::interaction_push_clip(self.list_bounds(panel));
	int row          = self.row_at(panel, mouse);
	bool row_pressed = false;
	if (row >= 0)
	{
		Rect row_bounds = self.row_bounds(panel, row);
		if (pressed)
		{
			row_pressed = ui::interaction_press(palette_row_widget(row), row_bounds);
		}
		else
		{
			(void)ui::interaction_hover(palette_row_widget(row), row_bounds);
		}
	}
	ui::interaction_pop_clip();
	if (pressed) ui::interaction_consume_pointer();
	if (row >= 0)
	{
		self.selected = row;
		if (pressed)
		{
			self.hold.stop();
			int id = self.selected_command();
			if (self.enabled_of(id, has_project, has_buffer) && row_pressed)
			{
				self.close();
				return id;
			}
		}
	}
	return -1;
}