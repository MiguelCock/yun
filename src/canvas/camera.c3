module yun::canvas;

import raylib6::rl;
import std::math;
import yun::ui;

const uint CANVAS_CAMERA_WIDGET = 900000;

fn ui::WidgetId canvas_camera_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, CANVAS_CAMERA_WIDGET);
}

fn void Canvas.cancel_motion(&self)
{
	ui::WidgetId widget = canvas_camera_widget();
	if (ui::interaction_pointer_captured_by(widget)) ui::interaction_release_pointer_capture();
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

	float dt           = math::min(rl::get_frame_time(), MAX_FRAME_DT);
	RLVector2 mouse    = ui::interaction_pointer();
	bool pointer_valid = ui::interaction_pointer_valid();

	if (self.block_pan) self.cancel_motion();

	float wheel = ui::interaction_wheel_move();
	if (wheel != 0.0f && !self.block_zoom && pointer_valid)
	{
		self.velocity = { 0.0f, 0.0f };
		self.zoom_at(wheel, mouse);
	}

	if (!self.block_pan && pointer_valid && !self.drag_pending && !self.dragging)
	{
		if (ui::interaction_pointer_pressed(rl::RLMouseButton.MIDDLE))
		{
			self.begin_drag(rl::RLMouseButton.MIDDLE, mouse);
			ui::interaction_capture_pointer(canvas_camera_widget(), rl::RLMouseButton.MIDDLE);
		}
		else if (ui::interaction_pointer_pressed(
			rl::RLMouseButton.LEFT
		) && !self.is_over_ui(mouse) && !ui::interaction_pointer_consumed())
		{
			self.begin_drag(rl::RLMouseButton.LEFT, mouse);
			ui::interaction_capture_pointer(canvas_camera_widget(), rl::RLMouseButton.LEFT);
		}
	}

	if (!self.block_pan && (self.drag_pending || self.dragging))
	{
		if (!ui::interaction_pointer_down(self.drag_button))
		{
			self.drag_pending = false;
			self.dragging = false;
			ui::WidgetId widget = canvas_camera_widget();
			if (ui::interaction_pointer_captured_by(widget)) ui::interaction_release_pointer_capture();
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
				RLVector2 screen_delta = self.clamp_delta(ui::interaction_pointer_delta());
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