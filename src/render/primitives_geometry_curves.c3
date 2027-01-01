module yun::render;

import std::math;
import std::math::geometry;
import std::math::vector;

const float RENDER_CIRCLE_SMOOTH_ERROR = 0.5f;
const float RENDER_RAD_90              = 1.57079632679489661923f;
const float RENDER_PI                  = 3.14159265358979323846f;
const float RENDER_TWO_PI              = 6.28318530717958647692f;

fn Vec2 render_curve_point(Vec2 center, float radius, float angle)
{
	return {
		center[0] + math::cos(angle) * radius,
		center[1] + math::sin(angle) * radius,
	};
}

fn int render_curve_resolve_segments(float radius, float start, float end, int segments)
{
	float angle      = end - start;
	int min_segments = (int)math::ceil(angle / RENDER_RAD_90);
	if (min_segments < 1) min_segments = 1;
	if (segments < min_segments)
	{
		float ratio = 1.0f - RENDER_CIRCLE_SMOOTH_ERROR / radius;
		float arg   = 2.0f * math::pow(ratio, 2.0f) - 1.0f;
		if (arg < -1.0f) arg = -1.0f;
		if (arg > 1.0f) arg = 1.0f;
		float th = math::acos(arg);
		if (th > 0.000001f)
		{
			float full = (float)math::ceil(RENDER_TWO_PI / th);
			segments = (int)(angle * full / (RENDER_TWO_PI));
		}
		if (segments < min_segments) segments = min_segments;
	}
	if (segments > RENDER_MAX_CURVE_SEGMENTS) segments = RENDER_MAX_CURVE_SEGMENTS;
	if (segments < 1) segments = 1;
	return segments;
}

fn int render_rounded_segments(float radius, int segments, bool outline)
{
	if (segments >= 4) return segments;
	float ratio = 1.0f - RENDER_CIRCLE_SMOOTH_ERROR / radius;
	float arg   = 2.0f * math::pow(ratio, 2.0f) - 1.0f;
	if (arg < -1.0f) arg = -1.0f;
	if (arg > 1.0f) arg = 1.0f;
	float th   = math::acos(arg);
	int result = 4;
	if (th > 0.000001f)
	{
		float full = (float)math::ceil(RENDER_TWO_PI / th);
		result = (int)(full / (outline ? 2.0f : 4.0f));
	}
	if (result <= 0) result = 4;
	if (result > RENDER_MAX_CURVE_SEGMENTS) result = RENDER_MAX_CURVE_SEGMENTS;
	return result;
}

fn void render_geometry_circle(
	RenderPrimitiveGeometry* geometry,
	RenderTransformStack* transforms,
	Vec2 center,
	float radius,
	RenderColor color
)
{
	if (radius <= 0.0f) radius = 0.1f;
	int segments = RENDER_CIRCLE_SEGMENTS;
	float step   = (RENDER_TWO_PI) / (float)segments;
	for (int i = 0; i < segments; i++)
	{
		Vec2 p0 = render_curve_point(center, radius, (float)i * step);
		Vec2 p1 = render_curve_point(center, radius, (float)(i + 1) * step);
		render_geometry_triangle(geometry, transforms, center, p0, p1, color);
	}
}

fn void render_geometry_circle_sector(
	RenderPrimitiveGeometry* geometry,
	RenderTransformStack* transforms,
	Vec2 center,
	float radius,
	float start_angle,
	float end_angle,
	int segments_in,
	RenderColor color
)
{
	if (start_angle == end_angle) return;
	if (radius <= 0.0f) radius = 0.1f;
	float start = start_angle;
	float end   = end_angle;
	if (end < start)
	{
		float tmp = start;
		start = end;
		end = tmp;
	}
	int segments = render_curve_resolve_segments(radius, start, end, segments_in);
	float step   = (end - start) / (float)segments;
	for (int i = 0; i < segments; i++)
	{
		float angle = start + (float)i * step;
		Vec2 p0     = render_curve_point(center, radius, angle);
		Vec2 p1     = render_curve_point(center, radius, angle + step);
		render_geometry_triangle(geometry, transforms, center, p0, p1, color);
	}
}

fn void render_geometry_circle_lines(
	RenderPrimitiveGeometry* geometry,
	RenderTransformStack* transforms,
	Vec2 center,
	float radius,
	RenderColor color
)
{
	int segments = RENDER_CIRCLE_LINE_SEGMENTS;
	float step   = (RENDER_TWO_PI) / (float)segments;
	for (int i = 0; i < segments; i++)
	{
		Vec2 p0 = render_curve_point(center, radius, (float)i * step);
		Vec2 p1 = render_curve_point(center, radius, (float)(i + 1) * step);
		render_geometry_line_pair(geometry, transforms, p0, p1, color);
	}
}

fn void render_geometry_circle_sector_lines(
	RenderPrimitiveGeometry* geometry,
	RenderTransformStack* transforms,
	Vec2 center,
	float radius,
	float start_angle,
	float end_angle,
	int segments_in,
	RenderColor color
)
{
	if (radius <= 0.0f) radius = 0.1f;
	float start = start_angle;
	float end   = end_angle;
	if (end < start)
	{
		float tmp = start;
		start = end;
		end = tmp;
	}
	int segments = render_curve_resolve_segments(radius, start, end, segments_in);
	float step   = (end - start) / (float)segments;
	Vec2 first   = render_curve_point(center, radius, start);
	render_geometry_line_pair(geometry, transforms, center, first, color);
	for (int i = 0; i < segments; i++)
	{
		float angle = start + (float)i * step;
		Vec2 p0     = render_curve_point(center, radius, angle);
		Vec2 p1     = render_curve_point(center, radius, angle + step);
		render_geometry_line_pair(geometry, transforms, p0, p1, color);
	}
	Vec2 last = render_curve_point(center, radius, end);
	render_geometry_line_pair(geometry, transforms, center, last, color);
}

fn void render_geometry_ring(
	RenderPrimitiveGeometry* geometry,
	RenderTransformStack* transforms,
	Vec2 center,
	float inner_radius,
	float outer_radius,
	float start_angle,
	float end_angle,
	int segments_in,
	RenderColor color
)
{
	if (start_angle == end_angle) return;
	float inner = inner_radius;
	float outer = outer_radius;
	if (outer < inner)
	{
		float tmp = outer;
		outer = inner;
		inner = tmp;
		if (outer <= 0.0f) outer = 0.1f;
	}
	float start = start_angle;
	float end   = end_angle;
	if (end < start)
	{
		float tmp = start;
		start = end;
		end = tmp;
	}
	if (inner <= 0.0f)
	{
		render_geometry_circle_sector(geometry, transforms, center, outer, start, end, segments_in, color);
		return;
	}
	int segments = render_curve_resolve_segments(outer, start, end, segments_in);
	float step   = (end - start) / (float)segments;
	for (int i = 0; i < segments; i++)
	{
		float a0 = start + (float)i * step;
		float a1 = a0 + step;
		Vec2 o0  = render_curve_point(center, outer, a0);
		Vec2 i0  = render_curve_point(center, inner, a0);
		Vec2 i1  = render_curve_point(center, inner, a1);
		Vec2 o1  = render_curve_point(center, outer, a1);
		render_geometry_triangle(geometry, transforms, o0, i0, i1, color);
		render_geometry_triangle(geometry, transforms, o0, i1, o1, color);
	}
}

fn void render_geometry_ring_lines(
	RenderPrimitiveGeometry* geometry,
	RenderTransformStack* transforms,
	Vec2 center,
	float inner_radius,
	float outer_radius,
	float start_angle,
	float end_angle,
	int segments_in,
	RenderColor color
)
{
	if (start_angle == end_angle) return;
	float inner = inner_radius;
	float outer = outer_radius;
	if (outer < inner)
	{
		float tmp = outer;
		outer = inner;
		inner = tmp;
		if (outer <= 0.0f) outer = 0.1f;
	}
	float start = start_angle;
	float end   = end_angle;
	if (end < start)
	{
		float tmp = start;
		start = end;
		end = tmp;
	}
	if (inner <= 0.0f)
	{
		render_geometry_circle_sector_lines(geometry, transforms, center, outer, start, end, segments_in, color);
		return;
	}
	int segments = render_curve_resolve_segments(outer, start, end, segments_in);
	float step   = (end - start) / (float)segments;
	render_geometry_line_pair(
		geometry,
		transforms,
		render_curve_point(center, outer, start),
		render_curve_point(center, inner, start),
		color
	);
	for (int i = 0; i < segments; i++)
	{
		float a0 = start + (float)i * step;
		float a1 = a0 + step;
		render_geometry_line_pair(
			geometry,
			transforms,
			render_curve_point(center, outer, a0),
			render_curve_point(center, outer, a1),
			color
		);
		render_geometry_line_pair(
			geometry,
			transforms,
			render_curve_point(center, inner, a0),
			render_curve_point(center, inner, a1),
			color
		);
	}
	render_geometry_line_pair(
		geometry,
		transforms,
		render_curve_point(center, outer, end),
		render_curve_point(center, inner, end),
		color
	);
}

fn void render_geometry_rounded_rect(
	RenderPrimitiveGeometry* geometry,
	RenderTransformStack* transforms,
	Rect rect,
	float radius,
	int segments_in,
	RenderColor color
)
{
	if (rect.width <= 0.0f || rect.height <= 0.0f) return;
	if (radius <= 0.0f)
	{
		render_geometry_rect(geometry, transforms, rect, color);
		return;
	}
	float max_radius = math::min(rect.width, rect.height) * 0.5f;
	if (radius > max_radius) radius = max_radius;
	if (radius <= 0.0f) return;
	int segments = render_rounded_segments(radius, segments_in, false);
	float step   = RENDER_RAD_90 / (float)segments;
	Vec2[12] points = {
		{ rect.x + radius, rect.y },
		{ rect.x + rect.width - radius, rect.y },
		{ rect.x + rect.width, rect.y + radius },
		{ rect.x + rect.width, rect.y + rect.height - radius },
		{ rect.x + rect.width - radius, rect.y + rect.height },
		{ rect.x + radius, rect.y + rect.height },
		{ rect.x, rect.y + rect.height - radius },
		{ rect.x, rect.y + radius },
		{ rect.x + radius, rect.y + radius },
		{ rect.x + rect.width - radius, rect.y + radius },
		{ rect.x + rect.width - radius, rect.y + rect.height - radius },
		{ rect.x + radius, rect.y + rect.height - radius },
	};
	float[4] angles = { RENDER_PI, RENDER_PI + RENDER_RAD_90, 0.0f, RENDER_RAD_90 };
	Vec2[4] centers = { points[8], points[9], points[10], points[11] };
	for (int k = 0; k < 4; k++)
	{
		for (int i = 0; i < segments; i++)
		{
			float a0 = angles[k] + (float)i * step;
			float a1 = a0 + step;
			Vec2 p0  = render_curve_point(centers[k], radius, a0);
			Vec2 p1  = render_curve_point(centers[k], radius, a1);
			render_geometry_triangle(geometry, transforms, centers[k], p0, p1, color);
		}
	}
	render_geometry_rect(
		geometry,
		transforms,
		{ .x = points[8].x, .y = rect.y, .width = points[9].x - points[8].x, .height = radius },
		color
	);
	render_geometry_rect(
		geometry,
		transforms,
		{
			.x = points[9].x,
			.y = points[9].y,
			.width = radius,
			.height = points[10].y - points[9].y,
		},
		color
	);
	render_geometry_rect(
		geometry,
		transforms,
		{
			.x = points[11].x,
			.y = points[11].y,
			.width = points[10].x - points[11].x,
			.height = radius,
		},
		color
	);
	render_geometry_rect(
		geometry,
		transforms,
		{
			.x = rect.x,
			.y = points[7].y,
			.width = radius,
			.height = points[6].y - points[7].y,
		},
		color
	);
	render_geometry_rect(
		geometry,
		transforms,
		{
			.x = points[8].x,
			.y = points[8].y,
			.width = points[9].x - points[8].x,
			.height = points[11].y - points[8].y,
		},
		color
	);
}

fn void render_geometry_rounded_rect_lines(
	RenderPrimitiveGeometry* geometry,
	RenderTransformStack* transforms,
	Rect rect,
	float radius,
	float thickness,
	int segments_in,
	RenderColor color
)
{
	if (rect.width <= 0.0f || rect.height <= 0.0f || thickness <= 0.0f) return;
	if (radius <= 0.0f)
	{
		geometry.topology = RenderPrimitiveTopology.TRIANGLES;
		render_geometry_rect_lines(geometry, transforms, rect, thickness, color);
		return;
	}
	float max_radius = math::min(rect.width, rect.height) * 0.5f;
	if (radius > max_radius) radius = max_radius;
	if (radius <= 0.0f) return;
	int segments       = render_rounded_segments(radius, segments_in, true);
	float step         = RENDER_RAD_90 / (float)segments;
	float outer_radius = radius + thickness;
	float inner_radius = radius;
	Vec2[16] points = {
		{ rect.x + inner_radius + 0.5f, rect.y - thickness + 0.5f },
		{ rect.x + rect.width - inner_radius - 0.5f, rect.y - thickness + 0.5f },
		{ rect.x + rect.width + thickness - 0.5f, rect.y + inner_radius + 0.5f },
		{ rect.x + rect.width + thickness - 0.5f, rect.y + rect.height - inner_radius - 0.5f },
		{ rect.x + rect.width - inner_radius - 0.5f, rect.y + rect.height + thickness - 0.5f },
		{ rect.x + inner_radius + 0.5f, rect.y + rect.height + thickness - 0.5f },
		{ rect.x - thickness + 0.5f, rect.y + rect.height - inner_radius - 0.5f },
		{ rect.x - thickness + 0.5f, rect.y + inner_radius + 0.5f },
		{ rect.x + inner_radius + 0.5f, rect.y + 0.5f },
		{ rect.x + rect.width - inner_radius - 0.5f, rect.y + 0.5f },
		{ rect.x + rect.width - 0.5f, rect.y + inner_radius + 0.5f },
		{ rect.x + rect.width - 0.5f, rect.y + rect.height - inner_radius - 0.5f },
		{ rect.x + rect.width - inner_radius - 0.5f, rect.y + rect.height - 0.5f },
		{ rect.x + inner_radius + 0.5f, rect.y + rect.height - 0.5f },
		{ rect.x + 0.5f, rect.y + rect.height - inner_radius - 0.5f },
		{ rect.x + 0.5f, rect.y + inner_radius + 0.5f },
	};
	Vec2[4] centers = {
		{ rect.x + inner_radius + 0.5f, rect.y + inner_radius + 0.5f },
		{ rect.x + rect.width - inner_radius - 0.5f, rect.y + inner_radius + 0.5f },
		{ rect.x + rect.width - inner_radius - 0.5f, rect.y + rect.height - inner_radius - 0.5f },
		{ rect.x + inner_radius + 0.5f, rect.y + rect.height - inner_radius - 0.5f },
	};
	float[4] angles = { RENDER_PI, RENDER_PI + RENDER_RAD_90, 0.0f, RENDER_RAD_90 };
	if (thickness > 1.0f)
	{
		geometry.topology = RenderPrimitiveTopology.TRIANGLES;
		for (int k = 0; k < 4; k++)
		{
			for (int i = 0; i < segments; i++)
			{
				float a0 = angles[k] + (float)i * step;
				float a1 = a0 + step;
				Vec2 v0  = render_curve_point(centers[k], inner_radius, a0);
				Vec2 v1  = render_curve_point(centers[k], inner_radius, a1);
				Vec2 v2  = render_curve_point(centers[k], outer_radius, a1);
				Vec2 v3  = render_curve_point(centers[k], outer_radius, a0);
				render_geometry_triangle(geometry, transforms, v0, v1, v2, color);
				render_geometry_triangle(geometry, transforms, v0, v2, v3, color);
			}
		}
		render_geometry_quad(geometry, transforms, points[0], points[8], points[9], points[1], color);
		render_geometry_quad(geometry, transforms, points[2], points[10], points[11], points[3], color);
		render_geometry_quad(geometry, transforms, points[13], points[5], points[4], points[12], color);
		render_geometry_quad(geometry, transforms, points[15], points[7], points[6], points[14], color);
		return;
	}
	geometry.topology = RenderPrimitiveTopology.LINES;
	for (int k = 0; k < 4; k++)
	{
		for (int i = 0; i < segments; i++)
		{
			float a0 = angles[k] + (float)i * step;
			float a1 = a0 + step;
			render_geometry_line_pair(
				geometry,
				transforms,
				render_curve_point(centers[k], outer_radius, a0),
				render_curve_point(centers[k], outer_radius, a1),
				color
			);
		}
	}
	for (int i = 0; i < 8; i += 2)
	{
		render_geometry_line_pair(geometry, transforms, points[i], points[i + 1], color);
	}
}