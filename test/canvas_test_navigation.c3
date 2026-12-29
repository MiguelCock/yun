module yun::canvas @test;

import raylib6::rl;
import std::math;
import yun::test_support;

fn void test_pan_target_is_zoom_scaled()
{
	Canvas c;
	c.target.zoom = 1.0f;
	c.pan_by({ 10.0f, 0.0f });
	assert(c.target.target[0] == -10.0f);

	c.target.zoom = 0.5f;
	c.target.target = { 0.0f, 0.0f };
	c.pan_by({ 10.0f, 0.0f });
	assert(c.target.target[0] == -20.0f);

	c.target.zoom = 2.0f;
	c.target.target = { 0.0f, 0.0f };
	c.pan_by({ 10.0f, 0.0f });
	assert(c.target.target[0] == -5.0f);
}

fn void test_pan_keeps_grabbed_world_point_under_cursor()
{
	Canvas c;
	c.target = {
		.offset = { 400.0f, 300.0f },
		.target = { 0.0f, 0.0f },
		.rotation = 0.0f,
		.zoom = 2.0f,
	};
	RLVector2 mouse0 = { 100.0f, 100.0f };
	RLVector2 world0 = screen_to_world_camera(c.target, mouse0);
	RLVector2 delta  = { 13.0f, -7.0f };
	c.pan_by(delta);
	RLVector2 mouse1 = { mouse0[0] + delta[0], mouse0[1] + delta[1] };
	RLVector2 world1 = screen_to_world_camera(c.target, mouse1);
	assert(math::is_approx(world0[0], world1[0], 0.001f));
	assert(math::is_approx(world0[1], world1[1], 0.001f));
}

fn void test_clamp_delta_caps_magnitude()
{
	Canvas c;
	RLVector2 large = c.clamp_delta({ 1000.0f, 0.0f });
	assert(math::is_approx(large[0], MAX_PAN_DELTA_PX, 0.001f));
	assert(large[1] == 0.0f);

	RLVector2 small = c.clamp_delta({ 1.0f, 2.0f });
	assert(small[0] == 1.0f && small[1] == 2.0f);
}

fn void test_edge_pan_delta()
{
	RLVector2 inside = { 500.0f, 400.0f };
	RLVector2 d      = edge_pan_delta(inside, 1000.0f, 800.0f, 40.0f, 48.0f, 900.0f, 1.0f, 0.1f);
	assert(d[0] == 0.0f && d[1] == 0.0f);

	d = edge_pan_delta({ 0.0f, 400.0f }, 1000.0f, 800.0f, 40.0f, 48.0f, 900.0f, 1.0f, 0.1f);
	assert(d[0] == -90.0f && d[1] == 0.0f);

	d = edge_pan_delta({ 1000.0f, 400.0f }, 1000.0f, 800.0f, 40.0f, 48.0f, 900.0f, 1.0f, 0.1f);
	assert(d[0] == 90.0f && d[1] == 0.0f);

	d = edge_pan_delta({ 500.0f, 40.0f }, 1000.0f, 800.0f, 40.0f, 48.0f, 900.0f, 1.0f, 0.1f);
	assert(d[0] == 0.0f && d[1] == -90.0f);

	d = edge_pan_delta({ 500.0f, 800.0f }, 1000.0f, 800.0f, 40.0f, 48.0f, 900.0f, 1.0f, 0.1f);
	assert(d[0] == 0.0f && d[1] == 90.0f);

	d = edge_pan_delta({ 0.0f, 400.0f }, 1000.0f, 800.0f, 40.0f, 48.0f, 900.0f, 2.0f, 0.1f);
	assert(d[0] == -45.0f);

	d = edge_pan_delta({ 0.0f, 400.0f }, 1000.0f, 800.0f, 40.0f, 48.0f, 900.0f, 1.0f, 0.0f);
	assert(d[0] == 0.0f && d[1] == 0.0f);
}

fn void test_keep_item_in_view_delta()
{
	Rect safe = { .x = 80.0f, .y = 60.0f, .width = 800.0f, .height = 600.0f };

	RLVector2 d = keep_item_in_view_delta({ .x = 400.0f, .y = 300.0f, .width = 50.0f, .height = 50.0f }, safe, 1.0f);
	assert(d[0] == 0.0f && d[1] == 0.0f);

	d = keep_item_in_view_delta({ .x = 10.0f, .y = 300.0f, .width = 50.0f, .height = 50.0f }, safe, 1.0f);
	assert(d[0] == -70.0f && d[1] == 0.0f);

	d = keep_item_in_view_delta({ .x = 900.0f, .y = 300.0f, .width = 50.0f, .height = 50.0f }, safe, 1.0f);
	assert(d[0] == 70.0f && d[1] == 0.0f);

	d = keep_item_in_view_delta({ .x = 400.0f, .y = 10.0f, .width = 50.0f, .height = 50.0f }, safe, 1.0f);
	assert(d[0] == 0.0f && d[1] == -50.0f);

	d = keep_item_in_view_delta({ .x = 400.0f, .y = 700.0f, .width = 50.0f, .height = 50.0f }, safe, 1.0f);
	assert(d[0] == 0.0f && d[1] == 90.0f);

	d = keep_item_in_view_delta({ .x = 200.0f, .y = 200.0f, .width = 900.0f, .height = 700.0f }, safe, 1.0f);
	assert(d[0] == 170.0f && d[1] == 190.0f);

	d = keep_item_in_view_delta({ .x = 10.0f, .y = 300.0f, .width = 50.0f, .height = 50.0f }, safe, 2.0f);
	assert(d[0] == -35.0f && d[1] == 0.0f);

	d = keep_item_in_view_delta({ .x = 10000.0f, .y = 300.0f, .width = 50.0f, .height = 50.0f }, safe, 1.0f);
	assert(d[0] == 800.0f && d[1] == 0.0f);

	d = keep_item_in_view_delta({ .x = -10000.0f, .y = 300.0f, .width = 50.0f, .height = 50.0f }, safe, 1.0f);
	assert(d[0] == -800.0f && d[1] == 0.0f);
}

fn void test_snap_value()
{
	assert(snap_value(10.0f, 16.0f) == 16.0f);
	assert(snap_value(7.0f, 16.0f) == 0.0f);
	assert(snap_value(-7.0f, 16.0f) == 0.0f);
	assert(snap_value(-9.0f, 16.0f) == -16.0f);
	assert(snap_value(10.0f, 0.0f) == 10.0f);
}

fn void test_usable_rect_with_insets()
{
	Rect r = usable_rect_for(1000.0f, 800.0f, 34.0f, 20.0f, 120.0f, 40.0f);
	assert(r.x == 120.0f && r.y == 34.0f);
	assert(r.width == 840.0f && r.height == 746.0f);

	Rect clamped = usable_rect_for(100.0f, 80.0f, 60.0f, 60.0f, 60.0f, 60.0f);
	assert(clamped.width == 0.0f && clamped.height == 0.0f);
}

fn void test_edge_pan_respects_insets()
{
	RLVector2 inside = { 500.0f, 400.0f };
	RLVector2 d      = edge_pan_delta(inside, 1000.0f, 800.0f, 34.0f, 48.0f, 900.0f, 1.0f, 0.1f, 20.0f, 120.0f, 40.0f);
	assert(d[0] == 0.0f && d[1] == 0.0f);

	d = edge_pan_delta({ 130.0f, 400.0f }, 1000.0f, 800.0f, 34.0f, 48.0f, 900.0f, 1.0f, 0.1f, 20.0f, 120.0f, 40.0f);
	assert(d[0] < 0.0f);
	d = edge_pan_delta({ 970.0f, 400.0f }, 1000.0f, 800.0f, 34.0f, 48.0f, 900.0f, 1.0f, 0.1f, 20.0f, 120.0f, 40.0f);
	assert(d[0] > 0.0f);
	d = edge_pan_delta({ 500.0f, 40.0f }, 1000.0f, 800.0f, 34.0f, 48.0f, 900.0f, 1.0f, 0.1f, 20.0f, 120.0f, 40.0f);
	assert(d[1] < 0.0f);
	d = edge_pan_delta({ 500.0f, 770.0f }, 1000.0f, 800.0f, 34.0f, 48.0f, 900.0f, 1.0f, 0.1f, 20.0f, 120.0f, 40.0f);
	assert(d[1] > 0.0f);
}

fn void test_fit_zoom_uses_all_insets()
{
	Canvas c;
	c.top_inset = 34.0f;
	c.bottom_inset = 20.0f;
	c.left_inset = 120.0f;
	c.right_inset = 40.0f;
	Rect content = { .x = 0.0f, .y = 0.0f, .width = 1000.0f, .height = 800.0f };
	c.fit_zoom(content, 1200, 900);
	Rect usable         = usable_rect_for(1200.0f, 900.0f, 34.0f, 20.0f, 120.0f, 40.0f);
	float expected_x    = (usable.width - 80.0f) / content.width;
	float expected_y    = (usable.height - 80.0f) / content.height;
	float expected_zoom = math::min(math::min(expected_x, expected_y), FIT_MAX_ZOOM);
	assert(math::is_approx(c.target.zoom, expected_zoom, 0.001f));
}

fn void test_snap_step_uses_explicit_override()
{
	test_support::reset_canvas();
	defer test_support::reset_canvas();

	CanvasSettings cs = settings();
	cs.snap_step = 8.0f;
	set_settings(cs);
	assert(snap_step(1.0f) == 8.0f);
	assert(snap_step(4.0f) == 8.0f);

	cs.snap_step = 0.0f;
	set_settings(cs);
	assert(snap_step(1.0f) == grid_step(1.0f));
	assert(snap_step(0.5f) == grid_step(0.5f));
}

fn void test_clamp_delta_respects_configured_limit()
{
	test_support::reset_canvas();
	defer test_support::reset_canvas();

	CanvasSettings cs = settings();
	cs.max_pan_delta = 10.0f;
	set_settings(cs);

	Canvas c          = { };
	RLVector2 clamped = c.clamp_delta({ 100.0f, 0.0f });
	assert(math::is_approx(clamped[0], 10.0f, 0.001f));
	assert(clamped[1] == 0.0f);
}

fn void test_zero_zoom_guards_and_grid_step_fallback()
{
	test_support::reset_canvas();
	defer test_support::reset_canvas();

	Canvas c = { };
	c.target.zoom = 0.0f;
	c.target.target = { 3.0f, 4.0f };
	c.pan_by({ 100.0f, 100.0f });
	assert(c.target.target[0] == 3.0f && c.target.target[1] == 4.0f);

	c.key_pan({ 10.0f, -20.0f });
	assert(c.target.target[0] == 13.0f && c.target.target[1] == -16.0f);

	assert(grid_step(0.0f) == settings().grid_cell);
	assert(grid_step(-1.0f) == settings().grid_cell);
}

fn void test_block_flags_guard_navigation_and_inertia()
{
	test_support::reset_canvas();
	defer test_support::reset_canvas();

	Canvas c;
	c.camera.offset = { 400.0f, 300.0f };
	c.target = c.camera;
	c.target.target = { 10.0f, 20.0f };
	c.target.zoom = 2.0f;

	c.block_pan = true;
	c.velocity = { 600.0f, -200.0f };
	c.apply_inertia(1.0f / 60.0f);
	assert(c.velocity[0] == 0.0f && c.velocity[1] == 0.0f);
	assert(c.target.target[0] == 10.0f && c.target.target[1] == 20.0f);

	c.key_pan({ 48.0f, 0.0f });
	c.pan_by({ 10.0f, 0.0f });
	c.ensure_item_visible({ .x = 100.0f, .y = 100.0f, .width = 50.0f, .height = 50.0f }, 0.1f);
	assert(c.target.target[0] == 10.0f && c.target.target[1] == 20.0f);

	c.block_zoom = true;
	c.zoom_at(2.0f, { 100.0f, 100.0f });
	assert(c.target.zoom == 2.0f);
	c.key_zoom(1.0f);
	assert(c.target.zoom > 2.0f);
	c.target.zoom = 2.0f;
	c.reset_zoom();
	assert(c.target.zoom == 2.0f);
	c.fit_zoom({ .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f }, 1000, 800);
	assert(c.target.zoom == 2.0f);
	c.fit_zoom_floor({ .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f }, 1000, 800, 1.5f);
	assert(c.target.zoom == 2.0f);

	c.block_pan = false;
	c.block_zoom = false;
	c.velocity = { 600.0f, 0.0f };
	c.apply_inertia(1.0f / 60.0f);
	assert(c.target.target[0] < 10.0f);
	assert(c.velocity[0] != 0.0f);
	float before_pan = c.target.target[0];
	c.key_pan({ 48.0f, 0.0f });
	assert(c.target.target[0] == before_pan + 24.0f);
	c.key_zoom(1.0f);
	assert(c.target.zoom > 2.0f);
	c.reset_zoom();
	assert(c.target.zoom == 1.0f);
}

fn void test_cancel_motion_clears_inertia_and_drag_state()
{
	Canvas c;
	c.velocity = { 120.0f, -30.0f };
	c.drag_pending = true;
	c.dragging = true;
	c.drag_start = { 15.0f, 25.0f };
	c.cancel_motion();
	assert(c.velocity[0] == 0.0f && c.velocity[1] == 0.0f);
	assert(!c.drag_pending && !c.dragging);
}

fn void test_usable_rect_for_screen_uses_bar_insets()
{
	Canvas c = { };
	c.top_inset = 34.0f;
	Rect top = c.usable_rect_for_screen(1000.0f, 800.0f);
	assert(top.x == 0.0f && top.y == 34.0f && top.width == 1000.0f && top.height == 766.0f);
	c.top_inset = 0.0f;
	c.left_inset = 140.0f;
	Rect left = c.usable_rect_for_screen(1000.0f, 800.0f);
	assert(left.x == 140.0f && left.y == 0.0f && left.width == 860.0f && left.height == 800.0f);
}