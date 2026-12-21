module yun::canvas;

import raylib6::rl;
import std::math;
import yun::skin;
import yun::style;
import yun::theme;
import yun::ui;

const float BASE_CELL                  = 64.0f;
const float MIN_GRID_PX                = 16.0f;
const float MAX_GRID_PX                = 64.0f;
const int MAJOR_EVERY                  = 8;
const int MAX_GRID_LINES               = 4096;
const int MAX_GRID_POINTS              = 12000;
const float DEFAULT_GRID_LINE_WIDTH    = 1.0f;
const float MIN_GRID_LINE_WIDTH        = 0.25f;
const float MAX_GRID_LINE_WIDTH        = 8.0f;
const float DEFAULT_GRID_DOT_RADIUS    = 1.0f;
const float MIN_GRID_DOT_RADIUS        = 0.25f;
const float MAX_GRID_DOT_RADIUS        = 8.0f;
const float DEFAULT_GRID_CROSS_SIZE    = 2.5f;
const float MIN_GRID_CROSS_SIZE        = 0.5f;
const float MAX_GRID_CROSS_SIZE        = 16.0f;
const float GRID_MAJOR_MARKER_SCALE    = 2.0f;
const float GRID_MAJOR_STROKE_SCALE    = 1.25f;
const float DRAG_THRESHOLD_PX          = 4.0f;
const float MAX_PAN_DELTA_PX           = 200.0f;
const float MIN_ZOOM                   = 0.1f;
const float MAX_ZOOM                   = 8.0f;
const float FIT_MAX_ZOOM               = 1.0f;
const float FIT_MARGIN                 = 40.0f;
const float ZOOM_STEP                  = 1.1f;
const float PAN_RESPONSIVENESS         = 20.0f;
const float ZOOM_RESPONSIVENESS        = 16.0f;
const float INERTIA_FRICTION_PER_FRAME = 0.9f;
const float EDGE_PAN_MARGIN            = 48.0f;
const float EDGE_PAN_SPEED             = 900.0f;
const float GRAB_FOLLOW_MARGIN_X       = 0.15f;
const float GRAB_FOLLOW_MARGIN_Y       = 0.15f;
const float GRAB_FOLLOW_MIN_X          = 80.0f;
const float GRAB_FOLLOW_MIN_Y          = 60.0f;
const float INERTIA_MIN_SPEED          = 5.0f;
const float MAX_FRAME_DT               = 0.05f;
const float CAMERA_SNAP_EPSILON        = 0.001f;
const bool SMOOTHING_ENABLED           = true;

enum GridStyle
{
	LINES,
	DOTS,
	CROSSES,
	DIAMONDS,
}

enum CameraMode : int
{
	LOCKED,
	FREE,
}

struct CanvasSettings
{
	float min_zoom;
	float max_zoom;
	float zoom_step;
	float key_pan_step;
	float pan_responsiveness;
	float zoom_responsiveness;
	bool smoothing;
	float inertia_friction;
	float inertia_min_speed;
	float drag_threshold;
	float max_pan_delta;
	bool grid;
	float grid_cell;
	float grid_min_px;
	float grid_max_px;
	float grid_line_width;
	float grid_dot_radius;
	float grid_cross_size;
	GridStyle grid_style;
	bool snap_to_grid;
	float snap_step;
	float jump_zoom_min;
	float jump_zoom_target;
	bool follow_selection;
}

const CanvasSettings DEFAULT_SETTINGS = {
	.min_zoom = MIN_ZOOM,
	.max_zoom = MAX_ZOOM,
	.zoom_step = ZOOM_STEP,
	.key_pan_step = 48.0f,
	.pan_responsiveness = PAN_RESPONSIVENESS,
	.zoom_responsiveness = ZOOM_RESPONSIVENESS,
	.smoothing = SMOOTHING_ENABLED,
	.inertia_friction = INERTIA_FRICTION_PER_FRAME,
	.inertia_min_speed = INERTIA_MIN_SPEED,
	.drag_threshold = DRAG_THRESHOLD_PX,
	.max_pan_delta = MAX_PAN_DELTA_PX,
	.grid = true,
	.grid_cell = BASE_CELL,
	.grid_min_px = MIN_GRID_PX,
	.grid_max_px = MAX_GRID_PX,
	.grid_line_width = DEFAULT_GRID_LINE_WIDTH,
	.grid_dot_radius = DEFAULT_GRID_DOT_RADIUS,
	.grid_cross_size = DEFAULT_GRID_CROSS_SIZE,
	.grid_style = GridStyle.LINES,
	.snap_to_grid = true,
	.snap_step = 0.0f,
	.jump_zoom_min = 0.6f,
	.jump_zoom_target = 1.0f,
	.follow_selection = true,
};

CanvasSettings g_canvas_settings = DEFAULT_SETTINGS;

fn void reset_settings()
{
	g_canvas_settings = DEFAULT_SETTINGS;
}

fn CanvasSettings settings()
{
	return g_canvas_settings;
}

fn void set_settings(CanvasSettings value)
{
	if (value.zoom_step < 1.001f) value.zoom_step = 1.001f;
	if (value.pan_responsiveness < 0.1f) value.pan_responsiveness = 0.1f;
	if (value.zoom_responsiveness < 0.1f) value.zoom_responsiveness = 0.1f;
	if (value.inertia_friction < 0.0f) value.inertia_friction = 0.0f;
	if (value.inertia_friction > 0.99f) value.inertia_friction = 0.99f;
	if (value.inertia_min_speed < 0.0f) value.inertia_min_speed = 0.0f;
	if (value.drag_threshold < 0.0f) value.drag_threshold = 0.0f;
	if (value.max_pan_delta < 1.0f) value.max_pan_delta = 1.0f;
	if (value.grid_cell < 1.0f) value.grid_cell = 1.0f;
	if (value.snap_step < 0.0f) value.snap_step = 0.0f;
	if (value.snap_step > 1024.0f) value.snap_step = 1024.0f;

	if (value.max_zoom < 0.02f) value.max_zoom = 0.02f;
	if (value.max_zoom > 100.0f) value.max_zoom = 100.0f;
	if (value.min_zoom < 0.001f) value.min_zoom = 0.001f;
	if (value.min_zoom > value.max_zoom - 0.001f) value.min_zoom = value.max_zoom - 0.001f;

	if (value.grid_max_px < 1.0f) value.grid_max_px = 1.0f;
	if (value.grid_min_px < 0.5f) value.grid_min_px = 0.5f;
	if (value.grid_min_px > value.grid_max_px - 0.5f) value.grid_min_px = value.grid_max_px - 0.5f;
	if (value.grid_line_width < MIN_GRID_LINE_WIDTH) value.grid_line_width = MIN_GRID_LINE_WIDTH;
	if (value.grid_line_width > MAX_GRID_LINE_WIDTH) value.grid_line_width = MAX_GRID_LINE_WIDTH;
	if (value.grid_dot_radius < MIN_GRID_DOT_RADIUS) value.grid_dot_radius = MIN_GRID_DOT_RADIUS;
	if (value.grid_dot_radius > MAX_GRID_DOT_RADIUS) value.grid_dot_radius = MAX_GRID_DOT_RADIUS;
	if (value.grid_cross_size < MIN_GRID_CROSS_SIZE) value.grid_cross_size = MIN_GRID_CROSS_SIZE;
	if (value.grid_cross_size > MAX_GRID_CROSS_SIZE) value.grid_cross_size = MAX_GRID_CROSS_SIZE;

	if (value.jump_zoom_target < 0.01f) value.jump_zoom_target = 0.01f;
	if (value.jump_zoom_min < 0.001f) value.jump_zoom_min = 0.001f;
	if (value.jump_zoom_min > value.jump_zoom_target) value.jump_zoom_min = value.jump_zoom_target;

	g_canvas_settings = value;
}

struct Canvas
{
	RLCamera2D camera;
	RLCamera2D target;
	RLVector2 velocity;
	float top_inset;
	float bottom_inset;
	float left_inset;
	float right_inset;
	bool pointer_over_ui;
	bool block_zoom;
	bool block_pan;
	bool drag_pending;
	bool dragging;
	RLMouseButton drag_button;
	RLVector2 drag_start;
	bool following;
	RLVector2 follow_center;
	CameraMode camera_mode;
	bool camera_manual;
	bool offset_override;
	float override_offset_x;
	float override_offset_y;
}

fn void Canvas.init(&self)
{
	RLCamera2D initial = {
		.offset = { (float)rl::get_screen_width() / 2.0f, (float)rl::get_screen_height() / 2.0f },
		.target = { 0.0f, 0.0f },
		.rotation = 0.0f,
		.zoom = 1.0f,
	};
	self.camera = initial;
	self.target = initial;
	self.top_inset = 0.0f;
	self.bottom_inset = 0.0f;
	self.left_inset = 0.0f;
	self.right_inset = 0.0f;
	self.following = false;
	self.follow_center = { 0.0f, 0.0f };
	self.camera_mode = CameraMode.LOCKED;
	self.camera_manual = false;
	self.offset_override = false;
	self.override_offset_x = 0.0f;
	self.override_offset_y = 0.0f;
}

fn void Canvas.set_offset_override(&self, float x, float y)
{
	self.offset_override = true;
	self.override_offset_x = x;
	self.override_offset_y = y;
	self.camera.offset = { x, y };
	self.target.offset = self.camera.offset;
}

fn void Canvas.clear_offset_override(&self)
{
	self.offset_override = false;
}

fn void Canvas.follow(&self, RLVector2 center)
{
	self.following = true;
	self.follow_center = center;
	self.target.target = center;
}

fn void Canvas.unfollow(&self)
{
	self.following = false;
}

fn void Canvas.lock_camera(&self)
{
	self.camera_mode = CameraMode.LOCKED;
}

fn void Canvas.free_camera(&self)
{
	self.camera_mode = CameraMode.FREE;
	self.following = false;
}

fn bool Canvas.camera_locked(&self)
{
	return self.camera_mode == CameraMode.LOCKED;
}

fn RLVector2 Canvas.usable_center_screen(&self)
{
	Rect usable = self.usable_rect();
	return { usable.x + usable.width * 0.5f, usable.y + usable.height * 0.5f };
}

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

fn void Canvas.draw_crosshair(&self)
{
	if (self.camera_mode != CameraMode.FREE || self.camera_manual) return;
	Rect usable = self.usable_rect();
	if (usable.width <= 0.0f || usable.height <= 0.0f) return;
	float cx     = usable.x + usable.width * 0.5f;
	float cy     = usable.y + usable.height * 0.5f;
	float gap    = ui::pxf(4.0f);
	float arm    = ui::pxf(12.0f);
	float thin   = ui::pxf(2.0f);
	float halo   = thin + ui::pxf(2.0f);
	RLColor ring = theme::current().focus_ring;
	RLColor dark = { 0, 0, 0, 170 };
	for (int pass = 0; pass < 2; pass++)
	{
		float thickness = pass == 0 ? halo : thin;
		RLColor color   = pass == 0 ? dark : ring;
		rl::draw_line_ex({ cx - gap - arm, cy }, { cx - gap, cy }, thickness, color);
		rl::draw_line_ex({ cx + gap, cy }, { cx + gap + arm, cy }, thickness, color);
		rl::draw_line_ex({ cx, cy - gap - arm }, { cx, cy - gap }, thickness, color);
		rl::draw_line_ex({ cx, cy + gap }, { cx, cy + gap + arm }, thickness, color);
	}
	rl::draw_circle_v({ cx, cy }, ui::pxf(1.5f), ring);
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

fn float snap_step(float zoom)
{
	if (g_canvas_settings.snap_step > 0.0f) return g_canvas_settings.snap_step;
	return grid_step(zoom);
}

fn float snap_value(float value, float step)
{
	if (step <= 0.0f) return value;
	return math::round(value / step) * step;
}

fn float grid_step(float zoom)
{
	if (zoom <= 0.0f) return g_canvas_settings.grid_cell;
	float step = g_canvas_settings.grid_cell;
	while (step * zoom < g_canvas_settings.grid_min_px) step *= 2.0f;
	while (step * zoom > g_canvas_settings.grid_max_px) step *= 0.5f;
	return step;
}

fn GridStyle grid_style_for_name(String name)
{
	if (name.compare_to("dots") == 0) return GridStyle.DOTS;
	if (name.compare_to("crosses") == 0) return GridStyle.CROSSES;
	if (name.compare_to("diamonds") == 0) return GridStyle.DIAMONDS;
	return GridStyle.LINES;
}

fn bool grid_major_index(sz index)
{
	sz rem = index % MAJOR_EVERY;
	if (rem < 0) rem += MAJOR_EVERY;
	return rem == 0;
}

fn float grid_line_width_world(float zoom)
{
	return g_canvas_settings.grid_line_width / zoom;
}

fn float grid_marker_width_world(float zoom, bool major)
{
	float width = g_canvas_settings.grid_line_width;
	if (major) width *= GRID_MAJOR_STROKE_SCALE;
	return width / zoom;
}

fn float grid_dot_radius_world(float zoom, bool major)
{
	float radius = g_canvas_settings.grid_dot_radius;
	if (major) radius *= GRID_MAJOR_MARKER_SCALE;
	return radius / zoom;
}

fn float grid_cross_arm_world(float zoom, bool major)
{
	float arm = g_canvas_settings.grid_cross_size;
	if (major) arm *= GRID_MAJOR_MARKER_SCALE;
	return arm / zoom;
}

fn void Canvas.draw_grid_markers(&self, Rect world, float step, float zoom, bool major_only)
{
	float spacing       = major_only ? step * (float)MAJOR_EVERY : step;
	sz ix0              = (sz)math::floor(world.x / spacing);
	sz ix1              = (sz)math::floor((world.x + world.width) / spacing);
	sz iy0              = (sz)math::floor(world.y / spacing);
	sz iy1              = (sz)math::floor((world.y + world.height) / spacing);
	float dot_minor     = grid_dot_radius_world(zoom, false);
	float dot_major     = grid_dot_radius_world(zoom, true);
	RLColor minor_color = theme::current().grid_minor;
	RLColor major_color = theme::current().grid_major;

	for (sz iy = iy0; iy <= iy1; iy++)
	{
		float y = (float)iy * spacing;
		bool my = major_only || grid_major_index(iy);
		for (sz ix = ix0; ix <= ix1; ix++)
		{
			bool mx       = major_only || grid_major_index(ix);
			bool major    = my && mx;
			float x       = (float)ix * spacing;
			float radius  = major ? dot_major : dot_minor;
			RLColor color = major ? major_color : minor_color;
			rl::draw_circle_v({ x, y }, radius, color);
		}
	}
}

fn float grid_cross_snap(float value, int thickness)
{
	if ((thickness & 1) != 0) return math::floor(value) + 0.5f;
	return math::round(value);
}

fn void grid_cross_quad(float x0, float y0, float w, float h)
{
	float x1 = x0 + w;
	float y1 = y0 + h;
	rl::gl_vertex2f(x0, y0);
	rl::gl_vertex2f(x0, y1);
	rl::gl_vertex2f(x1, y1);
	rl::gl_vertex2f(x1, y0);
}

fn void grid_cross_emit(float px, float py, int thick, float arm)
{
	float half_t = (float)thick * 0.5f;
	float cx     = grid_cross_snap(px, thick);
	float cy     = grid_cross_snap(py, thick);
	grid_cross_quad(cx - arm, cy - half_t, arm * 2.0f, (float)thick);
	grid_cross_quad(cx - half_t, cy - arm, (float)thick, arm * 2.0f);
}

fn void Canvas.draw_grid_crosses(&self)
{
	if (!g_canvas_settings.grid) return;
	Rect world = self.visible_world_rect();
	if (world.width <= 0.0f || world.height <= 0.0f) return;
	float step       = grid_step(self.camera.zoom);
	float line_count = world.width / step + world.height / step;
	if (line_count > MAX_GRID_LINES) return;
	sz ix0          = (sz)math::floor(world.x / step);
	sz ix1          = (sz)math::floor((world.x + world.width) / step);
	sz iy0          = (sz)math::floor(world.y / step);
	sz iy1          = (sz)math::floor((world.y + world.height) / step);
	sz count        = (ix1 - ix0 + 1) * (iy1 - iy0 + 1);
	bool major_only = count > MAX_GRID_POINTS;
	float spacing   = major_only ? step * (float)MAJOR_EVERY : step;
	if (major_only)
	{
		ix0 = (sz)math::floor(world.x / spacing);
		ix1 = (sz)math::floor((world.x + world.width) / spacing);
		iy0 = (sz)math::floor(world.y / spacing);
		iy1 = (sz)math::floor((world.y + world.height) / spacing);
	}
	Theme* t            = theme::current();
	RLColor minor_color = t.grid_minor;
	RLColor major_color = t.grid_major;
	float base_thick    = math::max(1.0f, math::round(g_canvas_settings.grid_line_width));
	float base_arm      = math::max(1.0f, g_canvas_settings.grid_cross_size);
	int minor_thick     = (int)math::round(base_thick);
	if (minor_thick < 1) minor_thick = 1;
	int major_thick = (int)math::round(base_thick * GRID_MAJOR_STROKE_SCALE);
	if (major_thick < 1) major_thick = 1;
	float minor_arm = math::round(base_arm);
	if (minor_arm < (float)minor_thick * 0.5f) minor_arm = (float)minor_thick * 0.5f;
	float major_arm = math::round(base_arm * GRID_MAJOR_MARKER_SCALE);
	if (major_arm < (float)major_thick * 0.5f) major_arm = (float)major_thick * 0.5f;
	float zoom       = self.camera.zoom > 0.0f ? self.camera.zoom : 1.0f;
	float rotation   = self.camera.rotation * math::PI / 180.0f;
	float sin_rot    = math::sin(rotation);
	float cos_rot    = math::cos(rotation);
	RLVector2 target = self.camera.target;
	RLVector2 offset = self.camera.offset;
	bool rotated     = rotation != 0.0f;
	rl::gl_set_texture(rl::gl_get_texture_id_default());
	rl::gl_begin(rl::RL_QUADS);
	rl::gl_tex_coord2f(0.5f, 0.5f);
	rl::gl_color4ub(minor_color[0], minor_color[1], minor_color[2], minor_color[3]);
	for (sz iy = iy0; iy <= iy1; iy++)
	{
		float wy = (float)iy * spacing;
		bool my  = !major_only && grid_major_index(iy);
		float dy = (wy - target[1]) * zoom;
		for (sz ix = ix0; ix <= ix1; ix++)
		{
			if (!major_only && grid_major_index(ix) && my) continue;
			float wx = (float)ix * spacing;
			float dx = (wx - target[0]) * zoom;
			float px;
			float py;
			if (rotated)
			{
				px = dx * cos_rot - dy * sin_rot + offset[0];
				py = dx * sin_rot + dy * cos_rot + offset[1];
			}
			else
			{
				px = dx + offset[0];
				py = dy + offset[1];
			}
			grid_cross_emit(px, py, minor_thick, minor_arm);
		}
	}
	rl::gl_color4ub(major_color[0], major_color[1], major_color[2], major_color[3]);
	for (sz iy = iy0; iy <= iy1; iy++)
	{
		float wy = (float)iy * spacing;
		bool my  = major_only || grid_major_index(iy);
		if (!my) continue;
		float dy = (wy - target[1]) * zoom;
		for (sz ix = ix0; ix <= ix1; ix++)
		{
			if (!major_only && !grid_major_index(ix)) continue;
			float wx = (float)ix * spacing;
			float dx = (wx - target[0]) * zoom;
			float px;
			float py;
			if (rotated)
			{
				px = dx * cos_rot - dy * sin_rot + offset[0];
				py = dx * sin_rot + dy * cos_rot + offset[1];
			}
			else
			{
				px = dx + offset[0];
				py = dy + offset[1];
			}
			grid_cross_emit(px, py, major_thick, major_arm);
		}
	}
	rl::gl_end();
}

fn void Canvas.draw_grid_diamonds(&self, Rect world, float step, float zoom)
{
	float x0            = world.x;
	float x1            = world.x + world.width;
	float y0            = world.y;
	float y1            = world.y + world.height;
	float thick         = grid_line_width_world(zoom);
	RLColor minor_color = theme::current().grid_minor;
	RLColor major_color = theme::current().grid_major;

	sz sum0 = (sz)math::floor((x0 + y0) / step);
	sz sum1 = (sz)math::ceil((x1 + y1) / step);
	for (sz k = sum0; k <= sum1; k++)
	{
		float c  = (float)k * step;
		float sx = math::max(x0, c - y1);
		float ex = math::min(x1, c - y0);
		if (sx >= ex) continue;
		rl::draw_line_ex({ sx, c - sx }, { ex, c - ex }, thick, grid_major_index(k) ? major_color : minor_color);
	}

	sz diff0 = (sz)math::floor((x0 - y1) / step);
	sz diff1 = (sz)math::ceil((x1 - y0) / step);
	for (sz k = diff0; k <= diff1; k++)
	{
		float c  = (float)k * step;
		float sx = math::max(x0, y0 + c);
		float ex = math::min(x1, y1 + c);
		if (sx >= ex) continue;
		rl::draw_line_ex({ sx, sx - c }, { ex, ex - c }, thick, grid_major_index(k) ? major_color : minor_color);
	}
}

fn void Canvas.draw_grid(&self)
{
	if (!g_canvas_settings.grid) return;
	Rect world = self.visible_world_rect();
	if (world.width <= 0.0f || world.height <= 0.0f) return;

	float step       = grid_step(self.camera.zoom);
	float major      = step * (float)MAJOR_EVERY;
	float thick      = grid_line_width_world(self.camera.zoom);
	float line_count = world.width / step + world.height / step;
	if (line_count > MAX_GRID_LINES) return;

	if (g_canvas_settings.grid_style == GridStyle.DOTS)
	{
		sz ix0   = (sz)math::floor(world.x / step);
		sz ix1   = (sz)math::floor((world.x + world.width) / step);
		sz iy0   = (sz)math::floor(world.y / step);
		sz iy1   = (sz)math::floor((world.y + world.height) / step);
		sz count = (ix1 - ix0 + 1) * (iy1 - iy0 + 1);
		self.draw_grid_markers(world, step, self.camera.zoom, count > MAX_GRID_POINTS);
		return;
	}
	if (g_canvas_settings.grid_style == GridStyle.DIAMONDS)
	{
		self.draw_grid_diamonds(world, step, self.camera.zoom);
		return;
	}

	float x0 = math::floor(world.x / step) * step;
	for (float x = x0; x <= world.x + world.width; x += step)
	{
		rl::draw_line_ex({ x, world.y }, { x, world.y + world.height }, thick, theme::current().grid_minor);
	}
	float y0 = math::floor(world.y / step) * step;
	for (float y = y0; y <= world.y + world.height; y += step)
	{
		rl::draw_line_ex({ world.x, y }, { world.x + world.width, y }, thick, theme::current().grid_minor);
	}

	float major_x0 = math::floor(world.x / major) * major;
	for (float x = major_x0; x <= world.x + world.width; x += major)
	{
		rl::draw_line_ex({ x, world.y }, { x, world.y + world.height }, thick, theme::current().grid_major);
	}
	float major_y0 = math::floor(world.y / major) * major;
	for (float y = major_y0; y <= world.y + world.height; y += major)
	{
		rl::draw_line_ex({ world.x, y }, { world.x + world.width, y }, thick, theme::current().grid_major);
	}
}

fn void Canvas.draw(&self)
{
	style::sync_chrome();
	ui::surface_draw(
		{ .x = 0.0f, .y = 0.0f, .width = (float)rl::get_screen_width(), .height = (float)rl::get_screen_height() },
		theme::current().window_bg,
		0.0f,
		skin::SurfaceId.APP
	);
	if (g_canvas_settings.grid && g_canvas_settings.grid_style == GridStyle.CROSSES)
	{
		self.draw_grid_crosses();
	}
	else
	{
		rl::@mode2d(self.camera)
		{
			self.draw_grid();
		};
	}
}