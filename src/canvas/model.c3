module yun::canvas;

import raylib6::rl;
import std::math;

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