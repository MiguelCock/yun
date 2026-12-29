module yun::project;

import raylib6::rl;
import yun::card;
import yun::completion;
import yun::editor;
import yun::input;
import yun::lsp;
import yun::vim;

fn void Project.handle_vim_keyboard(&self, FileCard* card, EditorMetrics metrics, bool* out_changed)
{
	bool changed = false;
	bool handled = false;
	double now   = rl::get_time();
	if (self.vim_state.table_identity != card.buffer.identity)
	{
		self.vim_state.attach_history(card.buffer.identity, card.history);
	}
	if (completion::completion_is_open() && self.vim_state.mode != vim::Mode.INSERT
		&& self.vim_state.mode != vim::Mode.REPLACE)
	{
		completion::completion_close();
	}
	char[64] typed;
	usz typed_len  = 0;
	vim::Mode mode = self.vim_state.mode;

	if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		vim::KeyEvent event = { .kind = vim::KeyKind.ESC, .codepoint = 0 };
		changed = self.vim_send_key(card, event, now) || changed;
		handled = true;
	}
	else if (ctrl_down())
	{
		bool shortcut = false;
		if (input::key_pressed(rl::RLKeyboardKey.R))
		{
			vim::KeyEvent event = { .kind = vim::KeyKind.CTRL_R, .codepoint = 0 };
			changed = self.vim_send_key(card, event, now) || changed;
			handled = true;
			shortcut = true;
		}
		else if (input::key_pressed(rl::RLKeyboardKey.W))
		{
			vim::KeyEvent event = { .kind = vim::KeyKind.CTRL_W, .codepoint = 0 };
			changed = self.vim_send_key(card, event, now) || changed;
			handled = true;
			shortcut = true;
		}
		else if (input::key_pressed(rl::RLKeyboardKey.U))
		{
			vim::KeyEvent event = { .kind = vim::KeyKind.CTRL_U, .codepoint = 0 };
			changed = self.vim_send_key(card, event, now) || changed;
			handled = true;
			shortcut = true;
		}
		else if (input::key_pressed(rl::RLKeyboardKey.H))
		{
			vim::KeyEvent event = { .kind = vim::KeyKind.CTRL_H, .codepoint = 0 };
			changed = self.vim_send_key(card, event, now) || changed;
			handled = true;
			shortcut = true;
		}
		else if (input::key_pressed(rl::RLKeyboardKey.C))
		{
			bool copied = vim_is_visual_mode(mode) ? self.vim_copy_visual(card) : self.copy_selection();
			if (copied) handled = true;
			shortcut = copied;
		}
		else if (input::key_pressed(rl::RLKeyboardKey.X))
		{
			if (vim_is_visual_mode(mode))
			{
				changed = self.vim_cut_visual(card, now) || changed;
				handled = true;
				shortcut = true;
			}
			else
			{
				changed = self.cut_selection(now) || changed;
				if (changed)
				{
					handled = true;
					if (mode == vim::Mode.REPLACE) self.vim_state.clear_replace_edits();
					if (mode == vim::Mode.NORMAL)
					{
						vim::KeyEvent esc = { .kind = vim::KeyKind.ESC, .codepoint = 0 };
						(void)self.vim_send_key(card, esc, now);
					}
				}
				shortcut = changed;
			}
		}
		else if (input::key_pressed(rl::RLKeyboardKey.V))
		{
			handled = true;
			shortcut = true;
			@pool()
			{
				String clip = self.read_clipboard(tmem);
				String text = editor::normalize_newlines(clip, tmem);
				if (text.len > 0)
				{
					if (vim_is_insert_like(mode))
					{
						self.vim_insert_clipboard(card, text, now, &typed[0], &typed_len, &changed);
					}
					else
					{
						if (!vim_is_visual_mode(mode) && !self.vim_state.is_idle_normal())
						{
							vim::KeyEvent esc = { .kind = vim::KeyKind.ESC, .codepoint = 0 };
							(void)self.vim_send_key(card, esc, now);
						}
						String body   = text;
						bool linewise = false;
						if (body.len > 0 && body[body.len - 1] == '\n')
						{
							linewise = true;
							body = body[0:body.len - 1];
						}
						if (body.len > 0 || linewise)
						{
							self.vim_state.set_register(body, linewise);
							vim::KeyEvent paste = { .kind = vim::KeyKind.CHAR, .codepoint = 'p' };
							changed = self.vim_send_key(card, paste, now) || changed;
						}
					}
				}
			};
		}
		else if (input::key_pressed(rl::RLKeyboardKey.A))
		{
			handled = true;
			shortcut = true;
			if (vim_is_insert_like(mode))
			{
				if (mode == vim::Mode.REPLACE) self.vim_state.clear_replace_edits();
				self.select_all();
			}
			else
			{
				vim::KeyKind select_kind = mode == vim::Mode.VISUAL_LINE
					? vim::KeyKind.SELECT_ALL_LINE
					: vim::KeyKind.SELECT_ALL_CHAR;
				vim::KeyEvent select_all = { .kind = select_kind, .codepoint = 0 };
				(void)self.vim_send_key(card, select_all, now);
			}
		}
		else if (input::key_pressed(rl::RLKeyboardKey.Z))
		{
			handled = true;
			shortcut = true;
			bool redo = shift_down();
			if (vim_is_insert_like(mode))
			{
				changed = self.vim_state.insert_undo_redo(
					card.buffer,
					card.history,
					&card.cursor,
					&card.selection_anchor,
					redo
				) || changed;
			}
			else
			{
				if (vim_is_visual_mode(mode) || !self.vim_state.is_idle_normal())
				{
					vim::KeyEvent esc = { .kind = vim::KeyKind.ESC, .codepoint = 0 };
					(void)self.vim_send_key(card, esc, now);
				}
				if (redo)
				{
					vim::KeyEvent redo_event = { .kind = vim::KeyKind.CTRL_R, .codepoint = 0 };
					changed = self.vim_send_key(card, redo_event, now) || changed;
				}
				else
				{
					vim::KeyEvent undo_event = { .kind = vim::KeyKind.CHAR, .codepoint = 'u' };
					changed = self.vim_send_key(card, undo_event, now) || changed;
				}
			}
		}
		else if (input::key_pressed(rl::RLKeyboardKey.Y))
		{
			handled = true;
			shortcut = true;
			if (vim_is_insert_like(mode))
			{
				changed = self.vim_state.insert_undo_redo(
					card.buffer,
					card.history,
					&card.cursor,
					&card.selection_anchor,
					true
				) || changed;
			}
			else
			{
				if (vim_is_visual_mode(mode) || !self.vim_state.is_idle_normal())
				{
					vim::KeyEvent esc = { .kind = vim::KeyKind.ESC, .codepoint = 0 };
					(void)self.vim_send_key(card, esc, now);
				}
				vim::KeyEvent redo_event = { .kind = vim::KeyKind.CTRL_R, .codepoint = 0 };
				changed = self.vim_send_key(card, redo_event, now) || changed;
			}
		}
		(void)shortcut;
		while (input::char_pressed() != 0)
		{
		}
	}
	else
	{
		vim::KeyKind special = vim::KeyKind.CHAR;
		bool has_special     = false;
		if (input::key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
		{
			special = vim::KeyKind.BACKSPACE;
			has_special = true;
		}
		if (input::key_pressed_repeat(rl::RLKeyboardKey.DELETE))
		{
			special = vim::KeyKind.DELETE;
			has_special = true;
		}
		if (input::key_pressed_repeat(rl::RLKeyboardKey.LEFT))
		{
			special = vim::KeyKind.LEFT;
			has_special = true;
		}
		if (input::key_pressed_repeat(rl::RLKeyboardKey.RIGHT))
		{
			special = vim::KeyKind.RIGHT;
			has_special = true;
		}
		if (input::key_pressed_repeat(rl::RLKeyboardKey.UP))
		{
			special = vim::KeyKind.UP;
			has_special = true;
		}
		if (input::key_pressed_repeat(rl::RLKeyboardKey.DOWN))
		{
			special = vim::KeyKind.DOWN;
			has_special = true;
		}
		if (input::key_pressed(rl::RLKeyboardKey.HOME))
		{
			special = vim::KeyKind.HOME;
			has_special = true;
		}
		if (input::key_pressed(rl::RLKeyboardKey.END))
		{
			special = vim::KeyKind.END;
			has_special = true;
		}
		if (input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
		{
			special = vim::KeyKind.ENTER;
			has_special = true;
		}
		if (input::key_pressed(rl::RLKeyboardKey.TAB))
		{
			special = vim::KeyKind.TAB;
			has_special = true;
		}
		if (has_special)
		{
			vim::KeyEvent event = { .kind = special, .codepoint = 0 };
			changed = self.vim_send_key(card, event, now) || changed;
			handled = true;
		}
		int codepoint = input::char_pressed();
		while (codepoint != 0)
		{
			if (codepoint >= 32 && codepoint != 127)
			{
				if (self.vim_state.mode == vim::Mode.INSERT)
				{
					char[4] encoded;
					int count = editor::utf8_encode(codepoint, &encoded[0]);
					if (typed_len + (usz)count <= typed.len)
					{
						for (int i = 0; i < count; i++) typed[typed_len + (usz)i] = encoded[i];
						typed_len += (usz)count;
					}
				}
				vim::KeyEvent event = { .kind = vim::KeyKind.CHAR, .codepoint = codepoint };
				changed = self.vim_send_key(card, event, now) || changed;
				handled = true;
			}
			codepoint = input::char_pressed();
		}
	}

	if (self.vim_state.mode != vim::Mode.INSERT && self.vim_state.mode != vim::Mode.REPLACE
		&& completion::completion_is_open())
	{
		completion::completion_close();
	}
	if (typed_len > 0 && self.vim_state.mode == vim::Mode.INSERT && !completion::completion_is_open())
	{
		String typed_text = (String)typed[0:typed_len];
		String[] triggers = lsp::lsp_completion_triggers((String)card.path);
		String trigger    = vim_completion_trigger(triggers, typed_text);
		if (trigger.len > 0)
		{
			completion::completion_request((String)card.path, card.buffer, card.cursor, 2, trigger);
		}
	}
	if (completion::completion_is_open()) completion::completion_refilter(card.buffer, card.cursor);

	if (changed)
	{
		self.finish_edit(metrics);
		if (out_changed) *out_changed = true;
	}
	else if (handled)
	{
		self.reveal_focused(metrics);
	}
}