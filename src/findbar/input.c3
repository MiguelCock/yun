module yun::findbar;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::editor;
import yun::find;
import yun::input;
import yun::keymap;
import yun::text;
import yun::ui;
import yun::vim;

fn Rect FindBar.bar_rect(&self, Rect card_rect, EditorMetrics metrics)
{
	(void)metrics;
	return {
		.x = card_rect.x + 1.0f,
		.y = card_rect.y + 1.0f,
		.width = card_rect.width - 2.0f,
		.height = (float)ui::px(BAR_HEIGHT),
	};
}

fn Rect FindBar.query_rect(&self, Rect card_rect, EditorMetrics metrics)
{
	Rect bar = self.bar_rect(card_rect, metrics);
	float x  = bar.x + (float)ui::px(PADDING);
	float y  = bar.y + (float)ui::px(PADDING) - (float)ui::px(2);
	float h  = (float)ui::px(ROW_HEIGHT);
	return { .x = x, .y = y, .width = (float)ui::px(150), .height = h };
}

fn Rect FindBar.replace_rect(&self, Rect card_rect, EditorMetrics metrics)
{
	Rect query = self.query_rect(card_rect, metrics);
	return {
		.x = query.x + query.width + (float)ui::px(6),
		.y = query.y,
		.width = (float)ui::px(150),
		.height = query.height,
	};
}

fn Rect FindBar.word_rect(&self, Rect card_rect, EditorMetrics metrics)
{
	Rect replace = self.replace_rect(card_rect, metrics);
	return {
		.x = replace.x + replace.width + (float)ui::px(8),
		.y = replace.y,
		.width = (float)ui::px(52),
		.height = replace.height,
	};
}

fn Rect FindBar.case_rect(&self, Rect card_rect, EditorMetrics metrics)
{
	Rect word = self.word_rect(card_rect, metrics);
	return {
		.x = word.x + word.width + (float)ui::px(4),
		.y = word.y,
		.width = (float)ui::px(44),
		.height = word.height,
	};
}

fn void FindBar.register_targets(&self, Rect card_rect, EditorMetrics metrics, RLCamera2D camera)
{
	ui::interaction_unregister_target_prefix("findbar");
	if (card_rect.width <= 0.0f || card_rect.height <= 0.0f || self.vim_search) return;
	ui::interaction_register_target(
		self.widget,
		"findbar",
		ui::interaction_world_rect_to_screen(self.bar_rect(card_rect, metrics), camera)
	);
	ui::interaction_register_target(
		self.query_widget(),
		"findbar.query",
		ui::interaction_world_rect_to_screen(self.query_rect(card_rect, metrics), camera)
	);
	ui::interaction_register_target(
		self.replace_widget(),
		"findbar.replace",
		ui::interaction_world_rect_to_screen(self.replace_rect(card_rect, metrics), camera)
	);
	ui::interaction_register_target(
		self.word_widget(),
		"findbar.word",
		ui::interaction_world_rect_to_screen(self.word_rect(card_rect, metrics), camera)
	);
	ui::interaction_register_target(
		self.case_widget(),
		"findbar.case",
		ui::interaction_world_rect_to_screen(self.case_rect(card_rect, metrics), camera)
	);
}

fn void FindBar.update_pointer(&self, Rect card_rect, EditorMetrics metrics, RLCamera2D camera)
{
	if (!ui::interaction_pointer_valid()) return;
	if (ui::interaction_pointer_consumed()) return;
	bool pressed = ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT);
	if (card_rect.width <= 0.0f || card_rect.height <= 0.0f || self.vim_search)
	{
		if (pressed)
		{
			self.consumed = true;
			ui::interaction_consume_pointer();
		}
		return;
	}
	Rect query   = ui::interaction_world_rect_to_screen(self.query_rect(card_rect, metrics), camera);
	Rect replace = ui::interaction_world_rect_to_screen(self.replace_rect(card_rect, metrics), camera);
	Rect word    = ui::interaction_world_rect_to_screen(self.word_rect(card_rect, metrics), camera);
	Rect case_r  = ui::interaction_world_rect_to_screen(self.case_rect(card_rect, metrics), camera);
	(void)ui::interaction_hover_cursor(self.query_widget(), query, rl::RLMouseCursor.IBEAM, 4);
	(void)ui::interaction_hover_cursor(self.replace_widget(), replace, rl::RLMouseCursor.IBEAM, 4);
	(void)ui::interaction_hover_cursor(self.word_widget(), word, rl::RLMouseCursor.POINTING_HAND, 5);
	(void)ui::interaction_hover_cursor(self.case_widget(), case_r, rl::RLMouseCursor.POINTING_HAND, 5);
	if (!pressed) return;
	self.consumed = true;
	if (ui::interaction_press(self.query_widget(), query))
	{
		self.field = find::FindField.QUERY;
		ui::interaction_consume_pointer();
		return;
	}
	if (ui::interaction_press(self.replace_widget(), replace))
	{
		self.field = find::FindField.REPLACE;
		ui::interaction_consume_pointer();
		return;
	}
	if (ui::interaction_press(self.word_widget(), word))
	{
		self.whole_word = !self.whole_word;
		self.needs_search = true;
		ui::interaction_consume_pointer();
		return;
	}
	if (ui::interaction_press(self.case_widget(), case_r))
	{
		self.case_sensitive = !self.case_sensitive;
		self.needs_search = true;
		ui::interaction_consume_pointer();
		return;
	}
	ui::interaction_consume_pointer();
}

fn int FindBar.update(
	&self,
	keymap::Keymap* keymap,
	PieceTable* table,
	History* history,
	bool content_changed,
	usz* out_reveal,
	bool* out_replaced,
	bool* out_jumped,
	usz* cursor = null,
	usz* selection_anchor = null,
	vim::State* vim_state = null,
	bool allow_replace = true,
	RLCamera2D camera = { },
	Rect card_rect = { },
	EditorMetrics metrics = { }
)
{
	*out_reveal = 0;
	*out_replaced = false;
	*out_jumped = false;
	if (!self.open) return 0;
	self.consumed = false;
	ui::interaction_push_layer(self.widget, (int)ui::InteractionLayer.PANEL);
	defer ui::interaction_pop_layer();
	if (content_changed) self.needs_search = true;

	bool ctrl  = input::key_down(rl::RLKeyboardKey.LEFT_CONTROL) || input::key_down(rl::RLKeyboardKey.RIGHT_CONTROL);
	double now = rl::get_time();

	if (keymap.pressed((int)commands::CommandId.OVERLAY_CLOSE, commands::CTX_FIND))
	{
		self.consumed = true;
		if (self.vim_search)
		{
			self.cancel_vim_search();
		}
		else
		{
			self.close();
		}
		return -1;
	}
	if (self.vim_search && (input::key_pressed(
		rl::RLKeyboardKey.ENTER
	) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER)))
	{
		self.consumed = true;
		if (self.needs_search) self.research(table);
		if (self.query_len > 0 && self.total > 0)
		{
			*out_reveal = self.current_start();
			*out_jumped = true;
		}
		self.close();
		return 1;
	}
	if (!self.vim_search && keymap.pressed((int)commands::CommandId.FIND_CYCLE_FIELD, commands::CTX_FIND))
	{
		self.consumed = true;
		self.cycle_field();
	}

	if (!self.vim_search && keymap.pressed((int)commands::CommandId.FIND_REPLACE, commands::CTX_FIND))
	{
		self.consumed = true;
		if (allow_replace && self.replace_current(table, history, now, cursor, selection_anchor, vim_state))
		{
			self.needs_search = true;
			*out_replaced = true;
		}
	}
	if (!self.vim_search && keymap.pressed((int)commands::CommandId.FIND_REPLACE_ALL, commands::CTX_FIND))
	{
		self.consumed = true;
		if (allow_replace && self.replace_all(table, history, now, cursor, selection_anchor, vim_state) > 0)
		{
			*out_replaced = true;
		}
	}
	if (keymap.pressed((int)commands::CommandId.FIND_PREV, commands::CTX_FIND))
	{
		self.consumed = true;
		if (self.move_prev())
		{
			*out_reveal = self.current_start();
			*out_jumped = true;
		}
	}
	if (keymap.pressed((int)commands::CommandId.FIND_NEXT, commands::CTX_FIND))
	{
		self.consumed = true;
		if (self.move_next())
		{
			*out_reveal = self.current_start();
			*out_jumped = true;
		}
	}

	if (input::key_pressed(rl::RLKeyboardKey.BACKSPACE) || input::key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
	{
		self.backspace();
	}
	if (ctrl && input::key_pressed(rl::RLKeyboardKey.V))
	{
		self.consumed = true;
		String clip = input::clipboard_view();
		if (clip.len > 0) (void)self.paste_text(clip);
		while (input::char_pressed() != 0)
		{
		}
	}
	if (!ctrl)
	{
		int codepoint = input::char_pressed();
		while (codepoint != 0)
		{
			self.append_codepoint(codepoint);
			codepoint = input::char_pressed();
		}
	}

	self.register_targets(card_rect, metrics, camera);
	self.update_pointer(card_rect, metrics, camera);
	if (self.needs_search) self.research(table);
	if (*out_reveal == 0 && self.total > 0) *out_reveal = self.current_start();
	return 1;
}