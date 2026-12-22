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

fn bool Project.vim_handle_fold_event(&self, FileCard* card, vim::KeyEvent event)
{
	if (!card || !card.buffer) return false;
	if (self.vim_fold_pending)
	{
		self.vim_fold_pending = false;
		if (event.kind != vim::KeyKind.CHAR) return false;
		switch (event.codepoint)
		{
			case 'a':
				(void)editor::fold_toggle_at_cursor(card, self.allocator, null);
				return true;
			case 'c':
				(void)editor::fold_close_at_cursor(card, self.allocator);
				return true;
			case 'o':
				(void)editor::fold_open_at_cursor(card, self.allocator);
				return true;
			case 'M':
				(void)editor::fold_fold_all(card, self.allocator);
				return true;
			case 'R':
				(void)editor::fold_unfold_all(card, self.allocator);
				return true;
			default:
				return true;
		}
	}
	if (event.kind == vim::KeyKind.CHAR && event.codepoint == 'z' && self.vim_state.mode == vim::Mode.NORMAL
		&& self.vim_state.is_idle_normal())
	{
		self.vim_fold_pending = true;
		return true;
	}
	return false;
}

fn bool Project.vim_send_key(&self, FileCard* card, vim::KeyEvent event, double now)
{
	if (self.vim_handle_fold_event(card, event)) return false;
	if (!card || !card.buffer) return false;
	usz previous_line = card.buffer.line_of(card.cursor);
	bool changed = self.vim_state.handle_event(
		card.buffer,
		card.history,
		&card.cursor,
		&card.selection_anchor,
		event,
		now
	);
	if (card.folds)
	{
		editor::fold_sync_card(card, self.allocator);
		usz line = card.buffer.line_of(card.cursor);
		if (card.folds.line_hidden(line)) editor::fold_skip_hidden_cursor(card, line >= previous_line);
	}
	return changed;
}

fn String vim_completion_trigger(String[] triggers, String text)
{
	for (usz t = 0; t < triggers.len; t++)
	{
		if (text.ends_with(triggers[t])) return triggers[t];
	}
	return "";
}

fn bool vim_is_visual_mode(vim::Mode mode)
{
	return mode == vim::Mode.VISUAL || mode == vim::Mode.VISUAL_LINE;
}

fn bool vim_is_insert_like(vim::Mode mode)
{
	return mode == vim::Mode.INSERT || mode == vim::Mode.REPLACE;
}

fn bool Project.vim_copy_visual(&self, FileCard* card)
{
	bool copied = false;
	@pool()
	{
		vim::Range range = vim::visual_selection_range(
			card.buffer,
			card.selection_anchor,
			card.cursor,
			self.vim_state.mode
		);
		if (range.valid && range.end > range.start)
		{
			String text = card.buffer.slice(range.start, range.end - range.start, tmem);
			if (text.len > 0)
			{
				self.set_clipboard(text);
				copied = true;
			}
		}
	};
	return copied;
}

fn bool Project.vim_cut_visual(&self, FileCard* card, double now)
{
	bool cut = false;
	@pool()
	{
		vim::Range range = vim::visual_selection_range(
			card.buffer,
			card.selection_anchor,
			card.cursor,
			self.vim_state.mode
		);
		if (range.valid && range.end > range.start)
		{
			String text = card.buffer.slice(range.start, range.end - range.start, tmem);
			if (text.len > 0) self.set_clipboard(text);
			cut = true;
		}
	};
	if (!cut) return false;
	vim::KeyEvent event = { .kind = vim::KeyKind.CHAR, .codepoint = 'd' };
	return self.vim_send_key(card, event, now);
}

fn void Project.vim_insert_clipboard(
	&self,
	FileCard* card,
	String text,
	double now,
	char* typed,
	usz* typed_len,
	bool* changed
)
{
	usz index = 0;
	while (index < text.len)
	{
		int codepoint = 0;
		usz consumed  = editor::utf8_decode(text, index, &codepoint);
		if (consumed == 0) break;
		index += consumed;
		vim::KeyEvent event = { .kind = vim::KeyKind.CHAR, .codepoint = codepoint };
		if (codepoint == '\n')
		{
			event.kind = vim::KeyKind.ENTER;
			event.codepoint = 0;
		}
		else if (codepoint == '\t')
		{
			event.kind = vim::KeyKind.TAB;
			event.codepoint = 0;
		}
		else if (codepoint < 32 || codepoint == 127)
		{
			continue;
		}
		if (event.kind == vim::KeyKind.CHAR && self.vim_state.mode == vim::Mode.INSERT)
		{
			char[4] encoded;
			int count = editor::utf8_encode(codepoint, &encoded[0]);
			if (*typed_len + (usz)count <= 64)
			{
				for (int i = 0; i < count; i++) typed[*typed_len + (usz)i] = encoded[i];
				*typed_len += (usz)count;
			}
		}
		if (self.vim_send_key(card, event, now)) *changed = true;
	}
}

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

fn bool editor_command_is_move(commands::CommandId id)
{
	switch (id)
	{
		case commands::CommandId.CURSOR_LEFT:
		case commands::CommandId.CURSOR_RIGHT:
		case commands::CommandId.CURSOR_UP:
		case commands::CommandId.CURSOR_DOWN:
		case commands::CommandId.CURSOR_WORD_LEFT:
		case commands::CommandId.CURSOR_WORD_RIGHT:
		case commands::CommandId.LINE_START:
		case commands::CommandId.LINE_END:
		case commands::CommandId.PAGE_UP:
		case commands::CommandId.PAGE_DOWN:
		case commands::CommandId.DOCUMENT_START:
		case commands::CommandId.DOCUMENT_END:
			return true;
		default:
			return false;
	}
}

fn bool editor_keymap_pressed(keymap::Keymap* keymap, commands::CommandId id)
{
	if (editor_command_is_move(id)) return keymap.pressed_move((int)id, commands::CTX_EDIT);
	if (commands::command_def(id).repeat) return keymap.pressed_repeat((int)id, commands::CTX_EDIT);
	return keymap.pressed((int)id, commands::CTX_EDIT);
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
		) || (ctrl_down() && input::key_pressed(rl::RLKeyboardKey.P)))
		{
			completion::completion_move(-1);
			return;
		}
		if (keymap.pressed_repeat(
			(int)commands::CommandId.COMPLETION_NEXT,
			commands::CTX_COMPLETION
		) || (ctrl_down() && input::key_pressed(rl::RLKeyboardKey.N)))
		{
			completion::completion_move(1);
			return;
		}
		if (keymap.pressed_repeat(
			(int)commands::CommandId.COMPLETION_ACCEPT,
			commands::CTX_COMPLETION
		) || input::key_pressed(rl::RLKeyboardKey.TAB) || input::key_pressed_repeat(rl::RLKeyboardKey.TAB))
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
		self.editor_exit();
		return;
	}

	if (keymap.pressed(
		(int)commands::CommandId.FIND,
		commands::CTX_EDIT
	) || keymap.pressed((int)commands::CommandId.REPLACE, commands::CTX_EDIT))
	{
		while (input::char_pressed() != 0)
		{
		}
		return;
	}

	if (keymap.pressed((int)commands::CommandId.TOGGLE_PREVIEW, commands::CTX_EDIT))
	{
		if (self.focused >= 0) self.toggle_preview(self.focused);
		while (input::char_pressed() != 0)
		{
		}
		return;
	}

	bool command_consumed = false;
	bool command_changed  = false;
	for (usz i = 0; i < commands::command_count(); i++)
	{
		commands::CommandId id   = (commands::CommandId)i;
		commands::CommandDef def = commands::command_def(id);
		if ((def.contexts & commands::CTX_EDIT) == 0) continue;
		if (id == commands::CommandId.FIND || id == commands::CommandId.REPLACE
			|| id == commands::CommandId.EXIT_EDITOR
			|| id == commands::CommandId.TOGGLE_PREVIEW) continue;
		if (!editor_keymap_pressed(keymap, id)) continue;
		EditorCommandResult result = self.apply_editor_command(id, metrics);
		if (result.handled)
		{
			command_consumed = true;
			command_changed = result.changed;
			break;
		}
	}

	if (command_consumed)
	{
		while (input::char_pressed() != 0)
		{
		}
		if (completion::completion_is_open()) completion::completion_refilter(table, card.cursor);
		if (command_changed && out_changed) *out_changed = true;
		return;
	}

	if (!ctrl_down())
	{
		char[64] typed;
		usz typed_len = 0;
		int codepoint = input::char_pressed();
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
			codepoint = input::char_pressed();
		}
		if (typed_len > 0)
		{
			String text        = (String)typed[0:typed_len];
			bool typed_changed = self.editor_type_text(text, metrics);
			if (typed_changed)
			{
				if (out_changed) *out_changed = true;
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
	}
	else
	{
		while (input::char_pressed() != 0)
		{
		}
	}

	if (completion::completion_is_open()) completion::completion_refilter(table, card.cursor);
}