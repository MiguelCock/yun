module yun::project;

import raylib6::rl;
import std::math;
import yun::canvas;
import yun::input;

fn bool ctrl_down()
{
	return input::key_down(rl::RLKeyboardKey.LEFT_CONTROL) || input::key_down(rl::RLKeyboardKey.RIGHT_CONTROL);
}

fn bool alt_down()
{
	return input::key_down(rl::RLKeyboardKey.LEFT_ALT) || input::key_down(rl::RLKeyboardKey.RIGHT_ALT);
}

fn float Project.grid_snap_step(&self, canvas::Canvas* canvas)
{
	if (!canvas::settings().snap_to_grid || alt_down()) return 0.0f;
	return canvas::snap_step(canvas.camera.zoom);
}

fn void Project.snap_card_to_grid(&self, int index, float zoom)
{
	if (!canvas::settings().snap_to_grid || alt_down()) return;
	if (index < 0 || index >= (int)self.cards.len()) return;
	float step = canvas::snap_step(zoom);
	self.cards[index].rect.x = canvas::snap_value(self.cards[index].rect.x, step);
	self.cards[index].rect.y = canvas::snap_value(self.cards[index].rect.y, step);
	self.invalidate_bounds_for_card(index);
}

fn void Project.snap_selected_to_grid(&self, float zoom)
{
	if (self.selected_cluster >= 0)
	{
		self.snap_cluster_to_grid(self.selected_cluster, zoom);
		return;
	}
	if (!canvas::settings().snap_to_grid || alt_down()) return;
	if (self.selected < 0 || self.selected >= (int)self.cards.len()) return;
	if (self.selection_count() <= 1)
	{
		self.snap_card_to_grid(self.selected, zoom);
		return;
	}
	float step    = canvas::snap_step(zoom);
	Rect anchor   = self.cards[self.selected].rect;
	float delta_x = canvas::snap_value(anchor.x, step) - anchor.x;
	float delta_y = canvas::snap_value(anchor.y, step) - anchor.y;
	if (delta_x == 0.0f && delta_y == 0.0f) return;
	for (sz i = 0; i < self.cards.len(); i++)
	{
		if (!self.is_card_selected((int)i)) continue;
		Rect old_rect = self.cards[i].rect;
		self.cards[i].move_by({ delta_x, delta_y });
		self.invalidate_bounds_after_geometry((int)i, old_rect);
	}
}

fn void Project.snap_cluster_to_grid(&self, int index, float zoom)
{
	if (!canvas::settings().snap_to_grid || alt_down()) return;
	if (index < 0 || index >= (int)self.folders.len()) return;
	float step  = canvas::snap_step(zoom);
	Rect bounds = self.cluster_visual_bounds(index);
	float x     = canvas::snap_value(bounds.x, step);
	float y     = canvas::snap_value(bounds.y, step);
	self.move_cluster(index, { x - bounds.x, y - bounds.y });
}