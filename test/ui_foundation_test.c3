module yun::ui @test;

import raylib6::rl;
import std::math;
import yun::settings;
import yun::skin;
import yun::style;
import yun::test_support;
import yun::theme;

fn void test_utf8_caret_helpers()
{
	String text = "éx";
	assert(prev_utf8(text, 0) == 0);
	assert(prev_utf8(text, 1) == 0);
	assert(prev_utf8(text, 2) == 0);
	assert(prev_utf8(text, 3) == 2);
	assert(utf8_caret_index(text, 0) == 0);
	assert(utf8_caret_index(text, 1) == 0);
	assert(utf8_caret_index(text, 2) == 2);
	assert(utf8_caret_index(text, 3) == 3);
	assert(utf8_caret_index(text, 99) == 3);
	assert(utf8_count(text) == 2);

	String emoji = "a😀b";
	assert(utf8_count(emoji) == 3);
	assert(prev_utf8(emoji, 6) == 5);
	assert(prev_utf8(emoji, 5) == 1);
	assert(prev_utf8(emoji, 1) == 0);
	assert(utf8_caret_index(emoji, 3) == 1);
	assert(utf8_caret_index(emoji, 4) == 1);
	assert(utf8_caret_index(emoji, 5) == 5);
	assert(prev_utf8("", 4) == 0);
}

fn void test_utf8_measure_and_caret_helpers()
{
	RLFont font = (RLFont) { };
	assert(measure_text_prefix(font, "", 10.0f, 0) == 0.0f);
	assert(measure_text_prefix(font, "abc", 10.0f, 0) == 0.0f);
	assert(text_caret_x(font, "", 10.0f, 2) == 0.0f);
	assert(text_caret_x(font, "abc", 10.0f, 0) == 0.0f);
	assert(text_caret_index_at_x(font, "", 10.0f, 50.0f) == 0);
	assert(text_caret_index_at_x(font, "abc", 10.0f, 0.0f) == 0);
	assert(text_caret_index_at_x(font, "abc", 10.0f, -4.0f) == 0);

	assert(text_scroll_to_caret(20.0f, 100.0f, 0.0f) == 0.0f);
	assert(text_scroll_to_caret(150.0f, 100.0f, 0.0f) == 50.0f);
	assert(text_scroll_to_caret(40.0f, 100.0f, 60.0f) == 40.0f);
	assert(text_scroll_to_caret(-10.0f, 100.0f, 0.0f) == 0.0f);
	assert(text_scroll_to_caret(20.0f, 0.0f, 30.0f) == 0.0f);
}

fn void test_control_state_flags_and_precedence()
{
	assert(control_state_from({ }) == ControlState.NORMAL);
	assert(control_state_from({ .focused = true }) == ControlState.FOCUSED);
	assert(control_state_from({ .focused = true, .toggled = true }) == ControlState.TOGGLED);
	assert(control_state_from({ .focused = true, .toggled = true, .selected = true }) == ControlState.SELECTED);
	assert(control_state_from(
		{
			.hovered = true,
			.selected = true,
		}
	) == ControlState.HOVER);
	assert(control_state_from(
		{
			.hovered = true,
			.pressed = true,
		}
	) == ControlState.PRESSED);
	assert(control_state_from(
		{
			.hovered = true,
			.pressed = true,
			.disabled = true,
		}
	) == ControlState.DISABLED);

	Rect r = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 40.0f };
	assert(control_state_full(r, { 20.0f, 30.0f }, false, true, false, true, false) == ControlState.HOVER);
	assert(control_state_full(r, { 0.0f, 0.0f }, false, true, false, true, false) == ControlState.SELECTED);
	assert(control_state_full(r, { 0.0f, 0.0f }, false, true, false, true, true) == ControlState.SELECTED);
	assert(control_state_full(r, { 0.0f, 0.0f }, false, true, false, false, true) == ControlState.TOGGLED);
	assert(control_state_full(r, { 0.0f, 0.0f }, false, true, false, false, false) == ControlState.NORMAL);
}

fn void test_control_fill_full_semantic_states()
{
	RLColor normal   = { 1, 2, 3, 4 };
	RLColor hover    = { 5, 6, 7, 8 };
	RLColor pressed  = { 9, 10, 11, 12 };
	RLColor selected = { 17, 18, 19, 20 };
	RLColor toggled  = { 21, 22, 23, 24 };
	RLColor disabled = { 13, 14, 15, 16 };
	assert(control_fill_full(ControlState.SELECTED, normal, hover, pressed, selected, toggled, disabled)[0] == 17);
	assert(control_fill_full(ControlState.TOGGLED, normal, hover, pressed, selected, toggled, disabled)[0] == 21);
	assert(control_fill_full(ControlState.FOCUSED, normal, hover, pressed, selected, toggled, disabled)[0] == 1);
	assert(control_fill(ControlState.SELECTED, normal, hover, pressed, disabled)[0] == 9);
}

fn void test_control_press_origin_activation()
{
	Rect r            = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 40.0f };
	RLVector2 inside  = { 20.0f, 30.0f };
	RLVector2 outside = { 0.0f, 0.0f };

	Control control;
	assert(!control.update(r, control_input(inside, false, false, false, true)));
	assert(control.state == ControlState.HOVER);
	assert(control.hovered);

	assert(!control.update(r, control_input(inside, true, true, false, true)));
	assert(control.state == ControlState.PRESSED);
	assert(control.pressed);
	assert(control.press_origin);

	assert(control.update(r, control_input(inside, false, false, true, true)));
	assert(control.state == ControlState.HOVER);
	assert(control.clicked);
	assert(!control.press_origin);
	assert(!control.pressed);
}

fn void test_control_press_origin_outside_start_and_drag_out()
{
	Rect r            = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 40.0f };
	RLVector2 inside  = { 20.0f, 30.0f };
	RLVector2 outside = { 0.0f, 0.0f };

	Control from_outside;
	assert(!from_outside.update(r, control_input(outside, true, true, false, true)));
	assert(!from_outside.press_origin);
	assert(!from_outside.pressed);
	assert(!from_outside.update(r, control_input(inside, true, false, false, true)));
	assert(!from_outside.pressed);
	assert(from_outside.state == ControlState.HOVER);
	assert(!from_outside.update(r, control_input(inside, false, false, true, true)));
	assert(!from_outside.clicked);

	Control drag_out;
	assert(!drag_out.update(r, control_input(inside, true, true, false, true)));
	assert(drag_out.state == ControlState.PRESSED);
	assert(!drag_out.update(r, control_input(outside, true, false, false, true)));
	assert(!drag_out.pressed);
	assert(drag_out.state == ControlState.NORMAL);
	assert(!drag_out.update(r, control_input(outside, false, false, true, true)));
	assert(!drag_out.clicked);

	Control disabled;
	assert(!disabled.update(r, control_input(inside, true, true, false, false)));
	assert(disabled.state == ControlState.DISABLED);
	assert(!disabled.press_origin);
	assert(!disabled.update(r, control_input(inside, false, false, true, false)));
	assert(!disabled.clicked);
}

fn void test_control_flags_through_update()
{
	Rect r            = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 40.0f };
	RLVector2 outside = { 0.0f, 0.0f };
	Control control;
	control.update(r, control_input(outside, false, false, false, true, true, false, false));
	assert(control.state == ControlState.FOCUSED);
	control.update(r, control_input(outside, false, false, false, true, false, true, false));
	assert(control.state == ControlState.SELECTED);
	control.update(r, control_input(outside, false, false, false, true, false, false, true));
	assert(control.state == ControlState.TOGGLED);
	assert(control.toggled);
	assert(!control.selected);
}

fn void test_text_physical_pixel_scale()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	ui::set_dpi(1.0f, 1.0f);
	assert(render_scale() == 1.0f);
	assert(physical_text_px(13.0f) == 13);
	ui::set_dpi(1.5f, 1.0f);
	assert(render_scale() == 1.5f);
	assert(physical_text_px(12.0f) == 18);
	ui::set_dpi(2.0f, 1.0f);
	assert(render_scale() == 2.0f);
	assert(physical_text_px(10.0f) == 20);
}

fn void test_grid_tokens_shift_polarity()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	theme::set_by_name("yun_dark");
	Theme* dark            = theme::current();
	RLColor dark_old_minor = theme::mix(dark.window_bg, dark.panel_text, 0.08f);
	RLColor dark_new_minor = theme::mix(dark.window_bg, dark.panel_text, 0.095f);
	RLColor dark_new_major = theme::mix(dark.window_bg, dark.panel_text, 0.19f);
	assert(dark.grid_minor[0] == dark_new_minor[0] && dark.grid_minor[1] == dark_new_minor[1]);
	assert(dark.grid_major[0] == dark_new_major[0] && dark.grid_major[1] == dark_new_major[1]);
	assert((int)dark.grid_minor[0] + (int)dark.grid_minor[1]
		+ (int)dark.grid_minor[2] > (int)dark_old_minor[0] + (int)dark_old_minor[1] + (int)dark_old_minor[2]);
	theme::set_by_name("yun_light");
	Theme* light            = theme::current();
	RLColor light_old_minor = theme::mix(light.window_bg, light.panel_text, 0.08f);
	RLColor light_new_minor = theme::mix(light.window_bg, light.panel_text, 0.095f);
	assert(light.grid_minor[0] == light_new_minor[0] && light.grid_minor[1] == light_new_minor[1]);
	assert((int)light.grid_minor[0] + (int)light.grid_minor[1]
		+ (int)light.grid_minor[2] < (int)light_old_minor[0] + (int)light_old_minor[1] + (int)light_old_minor[2]);
}

fn void test_theme_semantic_tokens_default_to_existing()
{
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_skin(tmem);
	defer skin::shutdown();
	skin::set_preset("classic", settings::SettingLayer.PROJECT);
	for (int i = 0; i < theme::count(); i++)
	{
		theme::set_index(i);
		Theme* t = theme::current();
		assert(test_support::color_same_rgba(t.control_bg, t.panel_field));
		assert(test_support::color_same_rgba(t.control_hover, t.topbar_hover));
		assert(test_support::color_same_rgba(t.control_pressed, theme::mix(t.panel_bg, t.card_focus, 0.38f)));
		assert(test_support::color_same_rgba(t.control_selected, t.panel_selected));
		assert(test_support::color_same_rgba(t.control_toggled, theme::mix(t.panel_bg, t.card_focus, 0.22f)));
		assert(test_support::color_same_rgba(t.control_disabled, t.panel_bg_alt));
		assert(test_support::color_same_rgba(t.control_text, t.panel_text));
		assert(test_support::color_same_rgba(t.control_text_disabled, t.panel_disabled));
		assert(test_support::color_same_rgba(t.control_border, t.panel_border));
		assert(test_support::color_same_rgba(
			t.focus_ring,
			t.card_focus
		) || theme::contrast(t.focus_ring, t.panel_bg) >= 3.0f);
		assert(test_support::color_same_rgba(t.scrim, t.loading_scrim));
		assert(test_support::color_same_rgba(t.separator, t.panel_border));
		assert(test_support::color_same_rgba(t.tooltip_bg, t.panel_bg_alt));
		assert(test_support::color_same_rgba(t.tooltip_border, t.panel_border));
		assert(test_support::color_same_rgba(t.tooltip_text, t.panel_text));
		assert(test_support::color_same_rgba(t.tooltip_shortcut_bg, t.panel_selected));
		assert(test_support::color_same_rgba(t.tooltip_shortcut_text, t.selection_text));
		assert(test_support::color_same_rgba(t.header_bg, t.panel_bg_alt));
		assert(test_support::color_same_rgba(t.header_text, t.panel_header));
		assert(test_support::color_same_rgba(t.header_border, t.panel_border));
		assert(test_support::color_same_rgba(t.list_hover, t.panel_bg_alt));
		assert(test_support::color_same_rgba(t.list_selected, t.panel_selected));
		assert(test_support::color_same_rgba(t.list_text, t.panel_text));
		assert(test_support::color_same_rgba(t.list_text_disabled, t.panel_disabled));
		assert(test_support::color_same_rgba(t.chip_bg, t.findbar_chip));
		assert(t.shadow[3] != (char)0);
		skin::set_card_style(skin::CardStyle.PAPER, settings::SettingLayer.PROJECT);
		style::CardLook paper  = style::card_look();
		RLColor paper_body_bg  = theme::blend(paper.body, t.window_bg);
		RLColor paper_title_bg = theme::blend(paper.title, paper_body_bg);
		assert(theme::contrast(paper.text, paper_body_bg) >= 4.5f);
		assert(theme::contrast(paper.text, paper_title_bg) >= 4.5f);
		assert(paper.has_shadow);
		assert(test_support::color_same_rgba(t.icon_tint, t.panel_text));
		assert(test_support::color_same_rgba(t.loading_scrim, theme::with_alpha(t.overlay, t.light ? 140 : 160)));
		assert(test_support::color_same_rgba(t.overlay_scrim, theme::with_alpha(t.overlay, t.light ? 180 : 200)));
		assert(theme::contrast(t.panel_text, t.panel_bg) >= 4.5f);
		assert(theme::contrast(t.selection_text, t.panel_selected) >= 4.5f);
		assert(theme::contrast(t.icon_tint, t.panel_bg) >= 4.5f);
	}
}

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

fn void test_scroll_list_state_and_geometry()
{
	ScrollList list = {
		.bounds = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 80.0f },
		.row_height = 20.0f,
		.row_count = 10,
		.scroll = 0,
	};
	assert(list.visible_rows() == 4);
	assert(list.max_scroll() == 6);
	assert(list.row_visible(0));
	assert(!list.row_visible(4));
	assert(!list.row_visible(-1));
	assert(!list.row_visible(10));

	list.scroll = -2;
	list.clamp();
	assert(list.scroll == 0);
	list.scroll = 99;
	list.clamp();
	assert(list.scroll == 6);

	list.scroll = 0;
	list.ensure_visible(7);
	assert(list.scroll == 4);
	assert(list.row_visible(4));
	assert(list.row_visible(7));
	assert(!list.row_visible(8));
	Rect row7 = list.row_rect(7);
	assert(row7.x == 10.0f && row7.y == 80.0f && row7.width == 100.0f && row7.height == 20.0f);

	assert(list.row_at({ 20.0f, 45.0f }) == 5);
	assert(list.row_at({ 20.0f, 100.0f }) == -1);
	assert(list.row_at({ 0.0f, 30.0f }) == -1);
	assert(list.handle_wheel({ 20.0f, 30.0f }, 1.0f));
	assert(list.scroll == 1);
	assert(!list.handle_wheel({ 0.0f, 0.0f }, -1.0f));
	assert(list.scroll == 1);
	assert(list.handle_wheel({ 20.0f, 30.0f }, -1.0f));
	assert(list.scroll == 4);
	assert(!list.handle_wheel({ 20.0f, 30.0f }, 0.0f));

	list.scroll = 0;
	list.ensure_visible(2);
	assert(list.scroll == 0);
	list.ensure_visible(9);
	assert(list.scroll == 6);
	list.ensure_visible(-1);
	assert(list.scroll == 6);

	ScrollList empty = {
		.bounds = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 10.0f },
		.row_height = 20.0f,
		.row_count = 5,
		.scroll = 3,
	};
	assert(empty.visible_rows() == 0);
	assert(empty.max_scroll() == 0);
	empty.clamp();
	assert(empty.scroll == 0);
	assert(empty.row_at({ 5.0f, 5.0f }) == -1);
}

fn void test_hold_repeat_timing_and_direction()
{
	HoldRepeat hold = hold_repeat();
	assert(hold.delay == HOLD_REPEAT_DELAY);
	assert(hold.interval == HOLD_REPEAT_INTERVAL);
	hold.start(1, 10.0);
	assert(hold.tick(1, 10.29) == 0);
	assert(hold.tick(1, 10.31) == 1);
	assert(hold.tick(1, 10.34) == 0);
	assert(hold.tick(1, 10.36) == 1);
	assert(hold.tick(0, 10.40) == 0);
	assert(hold.direction == 0);
	assert(hold.tick(1, 20.0) == 0);

	hold.start(-1, 0.0);
	assert(hold.tick(-1, 0.29) == 0);
	assert(hold.tick(-1, 0.31) == -1);
	assert(hold.tick(1, 0.40) == 0);
	assert(hold.direction == 0);
	hold.stop();
	assert(hold.direction == 0 && hold.next == 0.0);

	HoldRepeat custom = hold_repeat(0.10, 0.05);
	custom.start(2, 1.0);
	assert(custom.tick(2, 1.09) == 0);
	assert(custom.tick(2, 1.11) == 2);
	assert(custom.tick(2, 1.15) == 0);
	assert(custom.tick(2, 1.17) == 2);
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

fn void test_primitive_styles_use_semantic_tokens()
{
	test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_ui();
	defer test_support::reset_theme();

	Theme* t                 = theme::current();
	ButtonStyle button_theme = button_style();
	assert(test_support::color_same_rgba(button_theme.normal, t.control_bg));
	assert(test_support::color_same_rgba(button_theme.hover, t.control_hover));
	assert(test_support::color_same_rgba(button_theme.pressed, t.control_pressed));
	assert(test_support::color_same_rgba(button_theme.selected, t.control_selected));
	assert(test_support::color_same_rgba(button_theme.toggled, t.control_toggled));
	assert(test_support::color_same_rgba(button_theme.disabled, t.control_disabled));
	assert(test_support::color_same_rgba(button_theme.text, t.control_text));
	assert(test_support::color_same_rgba(button_theme.text_disabled, t.control_text_disabled));
	assert(test_support::color_same_rgba(button_theme.border, t.control_border));
	assert(test_support::color_same_rgba(button_fill(ControlState.HOVER, button_theme), t.control_hover));
	assert(test_support::color_same_rgba(
		button_text_color(ControlState.DISABLED, button_theme),
		t.control_text_disabled
	));

	TextFieldStyle field_theme = text_field_style();
	assert(test_support::color_same_rgba(field_theme.bg, t.control_bg));
	assert(test_support::color_same_rgba(field_theme.border, t.control_border));
	assert(test_support::color_same_rgba(field_theme.focus_border, t.focus_ring));
	assert(test_support::color_same_rgba(field_theme.text, t.control_text));
	assert(test_support::color_same_rgba(field_theme.placeholder, t.panel_dim));
	assert(test_support::color_same_rgba(field_theme.caret, t.panel_caret));

	ListRowStyle row_theme = list_row_style();
	assert(test_support::color_same_rgba(row_theme.hover, t.list_hover));
	assert(test_support::color_same_rgba(row_theme.selected, t.list_selected));
	assert(test_support::color_same_rgba(row_theme.disabled, t.control_disabled));
	assert(test_support::color_same_rgba(row_theme.text, t.list_text));
	assert(test_support::color_same_rgba(row_theme.text_disabled, t.list_text_disabled));
	assert(test_support::color_same_rgba(list_row_fill(ControlState.SELECTED, row_theme), t.list_selected));
	assert(test_support::color_same_rgba(list_row_text_color(ControlState.DISABLED, row_theme), t.list_text_disabled));

	ChipStyle chip_theme = chip_style();
	assert(test_support::color_same_rgba(chip_theme.bg, t.chip_bg));
	assert(test_support::color_same_rgba(chip_theme.selected, t.control_selected));
	assert(test_support::color_same_rgba(chip_theme.text, t.control_text));
	assert(test_support::color_same_rgba(chip_fill(ControlState.TOGGLED, chip_theme), t.control_selected));
	assert(chip_width((RLFont) { }, "", 12.0f, chip_theme) == chip_theme.padding_x * 2.0f);

	PanelStyle panel_theme = panel_style();
	assert(test_support::color_same_rgba(panel_theme.fill, t.panel_bg));
	assert(test_support::color_same_rgba(panel_theme.border, t.panel_border));
	assert(test_support::color_same_rgba(panel_theme.header_bg, t.header_bg));
	assert(test_support::color_same_rgba(panel_theme.header_text, t.header_text));
	assert(test_support::color_same_rgba(panel_theme.separator, t.separator));
	assert(test_support::color_same_rgba(panel_theme.shadow, t.shadow));
	assert(panel_theme.surface == skin::SurfaceId.PANEL);
	assert(!panel_theme.shadow_enabled);
	assert(!panel_theme.docked_bottom);
	PanelStyle modal_theme = modal_style();
	assert(modal_theme.shadow_enabled);
	PanelStyle menu_theme = panel_style_for(skin::SurfaceId.MENU);
	assert(menu_theme.surface == skin::SurfaceId.MENU);
	assert(test_support::color_same_rgba(menu_theme.fill, t.panel_bg));

	assert(test_support::color_same_rgba(control_fill_themed(ControlState.HOVER), t.control_hover));
	assert(test_support::color_same_rgba(control_fill_themed(ControlState.SELECTED), t.control_selected));
	assert(test_support::color_same_rgba(control_text_themed(ControlState.DISABLED), t.control_text_disabled));
}

fn void test_surface_base_color()
{
	RLColor fill  = { 10, 20, 30, 90 };
	RLColor clear = surface_base_color(fill, false);
	assert(test_support::color_same_rgba(clear, fill));
	RLColor with_image = surface_base_color(fill, true);
	assert(test_support::color_same_rgba(with_image, fill));
	assert(surface_with_alpha(fill, -4)[3] == 0);
	assert(surface_with_alpha(fill, 999)[3] == (char)255);
	RLColor alpha = surface_with_alpha(fill, 172);
	assert(alpha[0] == 10 && alpha[1] == 20 && alpha[2] == 30 && alpha[3] == (char)172);
}

fn void test_language_color_fallback_uses_theme_token()
{
	test_support::reset_theme();
	defer test_support::reset_theme();
	assert(test_support::color_same_rgba(skin::language_color("a.unknown"), theme::current().panel_dim));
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

fn void test_text_field_layout_helpers()
{
	TextFieldStyle style = { .padding_x = 8.0f, .padding_y = 3.0f };
	Rect field           = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 30.0f };
	Rect inner           = text_field_inner_rect(field, style);
	assert(inner.x == 18.0f && inner.y == 23.0f);
	assert(inner.width == 84.0f && inner.height == 24.0f);
}
fn void test_style_profiles_editor_ink_and_radius()
{
	@pool()
	{
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		skin::set_preset("classic", settings::SettingLayer.PROJECT);
		assert(style_card_radius() == 2.0f);
		assert(row_radius() == 2.0f);
		style::sync_chrome();
		assert(theme::contrast(theme::current().panel_text, theme::current().panel_bg) >= 4.5f);

		skin::set_preset("paper", settings::SettingLayer.PROJECT);
		style::begin_card_theme();
		assert(theme::contrast(style_editor_text(), theme::current().card_body) >= 4.5f);
		style::end_card_theme();
		(void)theme::set_by_name("yun_light");
		style::begin_card_theme();
		assert(theme::luminance(theme::current().card_body) > 0.5f);
		assert(theme::contrast(style_editor_text(), theme::current().card_body) >= 4.5f);
		style::end_card_theme();
		(void)theme::set_by_name("yun_dark");

		skin::set_preset("terminal", settings::SettingLayer.PROJECT);
		style::begin_card_theme();
		assert(theme::contrast(style_editor_text(), theme::current().card_body) >= 4.5f);
		style::end_card_theme();

		skin::set_preset("blueprint", settings::SettingLayer.PROJECT);
		assert(style_card_radius() == 0.0f);
		assert(row_radius() == 0.0f);
		style::begin_card_theme();
		assert(theme::contrast(style_editor_text(), theme::current().card_body) >= 4.5f);
		style::end_card_theme();

		skin::set_preset("classic", settings::SettingLayer.PROJECT);
		style::sync_chrome();
		RLColor flat_body = theme::current().card_body;
		skin::set_card_style(skin::CardStyle.PAPER, settings::SettingLayer.PROJECT);
		style::begin_card_theme();
		RLColor paper_body = theme::current().card_body;
		assert(flat_body[0] != paper_body[0] || flat_body[1] != paper_body[1] || flat_body[2] != paper_body[2]);
		assert(theme::contrast(style_editor_text(), paper_body) >= 4.5f);
		style::end_card_theme();
	};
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

fn void test_field_text_utf8_and_paste_helpers()
{
	char[12] buffer;
	int len = 0;
	buffer[0] = 0;
	assert(field_text_append(&buffer[0], &len, 8, 'a'));
	assert(field_text_append(&buffer[0], &len, 8, 0xE9));
	assert(field_text_append(&buffer[0], &len, 8, 0x1F600));
	assert(len == 7);
	assert(buffer[0] == 'a');
	assert(buffer[1] == (char)0xC3 && buffer[2] == (char)0xA9);
	assert(buffer[3] == (char)0xF0 && buffer[4] == (char)0x9F && buffer[5] == (char)0x98 && buffer[6] == (char)0x80);
	assert(buffer[7] == 0);
	assert(field_text_append(&buffer[0], &len, 8, 'b'));
	assert(len == 8);
	assert(!field_text_append(&buffer[0], &len, 8, 'c'));
	assert(!field_text_append(&buffer[0], &len, 8, 10));
	assert(!field_text_append(&buffer[0], &len, 8, 0xD800));
	assert(!field_text_append(&buffer[0], &len, 8, 0x110000));

	field_text_backspace(&buffer[0], &len);
	assert(len == 7 && buffer[7] == 0);
	field_text_backspace(&buffer[0], &len);
	field_text_backspace(&buffer[0], &len);
	assert(len == 1 && buffer[1] == 0);

	len = 0;
	buffer[0] = 0;
	assert(field_text_paste(&buffer[0], &len, 8, "x\né\t😀") == 3);
	assert(len == 7);
	assert(field_text_paste(&buffer[0], &len, 8, "z") == 1);
	assert(len == 8);
	assert(field_text_paste(&buffer[0], &len, 8, "z") == 0);

	char[5] small = { 0, 0, 0, 0, 0 };
	int small_len = 0;
	assert(field_text_paste(&small[0], &small_len, 3, "abé") == 2);
	assert(small_len == 2 && small[2] == 0);

	char[6] sentinel = { 'a', 'b', 'c', 'd', 'X', 'Y' };
	int sentinel_len = 0;
	assert(field_text_append(&sentinel[0], &sentinel_len, 4, '1'));
	assert(field_text_append(&sentinel[0], &sentinel_len, 4, '2'));
	assert(field_text_append(&sentinel[0], &sentinel_len, 4, '3'));
	assert(field_text_append(&sentinel[0], &sentinel_len, 4, '4'));
	assert(sentinel_len == 4);
	assert(sentinel[4] == 0 && sentinel[5] == 'Y');
	assert(!field_text_append(&sentinel[0], &sentinel_len, 4, '5'));
	assert(sentinel_len == 4 && sentinel[4] == 0 && sentinel[5] == 'Y');

	char[6] trunc = { 'a', 'b', 0, 0, 'P', 'Q' };
	int trunc_len = 2;
	assert(field_text_paste(&trunc[0], &trunc_len, 3, "😀a") == 0);
	assert(trunc_len == 2 && trunc[0] == 'a' && trunc[1] == 'b' && trunc[2] == 0);
	assert(trunc[3] == 0 && trunc[4] == 'P' && trunc[5] == 'Q');
	assert(field_text_paste(&trunc[0], &trunc_len, 3, "é") == 0);
	assert(trunc_len == 2);
	assert(field_text_paste(&trunc[0], &trunc_len, 3, "c") == 1);
	assert(trunc_len == 3 && trunc[2] == 'c' && trunc[3] == 0);
	assert(trunc[4] == 'P' && trunc[5] == 'Q');

	char[8] prefix_buf = { 0, 0, 0, 0, 0, 0, 0, 0 };
	int prefix_len     = 0;
	assert(field_text_paste(&prefix_buf[0], &prefix_len, 5, "aé😀z") == 2);
	assert(prefix_len == 3);
	assert(((String)prefix_buf[0:prefix_len]).compare_to("aé") == 0);
	assert(prefix_buf[prefix_len] == 0);
	assert(prefix_buf[4] == 0);

	assert(utf8_prefix_len("", 4) == 0);
	assert(utf8_prefix_len("abc", 2) == 2);
	assert(utf8_prefix_len("é", 0) == 0);
	assert(utf8_prefix_len("é", 1) == 0);
	assert(utf8_prefix_len("é", 2) == 2);
	assert(utf8_prefix_len("aé", 2) == 1);
	assert(utf8_prefix_len("aé", 3) == 3);
	assert(utf8_prefix_len("a😀", 3) == 1);
	assert(utf8_prefix_len("a😀", 5) == 5);
}