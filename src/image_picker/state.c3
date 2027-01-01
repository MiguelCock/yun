module yun::image_picker;

import std::io::path;
import yun::ui;

fn void ImagePicker.release_focus(&self)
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

fn ui::WidgetId ImagePicker.row_widget(&self, int index)
{
	(void)self;
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, 100 + (uint)index);
}

fn void ImagePicker.scan(&self)
{
	self.free_entries();
	String parent;
	if (path_parent(self.dir, &parent))
	{
		if (parent.len > 0 && parent.compare_to(self.dir) != 0)
		{
			self.entries.push({ .path = parent.copy(self.allocator), .dir = true, .parent = true });
		}
	}
	@pool()
	{
		PathList? listed = path::ls(tmem, (Path)self.dir, no_dirs: false, recursive: false, relative: false);
		if (catch err = listed) return;
		foreach (Path item : listed)
		{
			bool dir = path::is_dir(item);
			if (!dir && !image_path_supported((String)item)) continue;
			self.entries.push(
				{
					.path = ((String)item).copy(self.allocator),
					.dir = dir,
					.parent = false,
				}
			);
		}
		listed.free();
	};
	for (sz i = 1; i < self.entries.len(); i++)
	{
		sz j = i;
		while (j > 0 && entry_before(self.entries[j], self.entries[j - 1]))
		{
			self.entries.swap(j - 1, j);
			j--;
		}
	}
}

fn int ImagePicker.initial_selection(&self)
{
	return self.entries.len() > 0 && self.entries[0].parent ? (self.entries.len() > 1 ? 1 : 0) : 0;
}

fn bool ImagePicker.navigate(&self, String dir)
{
	if (dir.len == 0) return false;
	Path? absolute = dir.to_absolute_path(self.allocator);
	if (catch err = absolute) return false;
	if (!path::is_dir(absolute))
	{
		((String)absolute).free(self.allocator);
		return false;
	}
	if (self.dir.len) self.dir.free(self.allocator);
	self.dir = (String)absolute;
	self.preview_clear();
	self.scan();
	self.selected = self.initial_selection();
	self.scroll = 0;
	self.hold.stop();
	self.last_click_row = -1;
	self.last_click_at = 0.0;
	return true;
}

fn bool ImagePicker.open_at(&self, String dir)
{
	self.clear_result();
	bool ok = self.navigate(dir);
	if (!ok) ok = self.navigate(".");
	if (!ok) return false;
	self.open = true;
	if (self.focus_capture == 0) self.focus_capture = ui::interaction_focus_capture_overlay();
	return true;
}

fn void ImagePicker.select_path(&self, String path)
{
	for (sz i = 0; i < self.entries.len(); i++)
	{
		if (self.entries[i].path.compare_to(path) != 0) continue;
		self.selected = (int)i;
		if (self.selected < self.scroll) self.scroll = self.selected;
		if (self.selected >= self.scroll + VISIBLE_ROWS) self.scroll = self.selected - VISIBLE_ROWS + 1;
		if (self.scroll < 0) self.scroll = 0;
		return;
	}
}

fn bool ImagePicker.navigate_parent(&self)
{
	if (self.dir.len == 0) return false;
	String next;
	if (!path_parent(self.dir, &next)) return false;
	if (next.len == 0 || next.compare_to(self.dir) == 0) return false;
	String previous = self.dir.copy(self.allocator);
	bool ok         = self.navigate(next);
	if (ok) self.select_path(previous);
	previous.free(self.allocator);
	return ok;
}

fn void ImagePicker.move_selection(&self, int delta)
{
	if (self.entries.len() == 0)
	{
		self.selected = 0;
		self.scroll = 0;
		return;
	}
	int last = (int)self.entries.len() - 1;
	self.selected += delta;
	if (self.selected < 0) self.selected = 0;
	if (self.selected > last) self.selected = last;
	if (self.selected < self.scroll) self.scroll = self.selected;
	if (self.selected >= self.scroll + VISIBLE_ROWS) self.scroll = self.selected - VISIBLE_ROWS + 1;
	if (self.scroll < 0) self.scroll = 0;
}

fn String ImagePicker.selected_path(&self)
{
	if (self.selected < 0 || self.selected >= (int)self.entries.len()) return "";
	return self.entries[self.selected].path;
}

fn bool ImagePicker.selected_parent(&self)
{
	if (self.selected < 0 || self.selected >= (int)self.entries.len()) return false;
	return self.entries[self.selected].parent;
}

fn PickerAction ImagePicker.activate_selected(&self)
{
	if (self.selected < 0 || self.selected >= (int)self.entries.len()) return PickerAction.NONE;
	Entry entry = self.entries[self.selected];
	if (entry.parent)
	{
		(void)self.navigate_parent();
		return PickerAction.NONE;
	}
	if (entry.dir)
	{
		(void)self.navigate(entry.path);
		return PickerAction.NONE;
	}
	self.clear_result();
	self.result = entry.path.copy(self.allocator);
	self.preview_clear();
	self.hold.stop();
	self.open = false;
	self.release_focus();
	return PickerAction.SELECTED;
}

fn void ImagePicker.cancel(&self)
{
	self.preview_clear();
	self.open = false;
	self.release_focus();
	self.hold.stop();
	self.clear_result();
}

fn String ImagePicker.take_result(&self, Allocator allocator)
{
	if (self.result.len == 0) return "";
	String out = self.result.copy(allocator);
	self.clear_result();
	return out;
}

fn String ImagePicker.result_view(&self)
{
	return self.result;
}