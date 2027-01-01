module yun::render;

import std::collections::list;
import std::math;
import std::math::geometry;
import std::math::vector;

struct RenderPrimitiveGeometry
{
	List{RenderPrimitiveVertex} vertices;
	RenderPrimitiveTopology topology;
}

fn void render_primitive_geometry_init(RenderPrimitiveGeometry* geometry, Allocator allocator)
{
	*geometry = { };
	geometry.vertices.init(allocator);
}

fn void render_primitive_geometry_destroy(RenderPrimitiveGeometry* geometry)
{
	if (geometry == null) return;
	geometry.vertices.free();
	*geometry = { };
}

fn void render_primitive_geometry_reset(RenderPrimitiveGeometry* geometry)
{
	if (geometry == null) return;
	geometry.vertices.clear();
	geometry.topology = RenderPrimitiveTopology.NONE;
}

fn void render_geometry_vertex(
	RenderPrimitiveGeometry* geometry,
	RenderTransformStack* transforms,
	float x,
	float y,
	float u,
	float v,
	RenderColor color
)
{
	Vec2 position = { x, y };
	if (transforms != null) position = render_transform_stack_point(transforms, position);
	geometry.vertices.push(
		{
			.position = position,
			.uv = { u, v },
			.color = color,
		}
	);
}

fn void render_geometry_triangle(
	RenderPrimitiveGeometry* geometry,
	RenderTransformStack* transforms,
	Vec2 a,
	Vec2 b,
	Vec2 c,
	RenderColor color
)
{
	render_geometry_vertex(geometry, transforms, a[0], a[1], 0.0f, 0.0f, color);
	render_geometry_vertex(geometry, transforms, b[0], b[1], 0.0f, 0.0f, color);
	render_geometry_vertex(geometry, transforms, c[0], c[1], 0.0f, 0.0f, color);
}

fn void render_geometry_triangle_uv(
	RenderPrimitiveGeometry* geometry,
	RenderTransformStack* transforms,
	Vec2 a,
	Vec2 b,
	Vec2 c,
	Vec2 ua,
	Vec2 ub,
	Vec2 uc,
	RenderColor color
)
{
	render_geometry_vertex(geometry, transforms, a[0], a[1], ua[0], ua[1], color);
	render_geometry_vertex(geometry, transforms, b[0], b[1], ub[0], ub[1], color);
	render_geometry_vertex(geometry, transforms, c[0], c[1], uc[0], uc[1], color);
}

fn void render_geometry_triangle_colored(
	RenderPrimitiveGeometry* geometry,
	RenderTransformStack* transforms,
	Vec2 a,
	Vec2 b,
	Vec2 c,
	RenderColor ca,
	RenderColor cb,
	RenderColor cc
)
{
	render_geometry_vertex(geometry, transforms, a[0], a[1], 0.0f, 0.0f, ca);
	render_geometry_vertex(geometry, transforms, b[0], b[1], 0.0f, 0.0f, cb);
	render_geometry_vertex(geometry, transforms, c[0], c[1], 0.0f, 0.0f, cc);
}

fn void render_geometry_quad(
	RenderPrimitiveGeometry* geometry,
	RenderTransformStack* transforms,
	Vec2 a,
	Vec2 b,
	Vec2 c,
	Vec2 d,
	RenderColor color
)
{
	render_geometry_triangle(geometry, transforms, a, b, c, color);
	render_geometry_triangle(geometry, transforms, a, c, d, color);
}

fn void render_geometry_colored_quad(
	RenderPrimitiveGeometry* geometry,
	RenderTransformStack* transforms,
	Vec2 a,
	Vec2 b,
	Vec2 c,
	Vec2 d,
	RenderColor ca,
	RenderColor cb,
	RenderColor cc,
	RenderColor cd
)
{
	render_geometry_triangle_colored(geometry, transforms, a, b, c, ca, cb, cc);
	render_geometry_triangle_colored(geometry, transforms, a, c, d, ca, cc, cd);
}

fn void render_geometry_rect(
	RenderPrimitiveGeometry* geometry,
	RenderTransformStack* transforms,
	Rect rect,
	RenderColor color
)
{
	if (rect.width <= 0.0f || rect.height <= 0.0f) return;
	float right  = rect.x + rect.width;
	float bottom = rect.y + rect.height;
	Vec2 a       = { rect.x, rect.y };
	Vec2 b       = { rect.x, bottom };
	Vec2 c       = { right, bottom };
	Vec2 d       = { right, rect.y };
	render_geometry_quad(geometry, transforms, a, b, c, d, color);
}

fn void render_geometry_rect_lines(
	RenderPrimitiveGeometry* geometry,
	RenderTransformStack* transforms,
	Rect rect,
	float thickness,
	RenderColor color
)
{
	if (rect.width <= 0.0f || rect.height <= 0.0f || thickness <= 0.0f) return;
	float t = thickness;
	if (t > rect.width || t > rect.height)
	{
		if (rect.width >= rect.height)
		{
			t = rect.height * 0.5f;
		}
		else
		{
			t = rect.width * 0.5f;
		}
	}
	render_geometry_rect(geometry, transforms, { .x = rect.x, .y = rect.y, .width = rect.width, .height = t }, color);
	render_geometry_rect(
		geometry,
		transforms,
		{ .x = rect.x, .y = rect.y - t + rect.height, .width = rect.width, .height = t },
		color
	);
	render_geometry_rect(
		geometry,
		transforms,
		{ .x = rect.x, .y = rect.y + t, .width = t, .height = rect.height - t * 2.0f },
		color
	);
	render_geometry_rect(
		geometry,
		transforms,
		{
			.x = rect.x - t + rect.width,
			.y = rect.y + t,
			.width = t,
			.height = rect.height - t * 2.0f,
		},
		color
	);
}

fn void render_geometry_line(
	RenderPrimitiveGeometry* geometry,
	RenderTransformStack* transforms,
	Vec2 start,
	Vec2 end,
	float thickness,
	RenderColor color
)
{
	float dx     = end[0] - start[0];
	float dy     = end[1] - start[1];
	float length = math::sqrt(dx * dx + dy * dy);
	if (length <= 0.0f || thickness <= 0.0f) return;
	float scale = thickness / (2.0f * length);
	Vec2 radius = { -scale * dy, scale * dx };
	Vec2 strip0 = { start[0] - radius[0], start[1] - radius[1] };
	Vec2 strip1 = { start[0] + radius[0], start[1] + radius[1] };
	Vec2 strip2 = { end[0] - radius[0], end[1] - radius[1] };
	Vec2 strip3 = { end[0] + radius[0], end[1] + radius[1] };
	render_geometry_triangle(geometry, transforms, strip2, strip0, strip1, color);
	render_geometry_triangle(geometry, transforms, strip3, strip2, strip1, color);
}

fn void render_geometry_line_pair(
	RenderPrimitiveGeometry* geometry,
	RenderTransformStack* transforms,
	Vec2 start,
	Vec2 end,
	RenderColor color
)
{
	render_geometry_vertex(geometry, transforms, start[0], start[1], 0.0f, 0.0f, color);
	render_geometry_vertex(geometry, transforms, end[0], end[1], 0.0f, 0.0f, color);
}

fn RenderPrimitiveTopology render_primitive_tessellate(
	RenderPrimitiveGeometry* geometry,
	List{RenderQuad}* quads,
	RenderDrawCommand command,
	RenderTransformStack* transforms,
	int texture_width,
	int texture_height
)
{
	if (geometry == null) return RenderPrimitiveTopology.NONE;
	render_primitive_geometry_reset(geometry);
	RenderColor color = render_color_with_opacity(command.color, command.opacity);
	switch (command.kind)
	{
		case RenderDrawCommandKind.RECT:
			geometry.topology = RenderPrimitiveTopology.TRIANGLES;
			render_geometry_rect(geometry, transforms, command.rect, color);
		case RenderDrawCommandKind.ROUNDED_RECT:
			geometry.topology = RenderPrimitiveTopology.TRIANGLES;
			render_geometry_rounded_rect(geometry, transforms, command.rect, command.radius, command.segments, color);
		case RenderDrawCommandKind.RECT_LINES:
			geometry.topology = RenderPrimitiveTopology.TRIANGLES;
			render_geometry_rounded_rect_lines(
				geometry,
				transforms,
				command.rect,
				command.radius,
				command.thickness,
				command.segments,
				color
			);
		case RenderDrawCommandKind.LINE:
			geometry.topology = RenderPrimitiveTopology.TRIANGLES;
			render_geometry_line(geometry, transforms, command.a, command.b, command.thickness, color);
		case RenderDrawCommandKind.HAIRLINE:
			geometry.topology = RenderPrimitiveTopology.LINES;
			render_geometry_line_pair(geometry, transforms, command.a, command.b, color);
		case RenderDrawCommandKind.CIRCLE:
			geometry.topology = RenderPrimitiveTopology.TRIANGLES;
			render_geometry_circle(geometry, transforms, command.a, command.radius, color);
		case RenderDrawCommandKind.CIRCLE_SECTOR:
			geometry.topology = RenderPrimitiveTopology.TRIANGLES;
			render_geometry_circle_sector(
				geometry,
				transforms,
				command.a,
				command.radius,
				command.start_angle,
				command.end_angle,
				command.segments,
				color
			);
		case RenderDrawCommandKind.CIRCLE_LINES:
			geometry.topology = RenderPrimitiveTopology.LINES;
			render_geometry_circle_lines(geometry, transforms, command.a, command.radius, color);
		case RenderDrawCommandKind.RING:
			geometry.topology = RenderPrimitiveTopology.TRIANGLES;
			render_geometry_ring(
				geometry,
				transforms,
				command.a,
				command.inner_radius,
				command.radius,
				command.start_angle,
				command.end_angle,
				command.segments,
				color
			);
		case RenderDrawCommandKind.RING_LINES:
			geometry.topology = RenderPrimitiveTopology.LINES;
			render_geometry_ring_lines(
				geometry,
				transforms,
				command.a,
				command.inner_radius,
				command.radius,
				command.start_angle,
				command.end_angle,
				command.segments,
				color
			);
		case RenderDrawCommandKind.TRIANGLE:
			geometry.topology = RenderPrimitiveTopology.TRIANGLES;
			Vec2 ta = transforms != null ? render_transform_stack_point(transforms, command.a) : command.a;
			Vec2 tb = transforms != null ? render_transform_stack_point(transforms, command.b) : command.b;
			Vec2 tc = transforms != null ? render_transform_stack_point(transforms, command.c) : command.c;
			float area = (tb[0] - ta[0]) * (tc[1] - ta[1]) - (tb[1] - ta[1]) * (tc[0] - ta[0]);
			if (area <= 0.0f)
			{
				render_geometry_triangle(geometry, null, ta, tb, tc, color);
			}
		case RenderDrawCommandKind.QUADS:
			geometry.topology = RenderPrimitiveTopology.TRIANGLES;
			render_geometry_quads(geometry, quads, transforms, command);
		case RenderDrawCommandKind.TEXTURE:
			geometry.topology = RenderPrimitiveTopology.TRIANGLES;
			render_geometry_texture(geometry, transforms, command, texture_width, texture_height);
		default:
			geometry.topology = RenderPrimitiveTopology.NONE;
	}
	return geometry.topology;
}

fn void render_geometry_quads(
	RenderPrimitiveGeometry* geometry,
	List{RenderQuad}* quads,
	RenderTransformStack* transforms,
	RenderDrawCommand command
)
{
	if (quads == null || command.quad_start < 0 || command.quad_count < 0 || command.quad_start > (int)quads.len()
		|| command.quad_count > (int)quads.len() - command.quad_start) return;
	for (int q = 0; q < command.quad_count; q++)
	{
		RenderQuad quad = quads.get((sz)(command.quad_start + q));
		RenderColor c0  = render_color_with_opacity(quad.colors[0], command.opacity);
		RenderColor c1  = render_color_with_opacity(quad.colors[1], command.opacity);
		RenderColor c2  = render_color_with_opacity(quad.colors[2], command.opacity);
		RenderColor c3  = render_color_with_opacity(quad.colors[3], command.opacity);
		render_geometry_colored_quad(
			geometry,
			transforms,
			quad.positions[0],
			quad.positions[1],
			quad.positions[2],
			quad.positions[3],
			c0,
			c1,
			c2,
			c3
		);
	}
}

fn void render_geometry_texture(
	RenderPrimitiveGeometry* geometry,
	RenderTransformStack* transforms,
	RenderDrawCommand command,
	int texture_width,
	int texture_height
)
{
	Rect source = command.source;
	Rect dest   = command.rect;
	Vec2 origin = command.origin;
	bool full   = source.x == 0.0f && source.y == 0.0f && source.width == 0.0f && source.height == 0.0f;
	if (full)
	{
		source = { 0.0f, 0.0f, (float)texture_width, (float)texture_height };
	}
	if (texture_width <= 0 || texture_height <= 0) return;
	bool flip_x = false;
	if (source.width < 0.0f)
	{
		flip_x = true;
		source.width = -source.width;
	}
	if (source.height < 0.0f) source.y -= source.height;
	if (dest.width < 0.0f) dest.width = -dest.width;
	if (dest.height < 0.0f) dest.height = -dest.height;
	if (dest.width <= 0.0f || dest.height <= 0.0f) return;
	Vec2 top_left;
	Vec2 bottom_left;
	Vec2 bottom_right;
	Vec2 top_right;
	if (command.rotation == 0.0f)
	{
		float x = dest.x - origin[0];
		float y = dest.y - origin[1];
		top_left = { x, y };
		bottom_left = { x, y + dest.height };
		bottom_right = { x + dest.width, y + dest.height };
		top_right = { x + dest.width, y };
	}
	else
	{
		float sin_rot =  math::sin(command.rotation);
		float cos_rot =  math::cos(command.rotation);
		float dx      = -origin[0];
		float dy      = -origin[1];
		Vec2[4] offsets = {
			{ dx, dy },
			{ dx, dy + dest.height },
			{ dx + dest.width, dy + dest.height },
			{ dx + dest.width, dy },
		};
		Vec2[4] rotated;
		for (int i = 0; i < 4; i++)
		{
			rotated[i] = {
				dest.x + offsets[i][0] * cos_rot - offsets[i][1] * sin_rot,
				dest.y + offsets[i][0] * sin_rot + offsets[i][1] * cos_rot,
			};
		}
		top_left = rotated[0];
		bottom_left = rotated[1];
		bottom_right = rotated[2];
		top_right = rotated[3];
	}
	float u0          = source.x / (float)texture_width;
	float u1          = (source.x + source.width) / (float)texture_width;
	float v0          = source.y / (float)texture_height;
	float v1          = (source.y + source.height) / (float)texture_height;
	float u_left      = flip_x ? u1 : u0;
	float u_right     = flip_x ? u0 : u1;
	RenderColor color = render_color_with_opacity(command.color, command.opacity);
	render_geometry_triangle_uv(
		geometry,
		transforms,
		top_left,
		bottom_left,
		bottom_right,
		{ u_left, v0 },
		{ u_left, v1 },
		{ u_right, v1 },
		color
	);
	render_geometry_triangle_uv(
		geometry,
		transforms,
		top_left,
		bottom_right,
		top_right,
		{ u_left, v0 },
		{ u_right, v1 },
		{ u_right, v0 },
		color
	);
}