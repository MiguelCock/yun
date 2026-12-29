module yun::canvas @test;

import yun @norecurse;
import yun::config;
import yun::settings;
import yun::test_support;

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