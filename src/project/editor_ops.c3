module yun::project;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::card;
import yun::commands;
import yun::completion;
import yun::editor;
import yun::language;
import yun::lsp;
import yun::markdown;
import yun::text;
import yun::vim;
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

fn bool Project.has_selection(&self)
{
	FileCard* card = self.focused_card();
	if (!card || !card.buffer) return false;
	return editor::has_selection(card.selection_anchor, card.cursor);
}

fn void Project.select_all(&self)
{
	FileCard* card = self.focused_card();
	if (!card || !card.buffer) return;
	card.selection_anchor = 0;
	card.cursor = card.buffer.length();
	usz line = card.buffer.line_of(card.cursor);
	card.preferred_column = editor::column_for_offset(card.buffer, line, card.cursor);
}

fn String Project.copy_text(&self, Allocator allocator)
{
	FileCard* card = self.focused_card();
	if (!card || !card.buffer) return "";
	usz start = 0;
	usz end   = 0;
	editor::selection_range(card.selection_anchor, card.cursor, &start, &end);
	if (start == end)
	{
		if (card.buffer.length() == 0) return "";
		editor::line_copy_range(card.buffer, card.cursor, &start, &end);
	}
	if (start >= end) return "";
	return card.buffer.slice(start, end - start, allocator);
}

fn void Project.set_clipboard(&self, String text)
{
	if (self.clipboard.len > 0) self.clipboard.free(self.allocator);
	self.clipboard = text.copy(self.allocator);
	if (rl::is_window_ready())
	{
		@pool()
		{
			rl::set_clipboard_text(text.zstr_tcopy());
		};
	}
}

fn String Project.read_clipboard(&self, Allocator allocator)
{
	if (rl::is_window_ready())
	{
		ZString clip = rl::get_clipboard_text();
		if (clip)
		{
			String view = clip.str_view();
			if (view.len > 0) return view.copy(allocator);
		}
	}
	if (self.clipboard.len > 0) return self.clipboard.copy(allocator);
	return "";
}

fn bool Project.copy_selection(&self)
{
	bool copied = false;
	@pool()
	{
		String text = self.copy_text(tmem);
		if (text.len > 0)
		{
			self.set_clipboard(text);
			copied = true;
		}
	};
	return copied;
}

fn bool Project.cut_selection(&self, double now)
{
	FileCard* card = self.focused_editable_card();
	if (!card || !card.buffer || !card.history) return false;
	usz start = 0;
	usz end   = 0;
	editor::selection_range(card.selection_anchor, card.cursor, &start, &end);
	bool line_cut = start == end;
	if (line_cut)
	{
		if (card.buffer.length() == 0) return false;
		editor::line_delete_range(card.buffer, card.buffer.line_of(card.cursor), &start, &end);
	}
	if (start >= end) return false;
	usz copy_start = start;
	usz copy_end   = end;
	if (line_cut) editor::line_copy_range(card.buffer, card.cursor, &copy_start, &copy_end);
	if (copy_end > copy_start)
	{
		@pool()
		{
			String text = card.buffer.slice(copy_start, copy_end - copy_start, tmem);
			if (text.len > 0) self.set_clipboard(text);
		};
	}
	card.history.break_coalescing();
	sz history_mark = self.begin_external_history_edit(card);
	card.cursor = card.history.replace(card.buffer, start, end - start, "", now);
	card.history.break_coalescing();
	card.selection_anchor = card.cursor;
	self.end_external_history_edit(card, history_mark);
	return true;
}

fn bool Project.paste_text(&self, String text, double now)
{
	FileCard* card = self.focused_card();
	if (!card || !card.buffer || !card.history || text.len == 0) return false;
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
	card.selection_anchor = card.cursor;
	self.end_external_history_edit(card, history_mark);
	normalized.free(self.allocator);
	return true;
}

fn bool Project.paste_clipboard(&self, double now)
{
	String text = self.read_clipboard(self.allocator);
	if (text.len == 0) return false;
	bool pasted = self.paste_text(text, now);
	if (text.len > 0) text.free(self.allocator);
	return pasted;
}

fn bool Project.editor_insert_inline_text(&self, String text, EditorMetrics metrics, double now)
{
	FileCard* card = self.focused_editable_card();
	if (!card || !card.buffer || !card.history) return false;
	if (card.cursor > card.buffer.length()) card.cursor = card.buffer.length();
	if (card.selection_anchor > card.buffer.length()) card.selection_anchor = card.buffer.length();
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
	if (card.cursor > card.buffer.length()) card.cursor = card.buffer.length();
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
	if (!card.open) return null;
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
	if (card.cursor > card.buffer.length()) card.cursor = card.buffer.length();
	if (card.selection_anchor > card.buffer.length()) card.selection_anchor = card.buffer.length();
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
		if (end < start) end = start;
		card.cursor = card.history.replace(card.buffer, start, end - start, edit.new_text, now);
	}
	if (card.cursor > card.buffer.length()) card.cursor = card.buffer.length();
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
		if (self.find_card(file.path) < 0) return false;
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
			if (end < start) end = start;
			card.cursor = card.history.replace(card.buffer, start, end - start, text_edit.new_text, now);
		}
		if (card.cursor > card.buffer.length()) card.cursor = card.buffer.length();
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

fn bool Project.editor_newline(&self)
{
	FileCard* card = self.focused_editable_card();
	if (!card) return false;
	sz history_mark = self.begin_external_history_edit(card);
	bool changed = editor::newline_edit(
		card.buffer,
		card.history,
		&card.cursor,
		&card.selection_anchor,
		editor::settings(),
		self.allocator,
		rl::get_time()
	);
	self.end_external_history_edit(card, history_mark);
	return changed;
}

fn bool Project.editor_indent(&self)
{
	FileCard* card = self.focused_editable_card();
	if (!card) return false;
	editor::EditorSettings es = editor::settings();
	sz history_mark           = self.begin_external_history_edit(card);
	bool changed = editor::indent_edit(
		card.buffer,
		card.history,
		&card.cursor,
		&card.selection_anchor,
		es.indent_spaces,
		es.indent_width,
		self.allocator,
		rl::get_time()
	);
	self.end_external_history_edit(card, history_mark);
	return changed;
}

fn bool Project.editor_outdent(&self)
{
	FileCard* card = self.focused_editable_card();
	if (!card) return false;
	editor::EditorSettings es = editor::settings();
	sz history_mark           = self.begin_external_history_edit(card);
	bool changed = editor::outdent_edit(
		card.buffer,
		card.history,
		&card.cursor,
		&card.selection_anchor,
		es.indent_spaces,
		es.indent_width,
		self.allocator,
		rl::get_time()
	);
	self.end_external_history_edit(card, history_mark);
	return changed;
}

fn bool Project.editor_delete_word(&self, bool back)
{
	FileCard* card = self.focused_editable_card();
	if (!card) return false;
	PieceTable* table = card.buffer;
	History* history  = card.history;
	double now        = rl::get_time();
	usz start         = 0;
	usz end           = 0;
	editor::selection_range(card.selection_anchor, card.cursor, &start, &end);
	if (start == end)
	{
		usz length = 0;
		editor::word_delete_range(table, card.cursor, back, &start, &length);
		end = start + length;
	}
	if (start == end) return false;
	history.break_coalescing();
	sz history_mark = self.begin_external_history_edit(card);
	card.cursor = history.replace(table, start, end - start, "", now);
	history.break_coalescing();
	card.selection_anchor = card.cursor;
	self.end_external_history_edit(card, history_mark);
	return true;
}

fn bool Project.editor_delete(&self, bool back)
{
	FileCard* card = self.focused_editable_card();
	if (!card) return false;
	sz history_mark = self.begin_external_history_edit(card);
	bool changed = editor::delete_edit(
		card.buffer,
		card.history,
		&card.cursor,
		&card.selection_anchor,
		back,
		editor::settings().auto_closing_pairs,
		rl::get_time()
	);
	self.end_external_history_edit(card, history_mark);
	return changed;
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
				if (rows < 1) rows = 1;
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
				if (rows < 1) rows = 1;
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

fn bool Project.completion_accept_cmd(&self, EditorMetrics metrics)
{
	FileCard* card = self.focused_editable_card();
	if (!card) return false;
	sz history_mark = self.begin_external_history_edit(card);
	usz new_cursor  = completion::completion_accept(card.buffer, card.history, card.cursor, rl::get_time());
	self.end_external_history_edit(card, history_mark);
	bool changed = new_cursor != card.cursor;
	if (changed)
	{
		card.cursor = new_cursor;
		card.selection_anchor = new_cursor;
		self.finish_edit(metrics);
	}
	else
	{
		self.reveal_focused(metrics);
	}
	return changed;
}
fn bool Project.editor_type_text(&self, String text, EditorMetrics metrics)
{
	FileCard* card = self.focused_editable_card();
	if (!card || !card.history || !card.buffer) return false;
	sz history_mark = self.begin_soft_history_edit(card);
	editor::TypeResult result = editor::type_text(
		card.buffer,
		card.history,
		&card.cursor,
		&card.selection_anchor,
		text,
		editor::settings(),
		self.allocator,
		rl::get_time()
	);
	self.end_soft_history_edit(card, history_mark);
	if (result.changed)
	{
		self.finish_edit(metrics);
		return true;
	}
	if (result.handled)
	{
		self.last_input_time = rl::get_time();
		self.reveal_focused(metrics);
	}
	return false;
}

fn bool Project.editor_move_line(&self, bool up)
{
	FileCard* card = self.focused_editable_card();
	if (!card || !card.history || !card.buffer) return false;
	double now      = rl::get_time();
	sz history_mark = self.begin_external_history_edit(card);
	bool changed;
	if (up)
	{
		changed = editor::move_lines_up(
			card.buffer,
			card.history,
			&card.cursor,
			&card.selection_anchor,
			self.allocator,
			now
		);
	}
	else
	{
		changed = editor::move_lines_down(
			card.buffer,
			card.history,
			&card.cursor,
			&card.selection_anchor,
			self.allocator,
			now
		);
	}
	self.end_external_history_edit(card, history_mark);
	return changed;
}

fn bool Project.editor_duplicate_line(&self)
{
	FileCard* card = self.focused_editable_card();
	if (!card || !card.history || !card.buffer) return false;
	sz history_mark = self.begin_external_history_edit(card);
	bool changed = editor::duplicate_lines(
		card.buffer,
		card.history,
		&card.cursor,
		&card.selection_anchor,
		self.allocator,
		rl::get_time()
	);
	self.end_external_history_edit(card, history_mark);
	return changed;
}

fn bool Project.editor_delete_line(&self)
{
	FileCard* card = self.focused_editable_card();
	if (!card || !card.history || !card.buffer) return false;
	sz history_mark = self.begin_external_history_edit(card);
	bool changed = editor::delete_lines(
		card.buffer,
		card.history,
		&card.cursor,
		&card.selection_anchor,
		rl::get_time()
	);
	self.end_external_history_edit(card, history_mark);
	return changed;
}

fn bool Project.editor_toggle_comment(&self)
{
	FileCard* card = self.focused_editable_card();
	if (!card || !card.history || !card.buffer) return false;
	language::Language lang = language::language_for_path((String)card.path);
	sz history_mark         = self.begin_external_history_edit(card);
	bool changed = editor::toggle_line_comment(
		card.buffer,
		card.history,
		&card.cursor,
		&card.selection_anchor,
		lang,
		self.allocator,
		rl::get_time()
	);
	self.end_external_history_edit(card, history_mark);
	return changed;
}

fn bool Project.editor_toggle_block_comment(&self)
{
	FileCard* card = self.focused_editable_card();
	if (!card || !card.history || !card.buffer) return false;
	language::Language lang = language::language_for_path((String)card.path);
	sz history_mark         = self.begin_external_history_edit(card);
	bool changed = editor::toggle_block_comment(
		card.buffer,
		card.history,
		&card.cursor,
		&card.selection_anchor,
		lang,
		self.allocator,
		rl::get_time()
	);
	self.end_external_history_edit(card, history_mark);
	return changed;
}

fn bool Project.editor_join_lines(&self)
{
	FileCard* card = self.focused_editable_card();
	if (!card || !card.history || !card.buffer) return false;
	sz history_mark = self.begin_external_history_edit(card);
	bool changed = editor::join_lines(
		card.buffer,
		card.history,
		&card.cursor,
		&card.selection_anchor,
		self.allocator,
		rl::get_time()
	);
	self.end_external_history_edit(card, history_mark);
	return changed;
}

fn void Project.set_editor_caret(&self, FileCard* card, usz offset, bool extend_selection)
{
	if (!card || !card.buffer) return;
	usz length = card.buffer.length();
	if (offset > length) offset = length;
	card.cursor = offset;
	if (!extend_selection) card.selection_anchor = offset;
	usz line = card.buffer.line_of(card.cursor);
	card.preferred_column = editor::column_for_offset(card.buffer, line, card.cursor);
	if (card.history) card.history.break_coalescing();
	self.last_input_time = rl::get_time();
}

fn void Project.select_editor_word(&self, FileCard* card, usz offset)
{
	if (!card || !card.buffer) return;
	usz start = 0;
	usz end   = 0;
	editor::word_range(card.buffer, offset, &start, &end);
	card.selection_anchor = start;
	card.cursor = end;
	usz line = card.buffer.line_of(card.cursor);
	card.preferred_column = editor::column_for_offset(card.buffer, line, card.cursor);
	if (card.history) card.history.break_coalescing();
	self.last_input_time = rl::get_time();
}

fn void Project.select_editor_line(&self, FileCard* card, usz offset)
{
	if (!card || !card.buffer) return;
	usz start = 0;
	usz end   = 0;
	editor::select_line_range(card.buffer, offset, &start, &end);
	card.selection_anchor = start;
	card.cursor = end;
	usz line = card.buffer.line_of(card.cursor);
	card.preferred_column = editor::column_for_offset(card.buffer, line, card.cursor);
	if (card.history) card.history.break_coalescing();
	self.last_input_time = rl::get_time();
}

fn void Project.drag_editor_selection(&self, FileCard* card, EditorMetrics metrics, RLVector2 world, float dt)
{
	if (!card || !card.buffer || metrics.line_height <= 0.0f || metrics.char_width <= 0.0f) return;
	if (dt < 0.0f) dt = 0.0f;
	if (dt > 0.05f) dt = 0.05f;
	PieceTable* table = card.buffer;
	editor::fold_sync_card(card, self.allocator);
	lsp::InlayHint[] hints = lsp::lsp_inlay_hints_for((String)card.path);
	Rect text = editor::text_rect(
		card.rect,
		metrics,
		table.line_count(),
		self.editor_bottom_reserve(self.focused, metrics, self.editing)
	);
	float max_y    = editor::max_scroll(table.line_count(), metrics, text.height, card.folds);
	float margin_y = metrics.line_height * 2.0f;
	if (margin_y < 1.0f) margin_y = 1.0f;
	if (world[1] < text.y + margin_y)
	{
		float depth = (text.y + margin_y - world[1]) / margin_y;
		if (depth > 1.0f) depth = 1.0f;
		if (depth < 0.25f) depth = 0.25f;
		card.scroll -= metrics.line_height * 14.0f * depth * dt;
	}
	else if (world[1] > text.y + text.height - margin_y)
	{
		float depth = (world[1] - (text.y + text.height - margin_y)) / margin_y;
		if (depth > 1.0f) depth = 1.0f;
		if (depth < 0.25f) depth = 0.25f;
		card.scroll += metrics.line_height * 14.0f * depth * dt;
	}
	if (card.scroll < 0.0f) card.scroll = 0.0f;
	if (card.scroll > max_y) card.scroll = max_y;
	RLVector2 local = { world[0] - text.x + metrics.padding_x, world[1] - text.y + metrics.padding_y };
	usz probe = editor::offset_for_point(
		table,
		local[0],
		local[1],
		card.scroll,
		card.scroll_x,
		metrics,
		hints,
		card.folds
	);
	usz probe_line = table.line_of(probe);
	usz probe_end  = table.line_start(probe_line) + editor::line_length_bytes(table, probe_line);
	usz probe_cols = editor::column_for_offset(table, probe_line, probe_end);
	float max_x    = (float)probe_cols * metrics.char_width + metrics.char_width - text.width;
	if (max_x < 0.0f) max_x = 0.0f;
	float margin_x = metrics.char_width * 4.0f;
	if (margin_x < 1.0f) margin_x = 1.0f;
	if (world[0] < text.x + margin_x)
	{
		float depth = (text.x + margin_x - world[0]) / margin_x;
		if (depth > 1.0f) depth = 1.0f;
		if (depth < 0.25f) depth = 0.25f;
		card.scroll_x -= metrics.char_width * 40.0f * depth * dt;
	}
	else if (world[0] > text.x + text.width - margin_x)
	{
		float depth = (world[0] - (text.x + text.width - margin_x)) / margin_x;
		if (depth > 1.0f) depth = 1.0f;
		if (depth < 0.25f) depth = 0.25f;
		card.scroll_x += metrics.char_width * 40.0f * depth * dt;
	}
	if (card.scroll_x < 0.0f) card.scroll_x = 0.0f;
	if (card.scroll_x > max_x) card.scroll_x = max_x;
	usz offset = editor::offset_for_point(
		table,
		local[0],
		local[1],
		card.scroll,
		card.scroll_x,
		metrics,
		hints,
		card.folds
	);
	card.cursor = offset;
	usz line = table.line_of(card.cursor);
	card.preferred_column = editor::column_for_offset(table, line, card.cursor);
}

struct EditorCommandResult
{
	bool handled;
	bool changed;
	bool copied;
}

fn EditorCommandResult Project.apply_editor_command(&self, commands::CommandId id, EditorMetrics metrics)
{
	EditorCommandResult result = { .handled = true };
	double now                 = rl::get_time();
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