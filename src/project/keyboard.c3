module yun::project;

import raylib6::rl;
import std::math;
import yun::canvas;
import yun::card;
import yun::commands;
import yun::completion;
import yun::editor;
import yun::input;
import yun::keymap;
import yun::lsp;
import yun::text;
import yun::vim;

fn bool ctrl_down()
{
	return input::key_down(rl::RLKeyboardKey.LEFT_CONTROL) || input::key_down(rl::RLKeyboardKey.RIGHT_CONTROL);
}

fn bool alt_down()
{
	return input::key_down(rl::RLKeyboardKey.LEFT_ALT) || input::key_down(rl::RLKeyboardKey.RIGHT_ALT);
}

fn float Project.grid_snap_step(&self, canvas::Canvas* canvas)
{
	if (!canvas::settings().snap_to_grid || alt_down()) return 0.0f;
	return canvas::snap_step(canvas.camera.zoom);
}

fn void Project.snap_card_to_grid(&self, int index, float zoom)
{
	if (!canvas::settings().snap_to_grid || alt_down()) return;
	if (index < 0 || index >= (int)self.cards.len()) return;
	float step = canvas::snap_step(zoom);
	self.cards[index].rect.x = canvas::snap_value(self.cards[index].rect.x, step);
	self.cards[index].rect.y = canvas::snap_value(self.cards[index].rect.y, step);
	self.invalidate_bounds_for_card(index);
}

fn void Project.snap_selected_to_grid(&self, float zoom)
{
	if (self.selected_cluster >= 0)
	{
		self.snap_cluster_to_grid(self.selected_cluster, zoom);
		return;
	}
	if (!canvas::settings().snap_to_grid || alt_down()) return;
	if (self.selected < 0 || self.selected >= (int)self.cards.len()) return;
	if (self.selection_count() <= 1)
	{
		self.snap_card_to_grid(self.selected, zoom);
		return;
	}
	float step    = canvas::snap_step(zoom);
	Rect anchor   = self.cards[self.selected].rect;
	float delta_x = canvas::snap_value(anchor.x, step) - anchor.x;
	float delta_y = canvas::snap_value(anchor.y, step) - anchor.y;
	if (delta_x == 0.0f && delta_y == 0.0f) return;
	for (sz i = 0; i < self.cards.len(); i++)
	{
		if (!self.is_card_selected((int)i)) continue;
		Rect old_rect = self.cards[i].rect;
		self.cards[i].move_by({ delta_x, delta_y });
		self.invalidate_bounds_after_geometry((int)i, old_rect);
	}
}

fn void Project.snap_cluster_to_grid(&self, int index, float zoom)
{
	if (!canvas::settings().snap_to_grid || alt_down()) return;
	if (index < 0 || index >= (int)self.folders.len()) return;
	float step  = canvas::snap_step(zoom);
	Rect bounds = self.cluster_visual_bounds(index);
	float x     = canvas::snap_value(bounds.x, step);
	float y     = canvas::snap_value(bounds.y, step);
	self.move_cluster(index, { x - bounds.x, y - bounds.y });
}

fn bool shift_down()
{
	return input::key_down(rl::RLKeyboardKey.LEFT_SHIFT) || input::key_down(rl::RLKeyboardKey.RIGHT_SHIFT);
}

fn bool Project.vim_send_key(&self, FileCard* card, vim::KeyEvent event, double now)
{
	return self.vim_state.handle_event(card.buffer, card.history, &card.cursor, &card.selection_anchor, event, now);
}

fn String vim_completion_trigger(String[] triggers, String text)
{
	for (usz t = 0; t < triggers.len; t++)
	{
		if (text.ends_with(triggers[t])) return triggers[t];
	}
	return "";
}

fn void Project.handle_vim_keyboard(&self, FileCard* card, EditorMetrics metrics, bool* out_changed)
{
	bool changed = false;
	bool handled = false;
	double now   = rl::get_time();
	if (completion::completion_is_open() && self.vim_state.mode != vim::Mode.INSERT
		&& self.vim_state.mode != vim::Mode.REPLACE)
	{
		completion::completion_close();
	}
	char[64] typed;
	usz typed_len = 0;

	bool ctrl = ctrl_down();
	if (rl::is_key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		vim::KeyEvent event = { .kind = vim::KeyKind.ESC, .codepoint = 0 };
		changed = self.vim_send_key(card, event, now) || changed;
		handled = true;
	}
	if (ctrl)
	{
		vim::KeyKind kind = vim::KeyKind.CHAR;
		bool ctrl_event   = false;
		if (rl::is_key_pressed(rl::RLKeyboardKey.R))
		{
			kind = vim::KeyKind.CTRL_R;
			ctrl_event = true;
		}
		else if (rl::is_key_pressed(rl::RLKeyboardKey.W))
		{
			kind = vim::KeyKind.CTRL_W;
			ctrl_event = true;
		}
		else if (rl::is_key_pressed(rl::RLKeyboardKey.U))
		{
			kind = vim::KeyKind.CTRL_U;
			ctrl_event = true;
		}
		else if (rl::is_key_pressed(rl::RLKeyboardKey.H))
		{
			kind = vim::KeyKind.CTRL_H;
			ctrl_event = true;
		}
		if (ctrl_event)
		{
			vim::KeyEvent event = { .kind = kind, .codepoint = 0 };
			changed = self.vim_send_key(card, event, now) || changed;
			handled = true;
		}
	}
	else
	{
		vim::KeyKind special = vim::KeyKind.CHAR;
		bool has_special     = false;
		if (rl::is_key_pressed(rl::RLKeyboardKey.BACKSPACE) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
		{
			special = vim::KeyKind.BACKSPACE;
			has_special = true;
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.DELETE) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.DELETE))
		{
			special = vim::KeyKind.DELETE;
			has_special = true;
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.LEFT) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.LEFT))
		{
			special = vim::KeyKind.LEFT;
			has_special = true;
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.RIGHT) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.RIGHT))
		{
			special = vim::KeyKind.RIGHT;
			has_special = true;
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.UP) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.UP))
		{
			special = vim::KeyKind.UP;
			has_special = true;
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.DOWN) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.DOWN))
		{
			special = vim::KeyKind.DOWN;
			has_special = true;
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.HOME))
		{
			special = vim::KeyKind.HOME;
			has_special = true;
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.END))
		{
			special = vim::KeyKind.END;
			has_special = true;
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.ENTER) || rl::is_key_pressed(rl::RLKeyboardKey.KP_ENTER))
		{
			special = vim::KeyKind.ENTER;
			has_special = true;
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.TAB))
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

fn void Project.handle_keyboard(
	&self,
	keymap::Keymap* keymap,
	bool suppress_input,
	EditorMetrics metrics,
	bool* out_changed
)
{
	if (suppress_input) return;
	if (!self.editing) return;

	FileCard* card = self.focused_editable_card();
	if (!card) return;

	PieceTable* table = card.buffer;
	History* history  = card.history;
	double now        = rl::get_time();
	bool changed      = false;

	if (completion::completion_is_open())
	{
		if (keymap.pressed((int)commands::CommandId.COMPLETION_CLOSE, commands::CTX_COMPLETION))
		{
			completion::completion_close();
			return;
		}
		if (keymap.pressed_repeat(
			(int)commands::CommandId.COMPLETION_PREV,
			commands::CTX_COMPLETION
		) || (ctrl_down() && rl::is_key_pressed(rl::RLKeyboardKey.P)))
		{
			completion::completion_move(-1);
			return;
		}
		if (keymap.pressed_repeat(
			(int)commands::CommandId.COMPLETION_NEXT,
			commands::CTX_COMPLETION
		) || (ctrl_down() && rl::is_key_pressed(rl::RLKeyboardKey.N)))
		{
			completion::completion_move(1);
			return;
		}
		if (keymap.pressed_repeat(
			(int)commands::CommandId.COMPLETION_ACCEPT,
			commands::CTX_COMPLETION
		) || rl::is_key_pressed(rl::RLKeyboardKey.TAB) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.TAB))
		{
			if (self.completion_accept_cmd(metrics) && out_changed) *out_changed = true;
			return;
		}
	}

	if (editor::settings().vim_mode)
	{
		self.handle_vim_keyboard(card, metrics, out_changed);
		return;
	}

	if (keymap.pressed((int)commands::CommandId.EXIT_EDITOR, commands::CTX_EDIT))
	{
		self.focused = -1;
		return;
	}

	if (keymap.pressed((int)commands::CommandId.UNDO, commands::CTX_EDIT))
	{
		if (self.editor_undo()) changed = true;
	}
	if (keymap.pressed(
		(int)commands::CommandId.REDO,
		commands::CTX_EDIT
	) || (ctrl_down() && shift_down() && rl::is_key_pressed(rl::RLKeyboardKey.Z)))
	{
		if (self.editor_redo()) changed = true;
	}

	if (keymap.pressed_repeat((int)commands::CommandId.NEWLINE, commands::CTX_EDIT))
	{
		if (self.editor_newline()) changed = true;
	}
	if (keymap.pressed_repeat((int)commands::CommandId.INDENT, commands::CTX_EDIT))
	{
		if (self.editor_indent()) changed = true;
	}
	if (keymap.pressed_repeat((int)commands::CommandId.OUTDENT, commands::CTX_EDIT))
	{
		if (self.editor_outdent()) changed = true;
	}
	if (keymap.pressed_repeat((int)commands::CommandId.DELETE_BACK, commands::CTX_EDIT))
	{
		if (self.editor_delete(true)) changed = true;
	}
	if (keymap.pressed_repeat((int)commands::CommandId.DELETE_FORWARD, commands::CTX_EDIT))
	{
		if (self.editor_delete(false)) changed = true;
	}
	if (keymap.pressed_repeat((int)commands::CommandId.DELETE_WORD_BACK, commands::CTX_EDIT))
	{
		if (self.editor_delete_word(true)) changed = true;
	}
	if (keymap.pressed_repeat((int)commands::CommandId.DELETE_WORD_FORWARD, commands::CTX_EDIT))
	{
		if (self.editor_delete_word(false)) changed = true;
	}

	if (!ctrl_down())
	{
		usz start = 0;
		usz end   = 0;
		editor::selection_range(card.selection_anchor, card.cursor, &start, &end);

		char[64] typed;
		usz typed_len = 0;
		int codepoint = rl::get_char_pressed();
		while (codepoint != 0)
		{
			if (codepoint >= 32 && codepoint != 127)
			{
				char[4] encoded;
				int count = editor::utf8_encode(codepoint, &encoded[0]);
				if (typed_len + (usz)count <= typed.len)
				{
					for (int i = 0; i < count; i++) typed[typed_len + (usz)i] = encoded[i];
					typed_len += (usz)count;
				}
			}
			codepoint = rl::get_char_pressed();
		}
		if (typed_len > 0)
		{
			String text = (String)typed[0:typed_len];
			card.cursor = history.replace(table, start, end - start, text, now);
			card.selection_anchor = card.cursor;
			changed = true;
			if (!completion::completion_is_open())
			{
				String[] triggers = lsp::lsp_completion_triggers((String)card.path);
				for (usz t = 0; t < triggers.len; t++)
				{
					if (text.ends_with(triggers[t]))
					{
						completion::completion_request((String)card.path, table, card.cursor, 2, triggers[t]);
						break;
					}
				}
			}
		}
	}

	bool any_move = false;
	if (keymap.pressed_move((int)commands::CommandId.CURSOR_LEFT, commands::CTX_EDIT))
	{
		self.editor_move(EditorMove.LEFT, metrics);
		any_move = true;
	}
	if (keymap.pressed_move((int)commands::CommandId.CURSOR_RIGHT, commands::CTX_EDIT))
	{
		self.editor_move(EditorMove.RIGHT, metrics);
		any_move = true;
	}
	if (keymap.pressed_move((int)commands::CommandId.CURSOR_UP, commands::CTX_EDIT))
	{
		self.editor_move(EditorMove.UP, metrics);
		any_move = true;
	}
	if (keymap.pressed_move((int)commands::CommandId.CURSOR_DOWN, commands::CTX_EDIT))
	{
		self.editor_move(EditorMove.DOWN, metrics);
		any_move = true;
	}
	if (keymap.pressed_move((int)commands::CommandId.CURSOR_WORD_LEFT, commands::CTX_EDIT))
	{
		self.editor_move(EditorMove.WORD_LEFT, metrics);
		any_move = true;
	}
	if (keymap.pressed_move((int)commands::CommandId.CURSOR_WORD_RIGHT, commands::CTX_EDIT))
	{
		self.editor_move(EditorMove.WORD_RIGHT, metrics);
		any_move = true;
	}
	if (keymap.pressed_move((int)commands::CommandId.LINE_START, commands::CTX_EDIT))
	{
		self.editor_move(EditorMove.LINE_START, metrics);
		any_move = true;
	}
	if (keymap.pressed_move((int)commands::CommandId.LINE_END, commands::CTX_EDIT))
	{
		self.editor_move(EditorMove.LINE_END, metrics);
		any_move = true;
	}
	if (keymap.pressed_move((int)commands::CommandId.PAGE_UP, commands::CTX_EDIT))
	{
		self.editor_move(EditorMove.PAGE_UP, metrics);
		any_move = true;
	}
	if (keymap.pressed_move((int)commands::CommandId.PAGE_DOWN, commands::CTX_EDIT))
	{
		self.editor_move(EditorMove.PAGE_DOWN, metrics);
		any_move = true;
	}
	if (shift_down() && !any_move)
	{
		bool fallback_move  = false;
		EditorMove fallback = EditorMove.LEFT;
		if (rl::is_key_pressed(rl::RLKeyboardKey.LEFT) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.LEFT))
		{
			fallback = EditorMove.LEFT;
			fallback_move = true;
		}
		else if (rl::is_key_pressed(rl::RLKeyboardKey.RIGHT) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.RIGHT))
		{
			fallback = EditorMove.RIGHT;
			fallback_move = true;
		}
		else if (rl::is_key_pressed(rl::RLKeyboardKey.UP) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.UP))
		{
			fallback = EditorMove.UP;
			fallback_move = true;
		}
		else if (rl::is_key_pressed(rl::RLKeyboardKey.DOWN) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.DOWN))
		{
			fallback = EditorMove.DOWN;
			fallback_move = true;
		}
		if (fallback_move)
		{
			self.editor_move_select(fallback, metrics, true);
		}
	}

	if (completion::completion_is_open()) completion::completion_refilter(table, card.cursor);

	if (changed)
	{
		self.finish_edit(metrics);
		if (out_changed) *out_changed = true;
	}
}