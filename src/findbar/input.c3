module yun::findbar;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::editor;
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
	bool allow_replace = true
)
{
	*out_reveal = 0;
	*out_replaced = false;
	*out_jumped = false;
	if (!self.open) return 0;
	self.consumed = false;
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
		ZString clip = rl::get_clipboard_text();
		if (clip) (void)self.paste_text(clip.str_view());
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

	if (self.needs_search) self.research(table);
	if (*out_reveal == 0 && self.total > 0) *out_reveal = self.current_start();
	return 1;
}