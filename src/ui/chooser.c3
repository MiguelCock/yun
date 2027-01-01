module yun::ui;

import raylib6::rl;
import std::math;
import std::math::geometry;
import std::math::vector;

fn int overlay_visible_rows(int count, int max_visible)
{
	if (max_visible < 1) max_visible = 1;
	int visible = count < max_visible ? count : max_visible;
	return visible < 1 ? 1 : visible;
}

struct OverlayList
{
	Rect viewport;
	float row_height;
	int count;
	int selected;
	int scroll;
	int max_visible;
	float wheel_accum;
}

fn OverlayList overlay_list(Rect viewport, float row_height, int count, int max_visible)
{
	return {
		.viewport = viewport,
		.row_height = row_height,
		.count = count,
		.max_visible = max_visible,
	};
}

fn int OverlayList.visible_count(&self)
{
	return overlay_visible_rows(self.count, self.max_visible);
}

fn int OverlayList.max_scroll(&self)
{
	int extra = self.count - self.visible_count();
	return extra > 0 ? extra : 0;
}

fn void OverlayList.clamp(&self)
{
	if (self.count <= 0)
	{
		self.selected = 0;
		self.scroll = 0;
		return;
	}
	if (self.selected < 0) self.selected = 0;
	if (self.selected >= self.count) self.selected = self.count - 1;
	int visible = self.visible_count();
	if (self.selected < self.scroll) self.scroll = self.selected;
	if (self.selected >= self.scroll + visible) self.scroll = self.selected - visible + 1;
	int max_scroll = self.count - visible;
	if (max_scroll < 0) max_scroll = 0;
	if (self.scroll < 0) self.scroll = 0;
	if (self.scroll > max_scroll) self.scroll = max_scroll;
}

fn void OverlayList.scroll_by(&self, int delta)
{
	if (self.count <= 0)
	{
		self.selected = 0;
		self.scroll = 0;
		return;
	}
	int visible    = self.visible_count();
	int max_scroll = self.count - visible;
	if (max_scroll < 0) max_scroll = 0;
	self.scroll += delta;
	if (self.scroll < 0) self.scroll = 0;
	if (self.scroll > max_scroll) self.scroll = max_scroll;
	if (self.selected < self.scroll) self.selected = self.scroll;
	if (self.selected >= self.scroll + visible) self.selected = self.scroll + visible - 1;
	if (self.selected < 0) self.selected = 0;
	if (self.selected >= self.count) self.selected = self.count - 1;
}

fn void OverlayList.scroll_view(&self, int delta)
{
	if (self.count <= 0)
	{
		self.scroll = 0;
		return;
	}
	int max_scroll = self.count - self.visible_count();
	if (max_scroll < 0) max_scroll = 0;
	self.scroll += delta;
	if (self.scroll < 0) self.scroll = 0;
	if (self.scroll > max_scroll) self.scroll = max_scroll;
}

fn void OverlayList.move_selection(&self, int delta, bool wrap)
{
	if (self.count <= 0) return;
	int next = self.selected + delta;
	if (wrap)
	{
		next = next % self.count;
		if (next < 0) next += self.count;
	}
	else
	{
		if (next < 0) next = 0;
		if (next >= self.count) next = self.count - 1;
	}
	self.selected = next;
	self.clamp();
}

fn Rect OverlayList.row_rect(&self, int slot, float inset_x = 0.0f)
{
	float width = self.viewport.width - inset_x * 2.0f;
	if (width < 0.0f) width = 0.0f;
	return {
		.x = self.viewport.x + inset_x,
		.y = self.viewport.y + (float)slot * self.row_height,
		.width = width,
		.height = self.row_height,
	};
}

fn int OverlayList.row_at(&self, Vec2 point, float inset_x = 0.0f)
{
	if (self.row_height <= 0.0f || self.count <= 0) return -1;
	if (!interaction_point_in_clip(point)) return -1;
	if (!self.viewport.contains_point_inclusive(point)) return -1;
	float relative = point[1] - self.viewport.y;
	int slot       = (int)(relative / self.row_height);
	if (slot < 0 || slot >= self.visible_count()) return -1;
	int index = self.scroll + slot;
	if (index < 0 || index >= self.count) return -1;
	if (!self.row_rect(slot, inset_x).contains_point_inclusive(point)) return -1;
	return index;
}

fn bool OverlayList.handle_wheel(&self, Vec2 point, float wheel, int step = 3)
{
	if (wheel == 0.0f) return false;
	if (!self.viewport.contains_point_inclusive(point)) return false;
	if (!interaction_point_in_clip(point)) return false;
	self.wheel_accum += wheel;
	int notches = (int)self.wheel_accum;
	if (notches == 0) return false;
	self.wheel_accum -= (float)notches;
	self.scroll_by(-notches * step);
	return true;
}

fn void OverlayList.push_clip(&self)
{
	interaction_push_clip(self.viewport);
}

fn void OverlayList.pop_clip(&self)
{
	(void)self;
	interaction_pop_clip();
}

fn void OverlayList.register_targets(&self, uint layer, uint base_local, String prefix, float inset_x = 0.0f)
{
	if (prefix.len == 0) return;
	int visible = self.visible_count();
	for (int slot = 0; slot < visible; slot++)
	{
		int index = self.scroll + slot;
		if (index < 0 || index >= self.count) continue;
		interaction_register_target_indexed(
			interaction_widget_id(layer, base_local + (uint)index),
			prefix,
			index,
			self.row_rect(slot, inset_x)
		);
	}
}

fn void OverlayList.draw_scrollbar(&self, Rect track, RLColor track_color, RLColor thumb_color, RLColor hover_color)
{
	if (self.count <= self.visible_count()) return;
	int visible = self.visible_count();
	draw_scrollbar(
		track,
		(float)self.count * self.row_height,
		(float)visible * self.row_height,
		(float)self.scroll * self.row_height,
		false,
		track_color,
		thumb_color,
		hover_color
	);
}