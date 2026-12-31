module yun::project;

import raylib6::rl;
import std::math;
import yun::ui;
fn void Project.rebuild_all_folder_bounds(&self)
{
	int nf = (int)self.folders.len();
	if (nf == 0) return;
	@pool()
	{
		bool[] found  = alloc::new_array(tmem, bool, nf);
		float[] min_x = alloc::new_array(tmem, float, nf);
		float[] min_y = alloc::new_array(tmem, float, nf);
		float[] max_x = alloc::new_array(tmem, float, nf);
		float[] max_y = alloc::new_array(tmem, float, nf);
		for (sz i = 0; i < self.cards.len(); i++)
		{
			int folder = self.cards[i].folder;
			if (folder < 0 || folder >= nf) continue;
			Rect r   = self.cards[i].effective_rect();
			float x  = r.x;
			float y  = r.y;
			float x1 = r.x + r.width;
			float y1 = r.y + r.height;
			if (!found[folder])
			{
				min_x[folder] = x;
				min_y[folder] = y;
				max_x[folder] = x1;
				max_y[folder] = y1;
				found[folder] = true;
			}
			else
			{
				min_x[folder] = math::min(min_x[folder], x);
				min_y[folder] = math::min(min_y[folder], y);
				max_x[folder] = math::max(max_x[folder], x1);
				max_y[folder] = math::max(max_y[folder], y1);
			}
		}
		float pad   = ui::pxf(CLUSTER_PADDING);
		float title = ui::pxf(CLUSTER_TITLE_HEIGHT);
		for (int i = nf - 1; i >= 0; i--)
		{
			Rect full;
			if (found[i])
			{
				full = {
					.x = min_x[i] - pad,
					.y = min_y[i] - pad - title,
					.width = (max_x[i] - min_x[i]) + pad * 2.0f,
					.height = (max_y[i] - min_y[i]) + pad * 2.0f + title,
				};
				self.folders[i].bounds = full;
			}
			else
			{
				full = self.folders[i].bounds;
			}
			self.folders[i].bounds_valid = true;
			Rect visual = full;
			if (self.folders[i].collapsed)
			{
				Rect body = self.folders[i].body;
				if (body.width > 0.0f && body.height > 0.0f)
				{
					visual = collapsed_folder_chip_rect(full, body);
				}
				else
				{
					visual = {
						.x = full.x,
						.y = full.y,
						.width = ui::pxf(CLUSTER_COLLAPSED_WIDTH),
						.height = ui::pxf(CLUSTER_COLLAPSED_BODY),
					};
				}
			}
			int parent = self.folders[i].parent;
			if (parent < 0 || parent >= nf) continue;
			float x  = visual.x;
			float y  = visual.y;
			float x1 = visual.x + visual.width;
			float y1 = visual.y + visual.height;
			if (!found[parent])
			{
				min_x[parent] = x;
				min_y[parent] = y;
				max_x[parent] = x1;
				max_y[parent] = y1;
				found[parent] = true;
			}
			else
			{
				min_x[parent] = math::min(min_x[parent], x);
				min_y[parent] = math::min(min_y[parent], y);
				max_x[parent] = math::max(max_x[parent], x1);
				max_y[parent] = math::max(max_y[parent], y1);
			}
		}
	};
}

fn void Project.ensure_folder_bounds(&self)
{
	bool dirty = false;
	for (sz i = 0; i < self.folders.len(); i++)
	{
		if (self.folders[i].bounds_valid) continue;
		dirty = true;
		break;
	}
	if (!dirty) return;
	self.rebuild_all_folder_bounds();
}

fn void Project.toggle_collapse(&self, int index)
{
	if (index < 0 || index >= (int)self.folders.len()) return;
	if (!self.folders[index].collapsed)
	{
		Rect full = self.cluster_bounds(index);
		self.folders[index].body.x = full.x;
		self.folders[index].body.y = full.y;
	}
	if (self.folders[index].body.width <= 0.0f)
	{
		self.folders[index].body.width = ui::pxf(CLUSTER_COLLAPSED_WIDTH);
		self.folders[index].body.height = ui::pxf(CLUSTER_COLLAPSED_BODY);
	}
	bool expanding = self.folders[index].collapsed;
	self.folders[index].collapsed = !self.folders[index].collapsed;
	if (self.bounds_batch_depth > 0)
	{
		self.bounds_batch_pending = true;
	}
	else
	{
		if (expanding)
		{
			String folder_path = (String)self.folders[index].path;
			for (sz i = 0; i < self.folders.len(); i++)
			{
				if (path_is_inside(folder_path, (String)self.folders[i].path)) self.folders[i].bounds_valid = false;
			}
		}
		else
		{
			self.folders[index].bounds_valid = false;
		}
		int parent = self.folders[index].parent;
		while (parent >= 0 && parent < (int)self.folders.len())
		{
			self.folders[parent].bounds_valid = false;
			parent = self.folders[parent].parent;
		}
	}
	self.grid_dirty = true;
	self.content_bounds_valid = false;
}

fn void Project.move_cluster(&self, int index, RLVector2 delta)
{
	bool grid_clean = !self.grid_dirty;
	String root     = (String)self.folders[index].path;
	for (sz i = 0; i < self.cards.len(); i++)
	{
		if (!path_is_inside(root, (String)self.cards[i].path)) continue;
		Rect old_rect = self.cards[i].rect;
		self.cards[i].move_by(delta);
		if (grid_clean && self.card_visible((int)i))
		{
			self.grid.update_rect(old_rect, self.cards[i].rect, (int)i);
		}
	}
	for (sz i = 0; i < self.folders.len(); i++)
	{
		if (path_is_inside(root, (String)self.folders[i].path))
		{
			self.folders[i].bounds.x += delta[0];
			self.folders[i].bounds.y += delta[1];
			self.folders[i].body.x += delta[0];
			self.folders[i].body.y += delta[1];
		}
	}
	int parent = self.folders[index].parent;
	while (parent >= 0 && parent < (int)self.folders.len())
	{
		self.folders[parent].bounds_valid = false;
		parent = self.folders[parent].parent;
	}
	self.content_bounds_valid = false;
}