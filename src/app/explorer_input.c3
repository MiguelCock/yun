module yun;

import raylib6::rl;
import std::math;
import yun::card;
import yun::editor;
import yun::input;
import yun::project;
import yun::ui;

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