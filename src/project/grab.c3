module yun::project;

import raylib6::rl;
import std::math;
import yun::canvas;
import yun::card;
import yun::editor;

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