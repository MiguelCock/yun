module yun::canvas;

import raylib6::rl;
import std::math;

fn float fit_zoom_in_usable(Rect usable, Rect content, float margin, float min_zoom, float max_zoom)
{
	if (content.width <= 0.0f || content.height <= 0.0f) return max_zoom > 0.0f ? max_zoom : 1.0f;
	float width  = usable.width - margin * 2.0f;
	float height = usable.height - margin * 2.0f;
	if (width < 1.0f) width = 1.0f;
	if (height < 1.0f) height = 1.0f;
	float fit = math::min(width / content.width, height / content.height);
	if (max_zoom < min_zoom) max_zoom = min_zoom;
	return math::clamp(fit, min_zoom, max_zoom);
}

fn float Canvas.target_fit_zoom(&self, Rect content, float margin)
{
	CanvasSettings cs = settings();
	return fit_zoom_in_usable(self.usable_rect(), content, margin, cs.min_zoom, math::min(cs.max_zoom, FIT_MAX_ZOOM));
}

fn float track_target_zoom(float current_zoom, Rect usable, Rect target, float min_zoom, float max_zoom)
{
	float fit = fit_zoom_in_usable(usable, target, 0.0f, min_zoom, max_zoom);
	if (fit < current_zoom) return fit;
	return current_zoom;
}

fn void Canvas.track_target_rect(&self, Rect target)
{
	if (target.width <= 0.0f || target.height <= 0.0f) return;
	CanvasSettings cs = settings();
	Rect usable       = self.usable_rect();
	if (usable.width <= 0.0f || usable.height <= 0.0f) return;
	self.target.zoom = track_target_zoom(self.target.zoom, usable, target, cs.min_zoom, cs.max_zoom);
	self.target.target = {
		target.x + target.width * 0.5f,
		target.y + target.height * 0.5f,
	};
}

fn void Canvas.fit_target_rect(&self, Rect target)
{
	if (target.width <= 0.0f || target.height <= 0.0f) return;
	self.target.zoom = self.target_fit_zoom(target, FIT_MARGIN);
	self.target.target = {
		target.x + target.width * 0.5f,
		target.y + target.height * 0.5f,
	};
	self.velocity = { 0.0f, 0.0f };
}

fn Rect usable_rect_for(
	float screen_w,
	float screen_h,
	float top_inset,
	float bottom_inset,
	float left_inset,
	float right_inset
)
{
	float width  = screen_w - left_inset - right_inset;
	float height = screen_h - top_inset - bottom_inset;
	if (width < 0.0f) width = 0.0f;
	if (height < 0.0f) height = 0.0f;
	return { .x = left_inset, .y = top_inset, .width = width, .height = height };
}

fn float Canvas.usable_offset_y(&self)
{
	Rect usable = self.usable_rect();
	return usable.y + usable.height / 2.0f;
}

fn float Canvas.usable_width(&self)
{
	return self.usable_rect().width;
}

fn float Canvas.usable_height(&self)
{
	return self.usable_rect().height;
}

fn float Canvas.usable_offset_x(&self)
{
	Rect usable = self.usable_rect();
	return usable.x + usable.width / 2.0f;
}

fn Rect Canvas.usable_rect_for_screen(&self, float screen_w, float screen_h)
{
	return usable_rect_for(screen_w, screen_h, self.top_inset, self.bottom_inset, self.left_inset, self.right_inset);
}

fn Rect Canvas.focus_base_rect(&self, float docked_left_panel_width)
{
	float left = self.left_inset;
	if (docked_left_panel_width > 0.0f) left = math::max(0.0f, left - docked_left_panel_width);
	return usable_rect_for(
		(float)rl::get_screen_width(),
		(float)rl::get_screen_height(),
		self.top_inset,
		self.bottom_inset,
		left,
		self.right_inset
	);
}

fn Rect Canvas.usable_rect(&self)
{
	return self.usable_rect_for_screen((float)rl::get_screen_width(), (float)rl::get_screen_height());
}

fn Rect Canvas.usable_world_rect(&self)
{
	Rect usable  = self.usable_rect();
	RLVector2 tl = screen_to_world_camera(self.camera, { usable.x, usable.y });
	RLVector2 br = screen_to_world_camera(self.camera, { usable.x + usable.width, usable.y + usable.height });
	return { .x = tl[0], .y = tl[1], .width = br[0] - tl[0], .height = br[1] - tl[1] };
}

fn RLVector2 keep_item_in_view_delta(Rect item, Rect safe, float zoom)
{
	RLVector2 delta = { 0.0f, 0.0f };
	if (zoom <= 0.0f) zoom = 1.0f;
	if (safe.width < 1.0f) safe.width = 1.0f;
	if (safe.height < 1.0f) safe.height = 1.0f;

	float center_x    = item.x + item.width / 2.0f;
	float center_y    = item.y + item.height / 2.0f;
	float item_right  = item.x + item.width;
	float item_bottom = item.y + item.height;
	float safe_right  = safe.x + safe.width;
	float safe_bottom = safe.y + safe.height;

	if (item.width > safe.width)
	{
		delta[0] = (center_x - (safe.x + safe.width / 2.0f)) / zoom;
	}
	else if (item.x < safe.x)
	{
		delta[0] = (item.x - safe.x) / zoom;
	}
	else if (item_right > safe_right)
	{
		delta[0] = (item_right - safe_right) / zoom;
	}

	if (item.height > safe.height)
	{
		delta[1] = (center_y - (safe.y + safe.height / 2.0f)) / zoom;
	}
	else if (item.y < safe.y)
	{
		delta[1] = (item.y - safe.y) / zoom;
	}
	else if (item_bottom > safe_bottom)
	{
		delta[1] = (item_bottom - safe_bottom) / zoom;
	}

	float max_x = safe.width / zoom;
	float max_y = safe.height / zoom;
	delta[0] = math::clamp(delta[0], -max_x, max_x);
	delta[1] = math::clamp(delta[1], -max_y, max_y);
	if (math::is_nan(delta[0]) || math::is_inf(delta[0])) delta[0] = 0.0f;
	if (math::is_nan(delta[1]) || math::is_inf(delta[1])) delta[1] = 0.0f;
	return delta;
}

fn void Canvas.ensure_item_visible(&self, Rect item, float margin_ratio)
{
	if (self.block_pan || item.width <= 0.0f || item.height <= 0.0f) return;
	float zoom  = self.target.zoom > 0.0f ? self.target.zoom : 1.0f;
	RLVector2 a = rl::get_world_to_screen2d({ item.x, item.y }, self.target);
	RLVector2 b = rl::get_world_to_screen2d({ item.x + item.width, item.y + item.height }, self.target);
	Rect screen_item = {
		.x = math::min(a[0], b[0]),
		.y = math::min(a[1], b[1]),
		.width = math::abs(b[0] - a[0]),
		.height = math::abs(b[1] - a[1]),
	};
	Rect usable    = self.usable_rect();
	float margin_x = math::max(GRAB_FOLLOW_MIN_X, usable.width * margin_ratio);
	float margin_y = math::max(GRAB_FOLLOW_MIN_Y, usable.height * margin_ratio);
	Rect safe = {
		.x = usable.x + margin_x,
		.y = usable.y + margin_y,
		.width = usable.width - margin_x * 2.0f,
		.height = usable.height - margin_y * 2.0f,
	};
	RLVector2 delta = keep_item_in_view_delta(screen_item, safe, zoom);
	self.following = false;
	self.target.target[0] += delta[0];
	self.target.target[1] += delta[1];
}

fn void Canvas.fit_zoom_content(&self, Rect content, int screen_w, int screen_h)
{
	if (content.width <= 0.0f || content.height <= 0.0f) return;
	float margin = FIT_MARGIN;
	float width  = (float)screen_w - self.left_inset - self.right_inset;
	float height = (float)screen_h - self.top_inset - self.bottom_inset;
	if (width < 1.0f) width = 1.0f;
	if (height < 1.0f) height = 1.0f;
	float fit_x = (width - margin * 2.0f) / content.width;
	float fit_y = (height - margin * 2.0f) / content.height;
	float top   = math::min(g_canvas_settings.max_zoom, FIT_MAX_ZOOM);
	self.target.zoom = math::clamp(math::min(fit_x, fit_y), g_canvas_settings.min_zoom, top);
	self.target.target = {
		content.x + content.width / 2.0f,
		content.y + content.height / 2.0f,
	};
}

fn void Canvas.fit_zoom(&self, Rect content, int screen_w, int screen_h)
{
	if (self.block_zoom) return;
	self.fit_zoom_content(content, screen_w, screen_h);
}

fn void Canvas.fit_project(&self, Rect content, int screen_w, int screen_h)
{
	self.fit_zoom_content(content, screen_w, screen_h);
}

fn void Canvas.fit_zoom_floor(&self, Rect content, int screen_w, int screen_h, float floor)
{
	if (self.block_zoom) return;
	self.fit_zoom(content, screen_w, screen_h);
	if (floor <= 0.0f || self.target.zoom >= floor) return;
	self.target.zoom = floor;
	float width  = (float)screen_w - self.left_inset - self.right_inset;
	float height = (float)screen_h - self.top_inset - self.bottom_inset;
	if (width < 1.0f) width = 1.0f;
	if (height < 1.0f) height = 1.0f;
	self.target.target = {
		content.x + width / (2.0f * floor),
		content.y + height / (2.0f * floor),
	};
}