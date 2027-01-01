module yun::console;

import raylib6::rl;
import std::core::dstring;
import std::math::geometry;
import yun::editor;
import yun::input;
import yun::ui;

fn usz console_offset_at_x(String text, float x, float char_width)
{
	if (x <= 0.0f || char_width <= 0.0f) return 0;
	float col = 0.0f;
	usz i     = 0;
	while (i < text.len)
	{
		usz next = i + 1;
		while (next < text.len && (((int)text[next] & 0xC0) == 0x80)) next++;
		if (col + char_width * 0.5f >= x) return i;
		col += char_width;
		i = next;
	}
	return text.len;
}

fn sz console_columns_before(String text, usz offset)
{
	if (offset > text.len) offset = text.len;
	sz columns = 0;
	usz i      = 0;
	while (i < offset)
	{
		i++;
		while (i < offset && (((int)text[i] & 0xC0) == 0x80)) i++;
		columns++;
	}
	return columns;
}

fn bool console_word_byte(int b)
{
	return (b >= 'a' && b <= 'z') || (b >= 'A' && b <= 'Z') || (b >= '0' && b <= '9') || b == '_';
}

fn void console_word_range(String text, usz offset, usz* start, usz* end)
{
	*start = 0;
	*end = 0;
	if (text.len == 0) return;
	if (offset > text.len) offset = text.len;
	if (offset == text.len) offset--;
	int b = (int)text[offset] & 0xFF;
	if (!console_word_byte(b)) return;
	usz s = offset;
	while (s > 0)
	{
		int prev = (int)text[s - 1] & 0xFF;
		if (!console_word_byte(prev)) break;
		s--;
	}
	usz e = offset;
	while (e < text.len && console_word_byte((int)text[e] & 0xFF)) e++;
	*start = s;
	*end = e;
}

fn usz console_terminal_offset_at_column(ConsoleTerminal* terminal, int logical_line, int column)
{
	if (column <= 0) return 0;
	usz offset = 0;
	for (int x = 0; x < column && x < terminal.cols; x++)
	{
		TermCell* cell = terminal.logical_cell(logical_line, x);
		if (!cell || cell.width == 2 || cell.len == 0) continue;
		offset += (usz)cell.len;
	}
	return offset;
}

fn void ConsolePanel.clear_selection(&self)
{
	self.selecting = false;
	self.has_selection = false;
	self.sel_anchor_line = 0;
	self.sel_anchor_offset = 0;
	self.sel_cursor_line = 0;
	self.sel_cursor_offset = 0;
}

fn bool ConsolePanel.selection_range(
	&self,
	Console* console,
	sz* start_line,
	usz* start_offset,
	sz* end_line,
	usz* end_offset
)
{
	if (!self.has_selection) return false;
	if (console.terminal_active)
	{
		int total = console.terminal.logical_line_count();
		if (self.sel_anchor_line < 0 || self.sel_anchor_line >= (sz)total || self.sel_cursor_line < 0
			|| self.sel_cursor_line >= (sz)total)
		{
			self.clear_selection();
			return false;
		}
	}
	else if (console.buffer.first != self.sel_first_line)
	{
		self.clear_selection();
		return false;
	}
	bool forward = self.sel_anchor_line < self.sel_cursor_line
		|| (self.sel_anchor_line == self.sel_cursor_line && self.sel_anchor_offset <= self.sel_cursor_offset);
	if (forward)
	{
		*start_line = self.sel_anchor_line;
		*start_offset = self.sel_anchor_offset;
		*end_line = self.sel_cursor_line;
		*end_offset = self.sel_cursor_offset;
	}
	else
	{
		*start_line = self.sel_cursor_line;
		*start_offset = self.sel_cursor_offset;
		*end_line = self.sel_anchor_line;
		*end_offset = self.sel_anchor_offset;
	}
	if (*start_line == *end_line && *start_offset == *end_offset) return false;
	if (console.terminal_active)
	{
		usz start_len = console.terminal.line_byte_len((int)*start_line);
		usz end_len   = console.terminal.line_byte_len((int)*end_line);
		if (*start_offset > start_len) *start_offset = start_len;
		if (*end_offset > end_len) *end_offset = end_len;
		return true;
	}
	ConsoleLine* line = console.buffer.line_at(*start_line);
	if (!line) return false;
	if (*start_offset > line.text.len) *start_offset = line.text.len;
	line = console.buffer.line_at(*end_line);
	if (!line) return false;
	if (*end_offset > line.text.len) *end_offset = line.text.len;
	return true;
}

fn int ConsolePanel.output_row_at_point(&self, Console* console, EditorMetrics metrics, RLVector2 point)
{
	ui::ScrollList list = self.output_scroll_list(console, metrics);
	if (!ui::interaction_point_in_clip(point)) return -1;
	return list.row_at(point);
}

fn bool ConsolePanel.terminal_cell_at_point(
	&self,
	Console* console,
	EditorMetrics metrics,
	RLVector2 point,
	int* out_line,
	int* out_col
)
{
	if (!ui::interaction_point_in_clip(point)) return false;
	Rect area = self.terminal_rect();
	if (!area.contains_point_inclusive(point)) return false;
	ui::ScrollList list = self.terminal_scroll_list(console, metrics);
	int line            = list.row_at(point);
	if (line < 0) return false;
	int cols = terminal_cols(area, metrics);
	int col  = metrics.char_width > 0.0f ? (int)((point[0] - area.x) / metrics.char_width) : 0;
	if (col < 0) col = 0;
	if (col >= cols) return false;
	if (out_line != null) *out_line = line;
	if (out_col != null) *out_col = col;
	return true;
}

fn int ConsolePanel.selection_line_at_point(
	&self,
	Console* console,
	EditorMetrics metrics,
	RLVector2 point,
	bool clamped
)
{
	ui::ScrollList list = self.active_scroll_list(console, metrics);
	if (list.row_count <= 0) return -1;
	if (!clamped)
	{
		if (!ui::interaction_point_in_clip(point)) return -1;
		return list.row_at(point);
	}
	if (list.row_height <= 0.0f) return -1;
	int visible = list.visible_rows();
	if (visible < 1) visible = 1;
	float y = point[1];
	if (y < list.bounds.y) y = list.bounds.y;
	float max_y = list.bounds.y + (float)visible * list.row_height - 0.0001f;
	if (y > max_y) y = max_y;
	int slot = (int)((y - list.bounds.y) / list.row_height);
	if (slot < 0) slot = 0;
	if (slot >= visible) slot = visible - 1;
	int line = list.scroll + slot;
	if (line < 0) line = 0;
	if (line >= list.row_count) line = list.row_count - 1;
	return line;
}

fn int ConsolePanel.terminal_column_at_point(&self, EditorMetrics metrics, RLVector2 point)
{
	Rect area = self.terminal_rect();
	int cols  = terminal_cols(area, metrics);
	int col   = metrics.char_width > 0.0f ? (int)((point[0] - area.x) / metrics.char_width) : 0;
	if (col < 0) col = 0;
	if (col > cols) col = cols;
	return col;
}

fn void ConsolePanel.begin_selection(&self, Console* console, EditorMetrics metrics, RLVector2 point, bool double_click)
{
	if (console.terminal_active)
	{
		int line = self.selection_line_at_point(console, metrics, point, false);
		if (line < 0) return;
		int col    = self.terminal_column_at_point(metrics, point);
		usz offset = console_terminal_offset_at_column(&console.terminal, line, col);
		self.sel_first_line = 0;
		self.sel_anchor_line = line;
		self.sel_anchor_offset = offset;
		self.sel_cursor_line = line;
		self.sel_cursor_offset = offset;
		if (double_click)
		{
			usz start = 0;
			usz end   = 0;
			@pool()
			{
				String text = console.terminal.line_text_copy(tmem, line);
				console_word_range(text, offset, &start, &end);
			};
			self.sel_anchor_offset = start;
			self.sel_cursor_offset = end;
			self.has_selection = start != end;
			self.selecting = false;
		}
		else
		{
			self.has_selection = false;
			self.selecting = true;
		}
		return;
	}
	Rect output = self.output_rect();
	int line    = self.selection_line_at_point(console, metrics, point, false);
	if (line < 0) return;
	ConsoleLine* text_line = console.buffer.line_at(line);
	if (!text_line) return;
	float x    = point[0] - (output.x + ui::pxf(PADDING) - self.output_scroll_x);
	usz offset = console_offset_at_x(text_line.text, x, metrics.char_width);
	self.sel_first_line = console.buffer.first;
	self.sel_anchor_line = line;
	self.sel_anchor_offset = offset;
	self.sel_cursor_line = line;
	self.sel_cursor_offset = offset;
	if (double_click)
	{
		usz start = 0;
		usz end   = 0;
		console_word_range(text_line.text, offset, &start, &end);
		self.sel_anchor_offset = start;
		self.sel_cursor_offset = end;
		self.has_selection = start != end;
		self.selecting = false;
	}
	else
	{
		self.has_selection = false;
		self.selecting = true;
	}
}

fn void ConsolePanel.update_selection(&self, Console* console, EditorMetrics metrics, RLVector2 point)
{
	if (console.terminal_active)
	{
		int line = self.selection_line_at_point(console, metrics, point, true);
		if (line < 0) return;
		int col = self.terminal_column_at_point(metrics, point);
		self.sel_cursor_line = line;
		self.sel_cursor_offset = console_terminal_offset_at_column(&console.terminal, line, col);
		self.has_selection = self.sel_anchor_line != self.sel_cursor_line
			|| self.sel_anchor_offset != self.sel_cursor_offset;
		return;
	}
	Rect output = self.output_rect();
	int line    = self.selection_line_at_point(console, metrics, point, true);
	if (line < 0) return;
	ConsoleLine* text_line = console.buffer.line_at(line);
	if (!text_line) return;
	float x = point[0] - (output.x + ui::pxf(PADDING) - self.output_scroll_x);
	self.sel_cursor_line = line;
	self.sel_cursor_offset = console_offset_at_x(text_line.text, x, metrics.char_width);
	self.has_selection = self.sel_anchor_line != self.sel_cursor_line
		|| self.sel_anchor_offset != self.sel_cursor_offset;
}

fn String ConsolePanel.selection_text(&self, Console* console, Allocator allocator)
{
	if (console.terminal_active) return self.terminal_selection_text(console, allocator);
	sz start_line;
	usz start_offset;
	sz end_line;
	usz end_offset;
	if (!self.selection_range(console, &start_line, &start_offset, &end_line, &end_offset)) return "";
	DString out;
	out.init(allocator);
	for (sz i = start_line; i <= end_line; i++)
	{
		ConsoleLine* line = console.buffer.line_at(i);
		if (!line) break;
		usz a = i == start_line ? start_offset : 0;
		usz b = i == end_line ? end_offset : line.text.len;
		if (b > a) out.append_string(line.text[a:b - a]);
		if (i != end_line) out.append_char('\n');
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn String ConsolePanel.terminal_selection_text(&self, Console* console, Allocator allocator)
{
	sz start_line;
	usz start_offset;
	sz end_line;
	usz end_offset;
	if (!self.selection_range(console, &start_line, &start_offset, &end_line, &end_offset)) return "";
	DString out;
	out.init(allocator);
	for (sz i = start_line; i <= end_line; i++)
	{
		@pool()
		{
			String line = console.terminal.line_text_copy(tmem, (int)i);
			usz a       = i == start_line ? start_offset : 0;
			usz b       = i == end_line ? end_offset : line.len;
			if (a > line.len) a = line.len;
			if (b > line.len) b = line.len;
			if (b > a) out.append_string(line[a:b - a]);
		};
		if (i != end_line) out.append_char('\n');
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn void ConsolePanel.copy_selection_or_all(&self, Console* console)
{
	@pool()
	{
		String selected = self.selection_text(console, tmem);
		if (selected.len > 0)
		{
			input::clipboard_set(selected);
			return;
		}
	};
	self.copy_output(console);
}

fn void ConsolePanel.copy_output(&self, Console* console)
{
	if (console.terminal_active)
	{
		@pool()
		{
			String text = console.terminal.copy_all_text(tmem);
			input::clipboard_set(text);
		};
		return;
	}
	DString out;
	out.init(mem);
	for (sz i = 0; i < console.buffer.line_count(); i++)
	{
		ConsoleLine* line = console.buffer.line_at(i);
		out.append_string(line.text);
		out.append_char('\n');
	}
	input::clipboard_set(out.str_view());
	out.free();
}