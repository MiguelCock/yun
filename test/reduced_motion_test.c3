module yun::reduced_motion_test @test;

import raylib6::rl;
import std::math;
import yun::canvas;
import yun::notify;
import yun::project;
import yun::skin;
import yun::test_support;
import yun::topbar;
import yun::ui;

fn void test_caret_blink_and_reduced_motion()
{
	test_support::reset_ui();
	defer test_support::reset_ui();

	ui::set_animations(true);
	assert(!ui::reduced_motion());
	assert(ui::caret_blink_visible(0.0, 500));
	assert(ui::caret_blink_visible(0.2, 500));
	assert(!ui::caret_blink_visible(0.3, 500));
	assert(ui::caret_blink_visible(1.1, 500));
	assert(ui::caret_visible(0.2, 500));
	assert(!ui::caret_visible(0.3, 500));
	assert(ui::caret_visible(0.3, 0));

	ui::set_animations(false);
	assert(ui::reduced_motion());
	assert(!ui::caret_blink_visible(0.3, 500));
	assert(ui::caret_visible(0.3, 500));
	assert(ui::caret_visible(0.3, 0));
}

fn void test_tooltip_ready_reduced_motion()
{
	test_support::reset_ui();
	defer test_support::reset_ui();

	ui::set_animations(true);
	assert(!ui::tooltip_ready(0.0, 0.34));
	assert(ui::tooltip_ready(0.0, 0.35));

	ui::set_animations(false);
	assert(ui::tooltip_ready(0.0, 0.0));
	assert(ui::tooltip_ready(1.0, 1.0));
}

fn void test_jump_fade_reduced_motion()
{
	assert(project::jump_fade_for(10.0, 11.0, 1.0, false) == 1.0f);
	assert(project::jump_fade_for(10.5, 11.0, 1.0, false) == 0.5f);
	assert(project::jump_fade_for(11.0, 11.0, 1.0, false) == 0.0f);
	assert(project::jump_fade_for(11.5, 11.0, 1.0, false) == 0.0f);
	assert(project::jump_fade_for(10.0, 11.0, 1.0, true) == 1.0f);
	assert(project::jump_fade_for(10.5, 11.0, 1.0, true) == 1.0f);
	assert(project::jump_fade_for(10.999, 11.0, 1.0, true) == 1.0f);
	assert(project::jump_fade_for(11.0, 11.0, 1.0, true) == 0.0f);
	assert(project::jump_fade_for(11.5, 11.0, 1.0, true) == 0.0f);
	assert(project::jump_fade_for(10.5, 11.0, 0.0, true) == 0.0f);
}

fn void test_canvas_reduced_motion_snaps_and_stops_inertia()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_canvas();
	defer test_support::reset_canvas();

	Canvas c;
	c.target = {
		.offset = { 400.0f, 300.0f },
		.target = { 100.0f, -50.0f },
		.rotation = 0.0f,
		.zoom = 2.0f,
	};
	c.camera = {
		.offset = { 400.0f, 300.0f },
		.target = { 0.0f, 0.0f },
		.rotation = 0.0f,
		.zoom = 1.0f,
	};
	c.velocity = { 600.0f, 0.0f };

	ui::set_animations(false);
	c.apply_inertia(1.0f / 60.0f);
	assert(c.velocity[0] == 0.0f && c.velocity[1] == 0.0f);
	assert(c.target.target[0] == 100.0f && c.target.target[1] == -50.0f);
	c.ease_camera(1.0f / 60.0f);
	assert(c.camera.target[0] == 100.0f && c.camera.target[1] == -50.0f);
	assert(c.camera.zoom == 2.0f);
	assert(!c.following);

	ui::set_animations(true);
	c.target.target = { 100.0f, -50.0f };
	c.velocity = { 600.0f, 0.0f };
	c.apply_inertia(1.0f / 60.0f);
	assert(c.velocity[0] > 0.0f);
	assert(c.target.target[0] != 100.0f);
	c.target.target = { 100.0f, -50.0f };
	c.camera.target = { 0.0f, 0.0f };
	c.camera.zoom = 1.0f;
	c.ease_camera(1.0f / 60.0f);
	assert(c.camera.target[0] > 0.0f && c.camera.target[0] < 100.0f);
	assert(c.camera.zoom > 1.0f && c.camera.zoom < 2.0f);
}

fn void test_canvas_reduced_motion_keeps_zoom_anchor()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_canvas();
	defer test_support::reset_canvas();

	Canvas c;
	c.camera = {
		.offset = { 400.0f, 300.0f },
		.target = { 0.0f, 0.0f },
		.rotation = 0.0f,
		.zoom = 1.0f,
	};
	c.target = c.camera;
	ui::set_animations(false);
	RLVector2 anchor = { 120.0f, 90.0f };
	RLVector2 before = canvas::screen_to_world_camera(c.target, anchor);
	c.zoom_at(1.0f, anchor);
	RLVector2 target_world = canvas::screen_to_world_camera(c.target, anchor);
	assert(math::is_approx(before[0], target_world[0], 0.001f));
	assert(math::is_approx(before[1], target_world[1], 0.001f));
	c.ease_camera(1.0f / 60.0f);
	RLVector2 camera_world = canvas::screen_to_world_camera(c.camera, anchor);
	assert(math::is_approx(before[0], camera_world[0], 0.001f));
	assert(math::is_approx(before[1], camera_world[1], 0.001f));
}

fn void test_skin_animated_frame_reduced_motion()
{
	assert(skin::animated_frame(0.0, 4, 4.0f, 1.0f, false) == 0);
	assert(skin::animated_frame(0.30, 4, 4.0f, 1.0f, false) == 1);
	assert(skin::animated_frame(0.60, 4, 4.0f, 1.0f, false) == 2);
	assert(skin::animated_frame(1.0, 4, 4.0f, 1.0f, false) == 0);
	assert(skin::animated_frame(1.5, 4, 4.0f, 1.0f, false) == 2);
	assert(skin::animated_frame(0.30, 4, 4.0f, 1.0f, true) == 0);
	assert(skin::animated_frame(1.5, 4, 4.0f, 1.0f, true) == 0);
	assert(skin::animated_frame(0.30, 1, 4.0f, 1.0f, false) == 0);
	assert(skin::animated_frame(0.30, 4, 0.0f, 1.0f, false) == 0);
	assert(skin::animated_frame(0.30, 4, 4.0f, 0.0f, false) == 0);
}

fn void test_topbar_expand_step_reduced_motion()
{
	test_support::reset_ui();
	defer test_support::reset_ui();

	ui::set_animations(true);
	assert(math::is_approx(topbar::expand_step(0.015f, ui::reduced_motion()), 0.1f, 0.0001f));
	assert(math::is_approx(topbar::expand_step(0.15f, ui::reduced_motion()), 1.0f, 0.0001f));

	ui::set_animations(false);
	assert(topbar::expand_step(0.0f, ui::reduced_motion()) == 1.0f);
	assert(topbar::expand_step(0.015f, ui::reduced_motion()) == 1.0f);
}

fn void test_notifications_appear_immediately_under_reduced_motion()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	ui::set_animations(false);

	@pool()
	{
		notify::Notifier notifier;
		notifier.init(tmem);
		notifier.push("hello");
		assert(notifier.items.len() == 1);
		notifier.update(0.0f);
		assert(notifier.items.len() == 1);
		float ttl = notifier.ttl;
		notifier.update(ttl + 0.1f);
		assert(notifier.items.len() == 0);
		notifier.destroy();
	};
}