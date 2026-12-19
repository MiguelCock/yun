module yun::project;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::card;
import yun::completion;
import yun::editor;
import yun::lsp;
import yun::markdown;
import yun::text;

fn void Project.reveal_focused(&self, EditorMetrics metrics)
{
	FileCard* card = self.focused_card();
	if (!card || !card.buffer) return;
	Rect text = editor::text_rect(card.rect, metrics, card.buffer.line_count());
	card.scroll = editor::scroll_to_reveal(card.buffer, metrics, text.height, card.cursor, card.scroll);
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

fn bool Project.copy_selection(&self)
{
	FileCard* card = self.focused_card();
	if (!card || !card.buffer) return false;
	usz start = 0;
	usz end   = 0;
	editor::selection_range(card.selection_anchor, card.cursor, &start, &end);
	if (start >= end) return false;
	@pool()
	{
		String text = card.buffer.slice(start, end - start, tmem);
		rl::set_clipboard_text(text.zstr_tcopy());
	};
	return true;
}

fn bool Project.cut_selection(&self, double now)
{
	FileCard* card = self.focused_card();
	if (!card || !card.buffer || !card.history) return false;
	usz start = 0;
	usz end   = 0;
	editor::selection_range(card.selection_anchor, card.cursor, &start, &end);
	if (start >= end) return false;
	if (!self.copy_selection()) return false;
	card.cursor = card.history.replace(card.buffer, start, end - start, "", now);
	card.selection_anchor = card.cursor;
	return true;
}

fn bool Project.paste_clipboard(&self, double now)
{
	FileCard* card = self.focused_card();
	if (!card || !card.buffer || !card.history) return false;
	ZString clip = rl::get_clipboard_text();
	if (!clip) return false;
	String text = clip.str_view();
	if (text.len == 0) return false;
	usz start = 0;
	usz end   = 0;
	editor::selection_range(card.selection_anchor, card.cursor, &start, &end);
	card.cursor = card.history.replace(card.buffer, start, end - start, text, now);
	card.selection_anchor = card.cursor;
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

fn void Project.finish_edit(&self, EditorMetrics metrics)
{
	FileCard* card = self.focused_editable_card();
	if (!card) return;
	if (card.cursor > card.buffer.length()) card.cursor = card.buffer.length();
	if (card.selection_anchor > card.buffer.length()) card.selection_anchor = card.buffer.length();
	card.dirty = true;
	if (card.highlight) card.highlight.mark_dirty();
	if (card.view) markdown::view_mark_dirty(card.view);
	lsp::lsp_did_change((String)card.path, card.buffer);
	self.last_input_time = rl::get_time();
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
	card.dirty = true;
	if (card.highlight) card.highlight.mark_dirty();
	if (card.view) markdown::view_mark_dirty(card.view);
	lsp::lsp_did_change((String)card.path, card.buffer);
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
		card.dirty = true;
		if (card.highlight) card.highlight.mark_dirty();
		if (card.view) markdown::view_mark_dirty(card.view);
		lsp::lsp_did_change((String)card.path, card.buffer);
		applied = true;
	}
	return applied;
}

fn bool Project.editor_undo(&self)
{
	FileCard* card = self.focused_editable_card();
	if (!card) return false;
	usz cursor = card.cursor;
	if (!card.history.undo(card.buffer, &cursor)) return false;
	card.cursor = cursor;
	card.selection_anchor = cursor;
	return true;
}

fn bool Project.editor_redo(&self)
{
	FileCard* card = self.focused_editable_card();
	if (!card) return false;
	usz cursor = card.cursor;
	if (!card.history.redo(card.buffer, &cursor)) return false;
	card.cursor = cursor;
	card.selection_anchor = cursor;
	return true;
}

fn bool Project.editor_newline(&self)
{
	FileCard* card = self.focused_editable_card();
	if (!card) return false;
	editor::EditorSettings es = editor::settings();
	usz start                 = 0;
	usz end                   = 0;
	editor::selection_range(card.selection_anchor, card.cursor, &start, &end);
	card.history.break_coalescing();
	String text = editor::newline_text(
		card.buffer,
		start,
		es.auto_indent,
		es.indent_spaces,
		es.indent_width,
		self.allocator
	);
	card.cursor = card.history.replace(card.buffer, start, end - start, text, rl::get_time());
	text.free(self.allocator);
	card.selection_anchor = card.cursor;
	return true;
}

fn bool Project.editor_indent(&self)
{
	FileCard* card = self.focused_editable_card();
	if (!card) return false;
	editor::EditorSettings es = editor::settings();
	usz start                 = 0;
	usz end                   = 0;
	editor::selection_range(card.selection_anchor, card.cursor, &start, &end);
	card.history.break_coalescing();
	String unit = editor::indent_unit(self.allocator, es.indent_spaces, es.indent_width);
	card.cursor = card.history.replace(card.buffer, start, end - start, unit, rl::get_time());
	unit.free(self.allocator);
	card.selection_anchor = card.cursor;
	return true;
}

fn bool Project.editor_outdent(&self)
{
	FileCard* card = self.focused_editable_card();
	if (!card) return false;
	editor::EditorSettings es = editor::settings();
	usz start                 = card.buffer.line_start(card.buffer.line_of(card.cursor));
	usz count                 = editor::outdent_count(card.buffer, card.cursor, es.indent_spaces, es.indent_width);
	if (count == 0) return false;
	card.history.break_coalescing();
	card.cursor = card.history.replace(card.buffer, start, count, "", rl::get_time());
	card.selection_anchor = card.cursor;
	return true;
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
	card.cursor = history.replace(table, start, end - start, "", now);
	card.selection_anchor = card.cursor;
	return true;
}

fn bool Project.editor_delete(&self, bool back)
{
	FileCard* card = self.focused_editable_card();
	if (!card) return false;
	PieceTable* table = card.buffer;
	History* history  = card.history;
	double now        = rl::get_time();
	usz start         = 0;
	usz end           = 0;
	editor::selection_range(card.selection_anchor, card.cursor, &start, &end);
	if (start < end)
	{
		card.cursor = history.replace(table, start, end - start, "", now);
	}
	else if (back)
	{
		card.cursor = history.backspace(table, card.cursor, now);
	}
	else
	{
		card.cursor = history.delete_forward(table, card.cursor, now);
	}
	card.selection_anchor = card.cursor;
	return true;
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
	bool shift        = select;
	bool vertical     = false;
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
			card.cursor = editor::cursor_home(table, card.cursor);
			break;
		case EditorMove.LINE_END:
			card.cursor = editor::cursor_end(table, card.cursor);
			break;
		case EditorMove.UP:
			card.cursor = editor::cursor_up(table, card.cursor, card.preferred_column, &card.preferred_column);
			vertical = true;
			break;
		case EditorMove.DOWN:
			card.cursor = editor::cursor_down(table, card.cursor, card.preferred_column, &card.preferred_column);
			vertical = true;
			break;
		case EditorMove.PAGE_UP:
			{
				Rect page_text = editor::text_rect(card.rect, metrics, table.line_count());
				sz rows        = (sz)(page_text.height / metrics.line_height);
				if (rows < 1) rows = 1;
				card.cursor = editor::cursor_page(
					table,
					card.cursor,
					-rows,
					card.preferred_column,
					&card.preferred_column
				);
				vertical = true;
				break;
			}
		case EditorMove.PAGE_DOWN:
			{
				Rect page_text = editor::text_rect(card.rect, metrics, table.line_count());
				sz rows        = (sz)(page_text.height / metrics.line_height);
				if (rows < 1) rows = 1;
				card.cursor = editor::cursor_page(
					table,
					card.cursor,
					rows,
					card.preferred_column,
					&card.preferred_column
				);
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
}

fn bool Project.completion_accept_cmd(&self, EditorMetrics metrics)
{
	FileCard* card = self.focused_editable_card();
	if (!card) return false;
	usz new_cursor = completion::completion_accept(card.buffer, card.history, card.cursor, rl::get_time());
	bool changed   = new_cursor != card.cursor;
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