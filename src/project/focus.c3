module yun::project;

import raylib6::rl;
import std::collections::list;
import std::core::mem::alloc;
import std::math;
import yun::canvas;
import yun::card;
import yun::editor;
import yun::ui;

const float FOCUS_SCREEN_MARGIN = 24.0f;

fn int Project.focus(&self, int index)
{
	if (index < 0 || index >= (int)self.cards.len()) return self.focused;
	self.focused = index;
	self.selected = index;
	self.selected_cluster = -1;
	self.selection_group.clear();
	self.selection_cleared = false;
	self.cards[index].selection_anchor = self.cards[index].cursor;
	return index;
}

fn FileCard* Project.focused_card(&self)
{
	if (self.has_explicit_empty_selection() && !self.editing && self.focus_card < 0) return null;
	if (self.focused < 0 || self.focused >= (int)self.cards.len()) return null;
	return &self.cards[self.focused];
}

fn int Project.next_visible_card(&self, int from, int dir)
{
	int count = (int)self.cards.len();
	if (count == 0) return -1;
	int step    = dir >= 0 ? 1 : -1;
	int current = from;
	for (int i = 0; i < count; i++)
	{
		current += step;
		if (current < 0) current = count - 1;
		if (current >= count) current = 0;
		if (self.card_visible(current)) return current;
	}
	return -1;
}

fn FileCard* Project.selected_card(&self)
{
	if (self.selected < 0 || self.selected >= (int)self.cards.len()) return null;
	return &self.cards[self.selected];
}

fn bool Project.has_explicit_empty_selection(&self)
{
	return self.selection_cleared && self.selected < 0 && self.selected_cluster < 0 && self.selection_group.len() == 0;
}

fn void Project.clear_focused_for_empty_selection(&self)
{
	if (self.editing || self.focus_card >= 0) return;
	self.focused = -1;
}

fn void Project.select_card(&self, int index)
{
	self.selected = index;
	self.selected_cluster = -1;
	self.selection_group.clear();
	self.selection_cleared = index < 0;
	if (index < 0) self.clear_focused_for_empty_selection();
}

fn void Project.select_folder(&self, int index)
{
	self.selected = -1;
	self.selected_cluster = index;
	self.selection_group.clear();
	self.selection_cleared = false;
}

fn void Project.clear_selection(&self)
{
	self.selected = -1;
	self.selected_cluster = -1;
	self.selection_group.clear();
	self.selection_cleared = false;
}

fn void Project.clear_selection_explicit(&self)
{
	self.selected = -1;
	self.selected_cluster = -1;
	self.selection_group.clear();
	self.selection_cleared = true;
	self.clear_focused_for_empty_selection();
}

fn void Project.selection_clear_group(&self)
{
	self.selection_group.clear();
}

fn int Project.selection_count(&self)
{
	int count = 0;
	if (self.selected >= 0 && self.selected < (int)self.cards.len()) count++;
	for (sz i = 0; i < self.selection_group.len(); i++)
	{
		int index = self.selection_group[i];
		if (index < 0 || index >= (int)self.cards.len()) continue;
		if (index == self.selected) continue;
		count++;
	}
	return count;
}

fn bool Project.is_card_selected(&self, int index)
{
	if (index < 0 || index >= (int)self.cards.len()) return false;
	if (self.selected == index && self.selected_cluster < 0) return true;
	for (sz i = 0; i < self.selection_group.len(); i++)
	{
		if (self.selection_group[i] == index) return true;
	}
	return false;
}

fn void Project.selection_remove_value(&self, int index)
{
	for (sz i = 0; i < self.selection_group.len(); i++)
	{
		if (self.selection_group[i] == index)
		{
			self.selection_group.remove_at(i);
			return;
		}
	}
}

fn void Project.selection_add(&self, int index)
{
	if (index < 0 || index >= (int)self.cards.len()) return;
	self.selection_cleared = false;
	if (self.selected < 0 || self.selected >= (int)self.cards.len() || self.selected_cluster >= 0)
	{
		self.selected = index;
		self.selected_cluster = -1;
		self.selection_group.clear();
		return;
	}
	self.selected_cluster = -1;
	if (self.selected == index) return;
	sz pos = 0;
	while (pos < self.selection_group.len() && self.selection_group[pos] < index) pos++;
	if (pos < self.selection_group.len() && self.selection_group[pos] == index) return;
	self.selection_group.insert_at(pos, index);
}

fn void Project.selection_toggle(&self, int index)
{
	if (index < 0 || index >= (int)self.cards.len()) return;
	self.selection_cleared = false;
	if (!self.is_card_selected(index))
	{
		if (self.selected < 0 || self.selected >= (int)self.cards.len() || self.selected_cluster >= 0)
		{
			self.select_card(index);
			return;
		}
		self.selection_add(index);
		return;
	}
	if (index != self.selected || self.selected_cluster >= 0)
	{
		self.selection_remove_value(index);
		return;
	}
	self.selected_cluster = -1;
	if (self.selection_group.len() > 0)
	{
		self.selected = self.selection_group[0];
		self.selection_group.remove_at(0);
	}
	else
	{
		self.selected = -1;
		self.selection_cleared = true;
		self.clear_focused_for_empty_selection();
	}
}

fn void Project.selection_retain_valid(&self)
{
	for (sz i = self.selection_group.len(); i > 0; i--)
	{
		int index = self.selection_group[i - 1];
		if (index < 0 || index >= (int)self.cards.len() || index == self.selected)
		{
			self.selection_group.remove_at(i - 1);
		}
	}
	for (sz i = 1; i < self.selection_group.len(); i++)
	{
		int value = self.selection_group[i];
		sz j      = i;
		while (j > 0 && self.selection_group[j - 1] > value)
		{
			self.selection_group[j] = self.selection_group[j - 1];
			j--;
		}
		self.selection_group[j] = value;
	}
	for (sz i = self.selection_group.len(); i > 1; i--)
	{
		if (self.selection_group[i - 1] == self.selection_group[i - 2]) self.selection_group.remove_at(i - 1);
	}
}

fn void Project.selection_after_remove(&self, int index)
{
	if (self.has_explicit_empty_selection()) return;
	for (sz i = 0; i < self.selection_group.len();)
	{
		int current = self.selection_group[i];
		if (current == index)
		{
			self.selection_group.remove_at(i);
			continue;
		}
		if (current > index) self.selection_group[i] = current - 1;
		i++;
	}
	if (self.selected == index)
	{
		if (self.selection_group.len() > 0)
		{
			self.selected = self.selection_group[0];
			self.selection_group.remove_at(0);
		}
		else
		{
			self.selected = -1;
		}
	}
	else if (self.selected > index)
	{
		self.selected--;
	}
	self.selection_cleared = false;
}

fn int Project.select_cards_in_rect(&self, Rect box)
{
	self.selection_group.clear();
	self.selected = -1;
	self.selected_cluster = -1;
	int found = 0;
	for (sz i = 0; i < self.cards.len(); i++)
	{
		int index = (int)i;
		if (!self.card_visible(index)) continue;
		if (!rect_intersects(self.cards[i].effective_rect(), box)) continue;
		if (found == 0)
		{
			self.selected = index;
		}
		else
		{
			self.selection_group.push(index);
		}
		found++;
	}
	self.selection_cleared = found == 0;
	if (found == 0) self.clear_focused_for_empty_selection();
	return found;
}

fn void Project.select_nav_item(&self, NavItem item)
{
	if (item.folder)
	{
		self.select_folder(item.index);
	}
	else
	{
		self.select_card(item.index);
	}
}

fn bool Project.is_selected_item(&self, NavItem item)
{
	if (item.folder) return self.selected_cluster == item.index;
	return self.selected_cluster < 0 && self.selected == item.index;
}

fn Rect Project.nav_item_rect(&self, NavItem item)
{
	if (item.folder) return self.cluster_visual_bounds(item.index);
	return self.cards[item.index].effective_rect();
}

fn RLVector2 rect_center(Rect r)
{
	return { r.x + r.width * 0.5f, r.y + r.height * 0.5f };
}

fn RLVector2 Project.nav_item_center(&self, NavItem item)
{
	return rect_center(self.nav_item_rect(item));
}

fn void Project.nav_items(&self, List{NavItem}* out)
{
	for (sz i = 0; i < self.cards.len(); i++)
	{
		if (self.cards[i].folder != self.current_folder) continue;
		if (!self.card_visible((int)i)) continue;
		out.push({ .folder = false, .index = (int)i });
	}
	for (sz i = 0; i < self.folders.len(); i++)
	{
		if (self.folders[i].parent != self.current_folder) continue;
		if (!self.cluster_visible((int)i)) continue;
		out.push({ .folder = true, .index = (int)i });
	}
}

fn Rect Project.selected_item_rect(&self)
{
	if (self.selected_cluster >= 0 && self.selected_cluster < (int)self.folders.len())
	{
		return self.cluster_visual_bounds(self.selected_cluster);
	}
	FileCard* card = self.selected_card();
	if (card) return card.effective_rect();
	return { .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 0.0f };
}

fn Rect Project.selection_bounds(&self)
{
	if (self.selected_cluster >= 0 && self.selected_cluster < (int)self.folders.len())
	{
		return self.cluster_visual_bounds(self.selected_cluster);
	}
	bool found  = false;
	Rect bounds = { };
	for (sz i = 0; i < self.cards.len(); i++)
	{
		if (!self.is_card_selected((int)i)) continue;
		Rect r = self.cards[i].effective_rect();
		if (r.width <= 0.0f || r.height <= 0.0f) continue;
		if (!found)
		{
			bounds = r;
			found = true;
			continue;
		}
		float x1 = math::max(bounds.x + bounds.width, r.x + r.width);
		float y1 = math::max(bounds.y + bounds.height, r.y + r.height);
		bounds.x = math::min(bounds.x, r.x);
		bounds.y = math::min(bounds.y, r.y);
		bounds.width = x1 - bounds.x;
		bounds.height = y1 - bounds.y;
	}
	return bounds;
}

fn bool Project.camera_target_rect(&self, Rect* out)
{
	if (self.focus_card >= 0) return false;
	if (self.has_explicit_empty_selection()) return false;
	if (self.editing && self.focused >= 0 && self.focused < (int)self.cards.len())
	{
		Rect r = self.cards[self.focused].effective_rect();
		if (r.width > 0.0f && r.height > 0.0f)
		{
			*out = r;
			return true;
		}
	}
	if (self.selected_cluster >= 0 && self.selected_cluster < (int)self.folders.len() && self.cluster_visible(
		self.selected_cluster
	))
	{
		Rect r = self.cluster_visual_bounds(self.selected_cluster);
		if (r.width > 0.0f && r.height > 0.0f)
		{
			*out = r;
			return true;
		}
	}
	if (self.selected >= 0 && self.selected < (int)self.cards.len() && self.card_visible(self.selected))
	{
		Rect r = self.cards[self.selected].effective_rect();
		if (r.width > 0.0f && r.height > 0.0f)
		{
			*out = r;
			return true;
		}
	}
	if (self.focused >= 0 && self.focused < (int)self.cards.len() && self.card_visible(self.focused))
	{
		Rect r = self.cards[self.focused].effective_rect();
		if (r.width > 0.0f && r.height > 0.0f)
		{
			*out = r;
			return true;
		}
	}
	return false;
}

fn bool Project.camera_crosshair_target(&self, RLVector2 world, bool* out_folder, int* out_index)
{
	if (self.focus_card >= 0) return false;
	int card = self.hit_test(world);
	if (card >= 0)
	{
		*out_folder = false;
		*out_index = card;
		return true;
	}
	int folder = self.cluster_hit(world);
	if (folder >= 0 && folder < (int)self.folders.len() && self.cluster_visible(folder))
	{
		*out_folder = true;
		*out_index = folder;
		return true;
	}
	return false;
}

fn void Project.ensure_selection(&self)
{
	if (self.current_folder != ROOT_FOLDER)
	{
		if (self.current_folder < 0 || self.current_folder >= (int)self.folders.len() || !self.cluster_visible(
			self.current_folder
		))
		{
			self.current_folder = ROOT_FOLDER;
		}
	}
	if (self.has_explicit_empty_selection())
	{
		self.clear_focused_for_empty_selection();
		return;
	}
	self.selection_cleared = false;
	if (self.selected_cluster >= 0 && self.selected_cluster < (int)self.folders.len() && self.cluster_visible(
		self.selected_cluster
	))
	{
		self.selection_clear_group();
		return;
	}
	self.selection_retain_valid();
	for (sz i = self.selection_group.len(); i > 0; i--)
	{
		int index = self.selection_group[i - 1];
		if (index < 0 || index >= (int)self.cards.len() || !self.card_visible(index))
		{
			self.selection_group.remove_at(i - 1);
		}
	}
	if (self.selected < 0 || self.selected >= (int)self.cards.len() || !self.card_visible(self.selected))
	{
		self.selected = -1;
		if (self.selection_group.len() > 0)
		{
			self.selected = self.selection_group[0];
			self.selection_group.remove_at(0);
			self.selected_cluster = -1;
			return;
		}
	}
	if (self.selected >= 0 && self.selected < (int)self.cards.len())
	{
		self.selected_cluster = -1;
		return;
	}
	if (self.focused >= 0 && self.focused < (int)self.cards.len() && self.card_visible(self.focused))
	{
		self.current_folder = self.cards[self.focused].folder;
		self.select_card(self.focused);
		return;
	}
	@pool()
	{
		List{NavItem} items;
		items.init(tmem);
		self.nav_items(&items);
		if (items.len() > 0)
		{
			self.select_nav_item(items[0]);
		}
		else
		{
			self.clear_selection();
		}
	};
}

struct NavBest
{
	bool has_ray;
	bool has_fallback;
	float ray_primary;
	float ray_perp;
	float ray_center;
	float fallback_score;
	float fallback_primary;
	float fallback_perp;
	float fallback_perp_center;
	float fallback_center;
	NavItem ray_item;
	NavItem fallback_item;
}

struct NavMetrics
{
	float primary_gap;
	float perp_gap;
	float center_primary;
	float center_perp;
}

fn bool nav_columns_overlap(Rect a, Rect b)
{
	float left    = math::max(a.x, b.x);
	float right   = math::min(a.x + a.width, b.x + b.width);
	float overlap = right - left;
	float width   = math::min(a.width, b.width);
	return width > 0.0f && overlap >= width * 0.5f;
}

fn bool nav_stack_member(Rect a, Rect b)
{
	if (!nav_columns_overlap(a, b)) return false;
	float top    = math::max(a.y, b.y);
	float bottom = math::min(a.y + a.height, b.y + b.height);
	if (bottom - top > 0.01f) return true;
	float gap = math::max(a.y - (b.y + b.height), b.y - (a.y + a.height));
	return gap <= 0.01f;
}

fn int nav_find(int[] parent, int index)
{
	while (parent[index] != index)
	{
		parent[index] = parent[parent[index]];
		index = parent[index];
	}
	return index;
}

fn void nav_union(int[] parent, int a, int b)
{
	int root_a = nav_find(parent, a);
	int root_b = nav_find(parent, b);
	if (root_a != root_b) parent[root_b] = root_a;
}

fn bool nav_band_overlap(Rect a, Rect b, Dir dir)
{
	if (dir == Dir.LEFT || dir == Dir.RIGHT)
	{
		float top    = math::max(a.y, b.y);
		float bottom = math::min(a.y + a.height, b.y + b.height);
		return bottom - top > 0.01f;
	}
	float left  = math::max(a.x, b.x);
	float right = math::min(a.x + a.width, b.x + b.width);
	return right - left > 0.01f;
}

fn bool nav_ahead(Rect source, Rect target, Dir dir)
{
	RLVector2 origin = rect_center(source);
	RLVector2 center = rect_center(target);
	if (dir == Dir.LEFT) return center[0] < origin[0] - 0.5f;
	if (dir == Dir.RIGHT) return center[0] > origin[0] + 0.5f;
	if (dir == Dir.UP) return center[1] < origin[1] - 0.5f;
	return center[1] > origin[1] + 0.5f;
}

fn NavMetrics nav_metrics(Rect source, Rect target, Dir dir)
{
	NavMetrics metrics = { };
	RLVector2 origin   = rect_center(source);
	RLVector2 center   = rect_center(target);
	if (dir == Dir.LEFT || dir == Dir.RIGHT)
	{
		if (dir == Dir.RIGHT)
		{
			metrics.primary_gap = target.x - (source.x + source.width);
		}
		else
		{
			metrics.primary_gap = source.x - (target.x + target.width);
		}
		metrics.perp_gap = math::max(target.y - (source.y + source.height), source.y - (target.y + target.height));
		metrics.center_primary = math::abs(center[0] - origin[0]);
		metrics.center_perp = math::abs(center[1] - origin[1]);
	}
	else
	{
		if (dir == Dir.DOWN)
		{
			metrics.primary_gap = target.y - (source.y + source.height);
		}
		else
		{
			metrics.primary_gap = source.y - (target.y + target.height);
		}
		metrics.perp_gap = math::max(target.x - (source.x + source.width), source.x - (target.x + target.width));
		metrics.center_primary = math::abs(center[1] - origin[1]);
		metrics.center_perp = math::abs(center[0] - origin[0]);
	}
	metrics.primary_gap = math::max(metrics.primary_gap, 0.0f);
	metrics.perp_gap = math::max(metrics.perp_gap, 0.0f);
	return metrics;
}

fn bool nav_ray_better(NavBest* best, float primary, float perp, float center)
{
	if (!best.has_ray) return true;
	if (primary != best.ray_primary) return primary < best.ray_primary;
	if (perp != best.ray_perp) return perp < best.ray_perp;
	return center < best.ray_center;
}

fn bool nav_fallback_better(NavBest* best, float score, float primary, float perp, float perp_center, float center)
{
	if (!best.has_fallback) return true;
	if (score != best.fallback_score) return score < best.fallback_score;
	if (primary != best.fallback_primary) return primary < best.fallback_primary;
	if (perp != best.fallback_perp) return perp < best.fallback_perp;
	if (perp_center != best.fallback_perp_center) return perp_center < best.fallback_perp_center;
	return center < best.fallback_center;
}

fn void nav_best_consider(NavBest* best, NavItem item, Rect source, Rect target, Dir dir)
{
	if (!nav_ahead(source, target, dir)) return;
	NavMetrics metrics = nav_metrics(source, target, dir);
	if (nav_band_overlap(source, target, dir))
	{
		if (nav_ray_better(best, metrics.primary_gap, metrics.center_perp, metrics.center_primary))
		{
			best.has_ray = true;
			best.ray_primary = metrics.primary_gap;
			best.ray_perp = metrics.center_perp;
			best.ray_center = metrics.center_primary;
			best.ray_item = item;
		}
		return;
	}
	float score = math::sqrt(metrics.primary_gap * metrics.primary_gap + metrics.perp_gap * metrics.perp_gap);
	if (nav_fallback_better(
		best,
		score,
		metrics.primary_gap,
		metrics.perp_gap,
		metrics.center_perp,
		metrics.center_primary
	))
	{
		best.has_fallback = true;
		best.fallback_score = score;
		best.fallback_primary = metrics.primary_gap;
		best.fallback_perp = metrics.perp_gap;
		best.fallback_perp_center = metrics.center_perp;
		best.fallback_center = metrics.center_primary;
		best.fallback_item = item;
	}
}

fn bool Project.item_in_direction(&self, Dir dir, NavItem* out)
{
	NavItem source   = { };
	Rect source_rect;
	bool have_origin = false;
	if (self.selected_cluster >= 0 && self.selected_cluster < (int)self.folders.len())
	{
		source = { .folder = true, .index = self.selected_cluster };
		source_rect = self.cluster_visual_bounds(self.selected_cluster);
		have_origin = true;
	}
	else if (self.selected >= 0 && self.selected < (int)self.cards.len())
	{
		source = { .folder = false, .index = self.selected };
		source_rect = self.cards[self.selected].effective_rect();
		have_origin = true;
	}
	if (!have_origin) return false;

	bool found = false;
	@pool()
	{
		List{NavItem} items;
		items.init(tmem);
		self.nav_items(&items);
		if (items.len() == 0) return false;
		NavBest best              = { };
		bool horizontal_stack_nav = self.card_layout != CardLayout.GRID && (dir == Dir.LEFT || dir == Dir.RIGHT);
		if (horizontal_stack_nav)
		{
			sz count     = items.len();
			int[] parent = alloc::new_array(tmem, int, count);
			for (sz i = 0; i < count; i++) parent[i] = (int)i;
			for (sz i = 0; i < count; i++)
			{
				if (items[i].folder) continue;
				Rect ri = self.cards[items[i].index].effective_rect();
				for (sz j = i + 1; j < count; j++)
				{
					if (items[j].folder) continue;
					Rect rj = self.cards[items[j].index].effective_rect();
					if (nav_stack_member(ri, rj)) nav_union(parent, (int)i, (int)j);
				}
			}
			int source_root = -1;
			if (!source.folder)
			{
				for (sz i = 0; i < count; i++)
				{
					if (items[i].folder) continue;
					if (self.is_selected_item(items[i]))
					{
						source_root = nav_find(parent, (int)i);
						break;
					}
				}
			}
			bool[] seen = alloc::new_array(tmem, bool, count);
			for (sz i = 0; i < count; i++) seen[i] = false;
			RLVector2 source_center = rect_center(source_rect);
			for (sz i = 0; i < count; i++)
			{
				if (items[i].folder)
				{
					if (self.is_selected_item(items[i])) continue;
					NavItem target = items[i];
					nav_best_consider(&best, target, source_rect, self.nav_item_rect(target), dir);
					continue;
				}
				int root = nav_find(parent, (int)i);
				if (root == source_root || seen[(usz)root]) continue;
				seen[(usz)root] = true;
				int best_member = -1;
				float best_dy   =  0.0f;
				for (sz j = i; j < count; j++)
				{
					if (items[j].folder) continue;
					if (nav_find(parent, (int)j) != root) continue;
					RLVector2 c = rect_center(self.cards[items[j].index].effective_rect());
					float dy    = math::abs(c[1] - source_center[1]);
					if (best_member < 0 || dy < best_dy)
					{
						best_member = (int)j;
						best_dy = dy;
					}
				}
				if (best_member < 0) continue;
				NavItem target = items[(usz)best_member];
				nav_best_consider(&best, target, source_rect, self.nav_item_rect(target), dir);
			}
		}
		else
		{
			for (sz i = 0; i < items.len(); i++)
			{
				NavItem target = items[i];
				if (self.is_selected_item(target)) continue;
				nav_best_consider(&best, target, source_rect, self.nav_item_rect(target), dir);
			}
		}
		if (best.has_ray)
		{
			*out = best.ray_item;
			found = true;
		}
		else if (best.has_fallback)
		{
			*out = best.fallback_item;
			found = true;
		}
	};
	return found;
}

fn bool Project.cycle_nav_item(&self, int dir, NavItem* out)
{
	bool found = false;
	@pool()
	{
		List{NavItem} items;
		items.init(tmem);
		self.nav_items(&items);
		if (items.len() == 0) return false;
		int current = -1;
		for (sz i = 0; i < items.len(); i++)
		{
			if (self.is_selected_item(items[i]))
			{
				current = (int)i;
				break;
			}
		}
		int count = (int)items.len();
		int next;
		if (current < 0)
		{
			next = dir >= 0 ? 0 : count - 1;
		}
		else
		{
			next = (current + (dir >= 0 ? 1 : -1) + count) % count;
		}
		*out = items[(usz)next];
		found = true;
	};
	return found;
}

fn void Project.reveal_card(&self, int index)
{
	if (index < 0 || index >= (int)self.cards.len()) return;
	int folder = self.cards[index].folder;
	if (folder >= 0 && folder < (int)self.folders.len())
	{
		@pool()
		{
			List{int} ancestors;
			ancestors.init(tmem);
			int current = folder;
			while (current >= 0 && current < (int)self.folders.len() && current != ROOT_FOLDER)
			{
				ancestors.push(current);
				current = self.folders[current].parent;
			}
			for (sz i = ancestors.len(); i > 0; i--)
			{
				int ancestor = ancestors[(usz)(i - 1)];
				if (self.folders[ancestor].collapsed) self.toggle_collapse(ancestor);
			}
		};
		self.current_folder = folder;
	}
	else
	{
		self.current_folder = ROOT_FOLDER;
	}
	self.set_card_open(index, true);
}

fn void Project.enter_folder(&self, int index)
{
	if (index < 0 || index >= (int)self.folders.len()) return;
	self.folders[index].collapsed = false;
	self.current_folder = index;
	self.end_grab();
	self.cancel_marquee();
	self.clear_selection();
	@pool()
	{
		List{NavItem} items;
		items.init(tmem);
		self.nav_items(&items);
		if (items.len() > 0) self.select_nav_item(items[0]);
	};
	self.invalidate_bounds();
}

fn bool Project.leave_folder(&self)
{
	self.end_grab();
	self.cancel_marquee();
	if (self.current_folder == ROOT_FOLDER)
	{
		bool had = self.selected >= 0 || self.selected_cluster >= 0 || self.selection_group.len() > 0;
		self.clear_selection_explicit();
		return had;
	}
	int child = self.current_folder;
	self.current_folder = self.folders[child].parent;
	self.select_folder(child);
	return true;
}

fn void Project.begin_grab(&self)
{
	self.grab_moved = false;
	self.drag_group.clear();
	if (self.selected_cluster >= 0 && self.selected_cluster < (int)self.folders.len())
	{
		Rect bounds = self.cluster_visual_bounds(self.selected_cluster);
		self.grab_accum = { bounds.x, bounds.y };
		self.grab_accum_valid = true;
	}
	else if (self.selected >= 0 && self.selected < (int)self.cards.len())
	{
		self.grab_accum = { self.cards[self.selected].rect.x, self.cards[self.selected].rect.y };
		self.grab_accum_valid = true;
		if (self.selection_count() > 1)
		{
			self.drag_group.push({ .index = self.selected, .rect = self.cards[self.selected].rect });
			for (sz i = 0; i < self.selection_group.len(); i++)
			{
				int other = self.selection_group[i];
				if (other < 0 || other >= (int)self.cards.len() || other == self.selected) continue;
				self.drag_group.push({ .index = other, .rect = self.cards[other].rect });
			}
		}
	}
	else
	{
		self.grab_accum_valid = false;
	}
}

fn void Project.end_grab(&self)
{
	self.grabbing = false;
	self.grab_accum_valid = false;
	self.grab_moved = false;
	self.drag_group.clear();
}

fn void Project.apply_grab_delta(&self, RLVector2 delta, float step)
{
	if (!self.grab_accum_valid) self.begin_grab();
	if (!self.grab_accum_valid) return;
	if (!self.grab_moved && step > 0.0f)
	{
		if (self.selected_cluster >= 0 && self.selected_cluster < (int)self.folders.len())
		{
			Rect current = self.cluster_visual_bounds(self.selected_cluster);
			float sx     = canvas::snap_value(current.x, step);
			float sy     = canvas::snap_value(current.y, step);
			self.grab_accum = { sx, sy };
			if (sx != current.x || sy != current.y) self.move_cluster(
				self.selected_cluster,
				{ sx - current.x, sy - current.y }
			);
		}
		else if (self.selected >= 0 && self.selected < (int)self.cards.len())
		{
			FileCard* card = &self.cards[self.selected];
			card.rect.x = canvas::snap_value(card.rect.x, step);
			card.rect.y = canvas::snap_value(card.rect.y, step);
			self.grab_accum = { card.rect.x, card.rect.y };
			self.invalidate_bounds_for_card(self.selected);
		}
	}
	if (delta[0] != 0.0f || delta[1] != 0.0f) self.grab_moved = true;
	self.grab_accum[0] += delta[0];
	self.grab_accum[1] += delta[1];
	float target_x = step > 0.0f ? canvas::snap_value(self.grab_accum[0], step) : self.grab_accum[0];
	float target_y = step > 0.0f ? canvas::snap_value(self.grab_accum[1], step) : self.grab_accum[1];
	if (self.selected_cluster >= 0 && self.selected_cluster < (int)self.folders.len())
	{
		Rect current   = self.cluster_visual_bounds(self.selected_cluster);
		RLVector2 move = { target_x - current.x, target_y - current.y };
		if (move[0] != 0.0f || move[1] != 0.0f)
		{
			self.move_cluster(self.selected_cluster, move);
			self.grab_moved = true;
		}
	}
	else if (self.selected >= 0 && self.selected < (int)self.cards.len())
	{
		if (self.drag_group.len() > 1)
		{
			Rect anchor_origin = self.drag_group[0].rect;
			float delta_x      = target_x - anchor_origin.x;
			float delta_y      = target_y - anchor_origin.y;
			for (sz i = 0; i < self.drag_group.len(); i++)
			{
				int index = self.drag_group[i].index;
				if (index < 0 || index >= (int)self.cards.len()) continue;
				Rect origin   = self.drag_group[i].rect;
				Rect old_rect = self.cards[index].rect;
				float next_x  = origin.x + delta_x;
				float next_y  = origin.y + delta_y;
				if (next_x == old_rect.x && next_y == old_rect.y) continue;
				self.cards[index].rect.x = next_x;
				self.cards[index].rect.y = next_y;
				self.grab_moved = true;
				self.invalidate_bounds_after_geometry(index, old_rect);
			}
		}
		else
		{
			if (target_x != self.cards[self.selected].rect.x
				|| target_y != self.cards[self.selected].rect.y) self.grab_moved = true;
			self.cards[self.selected].rect.x = target_x;
			self.cards[self.selected].rect.y = target_y;
			self.invalidate_bounds_for_card(self.selected);
		}
	}
}

fn void Project.move_selected(&self, RLVector2 delta)
{
	if (self.selected_cluster >= 0 && self.selected_cluster < (int)self.folders.len())
	{
		self.move_cluster(self.selected_cluster, delta);
		return;
	}
	if (self.selection_count() > 1)
	{
		for (sz i = 0; i < self.cards.len(); i++)
		{
			if (!self.is_card_selected((int)i)) continue;
			Rect old_rect = self.cards[i].rect;
			self.cards[i].move_by(delta);
			self.invalidate_bounds_after_geometry((int)i, old_rect);
		}
		return;
	}
	if (self.selected >= 0 && self.selected < (int)self.cards.len())
	{
		self.cards[self.selected].move_by(delta);
		self.invalidate_bounds();
	}
}

fn bool Project.has_selected_item(&self)
{
	return self.selected >= 0 || self.selected_cluster >= 0;
}

fn void Project.minimize_selected(&self, EditorMetrics metrics)
{
	if (self.selected_cluster >= 0) return;
	if (self.selected < 0 || self.selected >= (int)self.cards.len()) return;
	FileCard* card = &self.cards[self.selected];
	card.rect.width = editor::min_card_width(metrics);
	card.rect.height = editor::min_card_height(metrics);
	self.invalidate_bounds();
}

fn bool Project.focused_editor(&self)
{
	return self.focus_card >= 0;
}

fn float focus_margin_for(Rect usable)
{
	if (usable.width <= 0.0f || usable.height <= 0.0f) return 0.0f;
	float margin = ui::pxf(FOCUS_SCREEN_MARGIN);
	float max_x  = math::max(0.0f, (usable.width - 1.0f) * 0.5f);
	float max_y  = math::max(0.0f, (usable.height - 1.0f) * 0.5f);
	return math::min(margin, math::min(max_x, max_y));
}

fn RLVector2 focus_card_size_for_reserved(Rect usable, float right_reserve)
{
	float margin      = focus_margin_for(usable);
	float minimum     = 1.0f;
	float max_reserve = math::max(0.0f, usable.width - margin * 2.0f - minimum);
	float reserve     = math::clamp(right_reserve, 0.0f, max_reserve);
	float width       = usable.width - margin * 2.0f - reserve;
	float height      = usable.height - margin * 2.0f;
	if (width < 1.0f) width = 1.0f;
	if (height < 1.0f) height = 1.0f;
	return { width, height };
}

fn RLVector2 focus_card_size_for(Rect usable)
{
	return focus_card_size_for_reserved(usable, 0.0f);
}

fn Rect focus_rect_for_reserved(Rect usable, RLVector2 center, float right_reserve)
{
	RLVector2 size = focus_card_size_for_reserved(usable, right_reserve);
	return {
		.x = center[0] - size[0] / 2.0f,
		.y = center[1] - size[1] / 2.0f,
		.width = size[0],
		.height = size[1],
	};
}

fn Rect focus_rect_for(Rect usable, RLVector2 center)
{
	return focus_rect_for_reserved(usable, center, 0.0f);
}

fn Rect focus_layout_rect(
	Rect base,
	float natural_width,
	float natural_height,
	float left_obstacle,
	float right_obstacle
)
{
	float raw_left   = left_obstacle > 0.0f ? math::max(base.x, left_obstacle) : base.x;
	float raw_right  = right_obstacle > 0.0f ? math::min(base.x + base.width, right_obstacle) : base.x + base.width;
	float free_width = math::max(0.0f, raw_right - raw_left);
	float margin     = focus_margin_for(base);
	float pad        = math::min(margin, math::max(0.0f, (free_width - 1.0f) * 0.5f));
	float left       = raw_left + pad;
	float right      = raw_right - pad;
	float available  = math::max(0.0f, right - left);
	float width      = math::min(natural_width, available);
	float height     = math::max(1.0f, natural_height);
	if (width < 1.0f) width = 1.0f;
	float x = left + (available - width) * 0.5f;
	float y = base.y + (base.height - height) * 0.5f;
	return { .x = x, .y = y, .width = width, .height = height };
}

fn Rect Project.focus_screen_rect(&self, Canvas* canvas)
{
	Rect base           = canvas.focus_base_rect(self.focus_left_panel_dock);
	RLVector2 size      = focus_card_size_for_reserved(base, self.focus_right_reserve);
	float left_obstacle = self.focus_left_panel_dock > 0.0f ? canvas.left_inset : 0.0f;
	return focus_layout_rect(base, size[0], size[1], left_obstacle, self.focus_right_obstacle);
}

fn Rect focus_world_rect_for_screen(Rect screen_rect, RLVector2 center)
{
	return {
		.x = center[0] - screen_rect.width * 0.5f,
		.y = center[1] - screen_rect.height * 0.5f,
		.width = screen_rect.width,
		.height = screen_rect.height,
	};
}

fn void Project.apply_focus_rect(&self, Canvas* canvas)
{
	int index = self.focus_card;
	if (index < 0 || index >= (int)self.cards.len()) return;
	Rect screen_rect = self.focus_screen_rect(canvas);
	Rect rect        = focus_world_rect_for_screen(screen_rect, canvas.target.target);
	self.cards[index].rect = rect;
	self.focus_screen_w = rect.width;
	self.focus_screen_h = rect.height;
	canvas.set_offset_override(screen_rect.x + screen_rect.width * 0.5f, screen_rect.y + screen_rect.height * 0.5f);
}

fn void Project.center_focus_canvas(&self, Canvas* canvas, RLVector2 center)
{
	canvas.unfollow();
	canvas.cancel_motion();
	canvas.block_pan = true;
	canvas.block_zoom = true;
	canvas.target.target = center;
	canvas.target.zoom = 1.0f;
	canvas.camera.target = center;
	canvas.camera.zoom = 1.0f;
}

fn void Project.cancel_interaction(&self)
{
	self.grabbing = false;
	self.grab_accum_valid = false;
	self.grab_moved = false;
	self.drag_card = false;
	self.drag_index = -1;
	self.drag_group.clear();
	self.drag_card_moved = false;
	self.drag_collapse_on_release = false;
	self.drag_cluster = false;
	self.drag_cluster_index = -1;
	self.drag_cluster_title = false;
	self.cluster_moved = false;
	self.resizing = false;
	self.resize_card = -1;
	self.resize_handle = -1;
	self.selecting = false;
	self.cancel_marquee();
}

fn bool Project.begin_focus(&self, int index, Canvas* canvas)
{
	if (index < 0 || index >= (int)self.cards.len()) return false;
	int previous_focused          = self.focused;
	int previous_selected         = self.selected;
	int previous_selected_cluster = self.selected_cluster;
	bool previous_cleared         = self.selection_cleared;
	List{int} previous_group;
	previous_group.init(self.allocator);
	for (sz i = 0; i < self.selection_group.len(); i++) previous_group.push(self.selection_group[i]);
	defer previous_group.free();
	self.cancel_interaction();
	int at = self.focus(index);
	if (at < 0 || at >= (int)self.cards.len()) return false;
	self.set_card_open(at, true);
	editor::ensure_buffer(&self.cards[at], self.allocator);
	if (!self.cards[at].buffer)
	{
		self.focused = previous_focused;
		self.selected = previous_selected;
		self.selected_cluster = previous_selected_cluster;
		self.selection_cleared = previous_cleared;
		self.selection_group.clear();
		for (sz i = 0; i < previous_group.len(); i++) self.selection_group.push(previous_group[i]);
		return false;
	}

	self.focus_saved_focused = previous_focused;
	self.focus_saved_rect = self.cards[at].rect;
	self.focus_saved_camera = canvas.camera;
	self.focus_saved_target = canvas.target;
	self.focus_card = at;

	RLVector2 center = self.cards[at].center();
	self.center_focus_canvas(canvas, center);
	self.apply_focus_rect(canvas);
	self.invalidate_bounds();
	return true;
}

fn bool Project.refocus(&self, int index, Canvas* canvas)
{
	if (self.focus_card < 0 || self.focus_card >= (int)self.cards.len() || index < 0
		|| index >= (int)self.cards.len()) return false;
	if (index == self.focus_card)
	{
		self.update_focus_rect(canvas);
		return true;
	}
	FileCard* card = &self.cards[index];
	self.set_card_open(index, true);
	editor::ensure_buffer(card, self.allocator);
	if (!card.buffer) return false;
	self.cancel_interaction();

	RLVector2 center = self.cards[self.focus_card].center();
	if (self.focus_card >= 0 && self.focus_card < (int)self.cards.len())
	{
		self.cards[self.focus_card].rect = self.focus_saved_rect;
		if (self.focus_saved_focused == self.focus_card) self.focus_saved_focused = index;
	}
	self.focus_saved_rect = self.cards[index].rect;
	self.focus_card = index;
	self.focused = index;
	self.select_card(index);
	self.center_focus_canvas(canvas, center);
	self.apply_focus_rect(canvas);
	self.invalidate_bounds();
	return true;
}

fn void Project.update_focus_rect(&self, Canvas* canvas)
{
	if (self.focus_card < 0) return;
	if (self.focus_card >= (int)self.cards.len()) return;
	FileCard* card   = &self.cards[self.focus_card];
	RLVector2 center = card.center();
	bool changed     = false;
	if (canvas.following)
	{
		canvas.unfollow();
		changed = true;
	}
	if (canvas.target.target[0] != center[0] || canvas.target.target[1] != center[1])
	{
		canvas.target.target = center;
		changed = true;
	}
	if (canvas.target.zoom != 1.0f)
	{
		canvas.target.zoom = 1.0f;
		changed = true;
	}
	if (canvas.camera.target[0] != center[0] || canvas.camera.target[1] != center[1])
	{
		canvas.camera.target = center;
		changed = true;
	}
	if (canvas.camera.zoom != 1.0f)
	{
		canvas.camera.zoom = 1.0f;
		changed = true;
	}
	if (canvas.velocity[0] != 0.0f || canvas.velocity[1] != 0.0f || canvas.drag_pending || canvas.dragging)
	{
		canvas.cancel_motion();
		changed = true;
	}
	if (self.grabbing || self.drag_card || self.drag_cluster || self.resizing || self.selecting)
	{
		self.cancel_interaction();
		changed = true;
	}
	canvas.block_pan = true;
	canvas.block_zoom = true;
	Rect screen_rect = self.focus_screen_rect(canvas);
	Rect desired     = focus_world_rect_for_screen(screen_rect, center);
	if (self.focus_screen_w != desired.width || self.focus_screen_h != desired.height || card.rect.x != desired.x
		|| card.rect.y != desired.y
		|| card.rect.width != desired.width
		|| card.rect.height != desired.height)
	{
		card.rect = desired;
		self.focus_screen_w = desired.width;
		self.focus_screen_h = desired.height;
		changed = true;
	}
	canvas.set_offset_override(screen_rect.x + screen_rect.width * 0.5f, screen_rect.y + screen_rect.height * 0.5f);
	if (changed) self.invalidate_bounds();
}

fn void Project.end_focus(&self, Canvas* canvas)
{
	if (self.focus_card < 0) return;
	if (self.focus_card < (int)self.cards.len())
	{
		FileCard* card = &self.cards[self.focus_card];
		if (card.rect.width == self.focus_screen_w && card.rect.height == self.focus_screen_h)
		{
			card.rect = self.focus_saved_rect;
		}
	}
	int restore = self.focus_saved_focused;
	if (restore < 0 || restore >= (int)self.cards.len()) restore = -1;
	self.focused = restore;
	self.focus_card = -1;
	self.focus_saved_focused = -1;
	self.focus_saved_rect = { };
	self.selection_group.clear();
	self.selection_cleared = false;
	canvas.camera = self.focus_saved_camera;
	canvas.target = self.focus_saved_target;
	canvas.block_pan = false;
	canvas.block_zoom = false;
	self.focus_right_reserve = 0.0f;
	self.focus_left_panel_dock = 0.0f;
	self.focus_right_obstacle = 0.0f;
	canvas.clear_offset_override();
	self.invalidate_bounds();
}