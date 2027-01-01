module yun::ui @test;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::style;
import yun::test_support;
import yun::theme;

fn void test_layout_insets_and_content_bounds()
{
	Rect outer = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 60.0f };
	Insets all = insets_all(4.0f);
	assert(all.left == 4.0f && all.top == 4.0f && all.right == 4.0f && all.bottom == 4.0f);
	Rect inside = rect_content(outer, all);
	assert(inside.x == 14.0f && inside.y == 24.0f);
	assert(inside.width == 92.0f && inside.height == 52.0f);

	Insets xy   = insets_xy(8.0f, 5.0f);
	Rect padded = rect_inset_sides(outer, xy.left, xy.top, xy.right, xy.bottom);
	assert(padded.x == 18.0f && padded.y == 25.0f);
	assert(padded.width == 84.0f && padded.height == 50.0f);

	Rect sides = rect_inset_sides(outer, 1.0f, 2.0f, 3.0f, 4.0f);
	assert(sides.x == 11.0f && sides.y == 22.0f);
	assert(sides.width == 96.0f && sides.height == 54.0f);
	assert(insets_sides(1.0f, 2.0f, 3.0f, 4.0f).bottom == 4.0f);

	Rect too_small = rect_content(outer, insets_all(80.0f));
	assert(too_small.width == 0.0f && too_small.height == 0.0f);

	Rect centered = rect_centered_in({ .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 40.0f }, 20.0f, 10.0f);
	assert(centered.x == 40.0f && centered.y == 15.0f);
	assert(centered.width == 20.0f && centered.height == 10.0f);
}

fn void test_shared_scroll_helpers()
{
	assert(scroll_clamp(10.0f, 100.0f, 0.0f) == 0.0f);
	assert(scroll_clamp(-5.0f, 100.0f, 40.0f) == 0.0f);
	assert(scroll_clamp(90.0f, 100.0f, 40.0f) == 60.0f);
	assert(scroll_clamp(20.0f, 30.0f, 40.0f) == 0.0f);
	assert(scroll_by_wheel(50.0f, -1.0f, 15.0f, 200.0f, 100.0f) == 65.0f);
	assert(scroll_by_wheel(5.0f, 1.0f, 15.0f, 200.0f, 100.0f) == 0.0f);
	assert(scroll_reveal(50.0f, 10.0f, 30.0f, 40.0f) == 10.0f);
	assert(scroll_reveal(50.0f, 80.0f, 100.0f, 40.0f) == 60.0f);
	assert(scroll_reveal(50.0f, 60.0f, 70.0f, 40.0f) == 50.0f);
	assert(scroll_reveal(50.0f, 0.0f, 10.0f, 0.0f) == 0.0f);
}

fn void test_draw_clip_stack_intersects_and_restores()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	assert(clip_draw_depth() == 0);
	clip_draw_push({ .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 80.0f });
	assert(clip_draw_depth() == 1);
	Rect first = clip_draw_current();
	assert(first.x == 10.0f && first.y == 20.0f && first.width == 100.0f && first.height == 80.0f);
	clip_draw_push({ .x = 50.0f, .y = 30.0f, .width = 100.0f, .height = 40.0f });
	assert(clip_draw_depth() == 2);
	Rect nested = clip_draw_current();
	assert(nested.x == 50.0f && nested.y == 30.0f);
	assert(nested.width == 60.0f && nested.height == 40.0f);
	clip_draw_push({ .x = 120.0f, .y = 100.0f, .width = 20.0f, .height = 20.0f });
	Rect empty = clip_draw_current();
	assert(clip_draw_depth() == 3 && empty.width == 0.0f && empty.height == 0.0f);
	clip_draw_pop();
	assert(clip_draw_depth() == 2);
	Rect restored = clip_draw_current();
	assert(restored.x == 50.0f && restored.width == 60.0f && restored.height == 40.0f);
	clip_draw_pop();
	clip_draw_pop();
	assert(clip_draw_depth() == 0);
	clip_draw_pop();
	assert(clip_draw_depth() == 0);
}

fn void test_draw_clip_overflow_and_reset_are_safe()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	assert(clip_draw_depth() == 0);
	for (int i = 0; i < 11; i++)
	{
		clip_draw_push(
			{
				.x = (float)i,
				.y = (float)i,
				.width = 100.0f - (float)i,
				.height = 100.0f - (float)i,
			}
		);
	}
	assert(clip_draw_depth() == 11);
	Rect capped = clip_draw_current();
	assert(capped.x == 7.0f && capped.width == 93.0f);
	clip_draw_pop();
	clip_draw_pop();
	clip_draw_pop();
	assert(clip_draw_depth() == 8);
	assert(clip_draw_current().x == 7.0f);
	for (int i = 0; i < 8; i++) clip_draw_pop();
	assert(clip_draw_depth() == 0);
	clip_draw_pop();
	assert(clip_draw_depth() == 0);

	clip_draw_push({ .x = 1.0f, .y = 2.0f, .width = 30.0f, .height = 40.0f });
	clip_draw_push({ .x = 5.0f, .y = 6.0f, .width = 20.0f, .height = 10.0f });
	assert(clip_draw_depth() == 2);
	reset();
	assert(clip_draw_depth() == 0);
	Rect empty = clip_draw_current();
	assert(empty.width == 0.0f && empty.height == 0.0f);
}

fn void test_text_elide_modes_and_utf8_boundaries()
{
	RLFont font = (RLFont) { };
	assert(elide_text_mode(font, "", 10.0f, 20.0f, TextElideMode.MIDDLE).len == 0);
	assert(elide_text_mode(font, "abc", 10.0f, 0.0f, TextElideMode.START).len == 0);
	assert(elide_text_mode(font, "abc", 10.0f, -1.0f, TextElideMode.END).len == 0);
	assert(elide_text(font, "", 10.0f, 20.0f).len == 0);
	assert(elide_text(font, "abc", 10.0f, 0.0f).len == 0);

	RLGlyphInfo[128] glyphs;
	for (int i = 0; i < 128; i++)
	{
		glyphs[i].value = i;
		glyphs[i].advance_x = 10;
	}
	RLFont metrics = {
		.base_size = 10,
		.glyph_count = 128,
		.texture = { .id = 1, .width = 128, .height = 128 },
		.glyphs = &glyphs[0],
	};
	String text = "abcdefghijklmnopqrstuvwxyz";
	float width = measure_text(metrics, text, 10.0f);
	assert(width > 0.0f);
	String end_elided = elide_text_mode(metrics, text, 10.0f, width * 0.5f, TextElideMode.END);
	assert(end_elided.len > 3);
	assert(measure_text(metrics, end_elided, 10.0f) <= width * 0.5f + 0.01f);
	String start_elided = elide_text_mode(metrics, text, 10.0f, width * 0.5f, TextElideMode.START);
	assert(start_elided.len > 3);
	assert(measure_text(metrics, start_elided, 10.0f) <= width * 0.5f + 0.01f);
	String middle_elided = elide_text_mode(metrics, text, 10.0f, width * 0.5f, TextElideMode.MIDDLE);
	assert(middle_elided.len > 3);
	assert(measure_text(metrics, middle_elided, 10.0f) <= width * 0.5f + 0.01f);
	assert(elide_text(metrics, text, 10.0f, width * 0.5f).compare_to(end_elided) == 0);

	float cw = measure_text(metrics, "a", 10.0f);
	assert(cw == 10.0f);
	assert(measure_text(metrics, "...", 10.0f) == 30.0f);
	String utf8 = "a\xC3\xA9bcdefz";
	assert(measure_text(metrics, utf8, 10.0f) == 80.0f);
	String utf8_end = elide_text_mode(metrics, utf8, 10.0f, 65.0f, TextElideMode.END);
	assert(utf8_end.compare_to("a\xC3\xA9b...") == 0);
	String utf8_start = elide_text_mode(metrics, utf8, 10.0f, 65.0f, TextElideMode.START);
	assert(utf8_start.compare_to("...efz") == 0);
	String utf8_middle = elide_text_mode(metrics, utf8, 10.0f, 65.0f, TextElideMode.MIDDLE);
	assert(utf8_middle.compare_to("a\xC3\xA9...z") == 0);
	String mid2 = elide_text_mode(metrics, utf8, 10.0f, 50.0f, TextElideMode.MIDDLE);
	assert(mid2.compare_to("a...z") == 0);
	String end2 = elide_text_mode(metrics, utf8, 10.0f, 50.0f, TextElideMode.END);
	assert(end2.compare_to("a\xC3\xA9...") == 0);
	String start2 = elide_text_mode(metrics, utf8, 10.0f, 50.0f, TextElideMode.START);
	assert(start2.compare_to("...fz") == 0);
}

fn void test_tooltip_anchor_geometry()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	set_ui_scale(1.0f);
	set_dpi(1.0f, 1.0f);
	RLVector2 anchor = { 10.0f, 20.0f };
	Rect tip         = tooltip_rect_for_anchor(anchor, 100.0f, 20.0f, 500.0f, 400.0f);
	assert(tip.x == 24.0f && tip.y == 40.0f && tip.width == 100.0f && tip.height == 20.0f);
	Rect far = tooltip_rect_for_anchor({ 490.0f, 390.0f }, 100.0f, 20.0f, 500.0f, 400.0f);
	assert(far.x == 396.0f && far.y == 362.0f);
}

fn void test_loading_glyph_and_dpi_scaling()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	set_animations(false);
	assert(reduced_motion());
	assert(loading_glyph_for(0.0, reduced_motion()).compare_to("...") == 0);
	assert(loading_glyph(1.0).compare_to("...") == 0);
	set_animations(true);
	assert(loading_glyph_for(0.0, true).compare_to("...") == 0);
	assert(loading_glyph_for(0.0, false).compare_to("|") == 0);
	assert(loading_glyph_for(0.2, false).compare_to("/") == 0);
	assert(loading_glyph_for(0.4, false).compare_to("-") == 0);
	assert(loading_glyph_for(2.0, false).compare_to("|") == 0);

	set_ui_scale(1.25f);
	assert(pxf(8.0f) == 10.0f);
	ButtonStyle button = button_style();
	assert(math::is_approx(button.padding_x, pxf(8.0f), 0.01f));
	assert(button.border_enabled == style::geometry().control_border);
}

fn void test_icon_button_surface_and_focus_ring_helpers()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	Rect r        = { .x = 10.0f, .y = 20.0f, .width = 40.0f, .height = 24.0f };
	ButtonStyle b = button_style();

	IconButtonPaint normal = icon_button_paint(r, 6.0f, ControlState.NORMAL, b);
	assert(normal.valid && !normal.circular && normal.radius == 6.0f);
	assert(normal.circle_radius == 12.0f);
	assert(test_support::color_same_rgba(normal.fill, b.normal));
	assert(normal.draw_error_border == false && normal.draw_focus_ring == false);

	IconButtonPaint error = icon_button_paint(r, 5.0f, ControlState.ERROR, b, true, false);
	assert(error.valid && error.draw_error_border && error.error_color[0] == b.error_text[0]);
	assert(error.draw_focus_ring && error.focus_radius == 5.0f);
	assert(test_support::color_same_rgba(error.fill, b.error));

	IconButtonPaint circular = icon_button_paint(r, 4.0f, ControlState.FOCUSED, b, true, true);
	assert(circular.valid && circular.circular && circular.focus_radius == 4.0f);
	assert(circular.draw_focus_ring && circular.circle_radius == 12.0f);

	IconButtonPaint invalid = icon_button_paint({ }, 4.0f, ControlState.NORMAL, b);
	assert(!invalid.valid);
	icon_button_surface({ }, 4.0f, ControlState.NORMAL, b);
	icon_button_surface(r, 4.0f, ControlState.ERROR, b, true, true);

	FocusRingCircleGeometry cg = focus_ring_circle_geometry(r);
	assert(cg.valid);
	assert(cg.center[0] == 30.0f && cg.center[1] == 32.0f);
	assert(cg.radius == 12.0f && cg.color_inner == 12.0f && cg.color_outer == 13.0f);
	assert(cg.halo_inner == 13.0f && cg.halo_outer == 15.0f);
	assert(!focus_ring_circle_geometry({ }).valid);
	focus_ring_circle({ });

	FocusRingRadiusGeometry rg = focus_ring_radius_geometry(r, 6.0f);
	Theme* t                   = theme::current();
	assert(rg.valid && rg.radius == 6.0f && rg.inner == 1.0f && rg.outer == 2.0f);
	assert(test_support::color_same_rgba(rg.color, t.focus_ring));
	assert(test_support::color_same_rgba(rg.halo, theme::with_alpha(theme::best_ink(t.focus_ring), 220)));
	assert(!focus_ring_radius_geometry({ }, 6.0f).valid);
	focus_ring_radius(r, 6.0f);
}