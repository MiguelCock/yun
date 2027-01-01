module yun::ui;

import raylib6::rl;
import std::math;
import std::math::geometry;
import std::math::vector;

fn bool interaction_pointer_valid()
{
	return g_interaction.input.pointer_valid;
}

fn Vec2 interaction_pointer()
{
	return g_interaction.input.pointer;
}

fn Vec2 interaction_pointer_delta()
{
	return g_interaction.input.delta;
}

fn float interaction_wheel_x()
{
	return g_interaction.input.wheel_x;
}

fn float interaction_wheel_y()
{
	return g_interaction.input.wheel_y;
}

fn float interaction_wheel_move()
{
	float wx = g_interaction.input.wheel_x;
	float wy = g_interaction.input.wheel_y;
	if (math::abs(wx) > math::abs(wy)) return wx;
	return wy;
}

fn bool interaction_pointer_down(rl::RLMouseButton button)
{
	int index = interaction_button_index(button);
	return index >= 0 && g_interaction.input.down[index];
}

fn bool interaction_pointer_pressed(rl::RLMouseButton button)
{
	int index = interaction_button_index(button);
	return index >= 0 && g_interaction.input.pressed[index];
}

fn bool interaction_pointer_released(rl::RLMouseButton button)
{
	int index = interaction_button_index(button);
	return index >= 0 && g_interaction.input.released[index];
}

fn bool interaction_pointer_consumed()
{
	return g_interaction.pointer_consumed && interaction_layer_order() <= g_interaction.consumed_order;
}

fn void interaction_consume_pointer()
{
	g_interaction.pointer_consumed = true;
	g_interaction.consumed_order = interaction_layer_order();
	g_interaction.frame_pointer_consumed = true;
}

fn void interaction_push_layer(WidgetId id, int order)
{
	if (g_interaction.layer_count >= INTERACTION_MAX_LAYERS) return;
	g_interaction.layers[g_interaction.layer_count] = {
		.id = id,
		.order = order,
	};
	g_interaction.layer_count++;
	if (g_interaction.layer_count > g_interaction.frame_layer_depth)
	{
		g_interaction.frame_layer_depth = g_interaction.layer_count;
		g_interaction.frame_layer_id = id;
	}
}

fn void interaction_pop_layer()
{
	if (g_interaction.layer_count > 0) g_interaction.layer_count--;
}

fn WidgetId interaction_layer()
{
	if (g_interaction.layer_count <= 0) return 0;
	return g_interaction.layers[g_interaction.layer_count - 1].id;
}

fn void interaction_push_clip(Rect rect)
{
	if (g_interaction.clip_count >= INTERACTION_MAX_CLIPS) return;
	Rect clip = rect;
	if (g_interaction.clip_count > 0)
	{
		clip = interaction_rect_intersect(g_interaction.clips[g_interaction.clip_count - 1], clip);
	}
	g_interaction.clips[g_interaction.clip_count] = clip;
	g_interaction.clip_count++;
	if (g_interaction.clip_count > g_interaction.frame_clip_depth)
	{
		g_interaction.frame_clip_depth = g_interaction.clip_count;
		g_interaction.frame_clip = clip;
	}
}

fn void interaction_pop_clip()
{
	if (g_interaction.clip_count > 0) g_interaction.clip_count--;
}

fn Rect interaction_clip()
{
	if (g_interaction.clip_count <= 0) return { .x = 0.0f, .y = 0.0f, .width = 1.0e9f, .height = 1.0e9f };
	return g_interaction.clips[g_interaction.clip_count - 1];
}

fn bool interaction_point_in_clip(Vec2 point)
{
	if (g_interaction.clip_count <= 0) return true;
	Rect clip = g_interaction.clips[g_interaction.clip_count - 1];
	if (clip.width <= 0.0f || clip.height <= 0.0f) return false;
	return clip.contains_point_inclusive(point);
}

fn bool interaction_pointer_over(Rect rect)
{
	if (!g_interaction.input.pointer_valid) return false;
	Vec2 point = g_interaction.input.pointer;
	return interaction_point_in_clip(point) && rect.contains_point_inclusive(point);
}

fn bool interaction_pointer_in(Rect rect)
{
	return interaction_pointer_over(rect) && !interaction_pointer_consumed();
}

fn bool interaction_hover(WidgetId id, Rect bounds)
{
	if (id == 0) return false;
	if (g_interaction.captured != 0 && g_interaction.captured != id) return false;
	if (!interaction_pointer_in(bounds)) return false;
	int order = interaction_layer_order();
	if (g_interaction.hovered == 0)
	{
		g_interaction.hovered = id;
		g_interaction.hovered_order = order;
		return true;
	}
	if (g_interaction.hovered == id)
	{
		if (order > g_interaction.hovered_order) g_interaction.hovered_order = order;
		return true;
	}
	if (order <= g_interaction.hovered_order) return false;
	g_interaction.hovered = id;
	g_interaction.hovered_order = order;
	return true;
}

fn bool interaction_is_hovered(WidgetId id)
{
	return id != 0 && g_interaction.hovered == id;
}

fn WidgetId interaction_hovered()
{
	return g_interaction.hovered;
}

fn bool interaction_hover_cursor(WidgetId id, Rect bounds, RLMouseCursor cursor, int priority = 5)
{
	if (!interaction_hover(id, bounds)) return false;
	request_cursor(cursor, priority);
	return true;
}

fn bool interaction_hover_tooltip(WidgetId id, Rect bounds, String text, String shortcut = "")
{
	if (!interaction_hover(id, bounds)) return false;
	tooltip_shortcut(text, shortcut);
	return true;
}

fn bool interaction_press(WidgetId id, Rect bounds, rl::RLMouseButton button = rl::RLMouseButton.LEFT)
{
	if (id == 0) return false;
	int index = interaction_button_index(button);
	if (index < 0 || !g_interaction.input.pressed[index]) return false;
	if (g_interaction.captured != 0 && g_interaction.captured != id) return false;
	if (!interaction_pointer_in(bounds)) return false;
	if (button == rl::RLMouseButton.LEFT)
	{
		g_interaction.press_origin = id;
		g_interaction.press_button = index;
	}
	int order = interaction_layer_order();
	if (g_interaction.hovered == 0 || g_interaction.hovered == id || order >= g_interaction.hovered_order)
	{
		g_interaction.hovered = id;
		g_interaction.hovered_order = order;
	}
	return true;
}

fn WidgetId interaction_press_origin()
{
	return g_interaction.press_origin;
}

fn bool interaction_is_pressed(WidgetId id)
{
	if (id == 0 || g_interaction.press_origin != id) return false;
	int index = g_interaction.press_button;
	return index >= 0 && index < INTERACTION_BUTTON_COUNT && g_interaction.input.down[index];
}

fn WidgetId interaction_click_target()
{
	return g_interaction.click_target;
}

fn bool interaction_click(WidgetId id, Rect bounds)
{
	if (id == 0 || g_interaction.click_target != id) return false;
	if (g_interaction.captured != 0 && g_interaction.captured != id) return false;
	if (!interaction_pointer_in(bounds)) return false;
	g_interaction.click_target = 0;
	return true;
}

fn int interaction_click_count(WidgetId id, Vec2 point, double now)
{
	bool repeated = g_interaction.last_click_widget == id && now - g_interaction.last_click_time >= 0.0
		&& now - g_interaction.last_click_time <= INTERACTION_DOUBLE_CLICK_SECONDS;
	if (repeated && point.distance_sq(
		g_interaction.last_click_pos
	) <= INTERACTION_DOUBLE_CLICK_DIST * INTERACTION_DOUBLE_CLICK_DIST)
	{
		if (g_interaction.last_click_count < 3) g_interaction.last_click_count++;
	}
	else
	{
		g_interaction.last_click_count = 1;
	}
	g_interaction.last_click_widget = id;
	g_interaction.last_click_time = now;
	g_interaction.last_click_pos = point;
	return g_interaction.last_click_count;
}

fn void interaction_capture_pointer(WidgetId id, rl::RLMouseButton button = rl::RLMouseButton.LEFT)
{
	int index = interaction_button_index(button);
	if (id == 0 || index < 0) return;
	g_interaction.captured = id;
	g_interaction.capture_button = index;
}

fn void interaction_release_pointer_capture()
{
	g_interaction.captured = 0;
	g_interaction.capture_button = 0;
}

fn WidgetId interaction_pointer_capture()
{
	return g_interaction.captured;
}

fn bool interaction_pointer_captured_by(WidgetId id)
{
	return id != 0 && g_interaction.captured == id;
}

fn bool interaction_drag_active(WidgetId id)
{
	if (!interaction_pointer_captured_by(id)) return false;
	int index = g_interaction.capture_button;
	return index >= 0 && index < INTERACTION_BUTTON_COUNT && g_interaction.input.down[index];
}

fn Vec2 interaction_world_to_screen(Vec2 world, RLCamera2D camera)
{
	float zoom    = camera.zoom != 0.0f ? camera.zoom : 1.0f;
	Vec2 relative = (world - camera.target).rotate(math::deg_to_rad(camera.rotation));
	return relative * zoom + camera.offset;
}

fn Vec2 interaction_screen_to_world(Vec2 screen, RLCamera2D camera)
{
	float zoom    = camera.zoom != 0.0f ? camera.zoom : 1.0f;
	Vec2 relative = ((screen - camera.offset) / zoom).rotate(-math::deg_to_rad(camera.rotation));
	return relative + camera.target;
}

fn Rect interaction_world_rect_to_screen(Rect world, RLCamera2D camera)
{
	Vec2 p0  = interaction_world_to_screen({ world.x, world.y }, camera);
	Vec2 p1  = interaction_world_to_screen({ world.x + world.width, world.y }, camera);
	Vec2 p2  = interaction_world_to_screen({ world.x + world.width, world.y + world.height }, camera);
	Vec2 p3  = interaction_world_to_screen({ world.x, world.y + world.height }, camera);
	Vec2 min = math::min(math::min(p0, p1), math::min(p2, p3));
	Vec2 max = math::max(math::max(p0, p1), math::max(p2, p3));
	return { .x = min[0], .y = min[1], .width = max[0] - min[0], .height = max[1] - min[1] };
}

fn Vec2 interaction_world_pointer(RLCamera2D camera)
{
	if (!g_interaction.input.pointer_valid) return { 0.0f, 0.0f };
	return interaction_screen_to_world(g_interaction.input.pointer, camera);
}

fn bool interaction_pointer_in_world(RLCamera2D camera, Rect world_rect)
{
	if (!g_interaction.input.pointer_valid) return false;
	Vec2 point = g_interaction.input.pointer;
	if (!interaction_point_in_clip(point) || interaction_pointer_consumed()) return false;
	return world_rect.contains_point_inclusive(interaction_screen_to_world(point, camera));
}

fn void interaction_push_world_clip(RLCamera2D camera, Rect world_rect)
{
	interaction_push_clip(interaction_world_rect_to_screen(world_rect, camera));
}