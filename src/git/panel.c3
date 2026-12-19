module yun::git;

import std::collections::list;
import std::math;
import yun::canvas;
import yun::ui;
const float PANEL_WIDTH   = 286.0f;
const float HEADER_H      = 30.0f;
const float BRANCH_H      = 24.0f;
const float REMOTE_H      = 26.0f;
const float SECTION_H     = 21.0f;
const float ROW_H         = 23.0f;
const float COMMIT_H      = 112.0f;
const float PAD           = 8.0f;
const int COMMIT_MAX      = 2048;
const int BRANCH_NAME_MAX = 128;
const int SCROLL_LINES    = 3;

enum PanelRowKind : int
{
	CONFLICT_HEADER,
	STAGED_HEADER,
	CHANGES_HEADER,
	UNTRACKED_HEADER,
	FILE_CONFLICT,
	FILE_STAGED,
	FILE_UNSTAGED,
	FILE_UNTRACKED,
}

struct PanelRow
{
	PanelRowKind kind;
	int entry;
}

struct Panel
{
	Allocator allocator;
	bool visible;
	bool focused;
	float bottom_inset;
	List{PanelRow} rows;
	ulong rows_revision;
	int selected;
	int scroll;
	int conflicts;
	int staged;
	int changes;
	int untracked;
	char[COMMIT_MAX] message;
	int message_len;
	int message_cursor;
	int commit_scroll;
	bool commit_focus;
	ulong action_seen;
	bool confirm_open;
	int confirm_row;
	bool error_open;
	bool branch_open;
	bool branch_create;
	bool editors_dirty;
	String branch_warning;
	int branch_selected;
	int branch_scroll;
	char[BRANCH_NAME_MAX] branch_input;
	int branch_input_len;
	String pending_open;
	bool open_pending;
	String pending_resolve_rel;
	String pending_resolve_abs;
	bool resolve_pending;
	bool history_pending;
	String pending_history_path;
	bool leave_requested;
	bool focus_requested;
}

fn void Panel.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.visible = false;
	self.focused = false;
	self.bottom_inset = 0.0f;
	self.rows.init(allocator);
	self.rows_revision = 0;
	self.selected = -1;
	self.scroll = 0;
	self.conflicts = 0;
	self.staged = 0;
	self.changes = 0;
	self.untracked = 0;
	self.message[0] = 0;
	self.message_len = 0;
	self.message_cursor = 0;
	self.commit_scroll = 0;
	self.commit_focus = false;
	self.action_seen = 0;
	self.confirm_open = false;
	self.confirm_row = -1;
	self.error_open = false;
	self.branch_open = false;
	self.branch_create = false;
	self.editors_dirty = false;
	self.branch_warning = "";
	self.branch_selected = -1;
	self.branch_scroll = 0;
	self.branch_input[0] = 0;
	self.branch_input_len = 0;
	self.pending_open = "";
	self.open_pending = false;
	self.pending_resolve_rel = "";
	self.pending_resolve_abs = "";
	self.resolve_pending = false;
	self.history_pending = false;
	self.pending_history_path = "";
	self.leave_requested = false;
	self.focus_requested = false;
}

fn void Panel.destroy(&self)
{
	self.rows.free();
	if (self.pending_open.len > 0) self.pending_open.free(self.allocator);
	if (self.pending_resolve_rel.len > 0) self.pending_resolve_rel.free(self.allocator);
	if (self.pending_resolve_abs.len > 0) self.pending_resolve_abs.free(self.allocator);
	if (self.pending_history_path.len > 0) self.pending_history_path.free(self.allocator);
	if (self.branch_warning.len > 0) self.branch_warning.free(self.allocator);
}

fn void Panel.open(&self)
{
	self.visible = true;
	self.focus_requested = true;
	self.leave_requested = false;
}

fn void Panel.close(&self)
{
	self.visible = false;
	self.focused = false;
	self.bottom_inset = 0.0f;
	self.confirm_open = false;
	self.branch_open = false;
	self.branch_create = false;
}

fn bool row_is_file(PanelRowKind kind)
{
	return kind == PanelRowKind.FILE_CONFLICT || kind == PanelRowKind.FILE_STAGED || kind == PanelRowKind.FILE_UNSTAGED
		|| kind == PanelRowKind.FILE_UNTRACKED;
}

fn void Panel.add_header(&self, PanelRowKind kind)
{
	self.rows.push({ .kind = kind, .entry = -1 });
}

fn void Panel.add_file(&self, PanelRowKind kind, int entry)
{
	self.rows.push({ .kind = kind, .entry = entry });
}

fn void Panel.rebuild(&self, State* git)
{
	self.rows.clear();
	self.conflicts = 0;
	self.staged = 0;
	self.changes = 0;
	self.untracked = 0;
	if (!git.has_status || !git.status.valid)
	{
		self.rows_revision = git.status_revision;
		self.selected = -1;
		self.scroll = 0;
		return;
	}
	for (sz i = 0; i < git.status.entries.len(); i++)
	{
		GitEntry* entry = &git.status.entries[i];
		if (entry.conflicted)
		{
			self.conflicts++;
		}
		else if (entry.untracked)
		{
			self.untracked++;
		}
		else
		{
			if (entry_has_staged(entry)) self.staged++;
			if (entry_has_unstaged(entry)) self.changes++;
		}
	}
	if (self.conflicts > 0)
	{
		self.add_header(PanelRowKind.CONFLICT_HEADER);
		for (sz i = 0; i < git.status.entries.len(); i++)
		{
			if (git.status.entries[i].conflicted) self.add_file(PanelRowKind.FILE_CONFLICT, (int)i);
		}
	}
	self.add_header(PanelRowKind.STAGED_HEADER);
	for (sz i = 0; i < git.status.entries.len(); i++)
	{
		GitEntry* entry = &git.status.entries[i];
		if (!entry.conflicted && entry_has_staged(entry)) self.add_file(PanelRowKind.FILE_STAGED, (int)i);
	}
	self.add_header(PanelRowKind.CHANGES_HEADER);
	for (sz i = 0; i < git.status.entries.len(); i++)
	{
		GitEntry* entry = &git.status.entries[i];
		if (!entry.conflicted && entry_has_unstaged(entry)) self.add_file(PanelRowKind.FILE_UNSTAGED, (int)i);
	}
	self.add_header(PanelRowKind.UNTRACKED_HEADER);
	for (sz i = 0; i < git.status.entries.len(); i++)
	{
		if (git.status.entries[i].untracked) self.add_file(PanelRowKind.FILE_UNTRACKED, (int)i);
	}
	self.rows_revision = git.status_revision;
	if (self.selected < 0 || self.selected >= (int)self.rows.len() || !row_is_file(self.rows[self.selected].kind))
	{
		self.select_first();
	}
}

fn void Panel.select_first(&self)
{
	for (sz i = 0; i < self.rows.len(); i++)
	{
		if (row_is_file(self.rows[i].kind))
		{
			self.selected = (int)i;
			return;
		}
	}
	self.selected = -1;
}

fn void Panel.move_selection(&self, int delta)
{
	if (self.rows.len() == 0) return;
	int start = self.selected;
	if (start < 0) start = delta > 0 ? -1 : (int)self.rows.len();
	int at = start;
	for (int i = 0; i < (int)self.rows.len(); i++)
	{
		at += delta;
		if (at < 0 || at >= (int)self.rows.len()) break;
		if (row_is_file(self.rows[at].kind))
		{
			self.selected = at;
			return;
		}
	}
}

fn void Panel.page_selection(&self, int direction, int visible)
{
	if (visible < 1) visible = 1;
	for (int i = 0; i < visible; i++) self.move_selection(direction);
}

fn ui::ScrollList Panel.list_scroll(&self, Canvas* canvas)
{
	return git_scroll_list(self.list_rect(canvas), (int)self.rows.len(), self.scroll);
}

fn int Panel.visible_rows(&self, Canvas* canvas)
{
	return self.list_scroll(canvas).visible_rows();
}

fn void Panel.ensure_visible(&self, Canvas* canvas)
{
	if (self.selected < 0) return;
	ui::ScrollList list = self.list_scroll(canvas);
	list.ensure_visible(self.selected);
	self.scroll = list.scroll;
}

fn PanelRow* Panel.selected_row(&self)
{
	if (self.selected < 0 || self.selected >= (int)self.rows.len()) return null;
	return &self.rows[self.selected];
}

fn GitEntry* Panel.entry_for(&self, State* git, int index)
{
	if (!git.has_status || index < 0 || index >= (int)git.status.entries.len()) return null;
	return &git.status.entries[index];
}

fn void Panel.set_message(&self, String text)
{
	self.message_len = 0;
	for (usz i = 0; i < text.len && self.message_len < COMMIT_MAX - 1; i++)
	{
		char c = text[i];
		if (c == '\r') continue;
		self.message[self.message_len] = c;
		self.message_len++;
	}
	self.message[self.message_len] = 0;
	self.message_cursor = self.message_len;
	self.commit_scroll = 0;
}

fn void Panel.clear_message(&self)
{
	self.message_len = 0;
	self.message_cursor = 0;
	self.commit_scroll = 0;
	self.message[0] = 0;
}

fn void Panel.insert_char(&self, char c)
{
	if (self.message_len >= COMMIT_MAX - 1) return;
	for (int i = self.message_len; i > self.message_cursor; i--)
	{
		self.message[i] = self.message[i - 1];
	}
	self.message[self.message_cursor] = c;
	self.message_cursor++;
	self.message_len++;
	self.message[self.message_len] = 0;
}

fn void Panel.insert_text(&self, String text)
{
	for (usz i = 0; i < text.len; i++)
	{
		char c = text[i];
		if (c == '\r') continue;
		self.insert_char(c);
	}
}

fn void Panel.backspace(&self)
{
	if (self.message_cursor <= 0) return;
	for (int i = self.message_cursor - 1; i < self.message_len - 1; i++)
	{
		self.message[i] = self.message[i + 1];
	}
	self.message_cursor--;
	self.message_len--;
	self.message[self.message_len] = 0;
}

fn void Panel.delete_forward(&self)
{
	if (self.message_cursor >= self.message_len) return;
	for (int i = self.message_cursor; i < self.message_len - 1; i++)
	{
		self.message[i] = self.message[i + 1];
	}
	self.message_len--;
	self.message[self.message_len] = 0;
}

fn int Panel.line_start(&self, int pos)
{
	if (pos > self.message_len) pos = self.message_len;
	while (pos > 0 && self.message[pos - 1] != '\n') pos--;
	return pos;
}

fn int Panel.line_end(&self, int pos)
{
	if (pos < 0) pos = 0;
	while (pos < self.message_len && self.message[pos] != '\n') pos++;
	return pos;
}

fn void Panel.move_vertical(&self, int direction)
{
	int line_start = self.line_start(self.message_cursor);
	int column     = self.message_cursor - line_start;
	if (direction < 0)
	{
		if (line_start == 0) return;
		int prev_end   = line_start - 1;
		int prev_start = self.line_start(prev_end);
		int target     = prev_start + math::min(column, prev_end - prev_start);
		self.message_cursor = target;
		return;
	}
	int line_end = self.line_end(self.message_cursor);
	if (line_end >= self.message_len) return;
	int next_start = line_end + 1;
	int next_end   = self.line_end(next_start);
	int target     = next_start + math::min(column, next_end - next_start);
	self.message_cursor = target;
}

fn String Panel.message_view(&self)
{
	return (String)self.message[0:self.message_len];
}

fn bool Panel.take_open(&self, String* path)
{
	if (!self.open_pending) return false;
	*path = self.pending_open;
	self.pending_open = "";
	self.open_pending = false;
	return true;
}
fn bool Panel.take_resolve(&self, String* rel, String* abs)
{
	if (!self.resolve_pending) return false;
	*rel = self.pending_resolve_rel;
	*abs = self.pending_resolve_abs;
	self.pending_resolve_rel = "";
	self.pending_resolve_abs = "";
	self.resolve_pending = false;
	return true;
}

fn bool Panel.take_history(&self, String* path)
{
	if (!self.history_pending) return false;
	*path = self.pending_history_path;
	self.pending_history_path = "";
	self.history_pending = false;
	return true;
}