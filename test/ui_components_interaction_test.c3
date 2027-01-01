module yun::ui @test;

import raylib6::rl;
import std::math;
import std::math::geometry;
import std::math::vector;
import yun::test_support;

macro bool component_layer_consumed(uint layer, int order)
{
	interaction_push_layer(interaction_widget_id(layer, 90001), order);
	bool result = interaction_pointer_consumed();
	interaction_pop_layer();
	return result;
}

fn void test_component_update_hover_press_click_keyboard_and_states()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	WidgetId id              = interaction_widget_id((uint)InteractionLayer.PANEL, 501);
	Rect bounds              = { .x = 10.0f, .y = 20.0f, .width = 80.0f, .height = 30.0f };
	ComponentOptions options = component_options();
	options.target = "component.button";
	options.tooltip = "Activate";
	options.tooltip_shortcut = "Ctrl+K";
	interaction_reset();

	InteractionInput hover_in = interaction_input({ 30.0f, 30.0f }, 1.0);
	interaction_begin_frame(hover_in);
	interaction_push_layer(id, (int)InteractionLayer.PANEL);
	ComponentState state = component_update(id, bounds, options);
	assert(state.hovered && !state.pressed && !state.activated);
	assert(state.state == ControlState.HOVER);
	assert(interaction_is_hovered(id));
	assert(cursor_requested() == RLMouseCursor.POINTING_HAND);
	assert(g_tooltip_active && g_tooltip.compare_to("Activate") == 0);
	Rect target;
	WidgetId target_id;
	assert(interaction_target_find("component.button", &target_id, &target));
	assert(target_id == id && target.x == 10.0f && target.width == 80.0f);
	interaction_pop_layer();

	InteractionInput press_in = interaction_input({ 30.0f, 30.0f }, 2.0);
	press_in.set_button(rl::RLMouseButton.LEFT, true, true, false);
	interaction_begin_frame(press_in);
	interaction_push_layer(id, (int)InteractionLayer.PANEL);
	state = component_update(id, bounds, options);
	assert(state.pointer_pressed && state.pressed && !state.activated);
	assert(state.state == ControlState.PRESSED);
	assert(state.focused && interaction_focused_on(id));
	assert(interaction_pointer_consumed());
	assert(component_layer_consumed((uint)InteractionLayer.CANVAS, (int)InteractionLayer.PANEL));
	interaction_pop_layer();

	InteractionInput release_in = interaction_input({ 30.0f, 30.0f }, 3.0);
	release_in.set_button(rl::RLMouseButton.LEFT, false, false, true);
	interaction_begin_frame(release_in);
	interaction_push_layer(id, (int)InteractionLayer.PANEL);
	state = component_update(id, bounds, options);
	assert(state.activated && !state.pressed && state.focused);
	assert(interaction_pointer_consumed());
	interaction_pop_layer();

	interaction_focus_register(id, 1);
	interaction_focus_set(id);
	InteractionInput enter_in = interaction_input({ 0.0f, 0.0f }, 4.0);
	enter_in.enter_pressed = true;
	interaction_begin_frame(enter_in);
	interaction_push_layer(id, (int)InteractionLayer.PANEL);
	state = component_update(id, bounds, options);
	assert(state.focused && state.activated);
	assert(state.state == ControlState.FOCUSED || state.state == ControlState.NORMAL);
	interaction_pop_layer();
	interaction_unregister_target("component.button");
	assert(!interaction_target_find("component.button", null, null));
}

fn void test_component_update_click_focus_policy()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	interaction_reset();
	WidgetId focusable       = interaction_widget_id((uint)InteractionLayer.PANEL, 511);
	Rect bounds              = { .x = 10.0f, .y = 20.0f, .width = 80.0f, .height = 30.0f };
	ComponentOptions options = component_options();
	InteractionInput press   = interaction_input({ 20.0f, 30.0f }, 1.0);
	press.set_button(rl::RLMouseButton.LEFT, true, true, false);
	interaction_begin_frame(press);
	interaction_push_layer(focusable, (int)InteractionLayer.PANEL);
	ComponentState state = component_update(focusable, bounds, options);
	assert(state.focused && interaction_focused_on(focusable));
	interaction_pop_layer();

	WidgetId plain = interaction_widget_id((uint)InteractionLayer.PANEL, 512);
	options.focusable = false;
	interaction_focus_clear();
	interaction_begin_frame(press);
	interaction_push_layer(plain, (int)InteractionLayer.PANEL);
	state = component_update(plain, bounds, options);
	assert(!state.focused && interaction_focused() != plain);
	interaction_pop_layer();

	WidgetId other = interaction_widget_id((uint)InteractionLayer.PANEL, 513);
	interaction_focus_set(other);
	options.focusable = true;
	options.disabled = true;
	interaction_begin_frame(press);
	interaction_push_layer(focusable, (int)InteractionLayer.PANEL);
	state = component_update(focusable, bounds, options);
	assert(!state.focused && interaction_focused_on(other));
	interaction_pop_layer();
}

fn void test_component_update_disabled_loading_error_drag_and_clip()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	WidgetId id = interaction_widget_id((uint)InteractionLayer.PANEL, 502);
	Rect bounds = { .x = 10.0f, .y = 20.0f, .width = 80.0f, .height = 30.0f };
	interaction_reset();
	ComponentOptions options = component_options();
	options.disabled = true;

	InteractionInput press = interaction_input({ 20.0f, 30.0f }, 1.0);
	press.set_button(rl::RLMouseButton.LEFT, true, true, false);
	interaction_begin_frame(press);
	interaction_push_layer(id, (int)InteractionLayer.PANEL);
	ComponentState state = component_update(id, bounds, options);
	assert(state.disabled && state.state == ControlState.DISABLED);
	assert(!state.activated && !state.pressed);
	assert(interaction_pointer_consumed());
	interaction_pop_layer();

	options = component_options();
	options.loading = true;
	interaction_begin_frame(interaction_input({ 30.0f, 30.0f }, 2.0));
	interaction_push_layer(id, (int)InteractionLayer.PANEL);
	state = component_update(id, bounds, options);
	assert(state.loading && state.state == ControlState.LOADING);
	assert(!state.activated);
	interaction_pop_layer();

	options = component_options();
	options.error = true;
	InteractionInput error_press = interaction_input({ 30.0f, 30.0f }, 3.0);
	error_press.set_button(rl::RLMouseButton.LEFT, true, true, false);
	interaction_begin_frame(error_press);
	interaction_push_layer(id, (int)InteractionLayer.PANEL);
	state = component_update(id, bounds, options);
	assert(state.error && state.state == ControlState.ERROR);
	interaction_pop_layer();
	InteractionInput error_release = interaction_input({ 30.0f, 30.0f }, 4.0);
	error_release.set_button(rl::RLMouseButton.LEFT, false, false, true);
	interaction_begin_frame(error_release);
	interaction_push_layer(id, (int)InteractionLayer.PANEL);
	state = component_update(id, bounds, options);
	assert(state.activated);
	interaction_pop_layer();

	options = component_options();
	options.draggable = true;
	InteractionInput drag_press = interaction_input({ 30.0f, 30.0f }, 5.0);
	drag_press.set_button(rl::RLMouseButton.LEFT, true, true, false);
	interaction_begin_frame(drag_press);
	interaction_push_layer(id, (int)InteractionLayer.PANEL);
	state = component_update(id, bounds, options);
	assert(state.pointer_pressed && state.dragging && state.state == ControlState.DRAG);
	assert(interaction_pointer_captured_by(id));
	interaction_pop_layer();

	InteractionInput drag_move = interaction_input({ 200.0f, 200.0f }, 6.0);
	drag_move.set_button(rl::RLMouseButton.LEFT, true, false, false);
	interaction_begin_frame(drag_move);
	interaction_push_layer(id, (int)InteractionLayer.PANEL);
	state = component_update(id, bounds, options);
	assert(state.dragging && !state.hovered && state.state == ControlState.DRAG);
	interaction_pop_layer();
	interaction_release_pointer_capture();

	options = component_options();
	interaction_begin_frame(interaction_input({ 30.0f, 30.0f }, 7.0));
	interaction_push_layer(id, (int)InteractionLayer.PANEL);
	interaction_push_clip({ .x = 0.0f, .y = 0.0f, .width = 5.0f, .height = 100.0f });
	state = component_update(id, bounds, options);
	assert(!state.hovered);
	interaction_pop_clip();
	interaction_pop_layer();

	WidgetId other = interaction_widget_id((uint)InteractionLayer.PANEL, 503);
	interaction_begin_frame(interaction_input({ 30.0f, 30.0f }, 8.0));
	interaction_push_layer(other, (int)InteractionLayer.PANEL);
	interaction_consume_pointer();
	interaction_pop_layer();
	interaction_push_layer(id, (int)InteractionLayer.PANEL);
	state = component_update(id, bounds, options);
	assert(!state.hovered);
	interaction_pop_layer();
}

fn void test_component_focus_traversal_and_overlay_scope()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	interaction_reset();
	WidgetId a = interaction_widget_id((uint)InteractionLayer.PANEL, 601);
	WidgetId b = interaction_widget_id((uint)InteractionLayer.PANEL, 602);
	Rect ra    = { .x = 0.0f, .y = 0.0f, .width = 50.0f, .height = 20.0f };
	Rect rb    = { .x = 60.0f, .y = 0.0f, .width = 50.0f, .height = 20.0f };
	interaction_begin_frame(interaction_input({ -100.0f, -100.0f }, 1.0));
	ComponentOptions options = component_options();
	options.focus_order = 2;
	component_update(b, rb, options);
	options.focus_order = 1;
	component_update(a, ra, options);
	assert(interaction_focus_next(false) == a);
	assert(interaction_focus_next(false) == b);
	assert(interaction_focus_next(true) == a);

	options.selected = true;
	ComponentState state = component_update(a, ra, options);
	assert(state.focused && state.selected);
	assert(state.state == ControlState.SELECTED);
	InteractionScope scope = interaction_focus_capture_overlay();
	assert(scope != 0 && interaction_focused() == 0);
	state = component_update(a, ra, options);
	assert(!state.focused);
	interaction_focus_release(scope);
	assert(interaction_focused() == a);
}

fn void test_overlay_list_geometry_scroll_hit_wheel_and_targets()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	Rect viewport    = { .x = 55.0f, .y = 42.0f, .width = 210.0f, .height = 84.0f };
	OverlayList list = overlay_list(viewport, 28.0f, 12, 3);
	assert(list.visible_count() == 3);
	assert(list.max_scroll() == 9);
	list.selected = 11;
	list.scroll = 0;
	list.clamp();
	assert(list.selected == 11 && list.scroll == 9);
	list.scroll_by(-2);
	assert(list.scroll == 7 && list.selected == 9);
	list.clamp();
	assert(list.selected == 9 && list.scroll == 7);
	list.scroll_by(10);
	assert(list.scroll == 9 && list.selected == 9);
	list.move_selection(5, true);
	assert(list.selected == 2 && list.scroll == 2);
	list.move_selection(-2, true);
	assert(list.selected == 0 && list.scroll == 0);
	list.move_selection(99, false);
	assert(list.selected == 11 && list.scroll == 9);
	list.move_selection(-99, false);
	assert(list.selected == 0 && list.scroll == 0);

	Rect row = list.row_rect(1, 3.0f);
	assert(row.x == 58.0f && row.y == 70.0f);
	assert(row.width == 204.0f && row.height == 28.0f);

	interaction_reset();
	interaction_begin_frame(interaction_input({ 100.0f, 84.0f }, 0.0));
	assert(list.row_at({ 100.0f, 84.0f }, 3.0f) == 1);
	assert(list.row_at({ 56.0f, 84.0f }, 3.0f) == -1);
	assert(list.row_at({ 100.0f, 200.0f }, 3.0f) == -1);
	interaction_push_clip({ .x = 0.0f, .y = 0.0f, .width = 60.0f, .height = 200.0f });
	assert(list.row_at({ 100.0f, 84.0f }, 3.0f) == -1);
	interaction_pop_clip();
	list.scroll = 0;
	list.selected = 0;
	list.wheel_accum = 0.0f;
	assert(!list.handle_wheel({ 100.0f, 84.0f }, -0.3f, 3));
	assert(list.scroll == 0);
	assert(!list.handle_wheel({ 100.0f, 84.0f }, -0.3f, 3));
	assert(list.scroll == 0);
	assert(!list.handle_wheel({ 100.0f, 84.0f }, -0.3f, 3));
	assert(list.scroll == 0);
	assert(list.handle_wheel({ 100.0f, 84.0f }, -0.3f, 3));
	assert(list.scroll == 3 && list.selected == 3);
	assert(!list.handle_wheel({ 5.0f, 5.0f }, -1.0f, 3));
	assert(list.handle_wheel({ 100.0f, 84.0f }, 1.2f, 3));
	assert(list.scroll == 0 && list.selected == 2);
	list.scroll = 0;
	list.selected = 0;
	list.wheel_accum = 0.0f;
	list.register_targets((uint)InteractionLayer.POPUP, 500, "overlay.row.", 3.0f);
	Rect found;
	WidgetId target_id;
	Vec2 center;
	assert(interaction_target_find("overlay.row.1", &target_id, &found));
	assert(target_id == interaction_widget_id((uint)InteractionLayer.POPUP, 501));
	assert(interaction_target_center("overlay.row.1", &center));
	assert(center[0] == 160.0f && center[1] == 84.0f);
	assert(!interaction_target_find("overlay.row.3", null, null));
	interaction_unregister_target_prefix("overlay.row.");
	assert(!interaction_target_find("overlay.row.0", null, null));
}

fn void test_menu_item_geometry_states_and_draw_layout()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	Rect panel = { .x = 100.0f, .y = 50.0f, .width = 200.0f, .height = 120.0f };
	Rect row1  = menu_list_row_rect(panel, 1, 6.0f, 26.0f, 2.0f);
	assert(row1.x == 102.0f && row1.y == 82.0f);
	assert(row1.width == 196.0f && row1.height == 26.0f);
	assert(menu_list_row_at(panel, { 110.0f, 90.0f }, 6.0f, 26.0f, 4, 2.0f) == 1);
	assert(menu_list_row_at(panel, { 101.0f, 90.0f }, 6.0f, 26.0f, 4, 2.0f) == -1);
	assert(menu_list_row_at(panel, { 299.0f, 90.0f }, 6.0f, 26.0f, 4, 2.0f) == -1);
	assert(menu_list_row_at(panel, { 110.0f, 52.0f }, 6.0f, 26.0f, 4, 2.0f) == -1);
	assert(menu_list_row_at(panel, { 99.0f, 90.0f }, 6.0f, 26.0f, 4, 2.0f) == -1);
	assert(menu_list_row_at(panel, { 110.0f, 90.0f }, 6.0f, 26.0f, 0, 2.0f) == -1);

	assert(menu_item_state(true, false, false, true) == ControlState.SELECTED);
	assert(menu_item_state(false, false, false, false) == ControlState.DISABLED);
	assert(menu_item_state(true, false, false, false) == ControlState.DISABLED);
	assert(menu_item_state(false, true, false, true) == ControlState.HOVER);
	assert(menu_item_state(false, true, true, true) == ControlState.PRESSED);
	assert(menu_item_state(false, false, false, true, true) == ControlState.FOCUSED);
	assert(menu_item_state(true, true, false, true, true) == ControlState.HOVER);
	assert(menu_item_state(true, false, false, true, true) == ControlState.SELECTED);
	assert(menu_item_state(false, false, false, true) == ControlState.NORMAL);
	MenuItemStyle style = menu_item_style();
	assert(menu_item_fill(ControlState.SELECTED, style)[3] == 255);
	assert(menu_item_fill(ControlState.NORMAL, style)[3] == 0);
	RLColor selected_text = menu_item_text_color(ControlState.SELECTED, style);
	RLColor disabled_text = menu_item_text_color(ControlState.DISABLED, style);
	assert(test_support::color_same_rgba(selected_text, style.selected_text));
	assert(test_support::color_same_rgba(disabled_text, style.disabled_text));
	MenuItemStyle custom = style;
	custom.normal_fill = { 1, 2, 3, 255 };
	custom.selected_fill = { 9, 8, 7, 255 };
	assert(menu_item_fill(ControlState.NORMAL, custom)[0] == 1);
	assert(menu_item_fill(ControlState.FOCUSED, custom)[0] == 9);
}

fn void test_component_focus_survives_buried_scope_release()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	interaction_reset();
	WidgetId a               = interaction_widget_id((uint)InteractionLayer.PANEL, 801);
	WidgetId b               = interaction_widget_id((uint)InteractionLayer.PANEL, 802);
	WidgetId c               = interaction_widget_id((uint)InteractionLayer.PANEL, 803);
	Rect bounds              = { .x = 0.0f, .y = 0.0f, .width = 40.0f, .height = 20.0f };
	ComponentOptions options = component_options();
	options.focusable = true;
	interaction_begin_frame(interaction_input({ -100.0f, -100.0f }, 1.0));
	component_update(a, bounds, options);
	interaction_focus_set(a);
	InteractionScope outer = interaction_focus_capture_overlay();
	assert(interaction_focused() == 0);
	interaction_begin_frame(interaction_input({ -100.0f, -100.0f }, 2.0));
	component_update(b, bounds, options);
	assert(interaction_focus_next(false) == b);
	InteractionScope inner = interaction_focus_capture_overlay();
	assert(interaction_focused() == 0);
	interaction_begin_frame(interaction_input({ -100.0f, -100.0f }, 3.0));
	component_update(c, bounds, options);
	assert(interaction_focus_next(false) == c);
	interaction_focus_release(outer);
	assert(interaction_focused_on(c));
	interaction_focus_release(inner);
	assert(interaction_focused_on(a));
	interaction_begin_frame(interaction_input({ -100.0f, -100.0f }, 4.0));
	ComponentState state = component_update(a, bounds, options);
	assert(state.focused);
}