module yun::canvas @test;

import raylib6::rl;
import std::math;
import yun::test_support;

fn void test_reset_zoom_returns_to_one()
{
	Canvas c;
	c.target.zoom = 4.0f;
	c.reset_zoom();
	assert(c.target.zoom == 1.0f);
}

fn void test_fit_zoom_centers_and_clamps()
{
	Canvas c;
	Rect content = { .x = 100.0f, .y = 50.0f, .width = 2000.0f, .height = 1000.0f };
	c.fit_zoom(content, 1200, 800);
	assert(c.target.zoom > MIN_ZOOM && c.target.zoom < 1.0f);
	assert(c.target.target[0] == 1100.0f);
	assert(c.target.target[1] == 550.0f);

	Rect tiny = { .x = 0.0f, .y = 0.0f, .width = 1.0f, .height = 1.0f };
	c.fit_zoom(tiny, 1200, 800);
	assert(c.target.zoom == FIT_MAX_ZOOM);

	Rect empty = { .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 0.0f };
	c.target.zoom = 2.0f;
	c.fit_zoom(empty, 1200, 800);
	assert(c.target.zoom == 2.0f);
}

fn void test_zoom_preserves_world_point_under_cursor()
{
	Canvas c;
	c.camera = {
		.offset = { 400.0f, 300.0f },
		.target = { 0.0f, 0.0f },
		.rotation = 0.0f,
		.zoom = 1.0f,
	};
	c.target = c.camera;
	RLVector2 anchor = { 120.0f, 90.0f };
	RLVector2 before = screen_to_world_camera(c.target, anchor);
	c.zoom_at(1.0f, anchor);
	RLVector2 after = screen_to_world_camera(c.target, anchor);
	assert(math::is_approx(before[0], after[0], 0.001f));
	assert(math::is_approx(before[1], after[1], 0.001f));
}

fn void test_zoom_is_geometric()
{
	Canvas c;
	c.camera.offset = { 400.0f, 300.0f };
	c.camera.target = { 0.0f, 0.0f };
	c.camera.zoom = 1.0f;
	c.target = c.camera;
	c.zoom_at(1.0f, { 400.0f, 300.0f });
	assert(math::is_approx(c.target.zoom, ZOOM_STEP, 0.0001f));
	c.zoom_at(2.0f, { 400.0f, 300.0f });
	assert(math::is_approx(c.target.zoom, ZOOM_STEP * ZOOM_STEP * ZOOM_STEP, 0.0001f));
}

fn void test_zoom_clamps()
{
	Canvas c;
	c.camera.offset = { 400.0f, 300.0f };
	c.camera.target = { 0.0f, 0.0f };
	c.camera.zoom = 1.0f;
	c.target = c.camera;
	for (int i = 0; i < 100; i++)
	{
		c.zoom_at(10.0f, { 400.0f, 300.0f });
	}
	assert(c.target.zoom == MAX_ZOOM);
	for (int i = 0; i < 100; i++)
	{
		c.zoom_at(-10.0f, { 400.0f, 300.0f });
	}
	assert(c.target.zoom == MIN_ZOOM);
}

fn void test_zoom_at_zero_is_noop()
{
	Canvas c;
	c.target.offset = { 400.0f, 300.0f };
	c.target.target = { 5.0f, -3.0f };
	c.target.zoom = 2.0f;
	c.zoom_at(0.0f, { 10.0f, 10.0f });
	assert(c.target.target[0] == 5.0f && c.target.target[1] == -3.0f);
	assert(c.target.zoom == 2.0f);
}

fn void test_zoom_anchor_targets_rendered_cursor_point()
{
	Canvas c;
	c.target.offset = { 400.0f, 300.0f };
	c.target.target = { 12.0f, -8.0f };
	c.target.zoom = 1.0f;
	c.camera = c.target;
	RLVector2 anchor = { 250.0f, 180.0f };
	RLVector2 world  = screen_to_world_camera(c.camera, anchor);
	c.zoom_at(3.0f, anchor);
	RLVector2 end = screen_to_world_camera(c.target, anchor);
	assert(math::is_approx(world[0], end[0], 0.001f));
	assert(math::is_approx(world[1], end[1], 0.001f));
}

fn void test_ease_factor_is_frame_rate_independent()
{
	float t60 = ease_factor(PAN_RESPONSIVENESS, 1.0f / 60.0f);
	float t30 = ease_factor(PAN_RESPONSIVENESS, 1.0f / 30.0f);
	assert(math::is_approx((1.0f - t60) * (1.0f - t60), 1.0f - t30, 0.001f));
	assert(t60 > 0.0f && t60 < 1.0f);
}

fn void test_ease_camera_converges()
{
	Canvas c;
	c.target.target = { 100.0f, -50.0f };
	c.target.zoom = 2.0f;
	c.camera.target = { 0.0f, 0.0f };
	c.camera.zoom = 1.0f;
	for (int i = 0; i < 240; i++)
	{
		c.ease_camera(1.0f / 60.0f);
	}
	assert(math::is_approx(c.camera.target[0], 100.0f, 0.1f));
	assert(math::is_approx(c.camera.target[1], -50.0f, 0.1f));
	assert(math::is_approx(c.camera.zoom, 2.0f, 0.001f));
}

fn void test_inertia_decays_to_stop()
{
	Canvas c;
	c.target.zoom = 1.0f;
	c.target.target = { 0.0f, 0.0f };
	c.velocity = { 600.0f, 0.0f };
	for (int i = 0; i < 600; i++)
	{
		c.apply_inertia(1.0f / 60.0f);
	}
	assert(c.velocity[0] == 0.0f && c.velocity[1] == 0.0f);
	assert(c.target.target[0] < 0.0f);
}

fn void test_key_pan()
{
	Canvas c;
	c.target.zoom = 2.0f;
	c.target.target = { 0.0f, 0.0f };
	c.key_pan({ 20.0f, -10.0f });
	assert(math::is_approx(c.target.target[0], 10.0f, 0.001f));
	assert(math::is_approx(c.target.target[1], -5.0f, 0.001f));
}

fn void test_key_zoom_clamps()
{
	Canvas c;
	c.target.zoom = MAX_ZOOM;
	c.key_zoom(1.0f);
	assert(c.target.zoom <= MAX_ZOOM);
	c.target.zoom = MIN_ZOOM;
	c.key_zoom(-1.0f);
	assert(c.target.zoom >= MIN_ZOOM);
	c.target.zoom = 1.0f;
	c.key_zoom(1.0f);
	assert(c.target.zoom > 1.0f);
}

fn void test_fit_zoom_floor_clamps()
{
	Canvas c;
	Rect content = { .x = 0.0f, .y = 0.0f, .width = 100000.0f, .height = 100000.0f };
	c.fit_zoom_floor(content, 1000, 800, 0.4f);
	assert(c.target.zoom == 0.4f);
	assert(c.target.target[0] > 0.0f && c.target.target[1] > 0.0f);
}

fn void test_fit_zoom_floor_no_clamp()
{
	test_support::reset_canvas();
	defer test_support::reset_canvas();
	Canvas c;
	Rect content = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
	c.fit_zoom_floor(content, 1000, 800, 0.4f);
	assert(c.target.zoom == FIT_MAX_ZOOM);
}

fn void test_zoom_at_uses_target_camera_anchor()
{
	Canvas c = { };
	c.camera = {
		.offset = { 500.0f, 400.0f },
		.target = { 0.0f, 0.0f },
		.rotation = 0.0f,
		.zoom = 1.0f,
	};
	c.target = c.camera;
	RLVector2 anchor = { 600.0f, 400.0f };
	RLVector2 before = screen_to_world_camera(c.target, anchor);
	c.zoom_at(1.0f, anchor);
	RLVector2 after = screen_to_world_camera(c.target, anchor);
	assert(math::is_approx(before[0], after[0], 0.001f));
	assert(math::is_approx(before[1], after[1], 0.001f));
	assert(!c.following);
}

fn void test_follow_center_and_unfollow()
{
	Canvas c = { };
	c.target.target = { 0.0f, 0.0f };
	c.follow({ 120.0f, 80.0f });
	assert(c.following);
	assert(c.target.target[0] == 120.0f && c.target.target[1] == 80.0f);
	c.key_pan({ 10.0f, 0.0f });
	assert(!c.following);
}

fn void test_follow_clears_on_manual_zoom()
{
	Canvas c = { };
	c.target.zoom = 1.0f;
	c.follow({ 120.0f, 80.0f });
	assert(c.following);
	c.key_zoom(1.0f);
	assert(!c.following);
	c.follow({ 10.0f, 20.0f });
	assert(c.following);
	c.reset_zoom();
	assert(!c.following);
}

fn void test_follow_settles_and_releases()
{
	Canvas c = { };
	c.target.target = { 100.0f, 100.0f };
	c.camera = c.target;
	c.follow({ 100.0f, 100.0f });
	assert(c.following);
	c.ease_camera(0.016f);
	assert(!c.following);
}

fn void test_update_recenters_offsets_and_stops_slow_inertia()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_canvas();
	defer test_support::reset_canvas();

	Canvas c = { };
	c.top_inset = 34.0f;
	c.bottom_inset = 20.0f;
	c.left_inset = 120.0f;
	c.right_inset = 40.0f;
	c.camera.offset = { 1.0f, 2.0f };
	c.target.offset = { 3.0f, 4.0f };
	c.camera.target = { 5.0f, 6.0f };
	c.target.target = { 5.0f, 6.0f };
	c.camera.zoom = 2.0f;
	c.target.zoom = 2.0f;
	c.velocity = { 1.0f, 0.0f };

	c.update();
	assert(c.camera.offset[0] == 120.0f && c.camera.offset[1] == 34.0f);
	assert(c.target.offset[0] == 120.0f && c.target.offset[1] == 34.0f);
	assert(c.velocity[0] == 0.0f && c.velocity[1] == 0.0f);
	assert(c.camera.target[0] == 5.0f && c.camera.target[1] == 6.0f);
}

fn void test_update_snaps_camera_when_smoothing_disabled()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_canvas();
	defer test_support::reset_canvas();

	CanvasSettings cs = settings();
	cs.smoothing = false;
	set_settings(cs);

	Canvas c = { };
	c.camera.target = { 0.0f, 0.0f };
	c.camera.zoom = 1.0f;
	c.target.target = { 100.0f, -50.0f };
	c.target.zoom = 2.0f;
	c.velocity = { 500.0f, 0.0f };
	c.follow({ 25.0f, 10.0f });

	c.update();
	assert(c.camera.target[0] == c.target.target[0]);
	assert(c.camera.target[1] == c.target.target[1]);
	assert(c.camera.zoom == 2.0f);
	assert(!c.following);
}

fn void test_begin_drag_clears_follow_and_velocity()
{
	Canvas c = { };
	c.follow({ 25.0f, 10.0f });
	c.velocity = { 400.0f, -20.0f };
	c.target.zoom = 2.0f;
	c.begin_drag(RLMouseButton.LEFT, { 12.0f, 34.0f });
	assert(!c.following);
	assert(c.drag_pending);
	assert(!c.dragging);
	assert(c.drag_button == RLMouseButton.LEFT);
	assert(c.drag_start[0] == 12.0f && c.drag_start[1] == 34.0f);
	assert(c.velocity[0] == 0.0f && c.velocity[1] == 0.0f);
}

fn void test_fit_project_ignores_block_zoom_and_empty_content()
{
	test_support::reset_canvas();
	defer test_support::reset_canvas();

	Canvas c = { };
	c.target.zoom = 2.0f;
	c.target.target = { 10.0f, 20.0f };
	Rect content = { .x = 100.0f, .y = 50.0f, .width = 2000.0f, .height = 1000.0f };
	c.block_zoom = true;
	c.fit_project(content, 1200, 800);
	assert(c.target.zoom > MIN_ZOOM && c.target.zoom < FIT_MAX_ZOOM);
	assert(c.target.target[0] == 1100.0f && c.target.target[1] == 550.0f);

	c.target.zoom = 2.0f;
	c.target.target = { 1.0f, 1.0f };
	c.fit_project({ .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 10.0f }, 1200, 800);
	assert(c.target.zoom == 2.0f);
	assert(c.target.target[0] == 1.0f && c.target.target[1] == 1.0f);

	c.fit_zoom(content, 1200, 800);
	assert(c.target.zoom == 2.0f);
	assert(c.target.target[0] == 1.0f && c.target.target[1] == 1.0f);
}

fn void test_camera_mode_transitions_and_target_fit_math()
{
	Canvas c;
	c.init();
	assert(c.camera_mode == CameraMode.LOCKED && c.camera_locked());
	c.pan_by({ 5.0f, 0.0f });
	assert(c.camera_mode == CameraMode.FREE);
	c.lock_camera();
	assert(c.camera_locked());
	c.key_pan({ 5.0f, 0.0f });
	assert(c.camera_mode == CameraMode.FREE);
	c.lock_camera();
	c.key_zoom(1.0f);
	assert(c.camera_mode == CameraMode.FREE);
	c.lock_camera();
	c.target.zoom = 1.0f;
	c.zoom_at(1.0f, { 0.0f, 0.0f });
	assert(c.camera_mode == CameraMode.FREE);
	c.lock_camera();
	c.reset_zoom();
	assert(c.camera_mode == CameraMode.FREE);

	Rect usable = { .x = 120.0f, .y = 34.0f, .width = 1120.0f, .height = 666.0f };
	Rect wide   = { .x = 0.0f, .y = 0.0f, .width = 2240.0f, .height = 333.0f };
	assert(math::is_approx(fit_zoom_in_usable(usable, wide, 0.0f, 0.1f, 8.0f), 0.5f, 0.001f));
	Rect tall = { .x = 0.0f, .y = 0.0f, .width = 560.0f, .height = 1332.0f };
	assert(math::is_approx(fit_zoom_in_usable(usable, tall, 0.0f, 0.1f, 8.0f), 0.5f, 0.001f));
	Rect small = { .x = 0.0f, .y = 0.0f, .width = 200.0f, .height = 100.0f };
	assert(math::is_approx(fit_zoom_in_usable(usable, small, 40.0f, 0.1f, 8.0f), 5.2f, 0.001f));
	assert(fit_zoom_in_usable(usable, small, 40.0f, 0.1f, 1.0f) == 1.0f);
	Rect huge = { .x = 0.0f, .y = 0.0f, .width = 100000.0f, .height = 100000.0f };
	assert(fit_zoom_in_usable(usable, huge, 0.0f, 0.1f, 8.0f) == 0.1f);

	Rect oversized = { .x = 0.0f, .y = 0.0f, .width = 2240.0f, .height = 333.0f };
	assert(math::is_approx(track_target_zoom(2.0f, usable, oversized, 0.1f, 8.0f), 0.5f, 0.001f));
	assert(track_target_zoom(0.4f, usable, oversized, 0.1f, 8.0f) == 0.4f);
	assert(track_target_zoom(0.8f, usable, small, 0.1f, 8.0f) == 0.8f);
}