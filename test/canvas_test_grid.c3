module yun::canvas @test;

import std::math;
import yun::test_support;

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