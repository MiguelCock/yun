module yun::ui @test;

import raylib6::rl;
import std::math;
import yun::test_support;

fn void test_easing_and_duration_tokens()
{
	assert(DURATION_FAST < DURATION_BASE);
	assert(DURATION_BASE < DURATION_SLOW);
	assert(DURATION_BASE == MOTION_SECONDS);

	assert(ease_out_cubic(0.0f) == 0.0f);
	assert(ease_out_cubic(1.0f) == 1.0f);
	assert(math::abs(ease_out_cubic(0.5f) - 0.875f) < 0.0001f);
	assert(ease_out_cubic(-1.0f) == 0.0f);
	assert(ease_out_cubic(2.0f) == 1.0f);

	assert(ease_smoothstep(0.0f) == 0.0f);
	assert(ease_smoothstep(1.0f) == 1.0f);
	assert(math::abs(ease_smoothstep(0.5f) - 0.5f) < 0.0001f);
	assert(math::abs(ease_smoothstep(0.25f) - 0.15625f) < 0.0001f);

	assert(ease_apply(Easing.LINEAR, 0.25f) == 0.25f);
	assert(math::abs(ease_apply(Easing.OUT_CUBIC, 0.5f) - 0.875f) < 0.0001f);
	assert(math::abs(ease_apply(Easing.SMOOTHSTEP, 0.25f) - 0.15625f) < 0.0001f);
}

fn void test_motion_fixed_dt_target_alpha_offset()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	set_animations(true);

	Motion motion;
	motion.update(true, DURATION_BASE * 0.5f);
	assert(math::abs(motion.value - 0.5f) < 0.0001f);
	assert(motion.target == 1.0f);
	assert(math::abs(motion.alpha() - 0.5f) < 0.0001f);
	assert(math::abs(motion.alpha(0.5f) - 0.25f) < 0.0001f);
	assert(math::abs(motion.offset(10.0f) - 5.0f) < 0.0001f);

	motion.update(true, DURATION_BASE);
	assert(motion.value == 1.0f);
	assert(motion.alpha() == 1.0f);
	assert(motion.offset(10.0f) == 0.0f);

	motion.update(false, DURATION_BASE * 0.25f);
	assert(math::abs(motion.value - 0.75f) < 0.0001f);
	assert(motion.target == 0.0f);
	motion.update(false, DURATION_BASE * 0.25f);
	assert(math::abs(motion.value - 0.5f) < 0.0001f);
	motion.update(false, DURATION_BASE);
	assert(motion.value == 0.0f);
	assert(motion.offset(10.0f) == 10.0f);

	Motion cubic;
	cubic.configure(DURATION_SLOW, Easing.OUT_CUBIC);
	assert(cubic.duration == DURATION_SLOW);
	assert(cubic.easing == Easing.OUT_CUBIC);
	cubic.update_target(1.0f, DURATION_SLOW * 0.5f);
	assert(math::abs(cubic.value - 0.875f) < 0.0001f);
	assert(cubic.target == 1.0f);
	cubic.configure(0.0f, Easing.SMOOTHSTEP);
	assert(cubic.duration == DURATION_BASE);
}

fn void test_motion_reduced_motion_gate()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	set_animations(false);
	assert(reduced_motion());
	assert(!animations());

	Motion motion;
	motion.update(true, 0.001f);
	assert(motion.value == 1.0f);
	assert(motion.alpha() == 1.0f);
	assert(motion.offset(12.0f) == 0.0f);
	motion.update(false, 0.001f);
	assert(motion.value == 0.0f);
	assert(motion.offset(12.0f) == 12.0f);
}

fn void test_layout_rect_helpers()
{
	Rect base  = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 50.0f };
	Rect inset = rect_inset(base, 5.0f, 10.0f);
	assert(inset.x == 15.0f && inset.y == 30.0f);
	assert(inset.width == 90.0f && inset.height == 30.0f);
	Rect empty = rect_inset(base, 60.0f, 30.0f);
	assert(empty.width == 0.0f && empty.height == 0.0f);

	Rect outer    = { .x = 0.0f, .y = 0.0f, .width = 200.0f, .height = 100.0f };
	Rect centered = rect_centered_in(outer, 80.0f, 40.0f);
	assert(centered.x == 60.0f && centered.y == 30.0f);
	assert(centered.width == 80.0f && centered.height == 40.0f);
}

fn void test_popover_placement()
{
	Rect anchor = { .x = 100.0f, .y = 100.0f, .width = 80.0f, .height = 20.0f };
	Rect normal = popover_place(anchor, 120.0f, 60.0f, 800.0f, 600.0f, 6.0f, 4.0f);
	assert(normal.x == 100.0f && normal.y == 126.0f);
	assert(normal.width == 120.0f && normal.height == 60.0f);

	Rect right_anchor = { .x = 700.0f, .y = 100.0f, .width = 80.0f, .height = 20.0f };
	Rect shifted      = popover_place(right_anchor, 120.0f, 60.0f, 800.0f, 600.0f, 6.0f, 4.0f);
	assert(shifted.x == 660.0f);

	Rect left_anchor = { .x = 0.0f, .y = 100.0f, .width = 20.0f, .height = 20.0f };
	Rect clamped     = popover_place(left_anchor, 120.0f, 60.0f, 800.0f, 600.0f, 6.0f, 4.0f);
	assert(clamped.x == 4.0f);

	Rect bottom_anchor = { .x = 100.0f, .y = 550.0f, .width = 80.0f, .height = 20.0f };
	Rect above         = popover_place(bottom_anchor, 120.0f, 60.0f, 800.0f, 600.0f, 6.0f, 4.0f);
	assert(above.y == 484.0f);
}

fn void test_panel_footer_section_geometry()
{
	Rect panel  = { .x = 10.0f, .y = 20.0f, .width = 200.0f, .height = 100.0f };
	Rect header = panel_header_rect(panel, 30.0f);
	assert(header.x == 10.0f && header.y == 20.0f && header.width == 200.0f && header.height == 30.0f);
	Rect body = panel_body_rect(panel, 30.0f);
	assert(body.x == 10.0f && body.y == 50.0f && body.width == 200.0f && body.height == 70.0f);
	Rect footer = footer_rect(panel, 20.0f);
	assert(footer.x == 10.0f && footer.y == 100.0f && footer.width == 200.0f && footer.height == 20.0f);
	Rect section = section_rect(panel, 24.0f);
	assert(section.x == 10.0f && section.y == 20.0f && section.width == 200.0f && section.height == 24.0f);

	Rect tall_header = panel_header_rect(panel, 300.0f);
	assert(tall_header.height == 100.0f);
	Rect empty_body = panel_body_rect(panel, 300.0f);
	assert(empty_body.y == 120.0f && empty_body.height == 0.0f);
}

fn void test_header_icon_layout_geometry()
{
	Rect header             = { .x = 10.0f, .y = 20.0f, .width = 300.0f, .height = 34.0f };
	HeaderIconLayout layout = header_icon_layout(header, 12.0f, 9.0f, 18.0f, 6.0f);
	assert(layout.icon.x == 22.0f && layout.icon.y == 29.0f);
	assert(layout.icon.width == 18.0f && layout.icon.height == 18.0f);
	assert(layout.title.x == 46.0f && layout.title.y == 29.0f);
	assert(layout.title.width == 252.0f);
	HeaderIconLayout tight = header_icon_layout(header, 10.0f, 0.0f, 20.0f, 4.0f);
	assert(tight.icon.x == 20.0f && tight.icon.y == 20.0f);
	assert(tight.title.x == 44.0f);
}

fn void test_list_row_leading_layout_geometry()
{
	Rect row                   = { .x = 100.0f, .y = 50.0f, .width = 200.0f, .height = 23.0f };
	ListRowLeadingLayout badge = list_row_leading_layout(row, 8.0f, 3.0f, 18.0f, 8.0f, 0.0f, true);
	assert(badge.leading.x == 108.0f && badge.leading.y == 53.0f);
	assert(badge.leading.width == 18.0f && badge.leading.height == 18.0f);
	assert(badge.label.x == 126.0f && badge.label.y == 53.0f);
	assert(badge.label.width == 174.0f);

	ListRowLeadingLayout with_icon = list_row_leading_layout(row, 6.0f, 2.0f, 16.0f, 8.0f, 4.0f, true);
	assert(with_icon.leading.x == 106.0f && with_icon.leading.y == 52.0f);
	assert(with_icon.label.x == 128.0f);

	ListRowLeadingLayout no_icon = list_row_leading_layout(row, 6.0f, 2.0f, 16.0f, 8.0f, 4.0f, false);
	assert(no_icon.leading.width == 0.0f);
	assert(no_icon.label.x == 108.0f);
}

fn void test_clip_rect_for_camera_transform()
{
	Rect clip   = { .x = 110.0f, .y = 60.0f, .width = 40.0f, .height = 20.0f };
	Rect direct = clip_rect_for_camera(clip, null);
	assert(direct.x == 110.0f && direct.y == 60.0f);
	assert(direct.width == 40.0f && direct.height == 20.0f);

	RLCamera2D camera = {
		.offset = { 640.0f, 360.0f },
		.target = { 100.0f, 50.0f },
		.rotation = 0.0f,
		.zoom = 2.0f,
	};
	Rect screen = clip_rect_for_camera(clip, &camera);
	assert(screen.x == 660.0f && screen.y == 380.0f);
	assert(screen.width == 80.0f && screen.height == 40.0f);

	camera.offset = { 100.0f, 80.0f };
	camera.target = { -500.0f, -300.0f };
	camera.zoom = 0.5f;
	Rect scaled = clip_rect_for_camera(clip, &camera);
	assert(scaled.x == 405.0f && scaled.y == 260.0f);
	assert(scaled.width == 20.0f && scaled.height == 10.0f);

	Rect reversed = clip_rect_for_camera({ .x = 10.0f, .y = 10.0f, .width = 0.0f, .height = 5.0f }, &camera);
	assert(reversed.width == 0.0f);
}