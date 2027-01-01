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
	ui::interaction_push_layer(self.widget, (int)ui::InteractionLayer.OVERLAY);
	defer ui::interaction_pop_layer();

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
	if (input::key_pressed(rl::RLKeyboardKey.TAB))
	{
		self.consumed = true;
		if (!self.replace_open)
		{
			self.replace_open = true;
			self.field = 1;
			self.register_targets();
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
	bool navigated = false;
	bool down_held = keymap.held((int)commands::CommandId.LIST_DOWN, commands::CTX_SEARCH);
	bool up_held   = keymap.held((int)commands::CommandId.LIST_UP, commands::CTX_SEARCH);
	if (keymap.pressed((int)commands::CommandId.LIST_DOWN, commands::CTX_SEARCH))
	{
		self.consumed = true;
		self.move_selection(1);
		self.hold.start(1, now);
		navigated = true;
	}
	else if (keymap.pressed((int)commands::CommandId.LIST_UP, commands::CTX_SEARCH))
	{
		self.consumed = true;
		self.move_selection(-1);
		self.hold.start(-1, now);
		navigated = true;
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
			navigated = true;
		}
		if (self.hold.direction != 0) self.consumed = true;
	}
	if (keymap.pressed((int)commands::CommandId.LIST_PAGE_DOWN, commands::CTX_SEARCH))
	{
		self.consumed = true;
		self.move_selection(visible);
		navigated = true;
	}
	if (keymap.pressed((int)commands::CommandId.LIST_PAGE_UP, commands::CTX_SEARCH))
	{
		self.consumed = true;
		self.move_selection(-visible);
		navigated = true;
	}
	if (navigated) self.ensure_visible();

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

	if (input::key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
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
	bool ctrl = input::key_down(rl::RLKeyboardKey.LEFT_CONTROL) || input::key_down(rl::RLKeyboardKey.RIGHT_CONTROL);
	if (ctrl && input::key_pressed(rl::RLKeyboardKey.V))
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
		while (input::char_pressed() != 0)
		{
		}
	}
	if (!ctrl)
	{
		int codepoint = input::char_pressed();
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
			codepoint = input::char_pressed();
		}
	}

	self.register_targets();
	if (!ui::interaction_pointer_valid()) return target;
	if (ui::interaction_pointer_consumed()) return target;
	RLVector2 mouse   = ui::interaction_pointer();
	Rect panel        = self.panel_rect();
	Rect query_rect   = self.query_rect();
	Rect replace_rect = self.replace_rect();
	Rect case_rect;
	Rect word_rect;
	self.chip_rects(&case_rect, &word_rect);
	bool pressed     = ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT);
	bool inside      = ui::interaction_point_in_rect(panel, mouse);
	bool scrolled    = false;
	Rect list_bounds = self.list_bounds();
	if (ui::interaction_point_in_rect(list_bounds, mouse) && ui::interaction_point_in_clip(mouse))
	{
		int notches = (int)ui::interaction_wheel_move();
		if (notches != 0)
		{
			int next       = self.scroll - notches * 3;
			int max_scroll = self.max_scroll();
			if (next < 0) next = 0;
			if (next > max_scroll) next = max_scroll;
			self.scroll = next;
			self.consumed = true;
			scrolled = true;
			self.register_targets();
		}
	}

	(void)ui::interaction_hover_cursor(self.query_widget(), query_rect, rl::RLMouseCursor.IBEAM, 4);
	if (self.replace_open)
	{
		(void)ui::interaction_hover_cursor(self.replace_widget(), replace_rect, rl::RLMouseCursor.IBEAM, 4);
	}
	(void)ui::interaction_hover_cursor(self.case_widget(), case_rect, rl::RLMouseCursor.POINTING_HAND, 5);
	(void)ui::interaction_hover_cursor(self.word_widget(), word_rect, rl::RLMouseCursor.POINTING_HAND, 5);
	Rect row_rect;
	ui::interaction_push_clip(list_bounds);
	int row = self.row_at_point(mouse, &row_rect);
	if (row >= 0)
	{
		(void)ui::interaction_hover_cursor(self.row_widget(row), row_rect, rl::RLMouseCursor.POINTING_HAND, 5);
	}
	ui::interaction_pop_clip();

	if (pressed)
	{
		self.consumed = true;
		if (!inside)
		{
			ui::interaction_consume_pointer();
			return target;
		}
		if (ui::interaction_press(self.query_widget(), query_rect))
		{
			self.field = 0;
			ui::interaction_consume_pointer();
			return target;
		}
		if (self.replace_open && ui::interaction_press(self.replace_widget(), replace_rect))
		{
			self.field = 1;
			ui::interaction_consume_pointer();
			return target;
		}
		if (ui::interaction_press(self.case_widget(), case_rect))
		{
			self.case_sensitive = !self.case_sensitive;
			self.schedule_restart(now);
			ui::interaction_consume_pointer();
			return target;
		}
		if (ui::interaction_press(self.word_widget(), word_rect))
		{
			self.whole_word = !self.whole_word;
			self.schedule_restart(now);
			ui::interaction_consume_pointer();
			return target;
		}
		if (row >= 0)
		{
			ui::interaction_push_clip(list_bounds);
			bool row_pressed = ui::interaction_press(self.row_widget(row), row_rect);
			ui::interaction_pop_clip();
			if (row_pressed)
			{
				self.selected = row;
				ui::interaction_consume_pointer();
				return self.activate();
			}
		}
		ui::interaction_consume_pointer();
		return target;
	}
	if (scrolled) ui::interaction_consume_pointer();
	return target;
}