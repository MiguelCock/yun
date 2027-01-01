module yun;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::project;
import yun::topbar;
import yun::ui;

const float EXPLORER_WIDTH         = 260.0f;
const float EXPLORER_HEADER_HEIGHT = 32.0f;
const float EXPLORER_ROW_HEIGHT    = 24.0f;
const float EXPLORER_INDENT        = 12.0f;
const uint EXPLORER_DOCK_BASE      = 300000;
const uint EXPLORER_ROW_BASE       = 310000;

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
	List{ExplorerRow} rows;
	String root;
	bool built;
	int built_cards_rev;
	int built_order_rev;
	int built_folders;
	int built_cards;
	uint built_collapsed_sig;
	int synced_selected;
	int synced_cluster;
	ui::InteractionScope focus_capture;
}

fn ui::WidgetId explorer_panel_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, EXPLORER_DOCK_BASE);
}

fn ui::WidgetId explorer_list_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, EXPLORER_DOCK_BASE + 1);
}

fn ui::WidgetId explorer_row_widget(int row)
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, EXPLORER_ROW_BASE + (uint)row);
}

fn void Explorer.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.open = false;
	self.focused = false;
	self.scroll = 0;
	self.selected_row = -1;
	self.rows.init(allocator);
	self.root = "";
	self.built = false;
	self.built_cards_rev = -1;
	self.built_order_rev = -1;
	self.built_folders = -1;
	self.built_cards = -1;
	self.built_collapsed_sig = 0;
	self.synced_selected = -2;
	self.synced_cluster = -2;
	self.focus_capture = 0;
}

fn void Explorer.release_focus_targets(&self)
{
	if (self.focus_capture != 0)
	{
		ui::InteractionScope top = ui::interaction_focus_scope();
		if (top == 0)
		{
			self.focus_capture = 0;
		}
		else if (top == self.focus_capture)
		{
			ui::interaction_focus_release(self.focus_capture);
			self.focus_capture = 0;
		}
	}
	ui::interaction_unregister_target_prefix("explorer");
}

fn void Explorer.destroy(&self)
{
	self.release_focus_targets();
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

fn Rect explorer_content_rect()
{
	Rect content = topbar::content_rect();
	if (content.width <= 0.0f || content.height <= 0.0f)
	{
		content = topbar::content_rect_for(topbar::position(), 1280.0f, 720.0f);
	}
	return content;
}

fn float Explorer.width(&self)
{
	Rect content = explorer_content_rect();
	float w      = ui::pxf(EXPLORER_WIDTH);
	float limit  = content.width * 0.45f;
	return w < limit ? w : limit;
}

fn Rect Explorer.panel_rect(&self)
{
	Rect content = explorer_content_rect();
	return { .x = content.x, .y = content.y, .width = self.width(), .height = content.height };
}

fn bool Explorer.contains_screen(&self, RLVector2 point)
{
	return self.open && ui::pointer_in(self.panel_rect(), point);
}

fn void Explorer.register_targets(&self, project::Project* project)
{
	ui::interaction_unregister_target_prefix("explorer");
	if (!self.open) return;
	ui::ScrollList list = self.list_for(project);
	ui::interaction_register_target(explorer_panel_widget(), "explorer", self.panel_rect());
	ui::interaction_register_target(explorer_list_widget(), "explorer.list", list.bounds);
	int visible = list.visible_rows();
	int last    = math::min(list.scroll + visible, (int)self.rows.len());
	for (int i = list.scroll; i < last; i++)
	{
		ui::interaction_register_target_indexed(explorer_row_widget(i), "explorer.row.", i, list.row_rect(i));
	}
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