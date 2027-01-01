module yun::project;

import raylib6::rl;
import std::math;
import yun::card;
import yun::editor;
import yun::input;
import yun::lsp;
import yun::markdown;
import yun::text;

fn bool Project.has_selection(&self)
{
	FileCard* card = self.focused_card();
	if (!card) return false;
	if (card.preview) return card.view != null && markdown::view_selection_has(card.view);
	if (!card.buffer) return false;
	return editor::has_selection(card.selection_anchor, card.cursor);
}

fn void Project.select_all(&self)
{
	FileCard* card = self.focused_card();
	if (!card) return;
	if (card.preview)
	{
		if (card.view) markdown::view_selection_select_all(card.view);
		return;
	}
	if (!card.buffer) return;
	card.selection_anchor = 0;
	card.cursor = card.buffer.length();
	usz line = card.buffer.line_of(card.cursor);
	card.preferred_column = editor::column_for_offset(card.buffer, line, card.cursor);
}

fn String Project.copy_text(&self, Allocator allocator)
{
	FileCard* card = self.focused_card();
	if (!card) return "";
	if (card.preview)
	{
		if (card.view && markdown::view_selection_has(card.view))
		{
			return markdown::view_selection_text(card.view, allocator);
		}
		return "";
	}
	if (!card.buffer) return "";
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
	input::clipboard_set(text);
}

fn String Project.read_clipboard(&self, Allocator allocator)
{
	String text = input::clipboard_get(allocator);
	if (text.len > 0) return text;
	if (input::clipboard_host_authoritative() || input::clipboard_mocked() || input::virtual_active()) return "";
	if (!rl::is_window_ready() && self.clipboard.len > 0) return self.clipboard.copy(allocator);
	return "";
}

fn bool Project.copy_selection(&self)
{
	bool copied = false;
	@pool()
	{
		FileCard* card = self.focused_card();
		if (card && card.preview && !(card.view && markdown::view_selection_has(card.view))) return false;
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
	FileCard* card = self.focused_editable_card();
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

fn void Project.set_editor_caret(&self, FileCard* card, usz offset, bool extend_selection)
{
	if (!card || !card.buffer) return;
	usz length = card.buffer.length();
	offset = math::min(offset, length);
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
	dt = math::clamp(dt, 0.0f, 0.05f);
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
	float margin_y = math::max(metrics.line_height * 2.0f, 1.0f);
	if (world[1] < text.y + margin_y)
	{
		float depth = math::clamp((text.y + margin_y - world[1]) / margin_y, 0.25f, 1.0f);
		card.scroll -= metrics.line_height * 14.0f * depth * dt;
	}
	else if (world[1] > text.y + text.height - margin_y)
	{
		float depth = math::clamp((world[1] - (text.y + text.height - margin_y)) / margin_y, 0.25f, 1.0f);
		card.scroll += metrics.line_height * 14.0f * depth * dt;
	}
	card.scroll = math::clamp(card.scroll, 0.0f, max_y);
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
	float max_x    = math::max((float)probe_cols * metrics.char_width + metrics.char_width - text.width, 0.0f);
	float margin_x = math::max(metrics.char_width * 4.0f, 1.0f);
	if (world[0] < text.x + margin_x)
	{
		float depth = math::clamp((text.x + margin_x - world[0]) / margin_x, 0.25f, 1.0f);
		card.scroll_x -= metrics.char_width * 40.0f * depth * dt;
	}
	else if (world[0] > text.x + text.width - margin_x)
	{
		float depth = math::clamp((world[0] - (text.x + text.width - margin_x)) / margin_x, 0.25f, 1.0f);
		card.scroll_x += metrics.char_width * 40.0f * depth * dt;
	}
	card.scroll_x = math::clamp(card.scroll_x, 0.0f, max_x);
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