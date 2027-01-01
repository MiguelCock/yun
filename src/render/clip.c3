module yun::render;

import std::math;
import std::math::geometry;
import std::math::vector;

struct RenderClipScissor
{
	int x;
	int y;
	int width;
	int height;
}

struct RenderClipStack
{
	Rect[RENDER_MAX_CLIPS] rects;
	int count;
}

fn Rect render_clip_unbounded()
{
	return { .x = 0.0f, .y = 0.0f, .width = 1.0e9f, .height = 1.0e9f };
}

fn Rect render_clip_empty()
{
	return { .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 0.0f };
}

fn bool render_clip_rect_is_empty(Rect rect)
{
	if (!math::is_finite(
		rect.x
	) || !math::is_finite(rect.y) || !math::is_finite(rect.width) || !math::is_finite(rect.height))
	{
		return true;
	}
	return rect.width <= 0.0f || rect.height <= 0.0f;
}

fn Rect render_clip_sanitize(Rect rect)
{
	if (render_clip_rect_is_empty(rect)) return render_clip_empty();
	return rect;
}

fn Rect render_clip_intersection(Rect a, Rect b)
{
	if (render_clip_rect_is_empty(a) || render_clip_rect_is_empty(b)) return render_clip_empty();
	Rect? overlap = a.intersection(b);
	if (try result = overlap) return result;
	return render_clip_empty();
}

fn bool render_clip_rects_equal(Rect a, Rect b)
{
	return a.x == b.x && a.y == b.y && a.width == b.width && a.height == b.height;
}

fn void render_clip_stack_reset(RenderClipStack* stack)
{
	if (stack == null) return;
	*stack = { };
}

fn bool render_clip_stack_push(RenderClipStack* stack, Rect rect)
{
	if (stack == null || stack.count >= RENDER_MAX_CLIPS) return false;
	Rect effective = rect;
	if (stack.count > 0)
	{
		effective = render_clip_intersection(stack.rects[stack.count - 1], rect);
	}
	else
	{
		effective = render_clip_sanitize(rect);
	}
	stack.rects[stack.count] = effective;
	stack.count++;
	return true;
}

fn bool render_clip_stack_pop(RenderClipStack* stack)
{
	if (stack == null || stack.count <= 0) return false;
	stack.count--;
	return true;
}

fn int render_clip_stack_depth(RenderClipStack* stack)
{
	if (stack == null) return 0;
	return stack.count;
}

fn Rect render_clip_stack_current(RenderClipStack* stack)
{
	if (stack == null || stack.count <= 0) return render_clip_unbounded();
	return stack.rects[stack.count - 1];
}

fn bool render_clip_stack_empty(RenderClipStack* stack)
{
	if (stack == null || stack.count <= 0) return false;
	return render_clip_rect_is_empty(stack.rects[stack.count - 1]);
}

fn bool render_clip_contains_point(Rect clip, Vec2 point)
{
	if (render_clip_rect_is_empty(clip)) return false;
	if (!math::is_finite(point[0]) || !math::is_finite(point[1])) return false;
	return clip.contains_point_inclusive(point);
}

fn Vec2 render_transform_scale(RenderTransform transform)
{
	float sx = transform.scale[0] == 0.0f ? 1.0f : transform.scale[0];
	float sy = transform.scale[1] == 0.0f ? 1.0f : transform.scale[1];
	return { sx, sy };
}

fn RenderTransform render_transform_identity()
{
	return {
		.translation = { 0.0f, 0.0f },
		.scale = { 1.0f, 1.0f },
		.rotation_radians = 0.0f,
	};
}

fn Vec2 render_transform_point(RenderTransform transform, Vec2 point)
{
	Vec2 scale   = render_transform_scale(transform);
	Vec2 scaled  = { point[0] * scale[0], point[1] * scale[1] };
	Vec2 rotated = scaled.rotate(transform.rotation_radians);
	return {
		rotated[0] + transform.translation[0],
		rotated[1] + transform.translation[1],
	};
}

fn Rect render_transform_rect(Rect rect, RenderTransform transform)
{
	if (!math::is_finite(
		rect.x
	) || !math::is_finite(
		rect.y
	) || !math::is_finite(
		rect.width
	) || !math::is_finite(
		rect.height
	) || !math::is_finite(
		transform.translation[0]
	) || !math::is_finite(
		transform.translation[1]
	) || !math::is_finite(
		transform.scale[0]
	) || !math::is_finite(transform.scale[1]) || !math::is_finite(transform.rotation_radians))
	{
		return render_clip_empty();
	}
	Vec2 p0  = render_transform_point(transform, { rect.x, rect.y });
	Vec2 p1  = render_transform_point(transform, { rect.x + rect.width, rect.y });
	Vec2 p2  = render_transform_point(transform, { rect.x + rect.width, rect.y + rect.height });
	Vec2 p3  = render_transform_point(transform, { rect.x, rect.y + rect.height });
	Vec2 min = math::min(math::min(p0, p1), math::min(p2, p3));
	Vec2 max = math::max(math::max(p0, p1), math::max(p2, p3));
	return { .x = min[0], .y = min[1], .width = max[0] - min[0], .height = max[1] - min[1] };
}


fn bool render_transform_is_finite(RenderTransform transform)
{
	return math::is_finite(
		transform.translation[0]
	) && math::is_finite(
		transform.translation[1]
	) && math::is_finite(
		transform.scale[0]
	) && math::is_finite(transform.scale[1]) && math::is_finite(transform.rotation_radians);
}

fn RenderTransform render_camera_transform(RenderCamera2D camera)
{
	float zoom          = camera.zoom != 0.0f ? camera.zoom : 1.0f;
	float rad           = camera.rotation_radians;
	Vec2 scaled_target  = { camera.target[0] * zoom, camera.target[1] * zoom };
	Vec2 rotated_target = scaled_target.rotate(rad);
	return {
		.translation = { camera.offset[0] - rotated_target[0], camera.offset[1] - rotated_target[1] },
		.scale = { zoom, zoom },
		.rotation_radians = rad,
	};
}

fn Vec2 render_camera_world_to_screen(RenderCamera2D camera, Vec2 world)
{
	return render_transform_point(render_camera_transform(camera), world);
}

fn Vec2 render_camera_screen_to_world(RenderCamera2D camera, Vec2 screen)
{
	float zoom     = camera.zoom != 0.0f ? camera.zoom : 1.0f;
	Vec2 relative  = { (screen[0] - camera.offset[0]) / zoom, (screen[1] - camera.offset[1]) / zoom };
	Vec2 unrotated = relative.rotate(-camera.rotation_radians);
	return { unrotated[0] + camera.target[0], unrotated[1] + camera.target[1] };
}

fn Rect render_camera_world_rect_to_screen(RenderCamera2D camera, Rect world)
{
	return render_transform_rect(world, render_camera_transform(camera));
}

fn void render_transform_stack_reset(RenderTransformStack* stack)
{
	if (stack == null) return;
	*stack = { };
}

fn int render_transform_stack_depth(RenderTransformStack* stack)
{
	if (stack == null) return 0;
	return stack.count;
}

fn RenderTransform render_transform_stack_current(RenderTransformStack* stack)
{
	if (stack == null || stack.count <= 0) return render_transform_identity();
	return stack.stack[stack.count - 1];
}

fn bool render_transform_stack_push(RenderTransformStack* stack, RenderTransform transform)
{
	if (stack == null || stack.count >= RENDER_MAX_TRANSFORMS) return false;
	if (!render_transform_is_finite(transform)) return false;
	stack.stack[stack.count] = transform;
	stack.count++;
	return true;
}

fn bool render_transform_stack_pop(RenderTransformStack* stack)
{
	if (stack == null || stack.count <= 0) return false;
	stack.count--;
	return true;
}

fn Vec2 render_transform_stack_point(RenderTransformStack* stack, Vec2 point)
{
	Vec2 result = point;
	if (stack == null) return result;
	for (int i = stack.count - 1; i >= 0; i--)
	{
		result = render_transform_point(stack.stack[i], result);
	}
	return result;
}

fn void render_transform_diagnostics_fill(
	RenderTransformStack* stack,
	RenderTransformDiagnostics* counters,
	RenderTransformDiagnostics* out
)
{
	if (out == null) return;
	*out = counters != null ? *counters : (RenderTransformDiagnostics) { };
	out.depth = render_transform_stack_depth(stack);
	out.current = render_transform_stack_current(stack);
}

fn Rect render_clip_to_physical(Rect logical, float scale)
{
	if (!math::is_finite(scale) || scale <= 0.0f) return render_clip_empty();
	if (render_clip_rect_is_empty(logical)) return render_clip_empty();
	return {
		.x = logical.x * scale,
		.y = logical.y * scale,
		.width = logical.width * scale,
		.height = logical.height * scale,
	};
}

fn Rect render_clip_to_physical_xy(Rect logical, float scale_x, float scale_y)
{
	if (!math::is_finite(scale_x) || !math::is_finite(scale_y) || scale_x <= 0.0f || scale_y <= 0.0f)
	{
		return render_clip_empty();
	}
	if (render_clip_rect_is_empty(logical)) return render_clip_empty();
	return {
		.x = logical.x * scale_x,
		.y = logical.y * scale_y,
		.width = logical.width * scale_x,
		.height = logical.height * scale_y,
	};
}

fn bool render_clip_to_scissor(Rect clip, int target_width, int target_height, RenderClipScissor* out)
{
	if (out == null || target_width <= 0 || target_height <= 0) return false;
	if (render_clip_rect_is_empty(clip)) return false;
	float left   = math::max(clip.x, 0.0f);
	float top    = math::max(clip.y, 0.0f);
	float right  = math::min(clip.x + clip.width, (float)target_width);
	float bottom = math::min(clip.y + clip.height, (float)target_height);
	if (right <= left || bottom <= top) return false;
	int x0 = (int)math::floor(left);
	int y0 = (int)math::floor(top);
	int x1 = (int)math::ceil(right);
	int y1 = (int)math::ceil(bottom);
	if (x1 <= x0 || y1 <= y0) return false;
	*out = {
		.x = x0,
		.y = y0,
		.width = x1 - x0,
		.height = y1 - y0,
	};
	return true;
}

fn void render_clip_diagnostics_fill(
	RenderClipStack* stack,
	RenderClipDiagnostics* counters,
	RenderClipDiagnostics* out
)
{
	if (out == null) return;
	*out = counters != null ? *counters : (RenderClipDiagnostics) { };
	out.depth = render_clip_stack_depth(stack);
	out.current = render_clip_stack_current(stack);
	out.empty = render_clip_stack_empty(stack);
}