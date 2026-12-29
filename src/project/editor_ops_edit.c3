module yun::project;

import raylib6::rl;
import yun::card;
import yun::completion;
import yun::editor;
import yun::language;
import yun::text;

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