module yun::canvas @test;

import raylib6::rl;
import std::math;
import yun @norecurse;
import yun::config;
import yun::settings;
import yun::skin;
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

fn void test_grid_step_is_pow2_multiple()
{
	float[5] zooms = { 0.05f, 0.25f, 1.0f, 3.0f, 8.0f };
	foreach (float zoom : zooms)
	{
		float ratio = grid_step(zoom) / BASE_CELL;
		while (ratio >= 2.0f) ratio *= 0.5f;
		while (ratio < 1.0f) ratio *= 2.0f;
		assert(ratio == 1.0f);
	}
}

fn void test_grid_step_keeps_spacing_in_range()
{
	float[6] zooms = { 0.05f, 0.1f, 0.5f, 1.0f, 2.0f, 8.0f };
	foreach (float zoom : zooms)
	{
		float px = grid_step(zoom) * zoom;
		assert(px >= MIN_GRID_PX && px <= MAX_GRID_PX);
	}
}

fn void test_grid_step_shrinks_as_zoom_grows()
{
	assert(grid_step(4.0f) <= grid_step(1.0f));
	assert(grid_step(1.0f) <= grid_step(0.25f));
}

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

fn void test_settings_clamp_zoom()
{
	test_support::reset_canvas();
	defer test_support::reset_canvas();
	CanvasSettings cs = settings();
	cs.min_zoom = 5.0f;
	cs.max_zoom = 2.0f;
	set_settings(cs);
	CanvasSettings got = settings();
	assert(got.min_zoom < got.max_zoom);
	assert(got.min_zoom <= 2.0f);
}

fn void test_settings_clamp_grid_and_step()
{
	test_support::reset_canvas();
	defer test_support::reset_canvas();
	CanvasSettings cs = settings();
	cs.grid_cell = 0.0f;
	cs.grid_min_px = 100.0f;
	cs.grid_max_px = 50.0f;
	cs.zoom_step = 0.5f;
	set_settings(cs);
	CanvasSettings got = settings();
	assert(got.grid_cell >= 1.0f);
	assert(got.grid_min_px < got.grid_max_px);
	assert(got.zoom_step > 1.0f);
}

fn void test_grid_element_defaults()
{
	test_support::reset_canvas();
	defer test_support::reset_canvas();
	CanvasSettings cs = settings();
	assert(cs.grid_line_width == DEFAULT_GRID_LINE_WIDTH);
	assert(cs.grid_dot_radius == DEFAULT_GRID_DOT_RADIUS);
	assert(cs.grid_cross_size == DEFAULT_GRID_CROSS_SIZE);
	assert(cs.grid_line_width == 1.0f);
	assert(cs.grid_dot_radius == 1.0f);
	assert(cs.grid_cross_size == 2.5f);
}

fn void test_settings_clamp_grid_elements()
{
	test_support::reset_canvas();
	defer test_support::reset_canvas();
	CanvasSettings cs = settings();
	cs.grid_line_width = 0.0f;
	cs.grid_dot_radius = 0.0f;
	cs.grid_cross_size = -1.0f;
	set_settings(cs);
	CanvasSettings low = settings();
	assert(low.grid_line_width == MIN_GRID_LINE_WIDTH);
	assert(low.grid_dot_radius == MIN_GRID_DOT_RADIUS);
	assert(low.grid_dot_radius > 0.0f);
	assert(low.grid_cross_size == MIN_GRID_CROSS_SIZE);

	cs = settings();
	cs.grid_line_width = 100.0f;
	cs.grid_dot_radius = 100.0f;
	cs.grid_cross_size = 100.0f;
	set_settings(cs);
	CanvasSettings high = settings();
	assert(high.grid_line_width == MAX_GRID_LINE_WIDTH);
	assert(high.grid_dot_radius == MAX_GRID_DOT_RADIUS);
	assert(high.grid_cross_size == MAX_GRID_CROSS_SIZE);
}

fn void test_grid_element_helpers_are_screen_constant()
{
	test_support::reset_canvas();
	defer test_support::reset_canvas();
	CanvasSettings cs = settings();
	cs.grid_line_width = 2.0f;
	cs.grid_dot_radius = 1.5f;
	cs.grid_cross_size = 4.0f;
	set_settings(cs);
	float step = grid_step(1.0f);

	assert(math::is_approx(grid_line_width_world(0.5f) * 0.5f, 2.0f, 0.001f));
	assert(math::is_approx(grid_marker_width_world(0.5f, false) * 0.5f, 2.0f, 0.001f));
	assert(math::is_approx(grid_marker_width_world(0.5f, true) * 0.5f, 2.5f, 0.001f));
	assert(math::is_approx(grid_dot_radius_world(2.0f, false) * 2.0f, 1.5f, 0.001f));
	assert(math::is_approx(grid_dot_radius_world(2.0f, true) * 2.0f, 3.0f, 0.001f));
	assert(math::is_approx(grid_cross_arm_world(0.25f, false) * 0.25f, 4.0f, 0.001f));
	assert(math::is_approx(grid_cross_arm_world(0.25f, true) * 0.25f, 8.0f, 0.001f));
	assert(grid_step(1.0f) == step);
}

fn void test_apply_canvas_settings_loads_and_clamps()
{
	@pool()
	{
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		assert(cfg.apply_json(
			"{\"canvas\":{\"grid_cell\":128,\"grid_line_width\":2.5,\"grid_dot_radius\":1.75,\"grid_cross_size\":4.5}}",
			"",
			settings::SettingLayer.GLOBAL
		));
		yun::apply_canvas_settings(&cfg);
		CanvasSettings loaded = settings();
		assert(loaded.grid_cell == 128.0f);
		assert(loaded.grid_line_width == 2.5f);
		assert(loaded.grid_dot_radius == 1.75f);
		assert(loaded.grid_cross_size == 4.5f);

		cfg.settings.set_float(settings::SettingId.CANVAS_GRID_LINE_WIDTH, 99.0, settings::SettingLayer.GLOBAL);
		cfg.settings.set_float(settings::SettingId.CANVAS_GRID_DOT_RADIUS, 0.0, settings::SettingLayer.GLOBAL);
		cfg.settings.set_float(settings::SettingId.CANVAS_GRID_CROSS_SIZE, -1.0, settings::SettingLayer.GLOBAL);
		yun::apply_canvas_settings(&cfg);
		CanvasSettings clamped = settings();
		assert(clamped.grid_line_width == MAX_GRID_LINE_WIDTH);
		assert(clamped.grid_dot_radius == MIN_GRID_DOT_RADIUS);
		assert(clamped.grid_cross_size == MIN_GRID_CROSS_SIZE);
	};
}

fn void test_settings_clamp_jump_zoom()
{
	test_support::reset_canvas();
	defer test_support::reset_canvas();
	CanvasSettings cs = settings();
	cs.jump_zoom_min = 4.0f;
	cs.jump_zoom_target = 1.0f;
	set_settings(cs);
	CanvasSettings got = settings();
	assert(got.jump_zoom_min <= got.jump_zoom_target);
}

fn void test_grid_style_defaults_and_names()
{
	test_support::reset_canvas();
	defer test_support::reset_canvas();
	assert(settings().grid_style == GridStyle.LINES);
	assert(grid_style_for_name("lines") == GridStyle.LINES);
	assert(grid_style_for_name("dots") == GridStyle.DOTS);
	assert(grid_style_for_name("crosses") == GridStyle.CROSSES);
	assert(grid_style_for_name("diamonds") == GridStyle.DIAMONDS);
	assert(grid_style_for_name("unknown") == GridStyle.LINES);
	assert(grid_major_index(0) && !grid_major_index(1) && grid_major_index(-8) && !grid_major_index(-7));
}

fn void test_grid_step_uses_cell()
{
	test_support::reset_canvas();
	defer test_support::reset_canvas();
	CanvasSettings cs = settings();
	cs.grid_cell = 32.0f;
	set_settings(cs);
	float ratio = grid_step(1.0f) / 32.0f;
	while (ratio >= 2.0f) ratio *= 0.5f;
	while (ratio < 1.0f) ratio *= 2.0f;
	assert(ratio == 1.0f);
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
	float expected_zoom = math::min(expected_x, expected_y);
	if (expected_zoom > FIT_MAX_ZOOM) expected_zoom = FIT_MAX_ZOOM;
	assert(math::is_approx(c.target.zoom, expected_zoom, 0.001f));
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

fn void test_settings_clamp_all_fields()
{
	test_support::reset_canvas();
	defer test_support::reset_canvas();

	CanvasSettings cs = DEFAULT_SETTINGS;
	cs.zoom_step = 0.0f;
	cs.pan_responsiveness = 0.0f;
	cs.zoom_responsiveness = -1.0f;
	cs.inertia_friction = -1.0f;
	cs.inertia_min_speed = -1.0f;
	cs.drag_threshold = -1.0f;
	cs.max_pan_delta = 0.0f;
	cs.grid_cell = 0.0f;
	cs.grid_min_px = 0.0f;
	cs.grid_max_px = 0.0f;
	cs.grid_line_width = 0.0f;
	cs.grid_dot_radius = 0.0f;
	cs.grid_cross_size = 0.0f;
	cs.snap_step = 5000.0f;
	cs.jump_zoom_min = 5.0f;
	cs.jump_zoom_target = 0.1f;
	cs.min_zoom = 0.0f;
	cs.max_zoom = 200.0f;
	set_settings(cs);

	CanvasSettings got = settings();
	assert(got.zoom_step >= 1.001f);
	assert(got.pan_responsiveness >= 0.1f);
	assert(got.zoom_responsiveness >= 0.1f);
	assert(got.inertia_friction == 0.0f);
	assert(got.inertia_min_speed == 0.0f);
	assert(got.drag_threshold == 0.0f);
	assert(got.max_pan_delta >= 1.0f);
	assert(got.grid_cell >= 1.0f);
	assert(got.grid_min_px >= 0.5f);
	assert(got.grid_min_px < got.grid_max_px);
	assert(got.grid_line_width >= MIN_GRID_LINE_WIDTH);
	assert(got.grid_dot_radius >= MIN_GRID_DOT_RADIUS);
	assert(got.grid_cross_size >= MIN_GRID_CROSS_SIZE);
	assert(got.snap_step == 1024.0f);
	assert(got.jump_zoom_min <= got.jump_zoom_target);
	assert(got.min_zoom < got.max_zoom);
	assert(got.max_zoom <= 100.0f);
}

fn void test_settings_friction_upper_clamp()
{
	test_support::reset_canvas();
	defer test_support::reset_canvas();

	CanvasSettings cs = settings();
	cs.inertia_friction = 2.0f;
	set_settings(cs);
	assert(settings().inertia_friction == 0.99f);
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