module yun;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::canvas;
import yun::card;
import yun::editor;
import yun::icons;
import yun::input;
import yun::project;
import yun::theme;
import yun::topbar;
import yun::ui;

const float EXPLORER_WIDTH         = 260.0f;
const float EXPLORER_HEADER_HEIGHT = 32.0f;
const float EXPLORER_ROW_HEIGHT    = 24.0f;
const float EXPLORER_INDENT        = 12.0f;
const double EXPLORER_DOUBLE_CLICK = 0.35;

enum ExplorerRowKind : int
{
	FOLDER,
	FILE,
}

struct ExplorerRow
{
	ExplorerRowKind kind;
	int index;
	int depth;
	bool expanded;
	bool has_children;
}

struct Explorer
{
	Allocator allocator;
	bool open;
	bool focused;
	int scroll;
	int selected_row;
	int hover_row;
	List{ExplorerRow} rows;
	String root;
	bool built;
	int built_cards_rev;
	int built_order_rev;
	int built_folders;
	int built_cards;
	uint built_collapsed_sig;
	double last_click;
	int last_click_row;
	int synced_selected;
	int synced_cluster;
}

fn void Explorer.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.open = false;
	self.focused = false;
	self.scroll = 0;
	self.selected_row = -1;
	self.hover_row = -1;
	self.rows.init(allocator);
	self.root = "";
	self.built = false;
	self.built_cards_rev = -1;
	self.built_order_rev = -1;
	self.built_folders = -1;
	self.built_cards = -1;
	self.built_collapsed_sig = 0;
	self.last_click = -10.0;
	self.last_click_row = -1;
	self.synced_selected = -2;
	self.synced_cluster = -2;
}

fn void Explorer.destroy(&self)
{
	self.rows.free();
	if (self.root.len > 0) self.root.free(self.allocator);
	self.root = "";
}

fn uint Explorer.collapsed_signature(&self, project::Project* project)
{
	uint sig = 2166136261u;
	for (int i = 0; i < (int)project.folders.len(); i++)
	{
		sig = (sig ^ (project.folders[i].collapsed ? 1u : 0u)) * 16777619u;
	}
	return sig;
}

fn void Explorer.append_folder_rows(&self, project::Project* project, int parent, int depth)
{
	for (int i = 0; i < (int)project.folders.len(); i++)
	{
		if (project.folders[i].parent != parent) continue;
		bool expanded     = !project.folders[i].collapsed;
		bool has_children = false;
		for (sz c = 0; c < project.cards.len(); c++)
		{
			if (project.cards[c].folder == i)
			{
				has_children = true;
				break;
			}
		}
		if (!has_children)
		{
			for (int f = 0; f < (int)project.folders.len(); f++)
			{
				if (project.folders[f].parent == i)
				{
					has_children = true;
					break;
				}
			}
		}
		self.rows.push(
			{
				.kind = ExplorerRowKind.FOLDER,
				.index = i,
				.depth = depth,
				.expanded = expanded,
				.has_children = has_children,
			}
		);
		if (!expanded) continue;
		self.append_folder_rows(project, i, depth + 1);
		for (sz c = 0; c < project.cards.len(); c++)
		{
			if (project.cards[c].folder != i) continue;
			self.rows.push(
				{
					.kind = ExplorerRowKind.FILE,
					.index = (int)c,
					.depth = depth + 1,
					.expanded = false,
					.has_children = false,
				}
			);
		}
	}
}

fn void Explorer.rebuild_rows(&self, project::Project* project)
{
	self.rows.clear();
	self.append_folder_rows(project, project::ROOT_FOLDER, 0);
	for (sz c = 0; c < project.cards.len(); c++)
	{
		if (project.cards[c].folder != project::ROOT_FOLDER) continue;
		self.rows.push(
			{
				.kind = ExplorerRowKind.FILE,
				.index = (int)c,
				.depth = 0,
				.expanded = false,
				.has_children = false,
			}
		);
	}
	self.built = true;
	self.built_cards_rev = project.cards_revision;
	self.built_order_rev = project.order_revision;
	self.built_folders = (int)project.folders.len();
	self.built_cards = (int)project.cards.len();
	self.built_collapsed_sig = self.collapsed_signature(project);
}

fn void Explorer.sync_from_project(&self, project::Project* project)
{
	if (project.selected == self.synced_selected && project.selected_cluster == self.synced_cluster) return;
	self.synced_selected = project.selected;
	self.synced_cluster = project.selected_cluster;
	if (project.selected_cluster >= 0)
	{
		int row = self.find_folder_row(project, project.selected_cluster);
		if (row >= 0) self.selected_row = row;
		return;
	}
	if (project.selected >= 0)
	{
		int row = self.find_file_row(project.selected);
		if (row >= 0) self.selected_row = row;
	}
}

fn void Explorer.ensure_rows(&self, project::Project* project)
{
	String root = (String)project.root;
	if (!self.built || self.root.compare_to(root) != 0)
	{
		if (self.root.len > 0) self.root.free(self.allocator);
		self.root = root.copy(self.allocator);
		self.built = false;
		self.scroll = 0;
		self.selected_row = -1;
		self.synced_selected = -2;
		self.synced_cluster = -2;
	}
	if (self.built && self.built_cards_rev == project.cards_revision && self.built_order_rev == project.order_revision
		&& self.built_folders == (int)project.folders.len()
		&& self.built_cards == (int)project.cards.len()
		&& self.built_collapsed_sig == self.collapsed_signature(
		project
	))
	{
		self.sync_from_project(project);
		return;
	}
	self.rebuild_rows(project);
	if (self.rows.len() == 0)
	{
		self.selected_row = -1;
		self.scroll = 0;
		return;
	}
	if (self.selected_row < 0 || self.selected_row >= (int)self.rows.len())
	{
		self.selected_row = 0;
		for (int i = 0; i < (int)self.rows.len(); i++)
		{
			ExplorerRow row = self.rows[(sz)i];
			if (row.kind == ExplorerRowKind.FILE && (row.index == project.selected || row.index == project.focused))
			{
				self.selected_row = i;
				break;
			}
		}
	}
	self.sync_from_project(project);
}

fn float Explorer.width(&self)
{
	Rect content = topbar::content_rect();
	float w      = ui::pxf(EXPLORER_WIDTH);
	float limit  = content.width * 0.45f;
	return w < limit ? w : limit;
}

fn Rect Explorer.panel_rect(&self)
{
	Rect content = topbar::content_rect();
	return { .x = content.x, .y = content.y, .width = self.width(), .height = content.height };
}

fn bool Explorer.contains_screen(&self, RLVector2 point)
{
	return self.open && ui::pointer_in(self.panel_rect(), point);
}

fn ui::ScrollList Explorer.list_for(&self, project::Project* project)
{
	self.ensure_rows(project);
	Rect panel     = self.panel_rect();
	float header_h = ui::pxf(EXPLORER_HEADER_HEIGHT);
	Rect area = {
		.x = panel.x + 2.0f,
		.y = panel.y + header_h,
		.width = math::max(0.0f, panel.width - 4.0f),
		.height = math::max(0.0f, panel.height - header_h),
	};
	ui::ScrollList list = {
		.bounds = area,
		.row_height = ui::pxf(EXPLORER_ROW_HEIGHT),
		.row_count = (int)self.rows.len(),
		.scroll = self.scroll,
	};
	list.clamp();
	return list;
}

fn Rect explorer_disclosure_rect(Rect row_rect, ExplorerRow row)
{
	float size = ui::pxf(16.0f);
	return {
		.x = row_rect.x + ui::pxf(5.0f) + (float)row.depth * ui::pxf(EXPLORER_INDENT),
		.y = row_rect.y + (row_rect.height - size) * 0.5f,
		.width = size,
		.height = size,
	};
}

fn int Explorer.find_folder_row(&self, project::Project* project, int folder)
{
	for (int i = 0; i < (int)self.rows.len(); i++)
	{
		ExplorerRow row = self.rows[(sz)i];
		if (row.kind == ExplorerRowKind.FOLDER && row.index == folder) return i;
	}
	return -1;
}

fn int Explorer.find_file_row(&self, int card)
{
	for (int i = 0; i < (int)self.rows.len(); i++)
	{
		ExplorerRow row = self.rows[(sz)i];
		if (row.kind == ExplorerRowKind.FILE && row.index == card) return i;
	}
	return -1;
}

fn void explorer_center_on_rect(App* app, Rect r)
{
	if (r.width <= 0.0f || r.height <= 0.0f) return;
	RLVector2 center = { r.x + r.width * 0.5f, r.y + r.height * 0.5f };
	app.canvas.target.target = center;
	app.canvas.camera.target = center;
}

fn void Explorer.select_row_preview(&self, App* app, int row_index)
{
	if (!self.open || row_index < 0 || row_index >= (int)self.rows.len()) return;
	project::Project* project = app.project;
	if (row_index >= project.cards.len() + (int)project.folders.len()) return;
	ExplorerRow row = self.rows[(sz)row_index];
	if (row.kind == ExplorerRowKind.FILE)
	{
		if (row.index < 0 || row.index >= (int)project.cards.len()) return;
		project.clear_selection();
		project.reveal_card(row.index);
		project.focus(row.index);
		project.select_card(row.index);
		self.synced_selected = project.selected;
		self.synced_cluster = project.selected_cluster;
		explorer_center_on_rect(app, project.cards[(sz)row.index].rect);
	}
	else
	{
		if (row.index < 0 || row.index >= (int)project.folders.len()) return;
		project.clear_selection();
		project.select_folder(row.index);
		self.synced_selected = project.selected;
		self.synced_cluster = project.selected_cluster;
		explorer_center_on_rect(app, project.cluster_visual_bounds(row.index));
	}
}

fn void Explorer.activate_file(&self, App* app, int card, bool edit)
{
	project::Project* project = app.project;
	if (card < 0 || card >= (int)project.cards.len()) return;
	project.clear_selection();
	project.reveal_card(card);
	project.focus(card);
	project.select_card(card);
	self.synced_selected = project.selected;
	self.synced_cluster = project.selected_cluster;
	FileCard* fc = &project.cards[(sz)card];
	editor::ensure_buffer(fc, project.allocator);
	explorer_center_on_rect(app, fc.rect);
	int row = self.find_file_row(card);
	if (row >= 0)
	{
		self.selected_row = row;
		ui::ScrollList list = self.list_for(project);
		list.ensure_visible(row);
		self.scroll = list.scroll;
	}
	if (edit && fc.buffer)
	{
		project.editing = true;
		*app.ui_mode = UiMode.EDIT;
		*app.edit_grace_frames = 2;
	}
}

fn void Explorer.toggle_folder_row(&self, App* app, int row_index)
{
	if (!self.open || row_index < 0 || row_index >= (int)self.rows.len()) return;
	ExplorerRow row = self.rows[(sz)row_index];
	if (row.kind != ExplorerRowKind.FOLDER) return;
	project::Project* project = app.project;
	if (row.index < 0 || row.index >= (int)project.folders.len()) return;
	project.toggle_collapse(row.index);
	self.built = false;
	self.ensure_rows(project);
	int found = self.find_folder_row(project, row.index);
	self.selected_row = found >= 0 ? found : (int)math::clamp((float)row_index, 0.0f, (float)self.rows.len() - 1.0f);
	ui::ScrollList list = self.list_for(project);
	list.ensure_visible(self.selected_row);
	self.scroll = list.scroll;
}

fn void Explorer.select_folder_row(&self, App* app, int row_index)
{
	if (!self.open || row_index < 0 || row_index >= (int)self.rows.len()) return;
	ExplorerRow row = self.rows[(sz)row_index];
	if (row.kind != ExplorerRowKind.FOLDER) return;
	project::Project* project = app.project;
	if (row.index < 0 || row.index >= (int)project.folders.len()) return;
	project.clear_selection();
	project.select_folder(row.index);
	self.synced_selected = project.selected;
	self.synced_cluster = project.selected_cluster;
	self.selected_row = row_index;
	explorer_center_on_rect(app, project.cluster_visual_bounds(row.index));
}

fn void Explorer.set_open(&self, App* app, bool open)
{
	if (open && app && app.git_panel && app.git_panel.visible)
	{
		app.git_panel.close();
		if (app.ui_mode && *app.ui_mode == UiMode.SCM && app.scm_saved_mode)
		{
			*app.ui_mode = *app.scm_saved_mode;
		}
	}
	self.open = open;
	if (!open)
	{
		self.focused = false;
		self.hover_row = -1;
		focus_layout_sync(app);
		return;
	}
	self.focused = true;
	self.ensure_rows(app.project);
	int current = app.project.selected >= 0 ? app.project.selected : app.project.focused;
	int row     = self.find_file_row(current);
	if (row < 0 && app.project.selected_cluster >= 0)
	{
		row = self.find_folder_row(app.project, app.project.selected_cluster);
	}
	if (row >= 0) self.selected_row = row;
	ui::ScrollList list = self.list_for(app.project);
	list.ensure_visible(self.selected_row);
	self.scroll = list.scroll;
	focus_layout_sync(app);
}

fn void Explorer.toggle(&self, App* app)
{
	self.set_open(app, !self.open);
}

fn void Explorer.update_input(&self, App* app, RLVector2 mouse, double now)
{
	if (!self.open) return;
	project::Project* project = app.project;
	ui::ScrollList list       = self.list_for(project);
	list.clamp();
	self.scroll = list.scroll;
	self.hover_row = list.row_at(mouse);
	bool inside       = ui::pointer_in(self.panel_rect(), mouse);
	bool left_pressed = input::mouse_button_pressed(rl::RLMouseButton.LEFT);
	if (inside)
	{
		float wheel = input::mouse_wheel_move();
		if (wheel != 0.0f)
		{
			int notches = (int)wheel;
			if (notches != 0)
			{
				list.scroll_by(-notches * 3);
				self.scroll = list.scroll;
			}
		}
	}
	if (left_pressed)
	{
		if (!inside)
		{
			self.focused = false;
			return;
		}
		self.focused = true;
		if (self.hover_row < 0) return;
		int row_index = self.hover_row;
		bool dbl      = self.last_click_row == row_index && now - self.last_click <= EXPLORER_DOUBLE_CLICK;
		self.last_click = now;
		self.last_click_row = row_index;
		ExplorerRow row = self.rows[(sz)row_index];
		if (row.kind == ExplorerRowKind.FOLDER)
		{
			self.selected_row = row_index;
			Rect row_rect = list.row_rect(row_index);
			if (dbl || ui::pointer_in(explorer_disclosure_rect(row_rect, row), mouse))
			{
				self.toggle_folder_row(app, row_index);
			}
			else
			{
				self.select_folder_row(app, row_index);
			}
		}
		else
		{
			self.selected_row = row_index;
			self.activate_file(app, row.index, dbl);
		}
	}
}

fn void Explorer.move_selection(&self, App* app, int delta)
{
	if (self.rows.len() == 0) return;
	ui::ScrollList list = self.list_for(app.project);
	int current         = self.selected_row < 0 ? 0 : self.selected_row;
	int row             = current + delta;
	if (row < 0) row = 0;
	if (row >= (int)self.rows.len()) row = (int)self.rows.len() - 1;
	self.selected_row = row;
	list.ensure_visible(row);
	self.scroll = list.scroll;
	self.select_row_preview(app, row);
}

fn int Explorer.parent_row(&self, project::Project* project, ExplorerRow row)
{
	int parent = project::ROOT_FOLDER;
	if (row.kind == ExplorerRowKind.FOLDER)
	{
		if (row.index < 0 || row.index >= (int)project.folders.len()) return -1;
		parent = project.folders[(sz)row.index].parent;
	}
	else
	{
		if (row.index < 0 || row.index >= (int)project.cards.len()) return -1;
		parent = project.cards[(sz)row.index].folder;
	}
	if (parent == project::ROOT_FOLDER) return -1;
	return self.find_folder_row(project, parent);
}

fn void Explorer.handle_keys(&self, App* app, double now)
{
	if (!self.open || !self.focused) return;
	project::Project* project = app.project;
	ui::ScrollList list       = self.list_for(project);
	list.clamp();
	self.scroll = list.scroll;
	if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		self.focused = false;
		return;
	}
	if (self.rows.len() == 0) return;
	if (input::key_pressed_repeat(rl::RLKeyboardKey.UP))
	{
		self.move_selection(app, -1);
	}
	else if (input::key_pressed_repeat(rl::RLKeyboardKey.DOWN))
	{
		self.move_selection(app, 1);
	}
	else if (input::key_pressed(rl::RLKeyboardKey.PAGE_UP))
	{
		self.move_selection(app, -10);
	}
	else if (input::key_pressed(rl::RLKeyboardKey.PAGE_DOWN))
	{
		self.move_selection(app, 10);
	}
	else if (input::key_pressed(rl::RLKeyboardKey.HOME))
	{
		self.move_selection(app, -((int)self.rows.len()));
	}
	else if (input::key_pressed(rl::RLKeyboardKey.END))
	{
		self.move_selection(app, (int)self.rows.len());
	}
	else if (input::key_pressed(rl::RLKeyboardKey.LEFT))
	{
		if (self.selected_row < 0 || self.selected_row >= (int)self.rows.len()) return;
		ExplorerRow row = self.rows[(sz)self.selected_row];
		if (row.kind == ExplorerRowKind.FOLDER && row.expanded)
		{
			self.toggle_folder_row(app, self.selected_row);
		}
		else
		{
			int parent = self.parent_row(project, row);
			if (parent >= 0)
			{
				self.selected_row = parent;
				ui::ScrollList l = self.list_for(project);
				l.ensure_visible(parent);
				self.scroll = l.scroll;
			}
		}
	}
	else if (input::key_pressed(rl::RLKeyboardKey.RIGHT))
	{
		if (self.selected_row < 0 || self.selected_row >= (int)self.rows.len()) return;
		ExplorerRow row = self.rows[(sz)self.selected_row];
		if (row.kind == ExplorerRowKind.FOLDER)
		{
			if (!row.expanded)
			{
				self.toggle_folder_row(app, self.selected_row);
			}
			else if (row.has_children && self.selected_row + 1 < (int)self.rows.len())
			{
				self.move_selection(app, 1);
			}
		}
		else
		{
			self.activate_file(app, row.index, true);
		}
	}
	else if (input::key_pressed(rl::RLKeyboardKey.ENTER))
	{
		if (self.selected_row < 0 || self.selected_row >= (int)self.rows.len()) return;
		ExplorerRow row = self.rows[(sz)self.selected_row];
		if (row.kind == ExplorerRowKind.FOLDER)
		{
			self.toggle_folder_row(app, self.selected_row);
		}
		else
		{
			self.activate_file(app, row.index, true);
		}
	}
	else if (input::key_pressed(rl::RLKeyboardKey.SPACE))
	{
		if (self.selected_row < 0 || self.selected_row >= (int)self.rows.len()) return;
		ExplorerRow row = self.rows[(sz)self.selected_row];
		if (row.kind == ExplorerRowKind.FOLDER)
		{
			self.toggle_folder_row(app, self.selected_row);
		}
		else
		{
			self.activate_file(app, row.index, false);
		}
	}
}

fn void Explorer.draw(&self, App* app, RLFont font)
{
	if (!self.open) return;
	project::Project* project = app.project;
	ui::ScrollList list       = self.list_for(project);
	self.scroll = list.scroll;
	Rect panel           = self.panel_rect();
	ui::PanelStyle style = ui::panel_style();
	ui::panel_draw(panel, style);
	float scale = ui::scale();
	float ts    = ui::text_scale();
	Rect header = ui::panel_header_rect(panel, EXPLORER_HEADER_HEIGHT * scale);
	ui::panel_header_surface(header, style);
	icons::draw(
		icons::IconKind.EXPLORER,
		{
			.x = header.x + ui::pxf(10.0f),
			.y = header.y + (header.height - ui::pxf(16.0f)) * 0.5f,
			.width = ui::pxf(16.0f),
			.height = ui::pxf(16.0f)
		},
		theme::current().panel_header
	);
	@pool()
	{
		String title = string::format(tmem, "Explorer (%d)", (long)project.cards.len());
		ui::text_draw(
			font,
			title,
			header.x + ui::pxf(34.0f),
			header.y + (header.height - 14.0f * ts) * 0.5f,
			14.0f * ts,
			theme::current().panel_header
		);
	};
	ui::separator_h(
		{
			.x = header.x + 2.0f,
			.y = header.y + header.height - 1.0f,
			.width = header.width - 4.0f,
			.height = 1.0f,
		}
	);
	Rect list_area = list.bounds;
	if (list_area.width <= 0.0f || list_area.height <= 0.0f) return;
	if (self.rows.len() == 0)
	{
		ui::empty_state(font, list_area, "No files", "Open a project to browse folders and files");
		return;
	}
	int visible = list.visible_rows();
	rl::begin_scissor_mode((int)list_area.x, (int)list_area.y, (int)list_area.width, (int)list_area.height);
	Theme* t = theme::current();
	for (int slot = 0; slot < visible; slot++)
	{
		int row_index = list.scroll + slot;
		if (row_index >= (int)self.rows.len()) break;
		ExplorerRow row = self.rows[(sz)row_index];
		Rect row_rect   = list.row_rect(row_index);
		bool selected   = row_index == self.selected_row;
		bool hovered    = row_index == self.hover_row;
		bool is_canvas  = row.kind == ExplorerRowKind.FILE
			&& (row.index == project.selected || row.index == project.focused);
		RLColor row_bg  = selected
			? t.panel_selected
			: (hovered ? t.control_hover : (is_canvas ? t.control_hover : (RLColor) { }));
		if (row_bg[3] != 0)
		{
			RLColor fill = row_bg;
			if (selected) fill = t.panel_selected;
			ui::row(row_rect, fill);
		}
		RLColor text_color = selected ? t.selection_text : t.panel_text;
		float base_x       = row_rect.x + ui::pxf(5.0f) + (float)row.depth * ui::pxf(EXPLORER_INDENT);
		float icon_size    = icons::icon_size(16);
		float row_mid_y    = row_rect.y + (row_rect.height - icon_size) * 0.5f;
		if (row.kind == ExplorerRowKind.FOLDER)
		{
			Rect chev = explorer_disclosure_rect(row_rect, row);
			if (row.has_children)
			{
				icons::draw(
					row.expanded ? icons::IconKind.CHEVRON_DOWN : icons::IconKind.CHEVRON_RIGHT,
					{
						.x = chev.x + ui::pxf(3.0f),
						.y = chev.y + ui::pxf(3.0f),
						.width = ui::pxf(10.0f),
						.height = ui::pxf(10.0f)
					},
					selected ? text_color : t.panel_dim
				);
			}
			Rect folder_icon = {
				.x = base_x + ui::pxf(18.0f),
				.y = row_mid_y,
				.width = icon_size,
				.height = icon_size
			};
			card::ColorTag tag = project.folders[(sz)row.index].color;
			RLColor icon_color = tag != card::ColorTag.NONE
				? theme::ensure_contrast(card::color_tag_color(tag), selected ? t.panel_selected : t.panel_bg, 2.5f)
				: (selected ? text_color : t.icon_tint);
			icons::draw_folder(row.expanded, folder_icon, icon_color);
			String name  = rl::get_file_name((ZString)project.folders[(sz)row.index].path.ptr).str_view();
			float text_x = base_x + ui::pxf(18.0f) + icon_size + ui::pxf(6.0f);
			float max_w  = list_area.x + list_area.width - ui::pxf(14.0f) - text_x;
			if (max_w > 0.0f)
			{
				String shown = ui::elide_text(font, name, 13.0f * ts, max_w);
				if (shown.len > 0) ui::text_draw(
					font,
					shown,
					text_x,
					row_rect.y + (row_rect.height - 13.0f * ts) * 0.5f,
					13.0f * ts,
					text_color
				);
			}
			if (tag != card::ColorTag.NONE)
			{
				RLColor dot_color = theme::ensure_contrast(
					card::color_tag_color(tag),
					selected ? t.panel_selected : t.panel_bg,
					2.0f
				);
				rl::draw_circle_v(
					{ list_area.x + list_area.width - ui::pxf(10.0f), row_rect.y + row_rect.height * 0.5f },
					ui::pxf(3.2f),
					dot_color
				);
			}
		}
		else
		{
			Rect file_icon = { .x = base_x + ui::pxf(18.0f), .y = row_mid_y, .width = icon_size, .height = icon_size };

			FileCard* fc       = &project.cards[(sz)row.index];
			card::ColorTag tag = fc.color;
			RLColor icon_color = tag != card::ColorTag.NONE
				? theme::ensure_contrast(card::color_tag_color(tag), selected ? t.panel_selected : t.panel_bg, 2.5f)
				: (selected ? text_color : t.icon_tint);
			(void)icons::draw_file((String)fc.path, file_icon, icon_color);
			float text_x = base_x + ui::pxf(18.0f) + icon_size + ui::pxf(6.0f);
			float max_w  = list_area.x + list_area.width - ui::pxf(14.0f) - text_x;
			if (max_w > 0.0f)
			{
				String shown = ui::elide_text(font, fc.name, 13.0f * ts, max_w);
				if (shown.len > 0) ui::text_draw(
					font,
					shown,
					text_x,
					row_rect.y + (row_rect.height - 13.0f * ts) * 0.5f,
					13.0f * ts,
					fc.missing ? t.panel_dim : text_color
				);
			}
			if (fc.dirty)
			{
				rl::draw_circle_v(
					{ list_area.x + list_area.width - ui::pxf(10.0f), row_rect.y + row_rect.height * 0.5f },
					ui::pxf(2.5f),
					theme::ensure_contrast(t.card_dirty, selected ? t.panel_selected : t.panel_bg, 2.0f)
				);
			}
			else if (tag != card::ColorTag.NONE)
			{
				RLColor dot_color = theme::ensure_contrast(
					card::color_tag_color(tag),
					selected ? t.panel_selected : t.panel_bg,
					2.0f
				);
				rl::draw_circle_v(
					{ list_area.x + list_area.width - ui::pxf(10.0f), row_rect.y + row_rect.height * 0.5f },
					ui::pxf(3.2f),
					dot_color
				);
			}
		}
	}
	rl::end_scissor_mode();
	if ((int)self.rows.len() > visible)
	{
		Rect track = {
			.x = list_area.x + list_area.width - ui::pxf(5.0f),
			.y = list_area.y,
			.width = ui::pxf(3.0f),
			.height = list_area.height,
		};
		list.draw_scrollbar(track);
	}
}