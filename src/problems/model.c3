module yun::problems;

import std::collections::list;
import yun::lsp;
import yun::ui;

const int ROW_HEIGHT       = 24;
const int PADDING          = 10;
const int PANEL_WIDTH      = 720;
const int MAX_VISIBLE_ROWS = 14;
const int TOP_MARGIN       = 24;
const float TITLE_HEIGHT   = 28.0f;

struct ProblemEntry
{
	String path;
	uint line;
	uint character;
	int severity;
	String message;
}

struct ProblemRow
{
	bool header;
	String label;
	int entry;
}

struct Problems
{
	Allocator allocator;
	bool open;
	List{ProblemEntry} entries;
	List{ProblemRow} rows;
	int selected;
	int scroll;
	bool consumed;
	ui::HoldRepeat hold;
	ui::Motion motion;
	ui::WidgetId widget;
	ui::InteractionScope focus_capture;
}

fn void Problems.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.open = false;
	self.entries.init(allocator);
	self.rows.init(allocator);
	self.selected = 0;
	self.scroll = 0;
	self.consumed = false;
	self.hold = ui::hold_repeat();
	self.widget = ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, PROBLEMS_PANEL_WIDGET);
	self.focus_capture = 0;
}

fn void Problems.free_contents(&self)
{
	for (sz i = 0; i < self.entries.len(); i++)
	{
		if (self.entries[i].path.len) self.entries[i].path.free(self.allocator);
		if (self.entries[i].message.len) self.entries[i].message.free(self.allocator);
	}
	self.entries.clear();
	for (sz i = 0; i < self.rows.len(); i++)
	{
		if (self.rows[i].header && self.rows[i].label.len) self.rows[i].label.free(self.allocator);
	}
	self.rows.clear();
}

fn void Problems.build_rows(&self)
{
	for (sz i = 0; i < self.rows.len(); i++)
	{
		if (self.rows[i].header && self.rows[i].label.len) self.rows[i].label.free(self.allocator);
	}
	self.rows.clear();
	for (sz i = 0; i < self.entries.len(); i++)
	{
		bool new_file = i == 0 || self.entries[i].path.compare_to(self.entries[i - 1].path) != 0;
		if (new_file)
		{
			self.rows.push({ .header = true, .label = self.entries[i].path.copy(self.allocator), .entry = -1 });
		}
		self.rows.push({ .header = false, .label = "", .entry = (int)i });
	}
}

fn void Problems.show(&self)
{
	self.free_contents();
	@pool()
	{
		List{lsp::LspDiagnosticRef} refs;
		refs.init(tmem);
		lsp::lsp_collect_all(&refs);
		for (sz i = 0; i < refs.len(); i++)
		{
			ProblemEntry entry;
			entry.path = refs[i].path.copy(self.allocator);
			entry.line = refs[i].diag.start_line;
			entry.character = refs[i].diag.start_character;
			entry.severity = refs[i].diag.severity;
			entry.message = refs[i].diag.message.copy(self.allocator);
			self.entries.push(entry);
		}
	};
	self.build_rows();
	self.selected = self.first_selectable();
	self.scroll = 0;
	self.hold.stop();
	self.open = true;
	self.release_focus();
	if (self.focus_capture == 0)
	{
		self.focus_capture = ui::interaction_focus_capture_overlay();
	}
}

fn void Problems.release_focus(&self)
{
	if (self.focus_capture == 0) return;
	ui::InteractionScope top = ui::interaction_focus_scope();
	if (top == 0)
	{
		self.focus_capture = 0;
		return;
	}
	if (top == self.focus_capture)
	{
		ui::interaction_focus_release(self.focus_capture);
		self.focus_capture = 0;
	}
}

fn void Problems.destroy(&self)
{
	if (self.open || self.focus_capture != 0) self.close();
	self.free_contents();
	self.entries.free();
	self.rows.free();
}

fn void Problems.close(&self)
{
	self.open = false;
	self.hold.stop();
	self.release_focus();
}

fn int Problems.first_selectable(&self)
{
	for (sz i = 0; i < self.rows.len(); i++)
	{
		if (!self.rows[i].header) return (int)i;
	}
	return 0;
}

fn ProblemEntry* Problems.entry_at(&self, int index)
{
	if (index < 0 || index >= (int)self.entries.len()) return null;
	return &self.entries[index];
}

fn int Problems.selected_entry(&self)
{
	if (self.selected < 0 || self.selected >= (int)self.rows.len()) return -1;
	if (self.rows[self.selected].header) return -1;
	return self.rows[self.selected].entry;
}

fn void Problems.clamp_scroll(&self)
{
	ui::ScrollList list = {
		.bounds = { .height = (float)MAX_VISIBLE_ROWS },
		.row_height = 1.0f,
		.row_count = (int)self.rows.len(),
		.scroll = self.scroll,
	};
	list.ensure_visible(self.selected);
	self.scroll = list.scroll;
}

fn void Problems.move_selection(&self, int delta)
{
	int count = (int)self.rows.len();
	if (count == 0) return;
	int step      = delta > 0 ? 1 : -1;
	int remaining = delta > 0 ? delta : -delta;
	int current   = self.selected;
	for (int i = 0; i < remaining; i++)
	{
		int next = current;
		for (int j = 0; j < count; j++)
		{
			next += step;
			if (next < 0) next = count - 1;
			if (next >= count) next = 0;
			if (!self.rows[next].header) break;
		}
		current = next;
	}
	self.selected = current;
	self.clamp_scroll();
}