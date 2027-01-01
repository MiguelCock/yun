module yun::browser;

import raylib6::rl;
import std::collections::list;
import std::io::path;
import std::math;
import yun::commands;
import yun::git;
import yun::icons;
import yun::input;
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
	ui::HoldRepeat hold;
}

fn void Browser.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.entries.init(allocator);
	self.open = false;
	self.selected = 0;
	self.scroll = 0;
	self.consumed = false;
	self.hold = ui::hold_repeat();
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
	self.hold.stop();
}

fn void Browser.navigate_parent(&self)
{
	String parent = self.parent_dir();
	self.navigate(parent);
	if (parent.len) parent.free(self.allocator);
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
	self.hold.stop();
}

fn int Browser.rows(&self)
{
	return (int)self.entries.len() + 2;
}

fn Rect Browser.panel_rect(&self)
{
	int width  = ui::px(BROWSER_WIDTH);
	int height = ui::px(BROWSER_HEIGHT);
	int x      = (rl::get_screen_width() - width) / 2;
	int y      = (rl::get_screen_height() - height) / 2;
	return { .x = (float)x, .y = (float)y, .width = (float)width, .height = (float)height };
}

fn ui::ScrollList Browser.list_scroll(&self)
{
	Rect panel  = self.panel_rect();
	float row_h = (float)ui::px(ROW_HEIGHT);
	return {
		.bounds = {
			.x = panel.x + (float)ui::px(4),
			.y = panel.y + (float)ui::px(36) - (float)ui::px(2),
			.width = panel.width - (float)ui::px(8),
			.height = row_h * (float)VISIBLE_ROWS,
		},
		.row_height = row_h,
		.row_count = self.rows(),
		.scroll = self.scroll,
	};
}

fn void Browser.clamp_scroll(&self)
{
	ui::ScrollList list = self.list_scroll();
	list.ensure_visible(self.selected);
	self.scroll = list.scroll;
}

fn void Browser.set_selected(&self, int index)
{
	int last = self.rows() - 1;
	if (index < 0) index = 0;
	if (index > last) index = last;
	self.selected = index;
	self.clamp_scroll();
}

fn void Browser.move_selection(&self, int delta)
{
	self.set_selected(self.selected + delta);
}

fn bool Browser.activate_selected(&self)
{
	if (self.selected == 0)
	{
		self.hold.stop();
		self.open = false;
		return true;
	}
	if (self.selected == 1)
	{
		self.navigate_parent();
		return false;
	}
	int index = self.selected - 2;
	if (index >= 0 && index < (int)self.entries.len())
	{
		self.navigate((String)self.entries[(sz)index]);
	}
	return false;
}

fn int Browser.row_at(&self, RLVector2 mouse)
{
	ui::ScrollList list = self.list_scroll();
	return list.row_at(mouse);
}

fn bool Browser.update(&self, keymap::Keymap* keymap, double now)
{
	if (!self.open) return false;
	self.consumed = false;

	bool down_held = keymap.held((int)commands::CommandId.LIST_DOWN, commands::CTX_BROWSER);
	bool up_held   = keymap.held((int)commands::CommandId.LIST_UP, commands::CTX_BROWSER);
	if (keymap.pressed((int)commands::CommandId.LIST_DOWN, commands::CTX_BROWSER))
	{
		self.consumed = true;
		self.move_selection(1);
		self.hold.start(1, now);
	}
	else if (keymap.pressed((int)commands::CommandId.LIST_UP, commands::CTX_BROWSER))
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

	if (keymap.pressed((int)commands::CommandId.OVERLAY_CLOSE, commands::CTX_BROWSER))
	{
		self.consumed = true;
		self.hold.stop();
		self.open = false;
		return false;
	}
	if (keymap.pressed((int)commands::CommandId.BROWSER_PARENT, commands::CTX_BROWSER))
	{
		self.consumed = true;
		self.navigate_parent();
		return false;
	}
	if (keymap.pressed((int)commands::CommandId.LIST_PAGE_DOWN, commands::CTX_BROWSER))
	{
		self.consumed = true;
		self.move_selection(self.list_scroll().visible_rows());
	}
	if (keymap.pressed((int)commands::CommandId.LIST_PAGE_UP, commands::CTX_BROWSER))
	{
		self.consumed = true;
		self.move_selection(-self.list_scroll().visible_rows());
	}
	if (input::key_pressed(rl::RLKeyboardKey.HOME))
	{
		self.consumed = true;
		self.set_selected(0);
	}
	if (input::key_pressed(rl::RLKeyboardKey.END))
	{
		self.consumed = true;
		self.set_selected(self.rows() - 1);
	}
	if (keymap.pressed((int)commands::CommandId.LIST_ACCEPT, commands::CTX_BROWSER))
	{
		self.consumed = true;
		self.hold.stop();
		return self.activate_selected();
	}

	RLVector2 mouse     = input::mouse_position();
	ui::ScrollList list = self.list_scroll();
	if (list.handle_wheel(mouse, input::mouse_wheel_move()))
	{
		self.consumed = true;
		self.scroll = list.scroll;
		int visible = list.visible_rows();
		if (visible > 0)
		{
			int last_visible = self.scroll + visible - 1;
			if (self.selected < self.scroll) self.selected = self.scroll;
			if (self.selected > last_visible) self.selected = last_visible;
		}
		int last = self.rows() - 1;
		if (self.selected < 0) self.selected = 0;
		if (self.selected > last) self.selected = last;
	}
	if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
	{
		int row = list.row_at(mouse);
		if (row >= 0)
		{
			self.consumed = true;
			self.hold.stop();
			self.set_selected(row);
			return self.activate_selected();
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

	Rect panel           = self.panel_rect();
	ui::PanelStyle style = ui::panel_style();
	ui::panel_draw(panel, style);
	ui::panel_header_draw(
		ui::font(),
		ui::panel_header_rect(panel, (float)ui::px(28)),
		(String)self.dir,
		ui::type_label(),
		style
	);

	ui::ScrollList list = self.list_scroll();
	RLVector2 mouse     = input::mouse_position();
	bool pressed        = input::mouse_button_down(rl::RLMouseButton.LEFT);
	int hover_row       = list.row_at(mouse);
	if (hover_row >= 0) ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	ui::ListRowStyle row_style = ui::list_row_style();
	int visible                = list.visible_rows();
	for (int slot = 0; slot < visible; slot++)
	{
		int i = self.scroll + slot;
		if (i >= self.rows()) break;
		Rect row_rect = list.row_rect(i);
		ui::ControlState row_state = ui::control_state_from(
			{
				.hovered = i == hover_row && i != self.selected,
				.pressed = i == hover_row && i != self.selected && pressed,
				.selected = i == self.selected,
			}
		);
		RLColor row_fill = ui::list_row_fill(row_state, row_style);
		if (row_fill[3] != 0) ui::row(row_rect, row_fill);
		String label = self.row_label(i);
		ui::ListRowLeadingLayout leading = ui::list_row_leading_layout(
			row_rect,
			(float)ui::px(6),
			(float)ui::px(4),
			icons::icon_size(ui::ICON_BODY),
			(float)ui::px(8),
			(float)ui::px(4),
			true
		);
		bool selected     = i == self.selected;
		RLColor icon_tint = selected ? row_style.text_selected : theme::current().icon_tint;
		bool has_icon     = icons::draw_folder(false, leading.leading, icon_tint);
		if (!has_icon)
		{
			leading = ui::list_row_leading_layout(
				row_rect,
				(float)ui::px(6),
				(float)ui::px(4),
				icons::icon_size(ui::ICON_BODY),
				(float)ui::px(8),
				(float)ui::px(4),
				false
			);
		}
		ui::text_draw(
			ui::font(),
			label,
			leading.label.x,
			ui::text_center_y(row_rect, ui::type_label()),
			ui::type_label(),
			ui::list_row_text_color(row_state, row_style)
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
					ui::text_draw_ex(
						ui::font(),
						(ZString)&text[0],
						{ panel.x + panel.width - (float)ui::px(28), row_rect.y + (float)ui::px(2) },
						ui::type_small(),
						0.0f,
						git::entry_color(entry)
					);
				}
			}
		}
	}
	if (visible > 0 && list.row_count > visible)
	{
		Rect track = {
			.x = panel.x + panel.width - (float)ui::px(5),
			.y = list.bounds.y,
			.width = (float)ui::px(3),
			.height = list.bounds.height,
		};
		list.draw_scrollbar(track);
	}

	ui::footer_draw(
		ui::font(),
		ui::footer_rect(panel, (float)ui::px(28)),
		"Enter: open/select    Backspace: up    Esc: cancel",
		ui::type_small()
	);
}