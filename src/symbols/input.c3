module yun::symbols;

import raylib6::rl;
import std::math::geometry;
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
	ui::interaction_push_layer(self.widget, (int)ui::InteractionLayer.OVERLAY);
	defer ui::interaction_pop_layer();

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
	bool navigated = false;
	bool down_held = keymap.held((int)commands::CommandId.LIST_DOWN, commands::CTX_SYMBOLS);
	bool up_held   = keymap.held((int)commands::CommandId.LIST_UP, commands::CTX_SYMBOLS);
	if (keymap.pressed((int)commands::CommandId.LIST_DOWN, commands::CTX_SYMBOLS))
	{
		self.consumed = true;
		self.move_selection(1);
		self.hold.start(1, now);
		navigated = true;
	}
	else if (keymap.pressed((int)commands::CommandId.LIST_UP, commands::CTX_SYMBOLS))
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
	if (keymap.pressed((int)commands::CommandId.LIST_PAGE_DOWN, commands::CTX_SYMBOLS))
	{
		self.consumed = true;
		self.move_selection(visible);
		navigated = true;
	}
	if (keymap.pressed((int)commands::CommandId.LIST_PAGE_UP, commands::CTX_SYMBOLS))
	{
		self.consumed = true;
		self.move_selection(-visible);
		navigated = true;
	}

	if (input::key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
	{
		usz before = self.query_len;
		ui::field_text_backspace_sz(&self.query[0], &self.query_len);
		if (self.query_len != before) self.dirty = true;
	}
	bool ctrl = input::key_down(rl::RLKeyboardKey.LEFT_CONTROL) || input::key_down(rl::RLKeyboardKey.RIGHT_CONTROL);
	if (ctrl && input::key_pressed(rl::RLKeyboardKey.V))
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
		while (input::char_pressed() != 0)
		{
		}
	}
	if (!ctrl)
	{
		int codepoint = input::char_pressed();
		while (codepoint != 0)
		{
			if (ui::field_text_append_sz(&self.query[0], &self.query_len, QUERY_MAX, codepoint))
			{
				self.dirty = true;
			}
			codepoint = input::char_pressed();
		}
	}

	bool refiltered = false;
	if (self.dirty)
	{
		self.refilter();
		refiltered = true;
	}
	if (navigated || refiltered) self.ensure_visible(self.visible_rows());
	self.register_targets();

	if (!ui::interaction_pointer_valid()) return target;
	if (ui::interaction_pointer_consumed()) return target;
	RLVector2 mouse     = ui::interaction_pointer();
	bool pressed        = ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT);
	ui::ScrollList list = self.list_scroll();
	Rect bounds         = list.bounds;
	bool scrolled       = false;
	if (ui::interaction_point_in_rect(bounds, mouse) && ui::interaction_point_in_clip(mouse))
	{
		int notches = (int)ui::interaction_wheel_move();
		if (notches != 0)
		{
			list.scroll_by(-notches * 3);
			self.scroll = list.scroll;
			self.consumed = true;
			scrolled = true;
			self.register_targets();
		}
	}

	Rect field = self.field_rect();
	(void)ui::interaction_hover_cursor(self.field_widget(), field, rl::RLMouseCursor.IBEAM, 4);
	ui::interaction_push_clip(bounds);
	int row       = self.row_at_mouse(mouse);
	Rect row_rect = { };
	if (row >= 0) row_rect = self.row_hit_rect(row);
	if (row >= 0)
	{
		(void)ui::interaction_hover_cursor(self.row_widget(row), row_rect, rl::RLMouseCursor.POINTING_HAND, 5);
	}

	if (pressed)
	{
		self.consumed = true;
		if (row >= 0)
		{
			bool row_pressed = ui::interaction_press(self.row_widget(row), row_rect);
			if (row_pressed)
			{
				ui::interaction_pop_clip();
				self.selected = row;
				ui::interaction_consume_pointer();
				return self.activate();
			}
		}
		ui::interaction_pop_clip();
		ui::interaction_consume_pointer();
		return target;
	}
	ui::interaction_pop_clip();
	if (scrolled) ui::interaction_consume_pointer();
	return target;
}