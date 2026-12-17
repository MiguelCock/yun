module yun::editor;

import libc;
import std::core::mem::alloc;
import std::io::os;
import yun::card;
import yun::highlight;
import yun::lsp;
import yun::markdown;
import yun::text;

fn usz line_length_bytes(PieceTable* table, usz line)
{
	usz start = table.line_start(line);
	usz end   = line + 1 < table.line_count() ? table.line_start(line + 1) : table.length();
	usz len   = end - start;
	if (len > 0 && table.char_at(end - 1) == '\n') len--;
	return len;
}

fn String line_text(PieceTable* table, usz line, Allocator allocator)
{
	return table.slice(table.line_start(line), line_length_bytes(table, line), allocator);
}

fn void ensure_buffer(FileCard* card, Allocator allocator)
{
	card.buffer_unloaded = false;
	bool created = false;
	if (!card.buffer)
	{
		PieceTable* buffer = alloc::new(allocator, PieceTable);
		(void)buffer.init_from_file(allocator, (String)card.path);
		card.buffer = buffer;
		created = true;
	}
	if (!card.history)
	{
		History* history = alloc::new(allocator, History);
		history.init(allocator);
		history.budget = g_editor_settings.history_budget;
		card.history = history;
	}
	if (!card.highlight && card.buffer)
	{
		card.highlight = highlight::create(allocator, card.buffer, (String)card.path);
	}
	if (!card.view && card.buffer && markdown::is_markdown_path((String)card.path))
	{
		card.view = markdown::view_create(allocator);
	}
	if (created && card.buffer) lsp::lsp_did_open((String)card.path, card.buffer);
	stamp_file(card);
}

fn void restore_buffer(FileCard* card, String text, Allocator allocator)
{
	destroy_buffer(card, allocator);
	PieceTable* buffer = alloc::new(allocator, PieceTable);
	buffer.init_from_buffer(allocator, text);
	card.buffer = buffer;

	History* history = alloc::new(allocator, History);
	history.init(allocator);
	history.budget = g_editor_settings.history_budget;
	card.history = history;

	card.highlight = highlight::create(allocator, card.buffer, (String)card.path);
	if (markdown::is_markdown_path((String)card.path)) card.view = markdown::view_create(allocator);
	lsp::lsp_did_open((String)card.path, card.buffer);
	stamp_file(card);
	card.dirty = true;
	card.cursor = 0;
	card.selection_anchor = 0;
	card.preferred_column = 0;
	card.scroll = 0.0f;
	card.scroll_x = 0.0f;
}

fn void stamp_file(FileCard* card)
{
	Time_t? mtime = os::native_get_modified_time((String)card.path);
	long? size    = os::native_file_size((String)card.path);
	if (catch err = mtime)
	{
		card.missing = true;
		return;
	}
	if (catch err = size)
	{
		card.missing = true;
		return;
	}
	card.mtime = (long)mtime;
	card.size = size;
	card.missing = false;
}

fn bool file_changed(FileCard* card)
{
	Time_t? mtime = os::native_get_modified_time((String)card.path);
	long? size    = os::native_file_size((String)card.path);
	if (catch err = mtime) return true;
	if (catch err = size) return true;
	return (long)mtime != card.mtime || size != card.size;
}

fn void destroy_buffer(FileCard* card, Allocator allocator)
{
	lsp::lsp_did_close((String)card.path);
	if (card.buffer)
	{
		card.buffer.destroy();
		alloc::free(allocator, card.buffer);
		card.buffer = null;
	}

	if (card.history)
	{
		card.history.free();
		alloc::free(allocator, card.history);
		card.history = null;
	}

	if (card.highlight)
	{
		highlight::destroy(card.highlight, allocator);
		card.highlight = null;
	}

	if (card.view)
	{
		markdown::view_destroy(card.view, allocator);
		card.view = null;
	}

	card.cursor = 0;
	card.selection_anchor = 0;
	card.preferred_column = 0;
	card.scroll = 0.0f;
	card.scroll_x = 0.0f;
	card.dirty = false;
	card.buffer_unloaded = false;
}

fn bool unload_buffer(FileCard* card, Allocator allocator)
{
	if (!card.buffer) return false;
	if (card.dirty) return false;
	destroy_buffer(card, allocator);
	return true;
}

fn void discard_buffer(FileCard* card, Allocator allocator)
{
	destroy_buffer(card, allocator);
}

fn bool save_buffer(FileCard* card, Allocator allocator)
{
	if (!card.buffer) return false;
	if (!card.buffer.save_to_file((String)card.path, allocator)) return false;
	card.dirty = false;
	stamp_file(card);
	return true;
}

fn bool reload_buffer(FileCard* card, Allocator allocator)
{
	if (!card.buffer) return false;
	PieceTable loaded;
	if (!loaded.init_from_file(allocator, (String)card.path))
	{
		loaded.destroy();
		return false;
	}
	card.buffer.destroy();
	*card.buffer = loaded;
	if (card.history) card.history.reset();
	if (card.highlight) card.highlight.mark_dirty();
	if (card.view) markdown::view_mark_dirty(card.view);
	lsp::lsp_did_change((String)card.path, card.buffer);
	card.cursor = 0;
	card.selection_anchor = 0;
	card.preferred_column = 0;
	card.scroll = 0.0f;
	card.scroll_x = 0.0f;
	card.dirty = false;
	stamp_file(card);
	return true;
}