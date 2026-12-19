module yun::project;

import raylib6::rl;
import std::collections::list;
import std::core::mem::alloc;
import std::math;
import yun::card;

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