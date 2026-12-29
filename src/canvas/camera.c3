module yun::canvas;

import raylib6::rl;
import std::math;
import yun::ui;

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


fn void Canvas.cancel_motion(&self)
{
	self.velocity = { 0.0f, 0.0f };
	self.drag_pending = false;
	self.dragging = false;
}

fn void Canvas.update(&self)
{
	if (self.offset_override)
	{
		self.camera.offset = { self.override_offset_x, self.override_offset_y };
		self.target.offset = self.camera.offset;
	}
	else
	{
		self.camera.offset = { self.usable_offset_x(), self.usable_offset_y() };
		self.target.offset = self.camera.offset;
	}

	float dt        = math::min(rl::get_frame_time(), MAX_FRAME_DT);
	RLVector2 mouse = rl::get_mouse_position();

	if (self.block_pan) self.cancel_motion();

	float wheel = rl::get_mouse_wheel_move();
	if (wheel != 0.0f && !self.block_zoom)
	{
		self.velocity = { 0.0f, 0.0f };
		self.zoom_at(wheel, mouse);
	}

	if (!self.block_pan && !self.drag_pending && !self.dragging)
	{
		if (rl::is_mouse_button_pressed(rl::RLMouseButton.MIDDLE))
		{
			self.begin_drag(rl::RLMouseButton.MIDDLE, mouse);
		}
		else if (rl::is_mouse_button_pressed(rl::RLMouseButton.LEFT) && !self.is_over_ui(mouse))
		{
			self.begin_drag(rl::RLMouseButton.LEFT, mouse);
		}
	}

	if (!self.block_pan && (self.drag_pending || self.dragging))
	{
		if (!rl::is_mouse_button_down(self.drag_button))
		{
			self.drag_pending = false;
			self.dragging = false;
		}
		else
		{
			float dx = mouse[0] - self.drag_start[0];
			float dy = mouse[1] - self.drag_start[1];
			if (self.drag_pending
				&& dx * dx + dy * dy > g_canvas_settings.drag_threshold * g_canvas_settings.drag_threshold)
			{
				self.dragging = true;
			}
			if (self.dragging)
			{
				RLVector2 screen_delta = self.clamp_delta(rl::get_mouse_delta());
				self.pan_by(screen_delta);
				if (dt > 0.0f)
				{
					RLVector2 world_delta = {
						screen_delta[0] / self.target.zoom,
						screen_delta[1] / self.target.zoom,
					};
					self.velocity[0] += (world_delta[0] / dt - self.velocity[0]) * 0.5f;
					self.velocity[1] += (world_delta[1] / dt - self.velocity[1]) * 0.5f;
				}
			}
		}
	}

	if (!self.dragging)
	{
		self.apply_inertia(dt);
	}

	self.ease_camera(dt);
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

fn void Canvas.begin_drag(&self, RLMouseButton button, RLVector2 mouse)
{
	self.following = false;
	self.drag_pending = true;
	self.drag_button = button;
	self.drag_start = mouse;
	self.velocity = { 0.0f, 0.0f };
}

fn float ease_factor(float responsiveness, float dt)
{
	return math::clamp(1.0f - math::exp(-responsiveness * dt), 0.0f, 1.0f);
}

fn RLVector2 screen_to_world_camera(RLCamera2D camera, RLVector2 screen)
{
	return rl::get_screen_to_world2d(screen, camera);
}

fn void Canvas.apply_inertia(&self, float dt)
{
	if (self.block_pan || ui::reduced_motion())
	{
		self.velocity = { 0.0f, 0.0f };
		return;
	}
	float speed_sq = self.velocity[0] * self.velocity[0] + self.velocity[1] * self.velocity[1];
	if (speed_sq <= g_canvas_settings.inertia_min_speed * g_canvas_settings.inertia_min_speed)
	{
		self.velocity = { 0.0f, 0.0f };
		return;
	}
	self.target.target[0] -= self.velocity[0] * dt;
	self.target.target[1] -= self.velocity[1] * dt;
	float decay = math::pow(g_canvas_settings.inertia_friction, dt * 60.0f);
	self.velocity[0] *= decay;
	self.velocity[1] *= decay;
}

fn RLVector2 edge_pan_delta(
	RLVector2 mouse,
	float width,
	float height,
	float top_inset,
	float margin,
	float speed,
	float zoom,
	float dt,
	float bottom_inset = 0.0f,
	float left_inset = 0.0f,
	float right_inset = 0.0f
)
{
	RLVector2 delta = { 0.0f, 0.0f };
	if (zoom <= 0.0f) zoom = 1.0f;
	if (margin <= 0.0f) return delta;

	float usable_width  = width - left_inset - right_inset;
	float usable_height = height - top_inset - bottom_inset;
	if (usable_width < margin * 2.0f) margin = usable_width * 0.5f;
	if (usable_height < margin * 2.0f) margin = usable_height * 0.5f;
	if (margin <= 0.0f) return delta;

	float left   = left_inset + margin;
	float right  = width - right_inset - margin;
	float top    = top_inset + margin;
	float bottom = height - bottom_inset - margin;

	if (mouse[0] < left)
	{
		delta[0] = -math::min(left - mouse[0], margin) / margin;
	}
	else if (mouse[0] > right)
	{
		delta[0] = math::min(mouse[0] - right, margin) / margin;
	}
	if (mouse[1] < top)
	{
		delta[1] = -math::min(top - mouse[1], margin) / margin;
	}
	else if (mouse[1] > bottom)
	{
		delta[1] = math::min(mouse[1] - bottom, margin) / margin;
	}

	float step = speed * dt / zoom;
	delta[0] *= step;
	delta[1] *= step;
	return delta;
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

fn void Canvas.ease_camera(&self, float dt)
{
	bool reduced = ui::reduced_motion();
	if (reduced) self.velocity = { 0.0f, 0.0f };
	if (!g_canvas_settings.smoothing || reduced)
	{
		self.camera = self.target;
		self.following = false;
		return;
	}

	float pan_t  = ease_factor(g_canvas_settings.pan_responsiveness, dt);
	float zoom_t = ease_factor(g_canvas_settings.zoom_responsiveness, dt);
	if (self.following && !self.dragging) self.target.target = self.follow_center;

	if (self.dragging)
	{
		self.camera.target = self.target.target;
	}
	else
	{
		self.camera.target[0] += (self.target.target[0] - self.camera.target[0]) * pan_t;
		self.camera.target[1] += (self.target.target[1] - self.camera.target[1]) * pan_t;
		if (math::abs(
			self.target.target[0] - self.camera.target[0]
		) < CAMERA_SNAP_EPSILON && math::abs(self.target.target[1] - self.camera.target[1]) < CAMERA_SNAP_EPSILON)
		{
			self.camera.target = self.target.target;
		}
	}

	self.camera.zoom += (self.target.zoom - self.camera.zoom) * zoom_t;
	if (math::abs(self.target.zoom - self.camera.zoom) < CAMERA_SNAP_EPSILON)
	{
		self.camera.zoom = self.target.zoom;
	}
	if (self.following && !self.dragging && math::abs(
		self.target.target[0] - self.camera.target[0]
	) < CAMERA_SNAP_EPSILON && math::abs(self.target.target[1] - self.camera.target[1]) < CAMERA_SNAP_EPSILON)
	{
		self.following = false;
	}
}

fn void Canvas.zoom_at(&self, float wheel, RLVector2 screen_anchor)
{
	if (self.block_zoom || wheel == 0.0f || self.target.zoom <= 0.0f) return;
	self.free_camera();
	RLVector2 world_under_cursor = screen_to_world_camera(self.target, screen_anchor);
	float new_zoom = math::clamp(
		self.target.zoom * math::pow(g_canvas_settings.zoom_step, wheel),
		g_canvas_settings.min_zoom,
		g_canvas_settings.max_zoom
	);
	self.target.zoom = new_zoom;
	self.target.target[0] = world_under_cursor[0] - (screen_anchor[0] - self.target.offset[0]) / new_zoom;
	self.target.target[1] = world_under_cursor[1] - (screen_anchor[1] - self.target.offset[1]) / new_zoom;
}

fn void Canvas.pan_by(&self, RLVector2 screen_delta)
{
	if (self.block_pan || self.target.zoom <= 0.0f) return;
	self.free_camera();
	self.target.target[0] -= screen_delta[0] / self.target.zoom;
	self.target.target[1] -= screen_delta[1] / self.target.zoom;
}

fn void Canvas.key_pan(&self, RLVector2 screen_delta)
{
	if (self.block_pan) return;
	self.free_camera();
	float zoom = self.target.zoom > 0.0f ? self.target.zoom : 1.0f;
	self.target.target[0] += screen_delta[0] / zoom;
	self.target.target[1] += screen_delta[1] / zoom;
	self.velocity = { 0.0f, 0.0f };
}

fn void Canvas.key_zoom(&self, float direction)
{
	self.free_camera();
	float zoom = self.target.zoom > 0.0f ? self.target.zoom : 1.0f;
	self.target.zoom = math::clamp(
		zoom * math::pow(g_canvas_settings.zoom_step, direction),
		g_canvas_settings.min_zoom,
		g_canvas_settings.max_zoom
	);
}

fn void Canvas.reset_zoom(&self)
{
	if (self.block_zoom) return;
	self.free_camera();
	self.target.zoom = 1.0f;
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

fn RLVector2 Canvas.clamp_delta(&self, RLVector2 delta)
{
	float len_sq = delta[0] * delta[0] + delta[1] * delta[1];
	if (len_sq <= g_canvas_settings.max_pan_delta * g_canvas_settings.max_pan_delta) return delta;
	float scale = g_canvas_settings.max_pan_delta / math::sqrt(len_sq);
	return { delta[0] * scale, delta[1] * scale };
}

fn bool Canvas.is_over_ui(&self, RLVector2 screen)
{
	return self.pointer_over_ui;
}

fn RLVector2 Canvas.screen_to_world(&self, RLVector2 screen)
{
	return screen_to_world_camera(self.camera, screen);
}

fn Rect Canvas.visible_world_rect(&self)
{
	RLVector2 min = self.screen_to_world({ 0.0f, 0.0f });
	RLVector2 max = self.screen_to_world({ (float)rl::get_screen_width(), (float)rl::get_screen_height() });
	return { .x = min[0], .y = min[1], .width = max[0] - min[0], .height = max[1] - min[1] };
}