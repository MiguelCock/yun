module yun::render;

import std::math;
import std::math::geometry;
import std::math::vector;

fn RenderColor render_color_with_opacity(RenderColor color, float opacity)
{
	if (!math::is_finite(opacity)) opacity = 0.0f;
	if (opacity < 0.0f) opacity = 0.0f;
	if (opacity > 1.0f) opacity = 1.0f;
	RenderColor result = color;
	int alpha          = (int)color[3] & 0xFF;
	int scaled         = (int)((float)alpha * opacity + 0.5f);
	if (scaled < 0) scaled = 0;
	if (scaled > 255) scaled = 255;
	result[3] = (char)scaled;
	return result;
}

fn int render_primitive_segments(int segments)
{
	if (segments <= 0) return 0;
	if (segments > RENDER_MAX_CURVE_SEGMENTS) return RENDER_MAX_CURVE_SEGMENTS;
	return segments;
}

fn void render_draw_list_set_opacity(RenderDrawList* list, float opacity)
{
	if (list == null || !list.initialized) return;
	if (!math::is_finite(opacity)) opacity = 0.0f;
	list.opacity = math::clamp(opacity, 0.0f, 1.0f);
}

fn float render_draw_list_opacity(RenderDrawList* list)
{
	if (list == null || !list.initialized) return 0.0f;
	return list.opacity;
}

fn bool render_draw_list_push_transform(RenderDrawList* list, RenderTransform transform)
{
	if (list == null || !list.initialized || !list.recording) return false;
	if (!render_transform_is_finite(transform))
	{
		list.transform_diagnostics.invalid++;
		return false;
	}
	if (render_transform_stack_depth(&list.transform_stack) >= RENDER_MAX_TRANSFORMS)
	{
		list.transform_diagnostics.overflows++;
		return false;
	}
	if (!render_transform_stack_push(&list.transform_stack, transform)) return false;
	list.transform_diagnostics.pushes++;
	render_draw_list_append(list, { .kind = RenderDrawCommandKind.TRANSFORM_PUSH, .transform = transform });
	return true;
}

fn bool render_draw_list_pop_transform(RenderDrawList* list)
{
	if (list == null || !list.initialized || !list.recording) return false;
	if (!render_transform_stack_pop(&list.transform_stack)) return false;
	list.transform_diagnostics.pops++;
	render_draw_list_append(list, { .kind = RenderDrawCommandKind.TRANSFORM_POP });
	return true;
}

fn bool render_draw_list_push_camera(RenderDrawList* list, RenderCamera2D camera)
{
	return render_draw_list_push_transform(list, render_camera_transform(camera));
}

fn void render_draw_list_transform_diagnostics(RenderDrawList* list, RenderTransformDiagnostics* out)
{
	if (out == null) return;
	if (list == null)
	{
		*out = { };
		return;
	}
	render_transform_diagnostics_fill(&list.transform_stack, &list.transform_diagnostics, out);
}

fn void render_draw_list_rounded_rect_ex(RenderDrawList* list, Rect rect, float radius, int segments, RenderColor color)
{
	float r = radius > 0.0f ? radius : 0.0f;
	render_draw_list_append(
		list,
		{
			.kind = RenderDrawCommandKind.ROUNDED_RECT,
			.rect = rect,
			.color = color,
			.radius = r,
			.segments = render_primitive_segments(segments),
		}
	);
}

fn void render_draw_list_rounded_rect_lines(
	RenderDrawList* list,
	Rect rect,
	float radius,
	float thickness,
	RenderColor color
)
{
	render_draw_list_rounded_rect_lines_ex(list, rect, radius, thickness, RENDER_DEFAULT_ROUNDED_SEGMENTS, color);
}

fn void render_draw_list_rounded_rect_lines_ex(
	RenderDrawList* list,
	Rect rect,
	float radius,
	float thickness,
	int segments,
	RenderColor color
)
{
	float r = radius > 0.0f ? radius : 0.0f;
	float t = thickness > 0.0f ? thickness : 0.0f;
	render_draw_list_append(
		list,
		{
			.kind = RenderDrawCommandKind.RECT_LINES,
			.rect = rect,
			.color = color,
			.radius = r,
			.thickness = t,
			.segments = render_primitive_segments(segments),
		}
	);
}

fn void render_draw_list_hairline(RenderDrawList* list, Vec2 start, Vec2 end, RenderColor color)
{
	render_draw_list_append(list, { .kind = RenderDrawCommandKind.HAIRLINE, .a = start, .b = end, .color = color });
}

fn void render_draw_list_circle(RenderDrawList* list, Vec2 center, float radius, RenderColor color)
{
	render_draw_list_append(
		list,
		{
			.kind = RenderDrawCommandKind.CIRCLE,
			.a = center,
			.color = color,
			.radius = radius,
			.segments = RENDER_CIRCLE_SEGMENTS,
		}
	);
}

fn void render_draw_list_circle_sector(
	RenderDrawList* list,
	Vec2 center,
	float radius,
	float start_angle,
	float end_angle,
	int segments,
	RenderColor color
)
{
	render_draw_list_append(
		list,
		{
			.kind = RenderDrawCommandKind.CIRCLE_SECTOR,
			.a = center,
			.color = color,
			.radius = radius,
			.start_angle = start_angle,
			.end_angle = end_angle,
			.segments = render_primitive_segments(segments),
		}
	);
}

fn void render_draw_list_circle_lines(RenderDrawList* list, Vec2 center, float radius, RenderColor color)
{
	render_draw_list_append(
		list,
		{
			.kind = RenderDrawCommandKind.CIRCLE_LINES,
			.a = center,
			.color = color,
			.radius = radius,
			.segments = RENDER_CIRCLE_LINE_SEGMENTS,
		}
	);
}

fn void render_draw_list_ring(
	RenderDrawList* list,
	Vec2 center,
	float inner_radius,
	float outer_radius,
	float start_angle,
	float end_angle,
	int segments,
	RenderColor color
)
{
	render_draw_list_append(
		list,
		{
			.kind = RenderDrawCommandKind.RING,
			.a = center,
			.color = color,
			.radius = outer_radius,
			.inner_radius = inner_radius,
			.start_angle = start_angle,
			.end_angle = end_angle,
			.segments = render_primitive_segments(segments),
		}
	);
}

fn void render_draw_list_ring_lines(
	RenderDrawList* list,
	Vec2 center,
	float inner_radius,
	float outer_radius,
	float start_angle,
	float end_angle,
	int segments,
	RenderColor color
)
{
	render_draw_list_append(
		list,
		{
			.kind = RenderDrawCommandKind.RING_LINES,
			.a = center,
			.color = color,
			.radius = outer_radius,
			.inner_radius = inner_radius,
			.start_angle = start_angle,
			.end_angle = end_angle,
			.segments = render_primitive_segments(segments),
		}
	);
}

fn void render_draw_list_triangle(RenderDrawList* list, Vec2 a, Vec2 b, Vec2 c, RenderColor color)
{
	render_draw_list_append(list, { .kind = RenderDrawCommandKind.TRIANGLE, .a = a, .b = b, .c = c, .color = color });
}

fn void render_draw_list_quads(RenderDrawList* list, RenderQuad[] quads)
{
	if (list == null || !list.initialized || !list.recording || quads.len == 0) return;
	int start = (int)list.quads.len();
	for (usz i = 0; i < quads.len; i++) list.quads.push(quads[i]);
	render_draw_list_append(
		list,
		{
			.kind = RenderDrawCommandKind.QUADS,
			.quad_start = start,
			.quad_count = (int)quads.len,
		}
	);
}

fn void render_draw_list_quad(RenderDrawList* list, Vec2[4] corners, RenderColor color)
{
	RenderQuad quad;
	quad.positions = corners;
	for (int i = 0; i < 4; i++) quad.colors[i] = color;
	RenderQuad[1] quads = { quad };
	render_draw_list_quads(list, quads[..]);
}

fn void render_draw_list_quad_ex(RenderDrawList* list, Vec2[4] corners, RenderColor[4] colors)
{
	RenderQuad quad;
	quad.positions = corners;
	quad.colors = colors;
	RenderQuad[1] quads = { quad };
	render_draw_list_quads(list, quads[..]);
}

fn void render_draw_list_rect_gradient(
	RenderDrawList* list,
	Rect rect,
	RenderColor top_left,
	RenderColor bottom_left,
	RenderColor bottom_right,
	RenderColor top_right
)
{
	Vec2[4] corners = {
		{ rect.x, rect.y },
		{ rect.x, rect.y + rect.height },
		{ rect.x + rect.width, rect.y + rect.height },
		{ rect.x + rect.width, rect.y },
	};
	RenderColor[4] colors = { top_left, bottom_left, bottom_right, top_right };
	render_draw_list_quad_ex(list, corners, colors);
}

fn void render_draw_list_texture_pro(
	RenderDrawList* list,
	RenderTexture texture,
	Rect source,
	Rect dest,
	Vec2 origin,
	float rotation_radians,
	RenderColor tint
)
{
	render_draw_list_append(
		list,
		{
			.kind = RenderDrawCommandKind.TEXTURE,
			.rect = dest,
			.source = source,
			.texture = texture,
			.origin = origin,
			.rotation = rotation_radians,
			.color = tint,
		}
	);
}