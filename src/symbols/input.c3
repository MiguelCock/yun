module yun::symbols;

import raylib6::rl;
import yun::commands;
import yun::input;
import yun::keymap;
import yun::project;
import yun::ui;

fn SymbolTarget Symbols.update(&self, keymap::Keymap* keymap, project::Project* project, double now)
{
	SymbolTarget target = { .valid = false, .path = "", .line = 0, .column = 0 };
	if (!self.open) return target;
	self.consumed = false;

	if (keymap.pressed((int)commands::CommandId.OVERLAY_CLOSE, commands::CTX_SYMBOLS))
	{
		self.consumed = true;
		self.close();
		return target;
	}
	if (keymap.pressed_repeat((int)commands::CommandId.LIST_ACCEPT, commands::CTX_SYMBOLS))
	{
		self.consumed = true;
		self.hold.stop();
		return self.activate();
	}

	int visible    = self.visible_rows();
	bool down_held = keymap.held((int)commands::CommandId.LIST_DOWN, commands::CTX_SYMBOLS);
	bool up_held   = keymap.held((int)commands::CommandId.LIST_UP, commands::CTX_SYMBOLS);
	if (keymap.pressed((int)commands::CommandId.LIST_DOWN, commands::CTX_SYMBOLS))
	{
		self.consumed = true;
		self.move_selection(1);
		self.hold.start(1, now);
	}
	else if (keymap.pressed((int)commands::CommandId.LIST_UP, commands::CTX_SYMBOLS))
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
	if (keymap.pressed((int)commands::CommandId.LIST_PAGE_DOWN, commands::CTX_SYMBOLS))
	{
		self.consumed = true;
		self.move_selection(visible);
	}
	if (keymap.pressed((int)commands::CommandId.LIST_PAGE_UP, commands::CTX_SYMBOLS))
	{
		self.consumed = true;
		self.move_selection(-visible);
	}
	self.ensure_visible(visible);

	if (rl::is_key_pressed(rl::RLKeyboardKey.BACKSPACE) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
	{
		usz before = self.query_len;
		ui::field_text_backspace_sz(&self.query[0], &self.query_len);
		if (self.query_len != before) self.dirty = true;
	}
	bool ctrl = rl::is_key_down(rl::RLKeyboardKey.LEFT_CONTROL) || rl::is_key_down(rl::RLKeyboardKey.RIGHT_CONTROL);
	if (ctrl && rl::is_key_pressed(rl::RLKeyboardKey.V))
	{
		self.consumed = true;
		String clip = input::clipboard_view();
		if (clip.len > 0)
		{
			if (ui::field_text_paste_sz(&self.query[0], &self.query_len, QUERY_MAX, clip) > 0)
			{
				self.dirty = true;
			}
		}
		while (rl::get_char_pressed() != 0)
		{
		}
	}
	if (!ctrl)
	{
		int codepoint = rl::get_char_pressed();
		while (codepoint != 0)
		{
			if (ui::field_text_append_sz(&self.query[0], &self.query_len, QUERY_MAX, codepoint))
			{
				self.dirty = true;
			}
			codepoint = rl::get_char_pressed();
		}
	}

	if (self.dirty) self.refilter();

	RLVector2 mouse = input::mouse_position();
	if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
	{
		int row = self.row_at_mouse(mouse);
		if (row >= 0)
		{
			self.selected = row;
			return self.activate();
		}
	}
	return target;
}