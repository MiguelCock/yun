module yun::project;

import raylib6::rl;
import std::collections::list;
import std::collections::map;
import std::io::path;
import std::math;
import yun::card;
import yun::completion;
import yun::editor;
import yun::gitignore;
import yun::lsp;
import yun::markdown;
import yun::spatial;
import yun::text;
import yun::vim;

const int ROOT_FOLDER               = -1;
const double POLL_SECONDS           =  1.0;
const float CLUSTER_PADDING         =  24.0f;
const float CLUSTER_TITLE_HEIGHT    =  30.0f;
const float CLUSTER_COLLAPSED_WIDTH =  240.0f;
const float CLUSTER_COLLAPSED_BODY  =  140.0f;
const float CLUSTER_GAP             =  16.0f;
const float CARD_GAP                =  16.0f;
const int CLUSTER_COLUMNS           =  3;
const String[] IGNORED_NAMES        =  { ".git", ".gitmodules", ".yun", "build", "out", "node_modules" };
const float DRAW_CULL_MARGIN        =  64.0f;
const int STACK_CARDS               =  10;
const float STACK_GAP               =  6.0f;
const float STACK_DIAGONAL_X        =  22.0f;
const float STACK_FAN_X             =  40.0f;

enum CardLayout : int
{
	GRID,
	DECK,
	FAN,
}
const float CARD_MIN_DRAW_PX        = 3.0f;
const float CARD_LOD_MIN_PX         = 48.0f;
const float CARD_DETAIL_MIN_PX      = 180.0f;
const float CLUSTER_TEXT_MIN_ZOOM   = 0.45f;
const double DOUBLE_CLICK_SECONDS   = 0.35;
const float DOUBLE_CLICK_DIST       = 6.0f;
const usz OPEN_SCAN_BUDGET          = 64;
const usz OPEN_BUILD_BUDGET         = 4096;
const double JUMP_HIGHLIGHT_SECONDS = 1.0;
const int JUMP_HIGHLIGHT_ALPHA      = 80;

enum OpenPhase : int
{
	SCAN,
	SORT,
	BUILD_FOLDERS,
	BUILD_CARDS,
	LAYOUT,
	DONE,
	FAILED,
}

enum Dir : int
{
	LEFT,
	RIGHT,
	UP,
	DOWN,
}

struct NavItem
{
	bool folder;
	int index;
}

struct OpenJob
{
	Allocator allocator;
	Project* project;
	Path root;
	PathList entries;
	List{Path} pending;
	List{Path} submodules;
	gitignore::Gitignore ignore;
	OpenPhase phase;
	bool cancelled;
	bool skip_nested;
	usz scanned_dirs;
	usz build_cursor;
}

faultdef COPY_FAILED;
faultdef RESOLVE_FAILED;

struct FolderCluster
{
	Path path;
	Rect bounds;
	Rect body;
	bool collapsed;
	int parent;
	bool bounds_valid;
	int card_count;
}

struct Project
{
	Path root;
	List{FileCard} cards;
	List{FolderCluster} folders;
	HashMap{String, int} folder_index;
	Allocator allocator;
	int focused;
	int selected;
	int selected_cluster;
	int current_folder;
	bool grabbing;
	bool grab_accum_valid;
	bool grab_moved;
	RLVector2 grab_accum;
	bool focus_toggle_requested;
	int hover_card;
	bool drag_card;
	int drag_index;
	bool drag_cluster;
	int drag_cluster_index;
	bool drag_cluster_title;
	bool cluster_moved;
	RLVector2 drag_world;
	RLVector2 drag_origin_world;
	Rect drag_origin_rect;
	Rect drag_cluster_origin_bounds;
	double last_input_time;
	double last_poll;
	double poll_seconds;
	double jump_highlight_seconds;
	bool external_reload;
	bool sleep_editors;
	bool autosave_enabled;
	double autosave_interval;
	double last_autosave;
	int pending_reload;
	int pending_close;
	bool resizing;
	int resize_card;
	int resize_handle;
	RLVector2 resize_origin_world;
	Rect resize_origin_rect;
	bool selecting;
	double last_click_time;
	RLVector2 last_click_pos;
	String jump_path;
	usz jump_line;
	double jump_until;
	int awake_count;
	int asleep_count;
	int stat_visible_cards;
	int stat_hidden_cards;
	int stat_culled_cards;
	int cards_revision;
	int order_revision;
	bool skip_nested_repos;
	CardLayout card_layout;
	bool editing;
	int focus_card;
	int focus_saved_focused;
	Rect focus_saved_rect;
	RLCamera2D focus_saved_camera;
	RLCamera2D focus_saved_target;
	float focus_screen_w;
	float focus_screen_h;
	spatial::Grid grid;
	bool grid_dirty;
	bool content_bounds_valid;
	Rect content_bounds_cache;
	int hover_cluster;
	EditorMetrics card_metrics;
	vim::State vim_state;
}

fn void Project.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.cards.init(allocator);
	self.folders.init(allocator);
	self.folder_index.init(allocator);
	self.focused = -1;
	self.selected = -1;
	self.selected_cluster = -1;
	self.current_folder = ROOT_FOLDER;
	self.grabbing = false;
	self.grab_accum_valid = false;
	self.grab_moved = false;
	self.grab_accum = { 0.0f, 0.0f };
	self.focus_toggle_requested = false;
	self.drag_card = false;
	self.drag_cluster = false;
	self.drag_cluster_title = false;
	self.last_poll = 0.0;
	self.poll_seconds = POLL_SECONDS;
	self.jump_highlight_seconds = JUMP_HIGHLIGHT_SECONDS;
	self.external_reload = true;
	self.sleep_editors = true;
	self.autosave_enabled = false;
	self.autosave_interval = 30.0;
	self.last_autosave = 0.0;
	self.pending_reload = -1;
	self.pending_close = -1;
	self.resizing = false;
	self.selecting = false;
	self.last_click_time = -1000.0;
	self.last_click_pos = { 0.0f, 0.0f };
	self.jump_path = "";
	self.jump_line = 0;
	self.jump_until = 0.0;
	self.awake_count = 0;
	self.asleep_count = 0;
	self.stat_visible_cards = 0;
	self.stat_hidden_cards = 0;
	self.stat_culled_cards = 0;
	self.cards_revision = 0;
	self.order_revision = 0;
	self.skip_nested_repos = true;
	self.card_layout = CardLayout.DECK;
	self.editing = false;
	self.focus_card = -1;
	self.focus_saved_focused = -1;
	self.focus_screen_w = 0.0f;
	self.focus_screen_h = 0.0f;
	self.grid.init(allocator, spatial::CELL_SIZE);
	self.grid_dirty = true;
	self.content_bounds_valid = false;
	self.hover_card = -1;
	self.hover_cluster = -1;
	self.drag_index = -1;
	self.resize_card = -1;
	self.card_metrics = editor::default_metrics();
	self.vim_state.init(allocator);
	Path? cwd = path::cwd(allocator);
	if (catch err = cwd)
	{
		self.root = (Path)"";
		return;
	}
	Path cwd_path      = cwd;
	String trimmed_cwd = path_trim_trailing_separators((String)cwd_path);
	self.root = (Path)trimmed_cwd.copy(allocator);
	cwd_path.free(allocator);
}

fn void Project.destroy_card(&self, FileCard* card)
{
	editor::destroy_buffer(card, self.allocator);
	if (((String)card.path).len) ((String)card.path).free(self.allocator);
	if (card.name.len) card.name.free(self.allocator);
}

fn void Project.destroy_cards(&self)
{
	for (sz i = 0; i < self.cards.len(); i++)
	{
		self.destroy_card(&self.cards[i]);
	}
	self.cards.clear();
}

fn void Project.destroy_folders(&self)
{
	for (sz i = 0; i < self.folders.len(); i++)
	{
		if (((String)self.folders[i].path).len) ((String)self.folders[i].path).free(self.allocator);
	}
	self.folders.clear();
	self.folder_index.clear();
}

fn void Project.destroy(&self)
{
	self.vim_state.destroy();
	self.destroy_cards();
	self.destroy_folders();
	self.cards.free();
	self.folders.free();
	self.folder_index.free();
	self.grid.destroy();
	self.clear_jump();
	if (((String)self.root).len) ((String)self.root).free(self.allocator);
}

fn void Project.reset(&self)
{
	self.discard_ephemeral(-1);
	self.destroy_cards();
	self.destroy_folders();
	self.cards_revision++;
	self.order_revision = 0;
	self.focused = -1;
	self.selected = -1;
	self.selected_cluster = -1;
	self.current_folder = ROOT_FOLDER;
	self.focus_card = -1;
	self.focus_saved_focused = -1;
	self.grabbing = false;
	self.grab_accum_valid = false;
	self.grab_moved = false;
	self.grab_accum = { 0.0f, 0.0f };
	self.focus_toggle_requested = false;
	self.drag_card = false;
	self.drag_cluster = false;
	self.drag_cluster_title = false;
	self.cluster_moved = false;
	self.selecting = false;
	self.hover_card = -1;
	self.hover_cluster = -1;
	self.drag_index = -1;
	self.resize_card = -1;
	self.vim_state.reset();
	self.grid_dirty = true;
	self.content_bounds_valid = false;
	self.clear_jump();
}

fn float jump_fade(double now, double until, double duration)
{
	if (duration <= 0.0) return 0.0f;
	float t = (float)((until - now) / duration);
	if (t < 0.0f) t = 0.0f;
	if (t > 1.0f) t = 1.0f;
	return t;
}

fn void Project.mark_jump(&self, String path, usz line, double now)
{
	if (self.jump_path.len) self.jump_path.free(self.allocator);
	self.jump_path = path.copy(self.allocator);
	self.jump_line = line;
	self.jump_until = now + self.jump_highlight_seconds;
}

fn void Project.clear_jump(&self)
{
	if (self.jump_path.len) self.jump_path.free(self.allocator);
	self.jump_path = "";
	self.jump_line = 0;
	self.jump_until = 0.0;
}


fn bool Project.open(&self, String new_root)
{
	OpenJob* job = open_job_create(self.allocator, self, new_root);
	while (!job.step(OPEN_BUILD_BUDGET))
	{
	}
	bool ok = job.phase == OpenPhase.DONE;
	open_job_destroy(job);
	if (ok)
	{
		self.layout();
		for (sz i = 0; i < self.folders.len(); i++) self.folders[i].collapsed = true;
	}
	return ok;
}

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