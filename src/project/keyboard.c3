module yun::project;

import raylib6::rl;
import yun::card;
import yun::commands;
import yun::completion;
import yun::editor;
import yun::input;
import yun::keymap;
import yun::lsp;
import yun::markdown;
import yun::text;
import yun::ui;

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

fn bool Project.handle_preview_keyboard(&self, FileCard* card, keymap::Keymap* keymap)
{
	if (keymap.pressed((int)commands::CommandId.EXIT_EDITOR, commands::CTX_EDIT))
	{
		if (card && card.view && markdown::view_selection_has(card.view))
		{
			markdown::view_selection_clear(card.view);
			return true;
		}
		self.editor_exit();
		return true;
	}
	if (keymap.pressed((int)commands::CommandId.TOGGLE_PREVIEW, commands::CTX_EDIT))
	{
		if (self.focused >= 0) self.toggle_preview(self.focused);
		return true;
	}
	if (!card || !card.view) return false;
	ui::SelectableTextKeyResult result = markdown::view_selection_handle_keyboard(card.view);
	if (result.handled)
	{
		if (result.copy) (void)self.copy_selection();
		return true;
	}
	if (keymap.pressed((int)commands::CommandId.COPY, commands::CTX_EDIT))
	{
		(void)self.copy_selection();
		return true;
	}
	if (keymap.pressed((int)commands::CommandId.SELECT_ALL, commands::CTX_EDIT))
	{
		markdown::view_selection_select_all(card.view);
		return true;
	}
	return false;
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

	FileCard* preview_card = self.focused_card();
	if (preview_card && preview_card.open && preview_card.preview)
	{
		editor::ensure_buffer(preview_card, self.allocator);
		if (preview_card.preview && self.preview_click_index == self.focused && input::any_key_pressed())
		{
			self.finish_preview_click_pending(metrics);
		}
		if (preview_card.preview)
		{
			if (self.handle_preview_keyboard(preview_card, keymap))
			{
				while (input::char_pressed() != 0)
				{
				}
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
			bool preview_changed = false;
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
					preview_changed = result.changed;
					break;
				}
			}
			while (input::char_pressed() != 0)
			{
			}
			if (preview_changed && out_changed) *out_changed = true;
			return;
		}
	}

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