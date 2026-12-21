module yun::project;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::canvas;
import yun::card;
import yun::editor;
import yun::ui;

const float FOCUS_SCREEN_MARGIN = 24.0f;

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
	self.drag_drop_bounds.clear();
	self.drag_drop_target = ROOT_FOLDER;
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