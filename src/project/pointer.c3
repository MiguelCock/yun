module yun::project;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::canvas;
import yun::card;
import yun::ui;

const float MARQUEE_DRAG_THRESHOLD_PX = 4.0f;
const uint PROJECT_CARD_WIDGET_BASE   = 1000;
const uint PROJECT_FOLDER_WIDGET_BASE = 200000;
const uint PROJECT_RESIZE_WIDGET_BASE = 300000;
const uint PROJECT_EDITOR_WIDGET_BASE = 400000;

fn ui::WidgetId project_card_widget(int index)
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, PROJECT_CARD_WIDGET_BASE + (uint)index);
}

fn ui::WidgetId project_folder_widget(int index)
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, PROJECT_FOLDER_WIDGET_BASE + (uint)index);
}

fn ui::WidgetId project_resize_widget(int index)
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, PROJECT_RESIZE_WIDGET_BASE + (uint)index);
}

fn ui::WidgetId project_editor_widget(int index)
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, PROJECT_EDITOR_WIDGET_BASE + (uint)index);
}

fn RLMouseCursor cursor_for_handle(int handle)
{
	if (handle == 0 || handle == 4) return rl::RLMouseCursor.RESIZE_NWSE;
	if (handle == 2 || handle == 6) return rl::RLMouseCursor.RESIZE_NESW;
	if (handle == 1 || handle == 5) return rl::RLMouseCursor.RESIZE_NS;
	if (handle == 3 || handle == 7) return rl::RLMouseCursor.RESIZE_EW;
	return rl::RLMouseCursor.DEFAULT;
}

fn void Project.pointer_press_card(&self, int card_hit, Canvas* canvas)
{
	if (card_hit < 0 || card_hit >= (int)self.cards.len()) return;
	Rect screen = ui::interaction_world_rect_to_screen(self.cards[card_hit].effective_rect(), canvas.camera);
	if (ui::interaction_press(project_card_widget(card_hit), screen))
	{
		ui::interaction_focus_set(project_card_widget(card_hit));
	}
}

fn void Project.register_pointer_target(&self, Canvas* canvas)
{
	ui::interaction_unregister_target_prefix("canvas.card.");
	int index = self.drag_card ? self.drag_index : self.hover_card;
	if (index < 0 || index >= (int)self.cards.len()) return;
	Rect screen = ui::interaction_world_rect_to_screen(self.cards[index].effective_rect(), canvas.camera);
	ui::interaction_register_target_indexed(project_card_widget(index), "canvas.card.", index, screen);
}

fn bool is_double_click(double now, RLVector2 pos, double last_time, RLVector2 last_pos)
{
	double delta = now - last_time;
	if (delta < 0.0 || delta > DOUBLE_CLICK_SECONDS) return false;
	float dx = pos[0] - last_pos[0];
	float dy = pos[1] - last_pos[1];
	return dx * dx + dy * dy <= DOUBLE_CLICK_DIST * DOUBLE_CLICK_DIST;
}

fn int Project.register_click(&self, double now, RLVector2 pos)
{
	if (is_double_click(now, pos, self.last_click_time, self.last_click_pos))
	{
		if (self.click_count < 3) self.click_count++;
	}
	else
	{
		self.click_count = 1;
	}
	self.last_click_time = now;
	self.last_click_pos = pos;
	return self.click_count;
}

fn int Project.hit_test(&self, RLVector2 world)
{
	if (self.focus_card >= 0)
	{
		int index = self.focus_card;
		if (index >= (int)self.cards.len()) return -1;
		return self.cards[index].contains(world) ? index : -1;
	}
	self.ensure_grid();
	bool stack      =  self.card_layout != CardLayout.GRID;
	bool focus_live =  self.editing || self.focus_card >= 0 || self.grabbing;
	int best        = -1;
	int best_rank   = -1;
	@pool()
	{
		List{int} candidates;
		candidates.init(tmem);
		self.grid.query_point(world, &candidates);
		for (sz i = 0; i < candidates.len(); i++)
		{
			int index = candidates[i];
			if (!self.card_visible(index)) continue;
			if (!self.cards[index].contains(world)) continue;
			int rank = 0;
			if (!stack && self.is_card_selected(index)) rank = 1;
			if (focus_live && index == self.focused) rank = 2;
			if (stack && self.grabbing && index == self.selected) rank = 3;
			if (self.drag_card && index == self.drag_index) rank = 4;
			if (self.resizing && index == self.resize_card) rank = 5;
			if (rank > best_rank || (rank == best_rank && index > best))
			{
				best = index;
				best_rank = rank;
			}
		}
	};
	return best;
}

fn void Project.begin_marquee(&self, RLVector2 world, float zoom)
{
	float z = zoom > 0.0f ? zoom : 1.0f;
	self.marquee_active = true;
	self.marquee_dragging = false;
	self.marquee_holding = true;
	self.marquee_start_world = world;
	self.marquee_end_world = world;
	self.marquee_threshold = MARQUEE_DRAG_THRESHOLD_PX / z;
}

fn void Project.update_marquee(&self, RLVector2 world)
{
	if (!self.marquee_active) return;
	self.marquee_end_world = world;
	if (self.marquee_dragging) return;
	float dx = world[0] - self.marquee_start_world[0];
	float dy = world[1] - self.marquee_start_world[1];
	if (dx * dx + dy * dy >= self.marquee_threshold * self.marquee_threshold) self.marquee_dragging = true;
}

fn Rect Project.marquee_rect(&self)
{
	float x1 = math::min(self.marquee_start_world[0], self.marquee_end_world[0]);
	float y1 = math::min(self.marquee_start_world[1], self.marquee_end_world[1]);
	float x2 = math::max(self.marquee_start_world[0], self.marquee_end_world[0]);
	float y2 = math::max(self.marquee_start_world[1], self.marquee_end_world[1]);
	return { .x = x1, .y = y1, .width = x2 - x1, .height = y2 - y1 };
}

fn void Project.cancel_marquee(&self)
{
	self.marquee_active = false;
	self.marquee_dragging = false;
	self.marquee_holding = false;
	self.marquee_start_world = { 0.0f, 0.0f };
	self.marquee_end_world = { 0.0f, 0.0f };
	self.marquee_threshold = 0.0f;
}

fn bool Project.finish_marquee(&self)
{
	if (!self.marquee_active) return false;
	bool dragged = self.marquee_dragging;
	Rect box     = self.marquee_rect();
	self.cancel_marquee();
	if (dragged) (void)self.select_cards_in_rect(box);
	return dragged;
}

fn void Project.begin_card_drag(&self, int index, RLVector2 world)
{
	if (index < 0 || index >= (int)self.cards.len()) return;
	self.drag_index = index;
	self.drag_card = true;
	self.drag_world = world;
	self.drag_drop_bounds.clear();
	for (sz i = 0; i < self.folders.len(); i++)
	{
		self.drag_drop_bounds.push(self.cluster_visual_bounds((int)i));
	}
	self.drag_drop_target = ROOT_FOLDER;
	self.drag_origin_world = world;
	self.drag_origin_rect = self.cards[index].rect;
	self.drag_card_moved = false;
	self.drag_group.clear();
	if (self.selected >= 0 && self.selected < (int)self.cards.len())
	{
		self.drag_group.push({ .index = self.selected, .rect = self.cards[self.selected].rect });
	}
	for (sz i = 0; i < self.selection_group.len(); i++)
	{
		int other = self.selection_group[i];
		if (other < 0 || other >= (int)self.cards.len() || other == self.selected) continue;
		self.drag_group.push({ .index = other, .rect = self.cards[other].rect });
	}
	bool has_anchor = false;
	for (sz i = 0; i < self.drag_group.len(); i++)
	{
		if (self.drag_group[i].index == index)
		{
			has_anchor = true;
			break;
		}
	}
	if (!has_anchor) self.drag_group.push({ .index = index, .rect = self.cards[index].rect });
}

fn void Project.update_card_drag(&self, RLVector2 world, float step)
{
	if (self.drag_index < 0 || self.drag_index >= (int)self.cards.len())
	{
		self.drag_card = false;
		return;
	}
	if (self.drag_group.len() == 0)
	{
		self.drag_group.push({ .index = self.drag_index, .rect = self.drag_origin_rect });
	}
	if (step > 0.0f)
	{
		RLVector2 total = { world[0] - self.drag_origin_world[0], world[1] - self.drag_origin_world[1] };
		float target_x  = canvas::snap_value(self.drag_origin_rect.x + total[0], step);
		float target_y  = canvas::snap_value(self.drag_origin_rect.y + total[1], step);
		float delta_x   = target_x - self.drag_origin_rect.x;
		float delta_y   = target_y - self.drag_origin_rect.y;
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
			self.drag_card_moved = true;
			self.invalidate_bounds_after_geometry(index, old_rect);
		}
	}
	else
	{
		RLVector2 delta = { world[0] - self.drag_world[0], world[1] - self.drag_world[1] };
		if (delta[0] != 0.0f || delta[1] != 0.0f)
		{
			for (sz i = 0; i < self.drag_group.len(); i++)
			{
				int index = self.drag_group[i].index;
				if (index < 0 || index >= (int)self.cards.len()) continue;
				Rect old_rect = self.cards[index].rect;
				self.cards[index].move_by(delta);
				self.drag_card_moved = true;
				self.invalidate_bounds_after_geometry(index, old_rect);
			}
		}
	}
	self.drag_world = world;
	self.drag_drop_target = self.folder_at_drag(world);
}

fn int Project.folder_at_drag(&self, RLVector2 world)
{
	if (self.focus_card >= 0) return ROOT_FOLDER;
	int best     = ROOT_FOLDER;
	usz best_len = 0;
	for (sz i = 0; i < self.folders.len() && i < self.drag_drop_bounds.len(); i++)
	{
		if (!self.cluster_visible((int)i)) continue;
		Rect r = self.drag_drop_bounds[i];
		if (world[0] < r.x || world[0] > r.x + r.width || world[1] < r.y || world[1] > r.y + r.height) continue;
		String fp = (String)self.folders[i].path;
		if (fp.len >= best_len)
		{
			best = (int)i;
			best_len = fp.len;
		}
	}
	return best;
}

fn bool Project.drop_active_selection(&self, int anchor)
{
	if (anchor < 0 || anchor >= (int)self.cards.len())
	{
		self.drop_failed = true;
		return false;
	}
	bool moved = true;
	int target = self.folder_at_drag(self.drag_world);
	if (self.drag_group.len() > 1)
	{
		moved = self.move_selection_to_folder(target);
	}
	else
	{
		int current = self.folder_for((String)self.cards[anchor].path);
		if (target != current) moved = self.move_card_to_folder(anchor, target);
	}
	if (!moved)
	{
		self.drop_failed = true;
	}
	else if (target >= 0 && target < (int)self.folders.len() && self.folders[target].collapsed)
	{
		self.toggle_collapse(target);
	}
	return moved;
}

fn bool Project.take_drop_failure(&self)
{
	bool failed = self.drop_failed;
	self.drop_failed = false;
	return failed;
}

fn void Project.end_card_drag(&self, bool moved)
{
	ui::WidgetId widget = project_card_widget(self.drag_index);
	if (ui::interaction_pointer_captured_by(widget)) ui::interaction_release_pointer_capture();
	self.drag_card = false;
	int anchor = self.drag_index;
	if (moved) (void)self.drop_active_selection(anchor);
	self.drag_group.clear();
	self.drag_drop_bounds.clear();
	self.drag_drop_target = ROOT_FOLDER;
	self.drag_card_moved = false;
	self.drag_collapse_on_release = false;
}

fn void Project.finish_card_drag(&self)
{
	if (!self.drag_card) return;
	int anchor    = self.drag_index;
	bool moved    = self.drag_card_moved;
	bool collapse = self.drag_collapse_on_release;
	self.end_card_drag(moved);
	if (!moved && collapse && anchor >= 0 && anchor < (int)self.cards.len()) self.select_card(anchor);
}

fn void Project.begin_editor_drag(&self, int index)
{
	self.selecting = true;
	ui::interaction_capture_pointer(project_editor_widget(index), rl::RLMouseButton.LEFT);
}

fn void Project.end_editor_drag(&self)
{
	self.selecting = false;
	if (self.focused < 0) return;
	ui::WidgetId widget = project_editor_widget(self.focused);
	if (ui::interaction_pointer_captured_by(widget)) ui::interaction_release_pointer_capture();
}

fn void Project.edge_pan_during_drag(&self, Canvas* canvas)
{
	if (!self.drag_card && !self.drag_cluster) return;
	float dt = math::min(rl::get_frame_time(), canvas::MAX_FRAME_DT);
	RLVector2 delta = canvas::edge_pan_delta(
		ui::interaction_pointer(),
		(float)rl::get_screen_width(),
		(float)rl::get_screen_height(),
		canvas.top_inset,
		canvas::EDGE_PAN_MARGIN,
		canvas::EDGE_PAN_SPEED,
		canvas.camera.zoom,
		dt,
		canvas.bottom_inset,
		canvas.left_inset,
		canvas.right_inset
	);
	canvas.target.target[0] += delta[0];
	canvas.target.target[1] += delta[1];
}

fn bool Project.pointer_over_ui(&self, RLVector2 world)
{
	return self.drag_card || self.drag_cluster || self.hit_test(world) >= 0 || self.cluster_hit(world) >= 0;
}