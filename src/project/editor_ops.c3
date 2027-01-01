module yun::project;

import raylib6::rl;
import std::math;
import yun::card;
import yun::commands;
import yun::editor;
import yun::lsp;
import yun::text;
import yun::vim_bar;

fn bool Project.vim_bar_visible_for(&self, int index)
{
	if (index < 0 || index >= (int)self.cards.len()) return false;
	int active = self.focus_card >= 0 ? self.focus_card : self.focused;
	if (index != active) return false;
	FileCard* card = &self.cards[index];
	if (card.preview) return false;
	return vim_bar::visible(editor::settings().vim_mode, true, card.open, card.buffer != null);
}

fn bool Project.vim_bar_visible(&self)
{
	int active = self.focus_card >= 0 ? self.focus_card : self.focused;
	return self.editing && self.vim_bar_visible_for(active);
}

fn float Project.editor_bottom_reserve(&self, int index, EditorMetrics metrics, bool editing)
{
	if (!editing || !self.vim_bar_visible_for(index)) return 0.0f;
	return vim_bar::bar_height(metrics);
}

fn float Project.editor_bottom_reserve_for_target(&self, int index, EditorMetrics metrics, bool editing)
{
	if (!editing || index < 0 || index >= (int)self.cards.len()) return 0.0f;
	FileCard* card = &self.cards[index];
	if (card.preview) return 0.0f;
	if (!vim_bar::visible(editor::settings().vim_mode, true, card.open, card.buffer != null)) return 0.0f;
	return vim_bar::bar_height(metrics);
}

fn bool Project.vim_bar_contains(&self, int index, EditorMetrics metrics, RLVector2 world, bool editing)
{
	if (!editing || !self.vim_bar_visible_for(index)) return false;
	return vim_bar::contains(self.cards[index].rect, metrics, world);
}

fn void Project.reveal_focused(&self, EditorMetrics metrics)
{
	FileCard* card = self.focused_card();
	if (!card || !card.buffer) return;
	editor::fold_sync_card(card, self.allocator);
	editor::fold_clamp_cursor(card);
	float reserve = self.editor_bottom_reserve(self.focused, metrics, self.editing);
	Rect text     = editor::text_rect(card.rect, metrics, card.buffer.line_count(), reserve);
	card.scroll = editor::scroll_to_reveal(card.buffer, metrics, text.height, card.cursor, card.scroll, card.folds);
	card.scroll_x = editor::scroll_x_to_reveal(
		card.buffer,
		metrics,
		text.width,
		card.cursor,
		card.scroll_x,
		lsp::lsp_inlay_hints_for((String)card.path)
	);
}

fn void Project.editor_move(&self, EditorMove move, EditorMetrics metrics)
{
	self.editor_move_select(move, metrics, shift_down());
}

fn void Project.editor_move_select(&self, EditorMove move, EditorMetrics metrics, bool select)
{
	FileCard* card = self.focused_editable_card();
	if (!card) return;
	PieceTable* table = card.buffer;
	History* history  = card.history;
	editor::fold_sync_card(card, self.allocator);
	bool shift    = select;
	bool vertical = false;
	history.break_coalescing();
	switch (move)
	{
		case EditorMove.LEFT:
			card.cursor = editor::cursor_prev(table, card.cursor);
			break;
		case EditorMove.RIGHT:
			card.cursor = editor::cursor_next(table, card.cursor);
			break;
		case EditorMove.WORD_LEFT:
			card.cursor = editor::cursor_word_left(table, card.cursor);
			break;
		case EditorMove.WORD_RIGHT:
			card.cursor = editor::cursor_word_right(table, card.cursor);
			break;
		case EditorMove.LINE_START:
			card.cursor = editor::smart_home(table, card.cursor);
			break;
		case EditorMove.LINE_END:
			card.cursor = editor::cursor_end(table, card.cursor);
			break;
		case EditorMove.DOCUMENT_START:
			card.cursor = 0;
			break;
		case EditorMove.DOCUMENT_END:
			card.cursor = table.length();
			break;
		case EditorMove.UP:
			card.cursor = editor::cursor_up(table, card.cursor, card.preferred_column, &card.preferred_column);
			editor::fold_skip_hidden_cursor(card, false);
			vertical = true;
			break;
		case EditorMove.DOWN:
			card.cursor = editor::cursor_down(table, card.cursor, card.preferred_column, &card.preferred_column);
			editor::fold_skip_hidden_cursor(card, true);
			vertical = true;
			break;
		case EditorMove.PAGE_UP:
			{
				Rect page_text = editor::text_rect(
					card.rect,
					metrics,
					table.line_count(),
					self.editor_bottom_reserve(self.focused, metrics, self.editing)
				);
				sz rows = (sz)(page_text.height / metrics.line_height);
				rows = math::max(rows, (sz)1);
				card.cursor = editor::cursor_page(
					table,
					card.cursor,
					-rows,
					card.preferred_column,
					&card.preferred_column
				);
				editor::fold_skip_hidden_cursor(card, false);
				vertical = true;
				break;
			}
		case EditorMove.PAGE_DOWN:
			{
				Rect page_text = editor::text_rect(
					card.rect,
					metrics,
					table.line_count(),
					self.editor_bottom_reserve(self.focused, metrics, self.editing)
				);
				sz rows = (sz)(page_text.height / metrics.line_height);
				rows = math::max(rows, (sz)1);
				card.cursor = editor::cursor_page(
					table,
					card.cursor,
					rows,
					card.preferred_column,
					&card.preferred_column
				);
				editor::fold_skip_hidden_cursor(card, true);
				vertical = true;
				break;
			}
	}
	if (!shift) card.selection_anchor = card.cursor;
	if (!vertical)
	{
		usz line = table.line_of(card.cursor);
		card.preferred_column = editor::column_for_offset(table, line, card.cursor);
	}
	self.reveal_focused(metrics);
}

fn void Project.editor_exit(&self)
{
	self.focused = -1;
	self.selection_clear_group();
	self.selection_cleared = false;
	self.vim_state.reset();
	self.vim_fold_pending = false;
}

struct EditorCommandResult
{
	bool handled;
	bool changed;
	bool copied;
}

fn bool editor_command_blocked_in_preview(commands::CommandId id)
{
	switch (id)
	{
		case commands::CommandId.CUT:
		case commands::CommandId.PASTE:
		case commands::CommandId.UNDO:
		case commands::CommandId.REDO:
		case commands::CommandId.NEWLINE:
		case commands::CommandId.INDENT:
		case commands::CommandId.OUTDENT:
		case commands::CommandId.DELETE_BACK:
		case commands::CommandId.DELETE_FORWARD:
		case commands::CommandId.DELETE_WORD_BACK:
		case commands::CommandId.DELETE_WORD_FORWARD:
		case commands::CommandId.MOVE_LINE_UP:
		case commands::CommandId.MOVE_LINE_DOWN:
		case commands::CommandId.DUPLICATE_LINE:
		case commands::CommandId.DELETE_LINE:
		case commands::CommandId.TOGGLE_COMMENT:
		case commands::CommandId.TOGGLE_BLOCK_COMMENT:
		case commands::CommandId.TOGGLE_FOLD:
		case commands::CommandId.FOLD_ALL:
		case commands::CommandId.UNFOLD_ALL:
		case commands::CommandId.JOIN_LINES:
		case commands::CommandId.CURSOR_LEFT:
		case commands::CommandId.CURSOR_RIGHT:
		case commands::CommandId.CURSOR_UP:
		case commands::CommandId.CURSOR_DOWN:
		case commands::CommandId.CURSOR_WORD_LEFT:
		case commands::CommandId.CURSOR_WORD_RIGHT:
		case commands::CommandId.LINE_START:
		case commands::CommandId.LINE_END:
		case commands::CommandId.DOCUMENT_START:
		case commands::CommandId.DOCUMENT_END:
		case commands::CommandId.PAGE_UP:
		case commands::CommandId.PAGE_DOWN:
			return true;
		default:
			return false;
	}
}

fn EditorCommandResult Project.apply_editor_command(&self, commands::CommandId id, EditorMetrics metrics)
{
	EditorCommandResult result = { .handled = true };
	double now                 = rl::get_time();
	if (self.focused_preview_active())
	{
		if (id == commands::CommandId.COPY)
		{
			result.copied = self.copy_selection();
			return result;
		}
		if (id == commands::CommandId.SELECT_ALL)
		{
			self.select_all();
			return result;
		}
		if (editor_command_blocked_in_preview(id)) return result;
		result.handled = false;
		return result;
	}
	switch (id)
	{
		case commands::CommandId.COPY:
			result.copied = self.copy_selection();
			return result;
		case commands::CommandId.CUT:
			if (self.cut_selection(now))
			{
				self.finish_edit(metrics);
				result.changed = true;
			}
			return result;
		case commands::CommandId.PASTE:
			if (self.paste_clipboard(now))
			{
				self.finish_edit(metrics);
				result.changed = true;
			}
			return result;
		case commands::CommandId.SELECT_ALL:
			self.select_all();
			self.reveal_focused(metrics);
			return result;
		case commands::CommandId.UNDO:
			if (self.editor_undo())
			{
				self.finish_edit(metrics);
				result.changed = true;
			}
			return result;
		case commands::CommandId.REDO:
			if (self.editor_redo())
			{
				self.finish_edit(metrics);
				result.changed = true;
			}
			return result;
		case commands::CommandId.NEWLINE:
			if (self.editor_newline())
			{
				self.finish_edit(metrics);
				result.changed = true;
			}
			return result;
		case commands::CommandId.INDENT:
			if (self.editor_indent())
			{
				self.finish_edit(metrics);
				result.changed = true;
			}
			return result;
		case commands::CommandId.OUTDENT:
			if (self.editor_outdent())
			{
				self.finish_edit(metrics);
				result.changed = true;
			}
			return result;
		case commands::CommandId.DELETE_BACK:
			if (self.editor_delete(true))
			{
				self.finish_edit(metrics);
				result.changed = true;
			}
			return result;
		case commands::CommandId.DELETE_FORWARD:
			if (self.editor_delete(false))
			{
				self.finish_edit(metrics);
				result.changed = true;
			}
			return result;
		case commands::CommandId.DELETE_WORD_BACK:
			if (self.editor_delete_word(true))
			{
				self.finish_edit(metrics);
				result.changed = true;
			}
			return result;
		case commands::CommandId.DELETE_WORD_FORWARD:
			if (self.editor_delete_word(false))
			{
				self.finish_edit(metrics);
				result.changed = true;
			}
			return result;
		case commands::CommandId.MOVE_LINE_UP:
			if (self.editor_move_line(true))
			{
				self.finish_edit(metrics);
				result.changed = true;
			}
			return result;
		case commands::CommandId.MOVE_LINE_DOWN:
			if (self.editor_move_line(false))
			{
				self.finish_edit(metrics);
				result.changed = true;
			}
			return result;
		case commands::CommandId.DUPLICATE_LINE:
			if (self.editor_duplicate_line())
			{
				self.finish_edit(metrics);
				result.changed = true;
			}
			return result;
		case commands::CommandId.DELETE_LINE:
			if (self.editor_delete_line())
			{
				self.finish_edit(metrics);
				result.changed = true;
			}
			return result;
		case commands::CommandId.TOGGLE_COMMENT:
			if (self.editor_toggle_comment())
			{
				self.finish_edit(metrics);
				result.changed = true;
			}
			return result;
		case commands::CommandId.TOGGLE_BLOCK_COMMENT:
			if (self.editor_toggle_block_comment())
			{
				self.finish_edit(metrics);
				result.changed = true;
			}
			return result;
		case commands::CommandId.TOGGLE_FOLD:
			{
				FileCard* card = self.focused_editable_card();
				if (!card || !card.buffer)
				{
					result.handled = false;
					return result;
				}
				(void)editor::fold_toggle_at_cursor(card, self.allocator, null);
				self.reveal_focused(metrics);
				return result;
			}
		case commands::CommandId.FOLD_ALL:
			{
				FileCard* card = self.focused_editable_card();
				if (!card || !card.buffer)
				{
					result.handled = false;
					return result;
				}
				(void)editor::fold_fold_all(card, self.allocator);
				self.reveal_focused(metrics);
				return result;
			}
		case commands::CommandId.UNFOLD_ALL:
			{
				FileCard* card = self.focused_editable_card();
				if (!card || !card.buffer)
				{
					result.handled = false;
					return result;
				}
				(void)editor::fold_unfold_all(card, self.allocator);
				self.reveal_focused(metrics);
				return result;
			}
		case commands::CommandId.JOIN_LINES:
			if (self.editor_join_lines())
			{
				self.finish_edit(metrics);
				result.changed = true;
			}
			return result;
		case commands::CommandId.CURSOR_LEFT:
			self.editor_move(EditorMove.LEFT, metrics);
			return result;
		case commands::CommandId.CURSOR_RIGHT:
			self.editor_move(EditorMove.RIGHT, metrics);
			return result;
		case commands::CommandId.CURSOR_UP:
			self.editor_move(EditorMove.UP, metrics);
			return result;
		case commands::CommandId.CURSOR_DOWN:
			self.editor_move(EditorMove.DOWN, metrics);
			return result;
		case commands::CommandId.CURSOR_WORD_LEFT:
			self.editor_move(EditorMove.WORD_LEFT, metrics);
			return result;
		case commands::CommandId.CURSOR_WORD_RIGHT:
			self.editor_move(EditorMove.WORD_RIGHT, metrics);
			return result;
		case commands::CommandId.LINE_START:
			self.editor_move(EditorMove.LINE_START, metrics);
			return result;
		case commands::CommandId.LINE_END:
			self.editor_move(EditorMove.LINE_END, metrics);
			return result;
		case commands::CommandId.DOCUMENT_START:
			self.editor_move(EditorMove.DOCUMENT_START, metrics);
			return result;
		case commands::CommandId.DOCUMENT_END:
			self.editor_move(EditorMove.DOCUMENT_END, metrics);
			return result;
		case commands::CommandId.PAGE_UP:
			self.editor_move(EditorMove.PAGE_UP, metrics);
			return result;
		case commands::CommandId.PAGE_DOWN:
			self.editor_move(EditorMove.PAGE_DOWN, metrics);
			return result;
		default:
			result.handled = false;
			return result;
	}
}