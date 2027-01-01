module yun::render;

import vulkan;

import std::collections::list;
import std::core::mem;
import std::math;
import std::math::geometry;
import std::math::vector;

struct VulkanVertex
{
	float x;
	float y;
	float r;
	float g;
	float b;
	float a;
}

struct VulkanDrawRange
{
	uint first_vertex;
	uint vertex_count;
	vk::VkRect2D scissor;
}

fn float render_vulkan_byte_float(char value)
{
	return (float)((int)value & 0xFF) / 255.0f;
}

fn VulkanVertex render_vulkan_vertex(VulkanOffscreenState* state, float x, float y, RenderColor color)
{
	return {
		.x = (x / (float)state.target_width) * 2.0f - 1.0f,
		.y = (y / (float)state.target_height) * 2.0f - 1.0f,
		.r = render_vulkan_byte_float(color[0]),
		.g = render_vulkan_byte_float(color[1]),
		.b = render_vulkan_byte_float(color[2]),
		.a = render_vulkan_byte_float(color[3]),
	};
}

fn void render_vulkan_add_triangle(List{VulkanVertex}* vertices, VulkanVertex a, VulkanVertex b, VulkanVertex c)
{
	vertices.push(a);
	vertices.push(b);
	vertices.push(c);
}

fn void render_vulkan_add_quad(
	List{VulkanVertex}* vertices,
	VulkanOffscreenState* state,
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
	VulkanVertex a = render_vulkan_vertex(state, ax, ay, color);
	VulkanVertex b = render_vulkan_vertex(state, bx, by, color);
	VulkanVertex c = render_vulkan_vertex(state, cx, cy, color);
	VulkanVertex d = render_vulkan_vertex(state, dx, dy, color);
	render_vulkan_add_triangle(vertices, a, b, c);
	render_vulkan_add_triangle(vertices, a, c, d);
}

fn void render_vulkan_add_rect(List{VulkanVertex}* vertices, VulkanOffscreenState* state, Rect rect, RenderColor color)
{
	if (rect.width <= 0.0f || rect.height <= 0.0f) return;
	float right  = rect.x + rect.width;
	float bottom = rect.y + rect.height;
	render_vulkan_add_quad(vertices, state, rect.x, rect.y, right, rect.y, right, bottom, rect.x, bottom, color);
}

fn void render_vulkan_add_line(
	List{VulkanVertex}* vertices,
	VulkanOffscreenState* state,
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
		state,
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
	VulkanOffscreenState* state,
	Rect rect,
	float thickness,
	RenderColor color
)
{
	if (rect.width <= 0.0f || rect.height <= 0.0f || thickness <= 0.0f) return;
	float t = math::min(thickness, math::min(rect.width, rect.height) * 0.5f);
	if (t <= 0.0f) return;
	render_vulkan_add_rect(vertices, state, { .x = rect.x, .y = rect.y, .width = rect.width, .height = t }, color);
	render_vulkan_add_rect(
		vertices,
		state,
		{ .x = rect.x, .y = rect.y + rect.height - t, .width = rect.width, .height = t },
		color
	);
	render_vulkan_add_rect(
		vertices,
		state,
		{ .x = rect.x, .y = rect.y + t, .width = t, .height = rect.height - t * 2.0f },
		color
	);
	render_vulkan_add_rect(
		vertices,
		state,
		{ .x = rect.x + rect.width - t, .y = rect.y + t, .width = t, .height = rect.height - t * 2.0f },
		color
	);
}

fn Rect render_vulkan_clip_intersection(Rect a, Rect b)
{
	Rect? overlap = a.intersection(b);
	if (try result = overlap) return result;
	return { .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 0.0f };
}

fn bool render_vulkan_clip_to_scissor(Rect clip, int width, int height, vk::VkRect2D* out)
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

fn bool render_vulkan_render_frame(VulkanOffscreenState* state, List{RenderDrawCommand}* commands, RenderError* error)
{
	List{VulkanVertex} vertices;
	vertices.init(mem);
	defer vertices.free();
	List{VulkanDrawRange} ranges;
	ranges.init(mem);
	defer ranges.free();
	vk::VkBuffer vertex_buffer       = (vk::VkBuffer)0;
	vk::VkDeviceMemory vertex_memory = (vk::VkDeviceMemory)0;
	defer render_vulkan_destroy_buffer_handles(state, &vertex_buffer, &vertex_memory);
	Rect base_clip = {
		.x = 0.0f,
		.y = 0.0f,
		.width = (float)state.target_width,
		.height = (float)state.target_height,
	};
	Rect[RENDER_MAX_CLIPS] clips;
	int clip_count    = 0;
	Rect current_clip = base_clip;
	for (sz i = 0; i < commands.len(); i++)
	{
		RenderDrawCommand command = commands.get(i);
		if (command.kind == RenderDrawCommandKind.CLIP_PUSH)
		{
			if (clip_count < RENDER_MAX_CLIPS)
			{
				current_clip = clip_count == 0
					? command.rect
					: render_vulkan_clip_intersection(clips[clip_count - 1], command.rect);
				clips[clip_count] = current_clip;
				clip_count++;
			}
			continue;
		}
		if (command.kind == RenderDrawCommandKind.CLIP_POP)
		{
			if (clip_count > 0) clip_count--;
			current_clip = clip_count == 0 ? base_clip : clips[clip_count - 1];
			continue;
		}
		vk::VkRect2D scissor;
		if (!render_vulkan_clip_to_scissor(current_clip, state.target_width, state.target_height, &scissor)) continue;
		uint first_vertex = (uint)vertices.len();
		if (command.kind == RenderDrawCommandKind.RECT || command.kind == RenderDrawCommandKind.ROUNDED_RECT)
		{
			render_vulkan_add_rect(&vertices, state, command.rect, command.color);
		}
		else if (command.kind == RenderDrawCommandKind.RECT_LINES)
		{
			render_vulkan_add_rect_lines(&vertices, state, command.rect, command.thickness, command.color);
		}
		else if (command.kind == RenderDrawCommandKind.LINE)
		{
			render_vulkan_add_line(&vertices, state, command.a, command.b, command.thickness, command.color);
		}
		uint vertex_count = (uint)vertices.len() - first_vertex;
		if (vertex_count == 0) continue;
		ranges.push(
			{
				.first_vertex = first_vertex,
				.vertex_count = vertex_count,
				.scissor = scissor,
			}
		);
	}
	if (vertices.len() > 0)
	{
		ulong vertex_bytes = (ulong)vertices.len() * (ulong)VulkanVertex::size;
		if (!render_vulkan_create_buffer(
			state,
			vertex_bytes,
			RENDER_VK_BUFFER_USAGE_VERTEX,
			RENDER_VK_MEMORY_HOST_VISIBLE,
			&vertex_buffer,
			&vertex_memory,
			error
		)) return false;
		void* mapped;
		if (g_vk.map_memory(
			state.device,
			vertex_memory,
			0,
			vertex_bytes,
			(vk::VkMemoryMapFlags)0,
			&mapped
		) != vk::VkResult.SUCCESS)
		{
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan vertex buffer map failed");
			return false;
		}
		mem::copy(mapped, vertices.entries, (sz)vertex_bytes);
		g_vk.unmap_memory(state.device, vertex_memory);
	}
	if (g_vk.reset_command_buffer(state.command_buffer, (vk::VkCommandBufferResetFlags)0) != vk::VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan command buffer reset failed");
		return false;
	}
	vk::VkCommandBufferBeginInfo begin_info = {
		.sType = vk::VkStructureType.COMMAND_BUFFER_BEGIN_INFO,
		.pNext = null,
		.flags = RENDER_VK_COMMAND_BUFFER_ONE_TIME,
		.pInheritanceInfo = null,
	};
	if (g_vk.begin_command_buffer(state.command_buffer, &begin_info) != vk::VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan command buffer begin failed");
		return false;
	}
	vk::VkClearValue clear_value = {
		.color = {
			.float32 = {
				render_vulkan_byte_float(state.clear_color[0]),
				render_vulkan_byte_float(state.clear_color[1]),
				render_vulkan_byte_float(state.clear_color[2]),
				render_vulkan_byte_float(state.clear_color[3]),
			},
		},
	};
	vk::VkRenderPassBeginInfo pass_info = {
		.sType = vk::VkStructureType.RENDER_PASS_BEGIN_INFO,
		.pNext = null,
		.renderPass = state.renderPass,
		.framebuffer = state.framebuffer,
		.renderArea = {
			.offset = { .x = 0, .y = 0 },
			.extent = { .width = (uint)state.target_width, .height = (uint)state.target_height },
		},
		.clearValueCount = 1,
		.pClearValues = &clear_value,
	};
	g_vk.cmd_begin_render_pass(state.command_buffer, &pass_info, vk::VkSubpassContents.INLINE);
	if (ranges.len() > 0)
	{
		g_vk.cmd_bind_pipeline(state.command_buffer, vk::VkPipelineBindPoint.GRAPHICS, state.pipeline);
		vk::VkViewport viewport = {
			.x = 0.0f,
			.y = 0.0f,
			.width = (float)state.target_width,
			.height = (float)state.target_height,
			.minDepth = 0.0f,
			.maxDepth = 1.0f,
		};
		g_vk.cmd_set_viewport(state.command_buffer, 0, 1, &viewport);
		vk::VkBuffer[1] buffers     = { vertex_buffer };
		vk::VkDeviceSize[1] offsets = { 0 };
		g_vk.cmd_bind_vertex_buffers(state.command_buffer, 0, 1, &buffers[0], &offsets[0]);
		for (sz i = 0; i < ranges.len(); i++)
		{
			VulkanDrawRange range = ranges.get(i);
			g_vk.cmd_set_scissor(state.command_buffer, 0, 1, &range.scissor);
			g_vk.cmd_draw(state.command_buffer, range.vertex_count, 1, range.first_vertex, 0);
		}
	}
	g_vk.cmd_end_render_pass(state.command_buffer);
	if (g_vk.end_command_buffer(state.command_buffer) != vk::VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan command buffer end failed");
		return false;
	}
	vk::VkSubmitInfo submit_info = {
		.sType = vk::VkStructureType.SUBMIT_INFO,
		.pNext = null,
		.waitSemaphoreCount = 0,
		.pWaitSemaphores = null,
		.pWaitDstStageMask = null,
		.commandBufferCount = 1,
		.pCommandBuffers = &state.command_buffer,
		.signalSemaphoreCount = 0,
		.pSignalSemaphores = null,
	};
	if (g_vk.queue_submit(
		state.queue,
		1,
		&submit_info,
		(vk::VkFence)0
	) != vk::VkResult.SUCCESS || g_vk.queue_wait_idle(state.queue) != vk::VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan frame submission failed");
		return false;
	}
	return true;
}