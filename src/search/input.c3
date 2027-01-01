module yun::search;

import raylib6::rl;
import std::math::geometry;
import yun::commands;
import yun::input;
import yun::keymap;
import yun::project;
import yun::ui;

fn SearchTarget Search.update(&self, keymap::Keymap* keymap, project::Project* project, double now)
{
	SearchTarget target = { .valid = false, .path = "", .line = 0, .column = 0 };
	if (!self.open) return target;
	self.consumed = false;

	if (keymap.pressed((int)commands::CommandId.OVERLAY_CLOSE, commands::CTX_SEARCH))
	{
		self.consumed = true;
		self.close();
		return target;
	}
	if (keymap.pressed((int)commands::CommandId.SEARCH_REPLACE, commands::CTX_SEARCH))
	{
		self.consumed = true;
		self.pending_replace = true;
		return target;
	}
	if (keymap.pressed((int)commands::CommandId.SEARCH_REPLACE_ALL, commands::CTX_SEARCH))
	{
		self.consumed = true;
		self.pending_replace_all = true;
		return target;
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.TAB))
	{
		self.consumed = true;
		if (!self.replace_open)
		{
			self.replace_open = true;
			self.field = 1;
		}
		else
		{
			self.field = self.field == 0 ? 1 : 0;
		}
		return target;
	}
	if (keymap.pressed_repeat((int)commands::CommandId.LIST_ACCEPT, commands::CTX_SEARCH))
	{
		self.consumed = true;
		if (self.field == 0) return self.activate();
		self.pending_replace = true;
		return target;
	}

	int visible    = self.visible_rows();
	bool down_held = keymap.held((int)commands::CommandId.LIST_DOWN, commands::CTX_SEARCH);
	bool up_held   = keymap.held((int)commands::CommandId.LIST_UP, commands::CTX_SEARCH);
	if (keymap.pressed((int)commands::CommandId.LIST_DOWN, commands::CTX_SEARCH))
	{
		self.consumed = true;
		self.move_selection(1);
		self.hold.start(1, now);
	}
	else if (keymap.pressed((int)commands::CommandId.LIST_UP, commands::CTX_SEARCH))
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
	if (keymap.pressed((int)commands::CommandId.LIST_PAGE_DOWN, commands::CTX_SEARCH))
	{
		self.consumed = true;
		self.move_selection(visible);
	}
	if (keymap.pressed((int)commands::CommandId.LIST_PAGE_UP, commands::CTX_SEARCH))
	{
		self.consumed = true;
		self.move_selection(-visible);
	}
	self.ensure_visible();

	if (keymap.pressed((int)commands::CommandId.SEARCH_TOGGLE_CASE, commands::CTX_SEARCH))
	{
		self.consumed = true;
		self.case_sensitive = !self.case_sensitive;
		self.schedule_restart(now);
	}
	if (keymap.pressed((int)commands::CommandId.SEARCH_TOGGLE_WORD, commands::CTX_SEARCH))
	{
		self.consumed = true;
		self.whole_word = !self.whole_word;
		self.schedule_restart(now);
	}

	if (rl::is_key_pressed(rl::RLKeyboardKey.BACKSPACE) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
	{
		if (self.field == 0)
		{
			usz before = self.query_len;
			ui::field_text_backspace_sz(&self.query[0], &self.query_len);
			if (self.query_len != before) self.schedule_restart(now);
		}
		else
		{
			ui::field_text_backspace_sz(&self.replacement[0], &self.replace_len);
		}
	}
	bool ctrl = rl::is_key_down(rl::RLKeyboardKey.LEFT_CONTROL) || rl::is_key_down(rl::RLKeyboardKey.RIGHT_CONTROL);
	if (ctrl && rl::is_key_pressed(rl::RLKeyboardKey.V))
	{
		self.consumed = true;
		String clip = input::clipboard_view();
		if (clip.len > 0)
		{
			if (self.field == 0)
			{
				usz before = self.query_len;
				(void)ui::field_text_paste_sz(&self.query[0], &self.query_len, QUERY_MAX, clip);
				if (self.query_len != before) self.schedule_restart(now);
			}
			else
			{
				(void)ui::field_text_paste_sz(&self.replacement[0], &self.replace_len, QUERY_MAX, clip);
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
			if (self.field == 0)
			{
				if (ui::field_text_append_sz(&self.query[0], &self.query_len, QUERY_MAX, codepoint))
				{
					self.schedule_restart(now);
				}
			}
			else
			{
				(void)ui::field_text_append_sz(&self.replacement[0], &self.replace_len, QUERY_MAX, codepoint);
			}
			codepoint = rl::get_char_pressed();
		}
	}

	// Mouse: fields and chips.
	RLVector2 mouse   = input::mouse_position();
	Rect query_rect   = self.query_rect();
	Rect replace_rect = self.replace_rect();
	Rect case_rect;
	Rect word_rect;
	self.chip_rects(&case_rect, &word_rect);
	bool case_over = ui::pointer_in(case_rect, mouse);
	bool word_over = ui::pointer_in(word_rect, mouse);
	if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
	{
		if (ui::pointer_in(query_rect, mouse))
		{
			self.field = 0;
			return target;
		}
		if (self.replace_open && ui::pointer_in(replace_rect, mouse))
		{
			self.field = 1;
			return target;
		}
		if (case_over)
		{
			self.case_sensitive = !self.case_sensitive;
			self.schedule_restart(now);
		}
		else if (word_over)
		{
			self.whole_word = !self.whole_word;
			self.schedule_restart(now);
		}
		else
		{
			int row = self.row_at_mouse(mouse);
			if (row >= 0)
			{
				self.selected = row;
				return self.activate();
			}
		}
	}
	return target;
}