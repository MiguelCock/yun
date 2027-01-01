module yun::render;

import vulkan;

import std::collections::list;
import std::math;
import std::math::geometry;
import std::math::vector;

struct VulkanVertex
{
	float x;
	float y;
	float u;
	float v;
	float r;
	float g;
	float b;
	float a;
}

struct VulkanDrawRange
{
	uint first_vertex;
	uint vertex_count;
	VkRect2D scissor;
	RenderTexture texture;
	VkDescriptorSet descriptor_set;
	bool text;
}

fn float render_vulkan_byte_float(char value)
{
	return (float)((int)value & 0xFF) / 255.0f;
}

fn VulkanVertex render_vulkan_vertex(float x, float y, int width, int height, RenderColor color)
{
	return {
		.x = (x / (float)width) * 2.0f - 1.0f,
		.y = (y / (float)height) * 2.0f - 1.0f,
		.r = render_vulkan_byte_float(color[0]),
		.g = render_vulkan_byte_float(color[1]),
		.b = render_vulkan_byte_float(color[2]),
		.a = render_vulkan_byte_float(color[3]),
	};
}

fn VulkanVertex render_vulkan_textured_vertex(
	float x,
	float y,
	float u,
	float v,
	int width,
	int height,
	RenderColor color
)
{
	VulkanVertex vertex = render_vulkan_vertex(x, y, width, height, color);
	vertex.u = u;
	vertex.v = v;
	return vertex;
}

fn void render_vulkan_add_triangle(List{VulkanVertex}* vertices, VulkanVertex a, VulkanVertex b, VulkanVertex c)
{
	vertices.push(a);
	vertices.push(b);
	vertices.push(c);
}

fn void render_vulkan_add_quad(
	List{VulkanVertex}* vertices,
	int width,
	int height,
	float ax,
	float ay,
	float bx,
	float by,
	float cx,
	float cy,
	float dx,
	float dy,
	RenderColor color
)
{
	VulkanVertex a = render_vulkan_vertex(ax, ay, width, height, color);
	VulkanVertex b = render_vulkan_vertex(bx, by, width, height, color);
	VulkanVertex c = render_vulkan_vertex(cx, cy, width, height, color);
	VulkanVertex d = render_vulkan_vertex(dx, dy, width, height, color);
	render_vulkan_add_triangle(vertices, a, b, c);
	render_vulkan_add_triangle(vertices, a, c, d);
}

fn void render_vulkan_add_textured_quad(
	List{VulkanVertex}* vertices,
	Rect rect,
	int width,
	int height,
	RenderColor color
)
{
	if (rect.width <= 0.0f || rect.height <= 0.0f) return;
	float right    = rect.x + rect.width;
	float bottom   = rect.y + rect.height;
	VulkanVertex a = render_vulkan_textured_vertex(rect.x, rect.y, 0.0f, 0.0f, width, height, color);
	VulkanVertex b = render_vulkan_textured_vertex(right, rect.y, 1.0f, 0.0f, width, height, color);
	VulkanVertex c = render_vulkan_textured_vertex(right, bottom, 1.0f, 1.0f, width, height, color);
	VulkanVertex d = render_vulkan_textured_vertex(rect.x, bottom, 0.0f, 1.0f, width, height, color);
	render_vulkan_add_triangle(vertices, a, b, c);
	render_vulkan_add_triangle(vertices, a, c, d);
}

fn void render_vulkan_add_rect(List{VulkanVertex}* vertices, Rect rect, int width, int height, RenderColor color)
{
	if (rect.width <= 0.0f || rect.height <= 0.0f) return;
	float right  = rect.x + rect.width;
	float bottom = rect.y + rect.height;
	render_vulkan_add_quad(
		vertices,
		width,
		height,
		rect.x,
		rect.y,
		right,
		rect.y,
		right,
		bottom,
		rect.x,
		bottom,
		color
	);
}

fn void render_vulkan_add_line(
	List{VulkanVertex}* vertices,
	int width,
	int height,
	Vec2 start,
	Vec2 end,
	float thickness,
	RenderColor color
)
{
	if (thickness <= 0.0f) return;
	float dx     = end[0] - start[0];
	float dy     = end[1] - start[1];
	float length = math::sqrt(dx * dx + dy * dy);
	if (length <= 0.0001f) return;
	float half =  thickness * 0.5f;
	float nx   = -dy / length * half;
	float ny   =  dx / length * half;
	render_vulkan_add_quad(
		vertices,
		width,
		height,
		start[0] - nx,
		start[1] - ny,
		start[0] + nx,
		start[1] + ny,
		end[0] + nx,
		end[1] + ny,
		end[0] - nx,
		end[1] - ny,
		color
	);
}

fn void render_vulkan_add_rect_lines(
	List{VulkanVertex}* vertices,
	Rect rect,
	int width,
	int height,
	float thickness,
	RenderColor color
)
{
	if (rect.width <= 0.0f || rect.height <= 0.0f || thickness <= 0.0f) return;
	float t = math::min(thickness, math::min(rect.width, rect.height) * 0.5f);
	if (t <= 0.0f) return;
	render_vulkan_add_rect(
		vertices,
		{ .x = rect.x, .y = rect.y, .width = rect.width, .height = t },
		width,
		height,
		color
	);
	render_vulkan_add_rect(
		vertices,
		{ .x = rect.x, .y = rect.y + rect.height - t, .width = rect.width, .height = t },
		width,
		height,
		color
	);
	render_vulkan_add_rect(
		vertices,
		{ .x = rect.x, .y = rect.y + t, .width = t, .height = rect.height - t * 2.0f },
		width,
		height,
		color
	);
	render_vulkan_add_rect(
		vertices,
		{
			.x = rect.x + rect.width - t,
			.y = rect.y + t,
			.width = t,
			.height = rect.height - t * 2.0f,
		},
		width,
		height,
		color
	);
}

fn Rect render_vulkan_clip_intersection(Rect a, Rect b)
{
	Rect? overlap = a.intersection(b);
	if (try result = overlap) return result;
	return { .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 0.0f };
}

fn bool render_vulkan_clip_to_scissor(Rect clip, int width, int height, VkRect2D* out)
{
	float left   = math::max(clip.x, 0.0f);
	float top    = math::max(clip.y, 0.0f);
	float right  = math::min(clip.x + clip.width, (float)width);
	float bottom = math::min(clip.y + clip.height, (float)height);
	if (right <= left || bottom <= top) return false;
	int x0 = (int)left;
	int y0 = (int)top;
	int x1 = (int)right;
	int y1 = (int)bottom;
	if (x1 <= x0 || y1 <= y0) return false;
	*out = {
		.offset = { .x = x0, .y = y0 },
		.extent = { .width = (uint)(x1 - x0), .height = (uint)(y1 - y0) },
	};
	return true;
}

fn bool render_vulkan_scissor_equal(VkRect2D a, VkRect2D b)
{
	return a.offset.x == b.offset.x && a.offset.y == b.offset.y && a.extent.width == b.extent.width
		&& a.extent.height == b.extent.height;
}