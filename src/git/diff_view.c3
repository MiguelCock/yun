module yun::git;

import std::collections::list;
import std::core::dstring;
import std::core::mem::alloc;
import yun::highlight;
import yun::text;
import yun::ui;
enum DiffMode : int
{
	INLINE,
	SIDE_BY_SIDE,
}

struct DiffRowView
{
	bool header;
	String header_text;
	bool has_left;
	bool has_right;
	DiffLineKind left_kind;
	DiffLineKind right_kind;
	String left_text;
	String right_text;
	int left_no;
	int right_no;
	int hunk_index;
	int left_line;
	int right_line;
}

struct DiffView
{
	Allocator allocator;
	bool open;
	bool close_requested;
	DiffMode mode;
	int scroll;
	float h_scroll;
	ulong diff_seen;
	String path;
	String orig_path;
	bool staged;
	bool untracked;
	String rev;
	bool patch_pending;
	ulong patch_action_seen;
	int selected_hunk;
	DiffFile diff;
	String error;
	List{DiffRowView} rows;
	int max_columns;
	int max_line_no;
	text::PieceTable left_table;
	text::PieceTable right_table;
	highlight::Highlighter* left_highlighter;
	highlight::Highlighter* right_highlighter;
	ui::InteractionScope focus_capture;
}

fn void DiffView.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.open = false;
	self.close_requested = false;
	self.mode = DiffMode.SIDE_BY_SIDE;
	self.scroll = 0;
	self.h_scroll = 0.0f;
	self.diff_seen = 0;
	self.path = "";
	self.orig_path = "";
	self.staged = false;
	self.untracked = false;
	self.rev = "";
	self.patch_pending = false;
	self.patch_action_seen = 0;
	self.selected_hunk = 0;
	self.diff.init(allocator);
	self.error = "";
	self.rows.init(allocator);
	self.max_columns = 0;
	self.max_line_no = 0;
	self.left_table.init_empty(allocator);
	self.right_table.init_empty(allocator);
	self.left_highlighter = null;
	self.right_highlighter = null;
	self.focus_capture = 0;
}

fn void DiffView.release_focus_targets(&self)
{
	git_release_focus_scope(&self.focus_capture);
	ui::interaction_unregister_target_prefix("git.diff");
}

fn void DiffView.destroy(&self)
{
	self.release_focus_targets();
	self.diff.destroy();
	self.rows.free();
	highlight::destroy(self.left_highlighter, self.allocator);
	highlight::destroy(self.right_highlighter, self.allocator);
	self.left_table.destroy();
	self.right_table.destroy();
	if (self.path.len > 0) self.path.free(self.allocator);
	if (self.orig_path.len > 0) self.orig_path.free(self.allocator);
	if (self.rev.len > 0) self.rev.free(self.allocator);
	if (self.error.len > 0) self.error.free(self.allocator);
}

fn void DiffView.release_content(&self)
{
	self.rows.clear();
	highlight::destroy(self.left_highlighter, self.allocator);
	highlight::destroy(self.right_highlighter, self.allocator);
	self.left_highlighter = null;
	self.right_highlighter = null;
	self.left_table.destroy();
	self.right_table.destroy();
	self.left_table.init_empty(self.allocator);
	self.right_table.init_empty(self.allocator);
	self.diff.destroy();
	self.diff.init(self.allocator);
	if (self.error.len > 0)
	{
		self.error.free(self.allocator);
		self.error = "";
	}
	self.patch_pending = false;
	self.selected_hunk = 0;
}

fn void DiffView.close(&self)
{
	self.release_content();
	self.open = false;
	self.close_requested = true;
	self.release_focus_targets();
}

fn String diff_basename(String path)
{
	for (sz i = (sz)path.len; i > 0; i--)
	{
		if (path[(usz)(i - 1)] == '/') return path[(usz)i:path.len - (usz)i];
	}
	return path;
}

fn void DiffView.add_header(&self, String text, int hunk_index)
{
	self.rows.push({ .header = true, .header_text = text, .hunk_index = hunk_index });
}

fn void DiffView.add_inline(&self, DiffLine* line)
{
	self.rows.push(
		{
			.has_left = true,
			.left_kind = line.kind,
			.left_text = line.text,
			.left_no = line.old_line > 0 ? line.old_line : line.new_line,
		}
	);
}

fn void DiffView.add_side(&self, DiffLine* left, DiffLine* right)
{
	DiffRowView row;
	row.header = false;
	row.header_text = "";
	row.has_left = left != null;
	row.has_right = right != null;
	row.left_kind = left ? left.kind : DiffLineKind.CONTEXT;
	row.right_kind = right ? right.kind : DiffLineKind.CONTEXT;
	row.left_text = left ? left.text : "";
	row.right_text = right ? right.text : "";
	row.left_no = left ? left.old_line : 0;
	row.right_no = right ? right.new_line : 0;
	row.left_line = -1;
	row.right_line = -1;
	row.hunk_index = -1;
	self.rows.push(row);
}

fn void DiffView.add_side_hunk(&self, DiffHunk* hunk)
{
	sz i = 0;
	while (i < hunk.lines.len())
	{
		DiffLine* line = &hunk.lines[i];
		if (line.kind == DiffLineKind.CONTEXT)
		{
			self.add_side(line, line);
			i++;
			continue;
		}
		if (line.kind == DiffLineKind.DELETE)
		{
			sz del_start = i;
			while (i < hunk.lines.len() && hunk.lines[i].kind == DiffLineKind.DELETE) i++;
			sz add_start = i;
			while (i < hunk.lines.len() && hunk.lines[i].kind == DiffLineKind.ADD) i++;
			sz del_count = add_start - del_start;
			sz add_count = i - add_start;
			sz count     = del_count > add_count ? del_count : add_count;
			for (sz k = 0; k < count; k++)
			{
				DiffLine* left  = k < del_count ? &hunk.lines[del_start + k] : null;
				DiffLine* right = k < add_count ? &hunk.lines[add_start + k] : null;
				self.add_side(left, right);
			}
			continue;
		}
		if (line.kind == DiffLineKind.ADD)
		{
			self.add_side(null, line);
			i++;
			continue;
		}
		self.add_side(line, null);
		i++;
	}
}

fn void DiffView.rebuild(&self)
{
	self.rows.clear();
	self.max_columns = 0;
	self.max_line_no = 0;
	for (sz h = 0; h < self.diff.hunks.len(); h++)
	{
		DiffHunk* hunk = &self.diff.hunks[h];
		self.add_header(hunk.header, (int)h);
		int old_end = hunk.old_start + hunk.old_count;
		int new_end = hunk.new_start + hunk.new_count;
		if (old_end > self.max_line_no) self.max_line_no = old_end;
		if (new_end > self.max_line_no) self.max_line_no = new_end;
		for (sz i = 0; i < hunk.lines.len(); i++)
		{
			DiffLine* line = &hunk.lines[i];
			if (line.text.len > (usz)self.max_columns) self.max_columns = (int)line.text.len;
			if (self.mode == DiffMode.INLINE)
			{
				self.add_inline(line);
			}
		}
		if (self.mode == DiffMode.SIDE_BY_SIDE) self.add_side_hunk(hunk);
	}
	if (self.scroll > (int)self.rows.len() - 1) self.scroll = (int)self.rows.len() - 1;
	if (self.scroll < 0) self.scroll = 0;
	self.rebuild_highlight_tables();
}

fn void DiffView.rebuild_highlight_tables(&self)
{
	highlight::destroy(self.left_highlighter, self.allocator);
	highlight::destroy(self.right_highlighter, self.allocator);
	self.left_highlighter = null;
	self.right_highlighter = null;
	self.left_table.destroy();
	self.right_table.destroy();
	self.left_table = (text::PieceTable) { };
	self.right_table = (text::PieceTable) { };
	if (self.mode != DiffMode.SIDE_BY_SIDE)
	{
		self.left_table.init_empty(self.allocator);
		self.right_table.init_empty(self.allocator);
		return;
	}

	DString left;
	left.init(self.allocator);
	DString right;
	right.init(self.allocator);
	int left_line  = 0;
	int right_line = 0;
	for (sz i = 0; i < self.rows.len(); i++)
	{
		DiffRowView* row = &self.rows[i];
		if (row.header) continue;
		if (row.has_left)
		{
			row.left_line = left_line++;
			left.append_string(row.left_text);
			left.append_char('\n');
		}
		if (row.has_right)
		{
			row.right_line = right_line++;
			right.append_string(row.right_text);
			right.append_char('\n');
		}
	}
	if (left.len() > 0)
	{
		self.left_table.init_from_buffer(self.allocator, left.str_view());
		self.left_highlighter = highlight::create(self.allocator, &self.left_table, self.path);
	}
	else
	{
		self.left_table.init_empty(self.allocator);
	}
	if (right.len() > 0)
	{
		self.right_table.init_from_buffer(self.allocator, right.str_view());
		self.right_highlighter = highlight::create(self.allocator, &self.right_table, self.path);
	}
	else
	{
		self.right_table.init_empty(self.allocator);
	}
	left.free();
	right.free();
}