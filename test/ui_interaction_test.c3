module yun::ui @test;

import raylib6::rl;
import std::math;
import std::math::geometry;
import std::math::vector;
import yun::test_support;

fn void test_interaction_ids_layers_and_click_through()
{
	interaction_reset();
	WidgetId low  = interaction_widget_id((uint)InteractionLayer.CANVAS, 7);
	WidgetId high = interaction_widget_id((uint)InteractionLayer.POPUP, 3);
	assert(interaction_widget_layer(low) == (uint)InteractionLayer.CANVAS);
	assert(interaction_widget_local(low) == 7);
	assert(low != high);

	Rect area              = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f };
	InteractionInput input = interaction_input({ 50.0f, 50.0f }, 1.0);
	input.set_button(rl::RLMouseButton.LEFT, true, true, false);
	interaction_begin_frame(input);
	interaction_push_layer(low, (int)InteractionLayer.CANVAS);
	assert(interaction_pointer_in(area));
	interaction_push_layer(high, (int)InteractionLayer.POPUP);
	assert(interaction_pointer_in(area));
	interaction_consume_pointer();
	interaction_pop_layer();
	assert(interaction_pointer_consumed());
	assert(!interaction_pointer_in(area));
	interaction_pop_layer();
	assert(interaction_pointer_consumed());

	interaction_begin_frame(input);
	interaction_push_layer(low, (int)InteractionLayer.CANVAS);
	interaction_consume_pointer();
	interaction_push_layer(high, (int)InteractionLayer.POPUP);
	assert(!interaction_pointer_consumed());
	assert(interaction_pointer_in(area));
	interaction_pop_layer();
	assert(interaction_pointer_consumed());
	interaction_pop_layer();
}

fn void test_interaction_hover_press_click_and_drag_capture()
{
	interaction_reset();
	WidgetId id = interaction_widget_id((uint)InteractionLayer.PANEL, 1);
	Rect bounds = { .x = 10.0f, .y = 10.0f, .width = 100.0f, .height = 40.0f };

	interaction_begin_frame(interaction_input({ 20.0f, 20.0f }, 1.0));
	assert(interaction_hover(id, bounds));
	assert(interaction_is_hovered(id));
	interaction_begin_frame(interaction_input({ 20.0f, 20.0f }, 2.0));
	assert(!interaction_is_hovered(id));

	interaction_begin_frame(interaction_input({ 20.0f, 20.0f }, 3.0));
	assert(interaction_hover(id, bounds));
	assert(!interaction_hover(interaction_widget_id((uint)InteractionLayer.PANEL, 2), bounds));
	interaction_begin_frame(interaction_input({ 500.0f, 500.0f }, 4.0));
	assert(!interaction_hover(id, bounds));
	interaction_begin_frame(interaction_input({ 20.0f, 20.0f }, 5.0));
	assert(!interaction_hover(id, { .x = 200.0f, .y = 200.0f, .width = 50.0f, .height = 50.0f }));

	InteractionInput press = interaction_input({ 20.0f, 20.0f }, 6.0);
	press.set_button(rl::RLMouseButton.LEFT, true, true, false);
	interaction_begin_frame(press);
	assert(interaction_press(id, bounds));
	assert(interaction_press_origin() == id);
	assert(interaction_pointer_down(rl::RLMouseButton.LEFT));
	interaction_capture_pointer(id, rl::RLMouseButton.LEFT);
	assert(interaction_pointer_captured_by(id));
	assert(interaction_drag_active(id));

	InteractionInput drag = interaction_input({ 180.0f, 180.0f }, 7.0);
	drag.set_button(rl::RLMouseButton.LEFT, true, false, false);
	interaction_begin_frame(drag);
	assert(interaction_pointer_captured_by(id));
	assert(interaction_drag_active(id));
	assert(!interaction_hover(id, bounds));
	assert(interaction_pointer_capture() == id);
	interaction_release_pointer_capture();
	assert(interaction_pointer_capture() == 0);

	interaction_begin_frame(press);
	interaction_press(id, bounds);
	InteractionInput release = interaction_input({ 20.0f, 20.0f }, 8.0);
	release.set_button(rl::RLMouseButton.LEFT, false, false, true);
	interaction_begin_frame(release);
	assert(interaction_click_target() == id);
	assert(interaction_click(id, bounds));
	assert(!interaction_click(id, bounds));

	InteractionInput capture_press = interaction_input({ 20.0f, 20.0f }, 9.0);
	capture_press.set_button(rl::RLMouseButton.LEFT, true, true, false);
	interaction_begin_frame(capture_press);
	interaction_capture_pointer(id, rl::RLMouseButton.LEFT);
	interaction_begin_frame(interaction_input({ 20.0f, 20.0f }, 10.0));
	assert(interaction_pointer_capture() == 0);

	interaction_begin_frame(capture_press);
	interaction_capture_pointer(id, rl::RLMouseButton.LEFT);
	WidgetId scope = interaction_focus_capture_overlay();
	assert(scope != 0);
	assert(interaction_pointer_capture() == 0);
	interaction_focus_release(scope);
}

fn void test_interaction_clipping_world_transforms_and_scroll_hit()
{
	interaction_reset();
	Rect large = { .x = 0.0f, .y = 0.0f, .width = 300.0f, .height = 200.0f };
	interaction_begin_frame(interaction_input({ 150.0f, 50.0f }, 0.0));
	assert(interaction_pointer_over(large));
	interaction_push_clip({ .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f });
	assert(!interaction_pointer_over(large));
	interaction_pop_clip();
	assert(interaction_pointer_over(large));

	interaction_begin_frame(interaction_input({ 160.0f, 50.0f }, 0.0));
	interaction_push_clip({ .x = 0.0f, .y = 0.0f, .width = 200.0f, .height = 100.0f });
	assert(interaction_pointer_over(large));
	interaction_push_clip({ .x = 0.0f, .y = 0.0f, .width = 150.0f, .height = 100.0f });
	assert(!interaction_pointer_over(large));
	interaction_pop_clip();
	assert(interaction_pointer_over(large));
	interaction_pop_clip();

	RLCamera2D camera = {
		.offset = { 400.0f, 300.0f },
		.target = { 10.0f, 20.0f },
		.rotation = 0.0f,
		.zoom = 2.0f,
	};
	Vec2 screen = interaction_world_to_screen({ 10.0f, 20.0f }, camera);
	assert(math::is_approx(screen[0], 400.0f, 0.001f));
	assert(math::is_approx(screen[1], 300.0f, 0.001f));
	Vec2 world = { 55.0f, -15.0f };
	Vec2 round = interaction_screen_to_world(interaction_world_to_screen(world, camera), camera);
	assert(math::is_approx(round[0], world[0], 0.001f));
	assert(math::is_approx(round[1], world[1], 0.001f));
	camera.rotation = 90.0f;
	round = interaction_screen_to_world(interaction_world_to_screen(world, camera), camera);
	assert(math::is_approx(round[0], world[0], 0.001f));
	assert(math::is_approx(round[1], world[1], 0.001f));
	camera.rotation = 37.0f;
	Vec2 ours   = interaction_world_to_screen(world, camera);
	Vec2 theirs = rl::get_world_to_screen2d(world, camera);
	assert(math::is_approx(ours[0], theirs[0], 0.01f));
	assert(math::is_approx(ours[1], theirs[1], 0.01f));
	Rect projected = interaction_world_rect_to_screen(
		{ .x = 0.0f, .y = 0.0f, .width = 10.0f, .height = 20.0f },
		camera
	);
	assert(projected.width > 0.0f && projected.height > 0.0f);

	camera = {
		.offset = { 0.0f, 0.0f },
		.target = { 0.0f, 0.0f },
		.rotation = 0.0f,
		.zoom = 1.0f,
	};
	interaction_begin_frame(interaction_input({ 150.0f, 50.0f }, 0.0));
	assert(interaction_pointer_in_world(camera, { .x = 100.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f }));
	assert(!interaction_pointer_in_world(camera, { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f }));
	interaction_push_world_clip(camera, { .x = 100.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f });
	assert(interaction_pointer_in_world(camera, { .x = 100.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f }));
	interaction_pop_clip();
	interaction_push_clip({ .x = 0.0f, .y = 0.0f, .width = 120.0f, .height = 100.0f });
	assert(!interaction_pointer_in_world(camera, { .x = 100.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f }));
	interaction_pop_clip();
}

fn void test_interaction_focus_order_capture_and_restore()
{
	interaction_reset();
	WidgetId a = interaction_widget_id((uint)InteractionLayer.PANEL, 1);
	WidgetId b = interaction_widget_id((uint)InteractionLayer.PANEL, 2);
	WidgetId c = interaction_widget_id((uint)InteractionLayer.PANEL, 3);
	interaction_begin_frame(interaction_input({ 0.0f, 0.0f }, 0.0));
	interaction_focus_register(a, 20);
	interaction_focus_register(b, 10);
	interaction_focus_register(c, 30);
	assert(interaction_focus_next() == b);
	assert(interaction_focus_next() == a);
	assert(interaction_focus_next() == c);
	assert(interaction_focus_next() == b);
	assert(interaction_focus_next(true) == c);
	interaction_focus_set(a);
	WidgetId scope = interaction_focus_capture_overlay();
	assert(scope != 0 && interaction_focus_scope() == scope);
	assert(interaction_focused() == 0);
	interaction_focus_register(b, 1);
	interaction_focus_register(c, 2);
	assert(interaction_focus_next() == b);
	assert(interaction_focus_next() == c);
	interaction_focus_release(scope);
	assert(interaction_focus_scope() == 0);
	assert(interaction_focused() == a);
	interaction_focus_release(scope);
	assert(interaction_focused() == a);

	interaction_focus_set(a);
	WidgetId outer = interaction_focus_capture_overlay();
	interaction_focus_set(b);
	WidgetId inner = interaction_focus_capture_overlay();
	interaction_focus_set(c);
	interaction_focus_release(inner);
	assert(interaction_focus_scope() == outer && interaction_focused() == b);
	interaction_focus_release(outer);
	assert(interaction_focus_scope() == 0 && interaction_focused() == a);

	InteractionInput tab_in = interaction_input({ 0.0f, 0.0f }, 1.0);
	tab_in.tab_pressed = true;
	interaction_begin_frame(tab_in);
	interaction_focus_set(a);
	interaction_focus_register(a, 1);
	interaction_focus_register(b, 2);
	assert(interaction_focus_handle_input());
	assert(interaction_focused() == b);
	InteractionInput back_in = interaction_input({ 0.0f, 0.0f }, 2.0);
	back_in.tab_pressed = true;
	back_in.shift_down = true;
	interaction_begin_frame(back_in);
	interaction_focus_set(b);
	interaction_focus_register(a, 1);
	interaction_focus_register(b, 2);
	assert(interaction_focus_handle_input());
	assert(interaction_focused() == a);
	InteractionInput enter_in = interaction_input({ 0.0f, 0.0f }, 3.0);
	enter_in.enter_pressed = true;
	interaction_begin_frame(enter_in);
	interaction_focus_set(b);
	assert(interaction_focus_activation() == b);
	assert(interaction_focus_handle_input());

	interaction_begin_frame(interaction_input({ 0.0f, 0.0f }, 4.0));
	interaction_focus_set(a);
	WidgetId dismiss_scope = interaction_focus_capture_overlay();
	interaction_focus_set(b);
	InteractionInput escape_in = interaction_input({ 0.0f, 0.0f }, 5.0);
	escape_in.escape_pressed = true;
	interaction_begin_frame(escape_in);
	assert(interaction_focus_handle_input());
	assert(interaction_focus_scope() == 0);
	assert(interaction_focused() == a);
	interaction_focus_release(dismiss_scope);
}

fn void test_interaction_focus_buried_release_preserves_scope_chain()
{
	interaction_reset();
	WidgetId a = interaction_widget_id((uint)InteractionLayer.PANEL, 31);
	WidgetId b = interaction_widget_id((uint)InteractionLayer.PANEL, 32);
	WidgetId c = interaction_widget_id((uint)InteractionLayer.PANEL, 33);
	interaction_focus_set(a);
	WidgetId outer = interaction_focus_capture_overlay();
	interaction_focus_set(b);
	WidgetId inner = interaction_focus_capture_overlay();
	assert(outer != inner && interaction_focus_scope() == inner);
	interaction_focus_release(outer);
	assert(interaction_focus_scope() == inner);
	assert(interaction_focused() == 0);
	interaction_focus_release(inner);
	assert(interaction_focus_scope() == 0);
	assert(interaction_focused() == a);

	interaction_begin_frame(interaction_input({ 0.0f, 0.0f }, 0.0));
	WidgetId focus_outer = interaction_widget_id((uint)InteractionLayer.PANEL, 41);
	WidgetId focus_mid   = interaction_widget_id((uint)InteractionLayer.PANEL, 42);
	WidgetId focus_inner = interaction_widget_id((uint)InteractionLayer.PANEL, 43);
	WidgetId w_outer     = interaction_widget_id((uint)InteractionLayer.PANEL, 51);
	WidgetId w_mid       = interaction_widget_id((uint)InteractionLayer.PANEL, 52);
	WidgetId w_inner     = interaction_widget_id((uint)InteractionLayer.PANEL, 53);
	interaction_focus_set(focus_outer);
	WidgetId scope_outer = interaction_focus_capture_overlay();
	interaction_focus_register(w_outer, 1);
	interaction_focus_set(focus_mid);
	WidgetId scope_mid = interaction_focus_capture_overlay();
	interaction_focus_register(w_mid, 1);
	interaction_focus_set(focus_inner);
	WidgetId scope_inner = interaction_focus_capture_overlay();
	interaction_focus_register(w_inner, 1);
	assert(interaction_focus_scope() == scope_inner);
	assert(interaction_focus_next() == w_inner);
	interaction_focus_set(c);
	interaction_focus_release(scope_mid);
	assert(interaction_focus_scope() == scope_inner);
	assert(interaction_focused() == c);
	assert(interaction_focus_next() == w_inner);
	interaction_focus_release(scope_inner);
	assert(interaction_focus_scope() == scope_outer);
	assert(interaction_focused() == focus_mid);
	assert(interaction_focus_next() == w_outer);
	interaction_focus_release(scope_outer);
	assert(interaction_focus_scope() == 0);
	assert(interaction_focused() == focus_outer);

	interaction_focus_set(a);
	WidgetId outer2 = interaction_focus_capture_overlay();
	WidgetId inner2 = interaction_focus_capture_overlay();
	interaction_focus_release(outer2);
	assert(interaction_focus_scope() == inner2);
	interaction_focus_release(inner2);
	assert(interaction_focus_scope() == 0);
	assert(interaction_focused() == a);
}

fn void test_interaction_click_count_and_cursor_hover()
{
	interaction_reset();
	WidgetId id = interaction_widget_id((uint)InteractionLayer.PANEL, 4);
	Vec2 p      = { 10.0f, 10.0f };
	assert(interaction_click_count(id, p, 1.0) == 1);
	assert(interaction_click_count(id, p, 1.1) == 2);
	assert(interaction_click_count(id, p, 1.2) == 3);
	assert(interaction_click_count(id, p, 1.3) == 3);
	assert(interaction_click_count(id, p, 2.0) == 1);
	assert(interaction_click_count(id, { 40.0f, 40.0f }, 2.05) == 1);
	assert(interaction_click_count(id, { 42.0f, 41.0f }, 2.1) == 2);
	assert(interaction_click_count(interaction_widget_id((uint)InteractionLayer.PANEL, 5), p, 2.2) == 1);

	test_support::reset_ui();
	defer test_support::reset_ui();
	Rect bounds = { .x = 10.0f, .y = 10.0f, .width = 50.0f, .height = 20.0f };
	interaction_begin_frame(interaction_input({ 20.0f, 20.0f }, 0.0));
	assert(interaction_hover_cursor(id, bounds, rl::RLMouseCursor.POINTING_HAND, 5));
	assert(cursor_requested() == rl::RLMouseCursor.POINTING_HAND);
	interaction_begin_frame(interaction_input({ 200.0f, 200.0f }, 1.0));
	assert(!interaction_hover_cursor(id, bounds, rl::RLMouseCursor.POINTING_HAND, 5));
}