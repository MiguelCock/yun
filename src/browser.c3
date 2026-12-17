module yun::browser;

import raylib6::rl;
import std::collections::list;
import std::io::path;
import std::math;
import yun::commands;
import yun::git;
import yun::icons;
import yun::keymap;
import yun::theme;
import yun::ui;

const int BROWSER_WIDTH  = 680;
const int BROWSER_HEIGHT = 460;
const int ROW_HEIGHT     = 24;
const int VISIBLE_ROWS   = 15;

struct Browser
{
	bool open;
	Path dir;
	List{Path} entries;
	Allocator allocator;
	int selected;
	int scroll;
	bool consumed;
}

fn void Browser.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.entries.init(allocator);
	self.open = false;
	self.selected = 0;
	self.scroll = 0;
	self.consumed = false;
}

fn String Browser.parent_dir(&self)
{
	return rl::get_prev_directory_path((ZString)self.dir.ptr).str_view().copy(self.allocator);
}

fn void Browser.free_entries(&self)
{
	for (sz i = 0; i < self.entries.len(); i++)
	{
		if (((String)self.entries[i]).len) ((String)self.entries[i]).free(self.allocator);
	}
	self.entries.clear();
}

fn void Browser.destroy(&self)
{
	if (((String)self.dir).len) ((String)self.dir).free(self.allocator);
	self.free_entries();
	self.entries.free();
}

fn void Browser.scan(&self)
{
	self.free_entries();
	PathList? list = path::ls(self.allocator, self.dir, no_dirs: false, recursive: false, relative: false);
	if (catch err = list) return;
	foreach (Path entry : list)
	{
		if (path::is_dir(entry)) self.entries.push(entry.copy(self.allocator));
	}
	for (sz i = 1; i < self.entries.len(); i++)
	{
		sz j = i;
		while (j > 0 && ((String)self.entries[j - 1]).compare_to((String)self.entries[j]) > 0)
		{
			self.entries.swap(j - 1, j);
			j--;
		}
	}
}

fn void Browser.navigate(&self, String dir)
{
	if (((String)self.dir).len) ((String)self.dir).free(self.allocator);
	self.dir = (Path)dir.copy(self.allocator);
	self.scan();
	self.selected = 0;
	self.scroll = 0;
}

fn void Browser.open_at(&self, String dir)
{
	self.navigate(dir);
	self.open = true;
}

fn void Browser.close(&self)
{
	self.open = false;
	self.consumed = false;
}

fn int Browser.rows(&self)
{
	return (int)self.entries.len() + 2;
}

fn void Browser.move_selection(&self, int delta)
{
	self.selected += delta;
	int last = self.rows() - 1;
	if (self.selected < 0) self.selected = 0;
	if (self.selected > last) self.selected = last;

	if (self.selected < self.scroll) self.scroll = self.selected;
	if (self.selected >= self.scroll + VISIBLE_ROWS) self.scroll = self.selected - VISIBLE_ROWS + 1;
}

fn bool Browser.update(&self, keymap::Keymap* keymap)
{
	if (!self.open) return false;
	self.consumed = false;

	if (keymap.pressed((int)commands::CommandId.LIST_DOWN, commands::CTX_BROWSER))
	{
		self.consumed = true;
		self.move_selection(1);
	}
	if (keymap.pressed((int)commands::CommandId.LIST_UP, commands::CTX_BROWSER))
	{
		self.consumed = true;
		self.move_selection(-1);
	}

	if (keymap.pressed((int)commands::CommandId.OVERLAY_CLOSE, commands::CTX_BROWSER))
	{
		self.consumed = true;
		self.open = false;
		return false;
	}
	if (keymap.pressed((int)commands::CommandId.BROWSER_PARENT, commands::CTX_BROWSER))
	{
		self.consumed = true;
		self.navigate(self.parent_dir());
		return false;
	}
	if (keymap.pressed((int)commands::CommandId.LIST_ACCEPT, commands::CTX_BROWSER))
	{
		self.consumed = true;
		if (self.selected == 0)
		{
			self.open = false;
			return true;
		}
		if (self.selected == 1)
		{
			self.navigate(self.parent_dir());
			return false;
		}
		int index = self.selected - 2;
		if (index >= 0 && index < (int)self.entries.len())
		{
			self.navigate((String)self.entries[(sz)index]);
		}
	}
	return false;
}

fn String Browser.row_label(&self, int index)
{
	if (index == 0) return "[Open this folder]";
	if (index == 1) return "..";
	Path entry = self.entries[(sz)(index - 2)];
	return rl::get_file_name((ZString)entry.ptr).str_view();
}

fn void Browser.draw(&self, git::GitStatus* git_status)
{
	if (!self.open) return;

	int width            = ui::px(BROWSER_WIDTH);
	int height           = ui::px(BROWSER_HEIGHT);
	int row_h            = ui::px(ROW_HEIGHT);
	int x                = (rl::get_screen_width() - width) / 2;
	int y                = (rl::get_screen_height() - height) / 2;
	Rect panel           = { .x = (float)x, .y = (float)y, .width = (float)width, .height = (float)height };
	ui::PanelStyle style = ui::panel_style();
	ui::panel_draw(panel, style);
	ui::panel_header_draw(
		ui::font(),
		ui::panel_header_rect(panel, (float)ui::px(28)),
		(String)self.dir,
		(float)ui::tpx(16),
		style
	);

	ui::ListRowStyle row_style = ui::list_row_style();
	int last                   = math::min(self.scroll + VISIBLE_ROWS, self.rows());
	for (int i = self.scroll; i < last; i++)
	{
		int row_y = y + ui::px(36) + (i - self.scroll) * row_h;
		Rect row_rect = {
			.x = (float)(x + ui::px(4)),
			.y = (float)(row_y - ui::px(2)),
			.width = (float)(width - ui::px(8)),
			.height = (float)row_h,
		};
		ui::ControlState row_state = ui::control_state_from({ .selected = i == self.selected });
		RLColor row_fill           = ui::list_row_fill(row_state, row_style);
		if (row_fill[3] != 0) ui::row(row_rect, row_fill);
		String label = self.row_label(i);
		ui::ListRowLeadingLayout leading = ui::list_row_leading_layout(
			row_rect,
			(float)ui::px(6),
			(float)ui::px(2),
			(float)ui::px(16),
			(float)ui::px(8),
			(float)ui::px(4),
			true
		);
		bool has_icon = icons::draw_folder(false, leading.leading, theme::current().icon_tint);
		if (!has_icon)
		{
			leading = ui::list_row_leading_layout(
				row_rect,
				(float)ui::px(6),
				(float)ui::px(2),
				(float)ui::px(16),
				(float)ui::px(8),
				(float)ui::px(4),
				false
			);
		}
		ui::text_draw(
			ui::font(),
			label,
			leading.label.x,
			leading.label.y,
			(float)ui::tpx(16),
			theme::current().panel_text
		);
		if (i >= 2)
		{
			git::GitEntry* entry = git::status_entry(git_status, (String)self.entries[(sz)(i - 2)]);
			if (entry)
			{
				char badge = git::entry_badge(entry);
				if (badge != ' ')
				{
					char[2] text = { badge, 0 };
					rl::draw_text_ex(
						ui::font(),
						(ZString)&text[0],
						{ (float)(x + width - ui::px(28)), (float)row_y },
						(float)ui::tpx(14),
						0.0f,
						git::entry_color(entry)
					);
				}
			}
		}
	}

	ui::footer_draw(
		ui::font(),
		ui::footer_rect(panel, (float)ui::px(28)),
		"Enter: open/select    Backspace: up    Esc: cancel",
		(float)ui::tpx(14)
	);
}