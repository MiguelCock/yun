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

fn void Project.handle_vim_keyboard(&self, FileCard* card, EditorMetrics metrics, bool* out_changed)
{
	bool changed = false;
	bool handled = false;
	double now   = rl::get_time();
	if (completion::completion_is_open()) completion::completion_close();
	if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		(void)self.vim_state.handle(card.buffer, card.history, &card.cursor, &card.selection_anchor, 27, now);
		handled = true;
	}
	else if (ctrl_down() && input::key_pressed(rl::RLKeyboardKey.R))
	{
		if (self.vim_state.handle(card.buffer, card.history, &card.cursor, &card.selection_anchor, 18, now))
		{
			changed = true;
		}
		handled = true;
	}
	else
	{
		int codepoint = input::char_pressed();
		while (codepoint != 0)
		{
			if (codepoint >= 32 && codepoint <= 126)
			{
				handled = true;
				if (self.vim_state.handle(
					card.buffer,
					card.history,
					&card.cursor,
					&card.selection_anchor,
					codepoint,
					now
				))
				{
					changed = true;
				}
				if (self.vim_state.mode == vim::Mode.INSERT) break;
			}
			codepoint = input::char_pressed();
		}
	}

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
		if (self.vim_state.mode == vim::Mode.INSERT)
		{
			if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
			{
				(void)self.vim_state.handle(
					card.buffer,
					card.history,
					&card.cursor,
					&card.selection_anchor,
					27,
					rl::get_time()
				);
				self.reveal_focused(metrics);
				return;
			}
		}
		else
		{
			self.handle_vim_keyboard(card, metrics, out_changed);
			return;
		}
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