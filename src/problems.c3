module yun::problems;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import std::core::mem::alloc;
import std::math;
import yun::commands;
import yun::editor;
import yun::keymap;
import yun::lsp;
import yun::icons;
import yun::theme;
import yun::topbar;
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
}

fn void Problems.destroy(&self)
{
	self.free_contents();
	self.entries.free();
	self.rows.free();
}

fn void Problems.close(&self)
{
	self.open = false;
	self.hold.stop();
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

fn Rect Problems.panel_rect(&self)
{
	float s     = ui::scale();
	int pad     = (int)((float)PADDING * s);
	int title_h = (int)(TITLE_HEIGHT * s);
	int row_h   = (int)((float)ROW_HEIGHT * s);
	if (row_h < 1) row_h = 1;

	Rect content = topbar::content_rect();
	int width    = (int)((float)PANEL_WIDTH * s);
	if (width > (int)content.width - pad * 2) width = (int)content.width - pad * 2;

	int rows = (int)self.rows.len();
	if (rows > MAX_VISIBLE_ROWS) rows = MAX_VISIBLE_ROWS;
	int avail    = (int)content.height - (int)TOP_MARGIN - pad * 2 - title_h;
	int max_rows = avail / row_h;
	if (max_rows < 1) max_rows = 1;
	if (rows > max_rows) rows = max_rows;
	if (rows < 1) rows = 1;

	int height = pad * 2 + title_h + rows * row_h;
	int x      = (int)content.x + ((int)content.width - width) / 2;
	int y      = (int)content.y + (int)TOP_MARGIN;
	return { .x = (float)x, .y = (float)y, .width = (float)width, .height = (float)height };
}

fn float Problems.list_y(&self)
{
	float s = ui::scale();
	return self.panel_rect().y + (float)PADDING * s + TITLE_HEIGHT * s;
}

fn int Problems.row_at(&self, RLVector2 mouse)
{
	float list_y = self.list_y();
	if (mouse[1] < list_y) return -1;
	int row = (int)((mouse[1] - list_y) / ((float)ROW_HEIGHT * ui::scale())) + self.scroll;
	if (row < 0 || row >= (int)self.rows.len()) return -1;
	return row;
}

fn int Problems.update(&self, keymap::Keymap* keymap, double now)
{
	if (!self.open) return -1;
	self.consumed = false;

	if (keymap.pressed((int)commands::CommandId.OVERLAY_CLOSE, commands::CTX_PROBLEMS))
	{
		self.consumed = true;
		self.open = false;
		self.hold.stop();
		return -1;
	}
	bool down_held = keymap.held((int)commands::CommandId.LIST_DOWN, commands::CTX_PROBLEMS);
	bool up_held   = keymap.held((int)commands::CommandId.LIST_UP, commands::CTX_PROBLEMS);
	if (keymap.pressed((int)commands::CommandId.LIST_DOWN, commands::CTX_PROBLEMS))
	{
		self.consumed = true;
		self.move_selection(1);
		self.hold.start(1, now);
	}
	else if (keymap.pressed((int)commands::CommandId.LIST_UP, commands::CTX_PROBLEMS))
	{
		self.consumed = true;
		self.move_selection(-1);
		self.hold.start(-1, now);
	}
	else
	{
		int held = 0;
		if (self.hold.direction > 0 && down_held)
		{
			held = 1;
		}
		else if (self.hold.direction < 0 && up_held)
		{
			held = -1;
		}
		int dir = self.hold.tick(held, now);
		if (dir != 0)
		{
			self.move_selection(dir);
			self.consumed = true;
		}
		if (self.hold.direction != 0) self.consumed = true;
	}
	if (keymap.pressed((int)commands::CommandId.LIST_PAGE_DOWN, commands::CTX_PROBLEMS))
	{
		self.consumed = true;
		self.move_selection(MAX_VISIBLE_ROWS);
	}
	if (keymap.pressed((int)commands::CommandId.LIST_PAGE_UP, commands::CTX_PROBLEMS))
	{
		self.consumed = true;
		self.move_selection(-MAX_VISIBLE_ROWS);
	}
	if (keymap.pressed((int)commands::CommandId.LIST_ACCEPT, commands::CTX_PROBLEMS))
	{
		self.consumed = true;
		self.hold.stop();
		int entry = self.selected_entry();
		if (entry >= 0)
		{
			self.open = false;
			return entry;
		}
	}

	Rect panel      = self.panel_rect();
	RLVector2 mouse = rl::get_mouse_position();
	bool inside     = mouse[0] >= panel.x && mouse[0] <= panel.x + panel.width && mouse[1] >= panel.y
		&& mouse[1] <= panel.y + panel.height;
	if (!inside)
	{
		if (rl::is_mouse_button_pressed(rl::RLMouseButton.LEFT))
		{
			self.open = false;
			self.hold.stop();
		}
		return -1;
	}
	int row = self.row_at(mouse);
	if (row >= 0 && !self.rows[row].header)
	{
		self.selected = row;
		if (rl::is_mouse_button_pressed(rl::RLMouseButton.LEFT))
		{
			self.hold.stop();
			int entry = self.rows[row].entry;
			self.open = false;
			return entry;
		}
	}
	return -1;
}

fn RLColor severity_color(int severity)
{
	switch (severity)
	{
		case lsp::DIAGNOSTIC_ERROR:
			return theme::current().diag_error;
		case lsp::DIAGNOSTIC_WARNING:
			return theme::current().diag_warning;
		case lsp::DIAGNOSTIC_INFO:
			return theme::current().diag_info;
		default:
			return theme::current().diag_hint;
	}
}

fn String severity_letter(int severity)
{
	switch (severity)
	{
		case lsp::DIAGNOSTIC_ERROR:
			return "E";
		case lsp::DIAGNOSTIC_WARNING:
			return "W";
		case lsp::DIAGNOSTIC_INFO:
			return "I";
		default:
			return "H";
	}
}

fn void Problems.draw(&self, RLFont font)
{
	if (!self.open)
	{
		self.motion.update(false);
		return;
	}
	self.motion.update(true);

	float s    = ui::scale();
	float ts   = ui::text_scale();
	Rect panel = self.panel_rect();
	panel.y -= self.motion.offset(ui::pxf(8.0f));
	ui::PanelStyle panel_style = ui::modal_style();
	ui::panel_draw(panel, panel_style);

	float icon_px    = icons::icon_size(20);
	float list_y     = panel.y + (float)PADDING * s + TITLE_HEIGHT * s;
	Rect header_rect = ui::panel_header_rect(panel, list_y - panel.y);
	ui::panel_header_surface(header_rect, panel_style);
	ui::HeaderIconLayout header_layout = ui::header_icon_layout(
		header_rect,
		(float)PADDING * s,
		(float)PADDING * s,
		icon_px,
		(float)ui::px(6)
	);
	icons::draw(icons::IconKind.PROBLEMS, header_layout.icon, theme::current().header_text);
	@pool()
	{
		String title = string::format(tmem, "Problems (%d)", (long)self.entries.len());
		ui::text_draw(
			font,
			title,
			header_layout.title.x,
			header_layout.title.y,
			18.0f * ts,
			theme::current().panel_text
		);
	};
	ui::separator_h({ .x = panel.x + 2.0f, .y = list_y - 1.0f, .width = panel.width - 4.0f, .height = 1.0f });
	if (self.rows.len() == 0)
	{
		ui::empty_state(
			font,
			{
				.x = panel.x + 2.0f,
				.y = list_y,
				.width = panel.width - 4.0f,
				.height = panel.height - (list_y - panel.y)
			},
			"No problems",
			"Diagnostics from the language server appear here"
		);
		return;
	}

	float row_h  = (float)ROW_HEIGHT * s;
	int max_rows = (int)((panel.y + panel.height - list_y) / row_h) + 1;
	if (max_rows < 1) max_rows = 1;
	int shown = (int)self.rows.len() - self.scroll;
	if (shown > max_rows) shown = max_rows;
	rl::begin_scissor_mode((int)panel.x + 2, (int)list_y, (int)panel.width - 4, (int)((float)shown * row_h));
	RLVector2 mouse        = rl::get_mouse_position();
	int hover_row          = self.row_at(mouse);
	bool pressed           = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
	ui::ListRowStyle style = ui::list_row_style();
	ui::ScrollList list = {
		.bounds = {
			.x = panel.x + 2.0f,
			.y = list_y,
			.width = panel.width - 4.0f,
			.height = (float)max_rows * row_h,
		},
		.row_height = row_h,
		.row_count = (int)self.rows.len(),
		.scroll = self.scroll,
	};
	for (int slot = 0; slot < max_rows; slot++)
	{
		int index = self.scroll + slot;
		if (index >= (int)self.rows.len()) break;
		ProblemRow row = self.rows[index];
		Rect row_rect  = list.row_rect(index);

		if (row.header)
		{
			ui::section_draw(
				font,
				{
					.x = panel.x,
					.y = row_rect.y,
					.width = panel.width,
					.height = row_h,
				},
				row.label,
				-1,
				15.0f * ts
			);
			continue;
		}

		ui::ControlState state = index == self.selected
			? ui::ControlState.SELECTED
			: ui::control_state_from(
				{
					.hovered = index == hover_row,
					.pressed = index == hover_row && pressed,
				}
			);
		if (index == hover_row && ui::pointer_in(panel, mouse))
		{
			ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
		}
		ui::list_row_draw(font, row_rect, "", "", 16.0f * ts, state, style);
		ProblemEntry* entry = self.entry_at(row.entry);
		if (!entry) continue;
		@pool()
		{
			String label = string::format(
				tmem,
				"%s  %d:%d  %s",
				severity_letter(entry.severity),
				(long)(entry.line + 1),
				(long)(entry.character + 1),
				entry.message
			);
			ui::text_draw(
				font,
				label,
				panel.x + (float)PADDING * s + 16.0f * s,
				row_rect.y + 3.0f * s,
				16.0f * ts,
				ui::list_row_text_color(state, style)
			);
		};
	}
	rl::end_scissor_mode();
	Rect track = {
		.x = panel.x + panel.width - (float)ui::px(5),
		.y = list_y,
		.width = (float)ui::px(3),
		.height = (float)max_rows * row_h,
	};
	list.draw_scrollbar(track);
}

fn float text_width(RLFont font, String text)
{
	return ui::measure_text(font, text, 14.0f * ui::text_scale());
}

fn void wrap_text(Allocator allocator, RLFont font, float max_width, String text, List{String}* out)
{
	DString line;
	line.init(allocator, 64);
	usz i = 0;
	while (i < text.len)
	{
		if (text[i] == '\n')
		{
			out.push(line.str_view().copy(allocator));
			line.clear();
			i++;
			continue;
		}
		usz start = i;
		while (i < text.len && text[i] != ' ' && text[i] != '\n') i++;
		String word = text[start:i - start];
		if (i < text.len && text[i] == ' ') i++;

		bool fits = false;
		@pool()
		{
			if (line.len() == 0)
			{
				fits = text_width(font, word) <= max_width;
			}
			else
			{
				String candidate = string::format(tmem, "%s %s", line.str_view(), word);
				fits = text_width(font, candidate) <= max_width;
			}
		};
		if (fits)
		{
			if (line.len() > 0) line.append_char(' ');
			line.append_string(word);
		}
		else
		{
			if (line.len() > 0)
			{
				out.push(line.str_view().copy(allocator));
				line.clear();
			}
			line.append_string(word);
		}
	}
	out.push(line.str_view().copy(allocator));
	line.free();
}

fn void draw_tooltip(String message, RLVector2 screen_pos, RLFont font)
{
	if (message.len == 0) return;
	@pool()
	{
		float s      = ui::scale();
		float ts     = ui::text_scale();
		float line_h = 18.0f * ts;
		List{String} lines;
		lines.init(tmem);
		wrap_text(tmem, font, 420.0f * s, message, &lines);

		int count = (int)lines.len();
		if (count > 12) count = 12;
		float width = 0.0f;
		for (int i = 0; i < count; i++)
		{
			float w = text_width(font, lines[(sz)i]);
			if (w > width) width = w;
		}
		float height = (float)count * line_h + 12.0f * s;
		Rect panel = {
			.x = screen_pos[0] + 14.0f * s,
			.y = screen_pos[1] + 14.0f * s,
			.width = width + 16.0f * s,
			.height = height,
		};
		if (panel.x + panel.width > (float)rl::get_screen_width()) panel.x = screen_pos[0] - panel.width - 8.0f * s;
		if (panel.y + panel.height > (float)rl::get_screen_height()) panel.y = screen_pos[1] - panel.height - 8.0f * s;
		if (panel.x < 4.0f) panel.x = 4.0f;
		if (panel.y < 4.0f) panel.y = 4.0f;

		ui::PanelStyle style = ui::panel_style();
		style.fill = theme::current().tooltip_bg;
		style.border = theme::current().tooltip_border;
		ui::panel_draw(panel, style);
		for (int i = 0; i < count; i++)
		{
			ui::text_draw(
				font,
				lines[(sz)i],
				panel.x + 8.0f * s,
				panel.y + 6.0f * s + (float)i * line_h,
				14.0f * ts,
				theme::current().tooltip_text
			);
		}
	};
}