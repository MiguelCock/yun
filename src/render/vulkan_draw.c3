module yun::render;

import vulkan;

import std::collections::list;
import std::core::mem;
import std::math::geometry;

struct VulkanFrameTarget
{
	VkFramebuffer framebuffer;
	VkRenderPass render_pass;
	VkPipeline pipeline;
	VkPipeline textured_pipeline;
	VkPipeline text_pipeline;
	int width;
	int height;
	bool has_depth;
}

struct VulkanFrameReadback
{
	VkImage image;
	VkBuffer buffer;
}

struct VulkanFrameResources
{
	VkBuffer vertex_buffer;
	VkDeviceMemory vertex_memory;
}

fn bool render_vulkan_record_frame(
	VulkanOffscreenState* state,
	List{RenderDrawCommand}* commands,
	List{RenderTextGlyph}* text_glyphs,
	VulkanFrameTarget target,
	VulkanFrameReadback* readback,
	VulkanFrameResources* resources,
	RenderError* error
)
{
	*resources = { };
	if (target.width <= 0 || target.height <= 0)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "Vulkan frame target size is invalid");
		return false;
	}
	if (readback != null)
	{
		if (readback.image == (VkImage)0 || readback.buffer == (VkBuffer)0)
		{
			render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "Vulkan frame readback target is incomplete");
			return false;
		}
		if (g_vk_wsi.cmd_pipeline_barrier == null)
		{
			render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan image barrier command is unavailable");
			return false;
		}
	}
	if (state.descriptor_pool != (VkDescriptorPool)0 && g_vk.reset_descriptor_pool(
		state.device,
		state.descriptor_pool,
		(VkDescriptorPoolResetFlags)0
	) != VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan texture descriptor pool reset failed");
		return false;
	}
	List{VulkanVertex} vertices;
	vertices.init(mem);
	defer vertices.free();
	List{VulkanDrawRange} ranges;
	ranges.init(mem);
	defer ranges.free();
	Rect base_clip = {
		.x = 0.0f,
		.y = 0.0f,
		.width = (float)target.width,
		.height = (float)target.height,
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
		VkRect2D scissor;
		if (!render_vulkan_clip_to_scissor(current_clip, target.width, target.height, &scissor))
		{
			continue;
		}
		if (command.kind == RenderDrawCommandKind.TEXT)
		{
			if (!render_vulkan_add_text_command(
				state,
				&vertices,
				&ranges,
				text_glyphs,
				command,
				target.width,
				target.height,
				scissor,
				error
			)) return false;
			continue;
		}
		uint first_vertex           = (uint)vertices.len();
		RenderTexture range_texture = 0;
		if (command.kind == RenderDrawCommandKind.TEXTURE)
		{
			if (command.texture == 0)
			{
				render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle in draw list");
				return false;
			}
			range_texture = command.texture;
			render_vulkan_add_textured_quad(&vertices, command.rect, target.width, target.height, command.color);
		}
		else if (command.kind == RenderDrawCommandKind.RECT || command.kind == RenderDrawCommandKind.ROUNDED_RECT)
		{
			render_vulkan_add_rect(&vertices, command.rect, target.width, target.height, command.color);
		}
		else if (command.kind == RenderDrawCommandKind.RECT_LINES)
		{
			render_vulkan_add_rect_lines(
				&vertices,
				command.rect,
				target.width,
				target.height,
				command.thickness,
				command.color
			);
		}
		else if (command.kind == RenderDrawCommandKind.LINE)
		{
			render_vulkan_add_line(
				&vertices,
				target.width,
				target.height,
				command.a,
				command.b,
				command.thickness,
				command.color
			);
		}
		uint vertex_count = (uint)vertices.len() - first_vertex;
		if (vertex_count == 0) continue;
		if (range_texture != 0 && ranges.len() > 0)
		{
			sz last_index         = ranges.len() - 1;
			VulkanDrawRange* last = ranges.get_ref(last_index);
			if (!last.text && last.texture == range_texture && last.vertex_count > 0
				&& last.first_vertex + last.vertex_count == first_vertex
				&& render_vulkan_scissor_equal(
				last.scissor,
				scissor
			))
			{
				last.vertex_count += vertex_count;
				continue;
			}
		}
		ranges.push(
			{
				.first_vertex = first_vertex,
				.vertex_count = vertex_count,
				.scissor = scissor,
				.texture = range_texture,
			}
		);
	}
	for (sz i = 0; i < ranges.len(); i++)
	{
		VulkanDrawRange range = ranges.get(i);
		if (range.texture == 0) continue;
		VkPipeline wanted = range.text ? target.text_pipeline : target.textured_pipeline;
		if (wanted == (VkPipeline)0)
		{
			render_error_set(
				error,
				RenderErrorKind.UNSUPPORTED,
				range.text ? "Vulkan text pipeline is unavailable" : "Vulkan textured pipeline is unavailable"
			);
			return false;
		}
		VkDescriptorSet set;
		if (!render_vulkan_allocate_texture_descriptor(state, range.texture, &set, error)) return false;
		range.descriptor_set = set;
		ranges.set(i, range);
	}
	if (vertices.len() > 0)
	{
		ulong vertex_bytes = (ulong)vertices.len() * (ulong)VulkanVertex::size;
		if (!render_vulkan_create_buffer(
			state,
			vertex_bytes,
			RENDER_VK_BUFFER_USAGE_VERTEX,
			RENDER_VK_MEMORY_HOST_VISIBLE,
			&resources.vertex_buffer,
			&resources.vertex_memory,
			error
		)) return false;
		void* mapped;
		if (g_vk.map_memory(
			state.device,
			resources.vertex_memory,
			0,
			vertex_bytes,
			(VkMemoryMapFlags)0,
			&mapped
		) != VkResult.SUCCESS)
		{
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan vertex buffer map failed");
			return false;
		}
		mem::copy(mapped, vertices.entries, (sz)vertex_bytes);
		g_vk.unmap_memory(state.device, resources.vertex_memory);
	}
	if (g_vk.reset_command_buffer(state.command_buffer, (VkCommandBufferResetFlags)0) != VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan command buffer reset failed");
		return false;
	}
	VkCommandBufferBeginInfo begin_info = {
		.sType = VkStructureType.COMMAND_BUFFER_BEGIN_INFO,
		.pNext = null,
		.flags = RENDER_VK_COMMAND_BUFFER_ONE_TIME,
		.pInheritanceInfo = null,
	};
	if (g_vk.begin_command_buffer(state.command_buffer, &begin_info) != VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan command buffer begin failed");
		return false;
	}
	VkClearValue clear_value = {
		.color = {
			.float32 = {
				render_vulkan_byte_float(state.clear_color[0]),
				render_vulkan_byte_float(state.clear_color[1]),
				render_vulkan_byte_float(state.clear_color[2]),
				render_vulkan_byte_float(state.clear_color[3]),
			},
		},
	};
	VkClearValue[2] clear_values = { clear_value, { } };
	if (target.has_depth)
	{
		clear_values[1].depthStencil.depth = 1.0f;
		clear_values[1].depthStencil.stencil = 0;
	}
	VkRenderPassBeginInfo pass_info = {
		.sType = VkStructureType.RENDER_PASS_BEGIN_INFO,
		.pNext = null,
		.renderPass = target.render_pass,
		.framebuffer = target.framebuffer,
		.renderArea = {
			.offset = { .x = 0, .y = 0 },
			.extent = { .width = (uint)target.width, .height = (uint)target.height },
		},
		.clearValueCount = target.has_depth ? 2u : 1u,
		.pClearValues = &clear_values[0],
	};
	g_vk.cmd_begin_render_pass(state.command_buffer, &pass_info, VkSubpassContents.INLINE);
	if (ranges.len() > 0)
	{
		VkViewport viewport = {
			.x = 0.0f,
			.y = 0.0f,
			.width = (float)target.width,
			.height = (float)target.height,
			.minDepth = 0.0f,
			.maxDepth = 1.0f,
		};
		g_vk.cmd_set_viewport(state.command_buffer, 0, 1, &viewport);
		VkBuffer[1] buffers     = { resources.vertex_buffer };
		VkDeviceSize[1] offsets = { 0 };
		g_vk.cmd_bind_vertex_buffers(state.command_buffer, 0, 1, &buffers[0], &offsets[0]);
		VkPipeline bound_pipeline = (VkPipeline)0;
		for (sz i = 0; i < ranges.len(); i++)
		{
			VulkanDrawRange range = ranges.get(i);
			if (range.texture != 0)
			{
				VkPipeline wanted = range.text ? target.text_pipeline : target.textured_pipeline;
				if (wanted == (VkPipeline)0)
				{
					render_error_set(
						error,
						RenderErrorKind.UNSUPPORTED,
						range.text ? "Vulkan text pipeline is unavailable" : "Vulkan textured pipeline is unavailable"
					);
					return false;
				}
				if (bound_pipeline != wanted)
				{
					g_vk.cmd_bind_pipeline(state.command_buffer, VkPipelineBindPoint.GRAPHICS, wanted);
					bound_pipeline = wanted;
				}
				VkDescriptorSet set = range.descriptor_set;
				g_vk.cmd_bind_descriptor_sets(
					state.command_buffer,
					VkPipelineBindPoint.GRAPHICS,
					state.texture_pipeline_layout,
					0,
					1,
					&set,
					0,
					null
				);
			}
			else if (bound_pipeline != target.pipeline)
			{
				g_vk.cmd_bind_pipeline(state.command_buffer, VkPipelineBindPoint.GRAPHICS, target.pipeline);
				bound_pipeline = target.pipeline;
			}
			g_vk.cmd_set_scissor(state.command_buffer, 0, 1, &range.scissor);
			g_vk.cmd_draw(state.command_buffer, range.vertex_count, 1, range.first_vertex, 0);
		}
	}
	g_vk.cmd_end_render_pass(state.command_buffer);
	if (readback != null)
	{
		VkBufferImageCopy region = {
			.bufferOffset = 0,
			.bufferRowLength = 0,
			.bufferImageHeight = 0,
			.imageSubresource = {
				.aspectMask = RENDER_VK_ASPECT_COLOR,
				.mipLevel = 0,
				.baseArrayLayer = 0,
				.layerCount = 1,
			},
			.imageOffset = { .x = 0, .y = 0, .z = 0 },
			.imageExtent = {
				.width = (uint)target.width,
				.height = (uint)target.height,
				.depth = 1,
			},
		};
		g_vk.cmd_copy_image_to_buffer(
			state.command_buffer,
			readback.image,
			VkImageLayout.TRANSFER_SRC_OPTIMAL,
			readback.buffer,
			1,
			&region
		);
		VkImageMemoryBarrier barrier = {
			.sType = VkStructureType.IMAGE_MEMORY_BARRIER,
			.pNext = null,
			.srcAccessMask = RENDER_VK_ACCESS_TRANSFER_READ,
			.dstAccessMask = (VkAccessFlags)0,
			.oldLayout = VkImageLayout.TRANSFER_SRC_OPTIMAL,
			.newLayout = RENDER_VK_IMAGE_LAYOUT_PRESENT_SRC,
			.srcQueueFamilyIndex = vk::VK_QUEUE_FAMILY_IGNORED,
			.dstQueueFamilyIndex = vk::VK_QUEUE_FAMILY_IGNORED,
			.image = readback.image,
			.subresourceRange = {
				.aspectMask = RENDER_VK_ASPECT_COLOR,
				.baseMipLevel = 0,
				.levelCount = 1,
				.baseArrayLayer = 0,
				.layerCount = 1,
			},
		};
		g_vk_wsi.cmd_pipeline_barrier(
			state.command_buffer,
			RENDER_VK_STAGE_TRANSFER,
			RENDER_VK_STAGE_BOTTOM,
			(VkDependencyFlags)0,
			0,
			null,
			0,
			null,
			1,
			&barrier
		);
	}
	if (g_vk.end_command_buffer(state.command_buffer) != VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan command buffer end failed");
		return false;
	}
	return true;
}

fn bool render_vulkan_begin_frame_target(void* ctx, RenderTarget target, RenderColor clear, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	render_error_clear(error);
	if (state.device == (VkDevice)0)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "Vulkan backend is not initialized");
		return false;
	}
	uint index;
	if (!render_vulkan_lookup_target(&state.resources, target, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid render target handle");
		return false;
	}
	state.pending_commands.clear();
	state.pending_text_glyphs.clear();
	state.clear_color = clear;
	state.frame_submitted = false;
	state.in_frame = true;
	state.active_target = target;
	return true;
}

fn bool render_vulkan_render_target_frame(
	VulkanOffscreenState* state,
	VulkanTargetSlot* slot,
	List{RenderDrawCommand}* commands,
	RenderError* error
)
{
	VulkanFrameTarget target = {
		.framebuffer = slot.framebuffer,
		.render_pass = slot.render_pass,
		.pipeline = slot.pipeline,
		.textured_pipeline = slot.textured_pipeline,
		.text_pipeline = slot.text_pipeline,
		.width = slot.desc.width,
		.height = slot.desc.height,
		.has_depth = slot.desc.depth_format == RenderPixelFormat.DEPTH24_STENCIL8,
	};
	VulkanFrameResources resources;
	defer render_vulkan_destroy_buffer_handles(state, &resources.vertex_buffer, &resources.vertex_memory);
	if (!render_vulkan_record_frame(
		state,
		commands,
		&state.pending_text_glyphs,
		target,
		null,
		&resources,
		error
	)) return false;
	VkSubmitInfo submit_info = {
		.sType = VkStructureType.SUBMIT_INFO,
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
		(VkFence)0
	) != VkResult.SUCCESS || g_vk.queue_wait_idle(state.queue) != VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan render target frame submission failed");
		return false;
	}
	slot.has_frame = true;
	slot.frames++;
	slot.layout = VkImageLayout.TRANSFER_SRC_OPTIMAL;
	return true;
}