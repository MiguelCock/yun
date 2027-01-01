module yun::project;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::card;
import yun::editor;
import yun::lsp;
import yun::markdown;
import yun::vim;

fn bool Project.editor_insert_inline_text(&self, String text, EditorMetrics metrics, double now)
{
	FileCard* card = self.focused_editable_card();
	if (!card || !card.buffer || !card.history) return false;
	card.cursor = math::min(card.cursor, card.buffer.length());
	card.selection_anchor = math::min(card.selection_anchor, card.buffer.length());
	String normalized = editor::normalize_newlines(text, self.allocator);
	if (normalized.len == 0)
	{
		normalized.free(self.allocator);
		return false;
	}
	usz start = 0;
	usz end   = 0;
	editor::selection_range(card.selection_anchor, card.cursor, &start, &end);
	card.history.break_coalescing();
	sz history_mark = self.begin_external_history_edit(card);
	card.cursor = card.history.replace(card.buffer, start, end - start, normalized, now);
	card.history.break_coalescing();
	if (editor::settings().vim_mode && self.vim_state.mode == vim::Mode.NORMAL)
	{
		card.cursor = vim::clamp_normal_cursor(card.buffer, card.cursor);
	}
	card.cursor = math::min(card.cursor, card.buffer.length());
	card.selection_anchor = card.cursor;
	self.end_external_history_edit(card, history_mark);
	normalized.free(self.allocator);
	self.finish_edit(metrics);
	return true;
}

enum EditorMove : int
{
	LEFT,
	RIGHT,
	UP,
	DOWN,
	WORD_LEFT,
	WORD_RIGHT,
	LINE_START,
	LINE_END,
	PAGE_UP,
	PAGE_DOWN,
	DOCUMENT_START,
	DOCUMENT_END,
}

fn FileCard* Project.focused_editable_card(&self)
{
	if (self.focused < 0 || self.focused >= (int)self.cards.len()) return null;
	FileCard* card = &self.cards[self.focused];
	if (!card.open || card.preview) return null;
	editor::ensure_buffer(card, self.allocator);
	if (!card.buffer) return null;
	return card;
}

fn bool Project.vim_history_card_active(&self, FileCard* card)
{
	if (!card || !card.buffer || !card.history) return false;
	if (self.focused < 0 || self.focused >= (int)self.cards.len()) return false;
	if (card != &self.cards[self.focused]) return false;
	if (self.vim_state.table_identity != card.buffer.identity)
	{
		self.vim_state.attach_history(card.buffer.identity, card.history);
	}
	return true;
}

fn sz Project.begin_external_history_edit(&self, FileCard* card)
{
	if (!self.vim_history_card_active(card)) return -1;
	return self.vim_state.begin_external_history_edit(card.history);
}

fn void Project.end_external_history_edit(&self, FileCard* card, sz history_mark)
{
	if (history_mark < 0 || !card || !card.buffer || !card.history) return;
	if (self.vim_state.table_identity != card.buffer.identity) return;
	self.vim_state.end_external_history_edit(card.history, history_mark);
}

fn sz Project.begin_soft_history_edit(&self, FileCard* card)
{
	if (!self.vim_history_card_active(card)) return -1;
	return card.history.index;
}

fn void Project.end_soft_history_edit(&self, FileCard* card, sz history_mark)
{
	if (history_mark < 0 || !card || !card.buffer || !card.history) return;
	if (self.vim_state.table_identity != card.buffer.identity) return;
	self.vim_state.record_external_history_edit(card.history, history_mark);
}

fn void Project.commit_card_edit(&self, FileCard* card)
{
	if (!card) return;
	card.cursor = math::min(card.cursor, card.buffer.length());
	card.selection_anchor = math::min(card.selection_anchor, card.buffer.length());
	card.dirty = true;
	if (card.highlight) card.highlight.mark_dirty();
	if (card.view) markdown::view_mark_dirty(card.view);
	if (card.buffer)
	{
		lsp::lsp_did_change((String)card.path, card.buffer);
		usz line = card.buffer.line_of(card.cursor);
		card.preferred_column = editor::column_for_offset(card.buffer, line, card.cursor);
	}
	self.last_input_time = rl::get_time();
}

fn void Project.finish_edit(&self, EditorMetrics metrics)
{
	FileCard* card = self.focused_editable_card();
	if (!card) return;
	self.commit_card_edit(card);
	self.reveal_focused(metrics);
}

fn bool formatting_edit_after(lsp::FormattingEdit a, lsp::FormattingEdit b)
{
	if (a.start_line != b.start_line) return a.start_line > b.start_line;
	return a.start_character > b.start_character;
}

fn bool Project.apply_formatting(&self, String path, List{lsp::FormattingEdit}* edits, double now)
{
	int index = self.find_card(path);
	if (index < 0) return false;
	FileCard* card = &self.cards[index];
	if (index == self.focused && card.preview) return false;
	editor::ensure_buffer(card, self.allocator);
	if (!card.buffer || !card.history) return false;

	for (sz i = 0; i < edits.len(); i++)
	{
		for (sz j = i + 1; j < edits.len(); j++)
		{
			if (formatting_edit_after(edits.get(j), edits.get(i)))
			{
				lsp::FormattingEdit tmp = edits.get(i);
				edits.set(i, edits.get(j));
				edits.set(j, tmp);
			}
		}
	}

	card.history.break_coalescing();
	sz history_mark = self.begin_external_history_edit(card);
	for (sz i = 0; i < edits.len(); i++)
	{
		lsp::FormattingEdit edit = edits.get(i);
		usz start                = lsp::offset_from_position(card.buffer, edit.start_line, edit.start_character);
		usz end                  = lsp::offset_from_position(card.buffer, edit.end_line, edit.end_character);
		end = math::max(end, start);
		card.cursor = card.history.replace(card.buffer, start, end - start, edit.new_text, now);
	}
	card.cursor = math::min(card.cursor, card.buffer.length());
	card.selection_anchor = card.cursor;
	card.history.break_coalescing();
	self.end_external_history_edit(card, history_mark);
	self.commit_card_edit(card);
	return true;
}

fn bool workspace_text_edit_after(lsp::WorkspaceTextEdit a, lsp::WorkspaceTextEdit b)
{
	if (a.start_line != b.start_line) return a.start_line > b.start_line;
	return a.start_character > b.start_character;
}

fn bool Project.apply_workspace_edit(&self, lsp::WorkspaceEdit* edit, double now)
{
	if (edit.files.len() == 0) return false;
	for (sz f = 0; f < edit.files.len(); f++)
	{
		lsp::WorkspaceFileEdit* file = &edit.files[f];
		int index                    = self.find_card(file.path);
		if (index < 0) return false;
		if (index == self.focused && self.cards[index].preview) return false;
	}

	bool applied = false;
	for (sz f = 0; f < edit.files.len(); f++)
	{
		lsp::WorkspaceFileEdit* file = &edit.files[f];
		int index                    = self.find_card(file.path);
		if (index < 0) return false;
		FileCard* card = &self.cards[index];
		editor::ensure_buffer(card, self.allocator);
		if (!card.buffer || !card.history) return false;

		for (sz i = 0; i < file.edits.len(); i++)
		{
			for (sz j = i + 1; j < file.edits.len(); j++)
			{
				if (workspace_text_edit_after(file.edits.get(j), file.edits.get(i)))
				{
					lsp::WorkspaceTextEdit tmp = file.edits.get(i);
					file.edits.set(i, file.edits.get(j));
					file.edits.set(j, tmp);
				}
			}
		}

		card.history.break_coalescing();
		sz history_mark = self.begin_external_history_edit(card);
		for (sz e = 0; e < file.edits.len(); e++)
		{
			lsp::WorkspaceTextEdit text_edit = file.edits.get(e);
			usz start = lsp::offset_from_position(card.buffer, text_edit.start_line, text_edit.start_character);
			usz end = lsp::offset_from_position(card.buffer, text_edit.end_line, text_edit.end_character);
			end = math::max(end, start);
			card.cursor = card.history.replace(card.buffer, start, end - start, text_edit.new_text, now);
		}
		card.cursor = math::min(card.cursor, card.buffer.length());
		card.selection_anchor = card.cursor;
		card.history.break_coalescing();
		self.end_external_history_edit(card, history_mark);
		self.commit_card_edit(card);
		applied = true;
	}
	return applied;
}

fn bool Project.editor_undo(&self)
{
	FileCard* card = self.focused_editable_card();
	if (!card || !card.buffer || !card.history) return false;
	(void)self.vim_history_card_active(card);
	usz cursor = card.cursor;
	usz anchor = cursor;
	if (!self.vim_state.external_undo(card.buffer, card.history, &cursor, &anchor)) return false;
	card.cursor = cursor;
	card.selection_anchor = cursor;
	return true;
}

fn bool Project.editor_redo(&self)
{
	FileCard* card = self.focused_editable_card();
	if (!card || !card.buffer || !card.history) return false;
	(void)self.vim_history_card_active(card);
	usz cursor = card.cursor;
	usz anchor = cursor;
	if (!self.vim_state.external_redo(card.buffer, card.history, &cursor, &anchor)) return false;
	card.cursor = cursor;
	card.selection_anchor = cursor;
	return true;
}