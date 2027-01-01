module yun::ui @test;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::style;
import yun::test_support;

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

	Rect centered = rect_centered_in_bounds({ .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 40.0f }, 20.0f, 10.0f);
	assert(centered.x == 40.0f && centered.y == 15.0f);
	assert(centered.width == 20.0f && centered.height == 10.0f);

	Rect clamped = rect_clamp_within({ .x = -10.0f, .y = 80.0f, .width = 30.0f, .height = 30.0f }, outer);
	assert(clamped.x == 10.0f && clamped.y == 50.0f);
	assert(clamped.width == 30.0f && clamped.height == 30.0f);
	Rect oversized = rect_clamp_within({ .x = 0.0f, .y = 0.0f, .width = 200.0f, .height = 200.0f }, outer);
	assert(oversized.x == 10.0f && oversized.y == 20.0f);
	assert(oversized.width == 100.0f && oversized.height == 60.0f);
}

fn void test_stack_rows_columns_gaps_and_overflow()
{
	Rect bounds = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 50.0f };
	Stack row   = stack_begin(bounds, StackAxis.ROW, 5.0f);
	assert(row.remaining() == 100.0f);
	Rect first = row.next(30.0f);
	assert(first.x == 10.0f && first.y == 20.0f && first.width == 30.0f && first.height == 50.0f);
	assert(row.remaining() == 65.0f);
	Rect second = row.next(40.0f);
	assert(second.x == 45.0f && second.width == 40.0f);
	Rect third = row.next(80.0f);
	assert(third.x == 90.0f && third.width == 20.0f);
	assert(row.remaining() == 0.0f);
	Rect overflow = row.next(10.0f);
	assert(overflow.width == 0.0f && overflow.height == 0.0f);
	Rect zero = stack_begin(bounds, StackAxis.ROW, 0.0f).next(0.0f);
	assert(zero.width == 0.0f && zero.height == 0.0f);

	Stack column = stack_begin(bounds, StackAxis.COLUMN, 4.0f);
	Rect top     = column.next(15.0f);
	assert(top.x == 10.0f && top.y == 20.0f && top.width == 100.0f && top.height == 15.0f);
	Rect next = column.next(10.0f);
	assert(next.y == 39.0f && next.height == 10.0f);
	assert(column.remaining() == 17.0f);

	Rect slot = stack_equal_slot(bounds, StackAxis.ROW, 10.0f, 1, 3);
	assert(math::is_approx(slot.x, 46.666668f, 0.001f));
	assert(math::is_approx(slot.width, 26.666666f, 0.001f));
	assert(stack_equal_slot(bounds, StackAxis.ROW, 10.0f, 3, 3).width == 0.0f);
	assert(stack_equal_slot(bounds, StackAxis.COLUMN, 0.0f, 0, 2).height == 25.0f);

	Rect[3] slots;
	layout_equal_slots(bounds, StackAxis.COLUMN, 10.0f, 2, &slots[0], 3);
	assert(slots[0].y == 20.0f && slots[0].height == 20.0f);
	assert(slots[1].y == 50.0f && slots[1].height == 20.0f);
	assert(slots[2].width == 0.0f && slots[2].height == 0.0f);
}

fn void test_scroll_area_and_shared_scroll_helpers()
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

	Rect item   = { .x = 10.0f, .y = 100.0f, .width = 50.0f, .height = 20.0f };
	Rect offset = scroll_offset_rect(item, 35.0f);
	assert(offset.x == 10.0f && offset.y == 65.0f && offset.width == 50.0f && offset.height == 20.0f);

	ScrollArea area = scroll_area({ .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f }, 200.0f, 10.0f, 20.0f);
	assert(area.max_scroll() == 120.0f);
	area.scroll = 500.0f;
	area.clamp();
	assert(area.scroll == 120.0f);
	assert(area.scroll_by(-40.0f));
	assert(area.scroll == 80.0f);
	assert(!area.scroll_by(-500.0f) || area.scroll == 0.0f);
	area.scroll = 0.0f;
	area.ensure_visible(90.0f, 120.0f);
	assert(area.scroll == 40.0f);
	area.ensure_visible(0.0f, 20.0f);
	assert(area.scroll == 0.0f);
	assert(area.visible_rect({ .x = 4.0f, .y = 50.0f, .width = 10.0f, .height = 10.0f }).y == 50.0f);

	test_support::reset_ui();
	defer test_support::reset_ui();
	Rect viewport        = { .x = 20.0f, .y = 30.0f, .width = 100.0f, .height = 50.0f };
	ScrollArea clip_area = scroll_area(viewport, 200.0f, 0.0f, 20.0f);
	interaction_reset();
	interaction_begin_frame(interaction_input({ 60.0f, 40.0f }, 0.0));
	clip_area.push_clip();
	assert(interaction_pointer_in({ .x = 60.0f, .y = 40.0f, .width = 10.0f, .height = 10.0f }));
	clip_area.scroll = 20.0f;
	assert(interaction_point_in_clip({ 60.0f, 40.0f }));
	clip_area.pop_clip();
	assert(interaction_clip_depth() == 0);
}

fn void test_text_truncate_and_elide_helpers()
{
	assert(text_truncate_utf8("abc", 5).compare_to("abc") == 0);
	assert(text_truncate_utf8("abcdef", 3).compare_to("abc") == 0);
	assert(text_truncate_utf8("éx", 1).len == 0);
	assert(text_truncate_utf8("aéx", 2).compare_to("a") == 0);
	assert(text_truncate_utf8("aéx", 3).compare_to("aé") == 0);
	assert(elide_text_mode((RLFont) { }, "", 10.0f, 20.0f, TextElideMode.MIDDLE).len == 0);
	assert(elide_text_mode((RLFont) { }, "abc", 10.0f, 0.0f, TextElideMode.START).len == 0);
	assert(elide_text_mode((RLFont) { }, "abc", 10.0f, -1.0f, TextElideMode.END).len == 0);
}

fn void test_dialog_layout_and_tooltip_anchor_geometry()
{
	Rect screen         = { .x = 0.0f, .y = 0.0f, .width = 800.0f, .height = 600.0f };
	DialogLayout dialog = dialog_layout(screen, 400.0f, 300.0f, 20.0f, 32.0f, 24.0f);
	assert(dialog.panel.x == 200.0f && dialog.panel.y == 150.0f);
	assert(dialog.panel.width == 400.0f && dialog.panel.height == 300.0f);
	assert(dialog.header.y == 150.0f && dialog.header.height == 32.0f);
	assert(dialog.footer.y == 426.0f && dialog.footer.height == 24.0f);
	assert(dialog.body.y == 182.0f && dialog.body.height == 244.0f);

	DialogLayout clamped = dialog_layout(screen, 1200.0f, 900.0f, 16.0f, 30.0f, 20.0f);
	assert(clamped.panel.x == 16.0f && clamped.panel.y == 16.0f);
	assert(clamped.panel.width == 768.0f && clamped.panel.height == 568.0f);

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

fn void test_state_loading_glyph_and_reduced_motion()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	set_animations(false);
	assert(reduced_motion());
	assert(state_loading_glyph_for(0.0, reduced_motion()).compare_to("...") == 0);
	assert(state_loading_glyph(1.0).compare_to("...") == 0);
	set_animations(true);
	assert(state_loading_glyph_for(0.0, true).compare_to("...") == 0);
	assert(state_loading_glyph_for(0.0, false).compare_to("|") == 0);
	assert(state_loading_glyph_for(0.2, false).compare_to("/") == 0);
	assert(state_loading_glyph_for(0.4, false).compare_to("-") == 0);
	assert(state_loading_glyph_for(2.0, false).compare_to("|") == 0);

	set_ui_scale(1.25f);
	assert(pxf(8.0f) == 10.0f);
	ToggleStyle toggle = toggle_style();
	Rect scaled        = toggle_track_rect({ .x = 0.0f, .y = 0.0f, .width = 60.0f, .height = 30.0f });
	assert(math::is_approx(scaled.width, pxf(34.0f), 0.01f));
	assert(toggle.border_enabled == style::geometry().control_border);
}