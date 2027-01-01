module yun::render;

import vulkan;

import std::collections::list;
import std::core::mem;
import std::core::mem::alloc;

fn bool render_vulkan_begin_frame(void* ctx, RenderColor clear, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	render_error_clear(error);
	if (state.window.windowed)
	{
		if (!render_vulkan_window_ready_for_frame(&state.window))
		{
			render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "Vulkan window swapchain is not configured");
			return false;
		}
	}
	else if (!state.target_configured)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "Vulkan offscreen target is not configured");
		return false;
	}
	state.pending_commands.clear();
	state.pending_text_glyphs.clear();
	state.pending_quads.clear();
	state.clear_color = clear;
	state.frame_submitted = false;
	state.has_frame = false;
	state.active_target = 0;
	state.in_frame = true;
	return true;
}

fn bool render_vulkan_submit(void* ctx, RenderDrawList* list, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	render_error_clear(error);
	if (state.frame_submitted)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan backend supports one draw list per frame");
		return false;
	}
	if (!render_validate_transform_commands(&list.commands, error)) return false;
	for (sz i = 0; i < list.commands.len(); i++)
	{
		RenderDrawCommand command = list.commands.get(i);
		if (command.kind == RenderDrawCommandKind.MATERIAL)
		{
			if (!render_vulkan_validate_material_draw(state, command, error)) return false;
			continue;
		}
		if (command.kind != RenderDrawCommandKind.TEXTURE) continue;
		uint index;
		if (!render_vulkan_lookup_texture(&state.resources, command.texture, &index))
		{
			render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle in draw list");
			return false;
		}
		if ((state.resources.textures[index].usage & RENDER_TEXTURE_USAGE_SAMPLED) == 0)
		{
			render_error_set(error, RenderErrorKind.UNSUPPORTED, "texture was not created for sampling");
			return false;
		}
	}
	if (!render_vulkan_validate_text_draw_list(state, list, error)) return false;
	state.pending_text_glyphs.clear();
	for (sz i = 0; i < list.text_glyphs.len(); i++)
	{
		state.pending_text_glyphs.push(list.text_glyphs.get(i));
	}
	state.pending_quads.clear();
	for (sz i = 0; i < list.quads.len(); i++)
	{
		state.pending_quads.push(list.quads.get(i));
	}
	for (sz i = 0; i < list.commands.len(); i++)
	{
		state.pending_commands.push(list.commands.get(i));
	}
	state.frame_submitted = true;
	return true;
}

fn bool render_vulkan_end_frame(void* ctx, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	render_error_clear(error);
	bool target_frame = state.active_target != 0;
	bool ok;
	if (target_frame)
	{
		uint index;
		if (!render_vulkan_lookup_target(&state.resources, state.active_target, &index))
		{
			render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid render target handle");
			ok = false;
		}
		else
		{
			ok = render_vulkan_render_target_frame(
				state,
				&state.resources.targets[index],
				&state.pending_commands,
				error
			);
		}
	}
	else
	{
		ok = state.window.windowed
			? render_vulkan_window_end_frame(state, error)
			: render_vulkan_render_frame(state, &state.pending_commands, error);
	}
	state.pending_commands.clear();
	state.pending_text_glyphs.clear();
	state.in_frame = false;
	state.active_target = 0;
	if (!ok) return false;
	state.frame_submitted = false;
	if (!target_frame) state.has_frame = true;
	return true;
}

fn bool render_vulkan_readback(
	void* ctx,
	RenderPixelFormat format,
	Allocator allocator,
	char[]* out_pixels,
	RenderError* error
)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	render_error_clear(error);
	if (state.window.windowed)
	{
		return render_vulkan_window_readback(state, format, allocator, out_pixels, error);
	}
	if (format != RenderPixelFormat.RGBA8)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan readback only supports RGBA8");
		return false;
	}
	if (!state.has_frame || !state.target_configured)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "no Vulkan frame is available for readback");
		return false;
	}
	if (g_vk.reset_command_buffer(state.command_buffer, (VkCommandBufferResetFlags)0) != VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan readback command buffer reset failed");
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
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan readback command buffer begin failed");
		return false;
	}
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
			.width = (uint)state.target_width,
			.height = (uint)state.target_height,
			.depth = 1,
		},
	};
	g_vk.cmd_copy_image_to_buffer(
		state.command_buffer,
		state.image,
		VkImageLayout.TRANSFER_SRC_OPTIMAL,
		state.readback_buffer,
		1,
		&region
	);
	if (g_vk.end_command_buffer(state.command_buffer) != VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan readback command buffer end failed");
		return false;
	}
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
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan readback submission failed");
		return false;
	}
	char[] pixels = alloc::alloc_array(allocator, char, (sz)state.readback_size);
	void* mapped;
	if (g_vk.map_memory(
		state.device,
		state.readback_memory,
		0,
		state.readback_size,
		(VkMemoryMapFlags)0,
		&mapped
	) != VkResult.SUCCESS)
	{
		alloc::free(allocator, pixels.ptr);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan readback memory map failed");
		return false;
	}
	mem::copy(pixels.ptr, mapped, (sz)state.readback_size);
	g_vk.unmap_memory(state.device, state.readback_memory);
	*out_pixels = pixels;
	return true;
}

fn bool render_vulkan_render_frame(VulkanOffscreenState* state, List{RenderDrawCommand}* commands, RenderError* error)
{
	VulkanFrameTarget target = {
		.framebuffer = state.framebuffer,
		.render_pass = state.renderPass,
		.pipeline = state.pipeline,
		.line_pipeline = state.line_pipeline,
		.textured_pipeline = state.textured_pipeline,
		.text_pipeline = state.text_pipeline,
		.material_rounded_pipeline = state.material_rounded_pipeline,
		.material_inner_shadow_pipeline = state.material_inner_shadow_pipeline,
		.material_glass_pipeline = state.material_glass_pipeline,
		.width = state.target_width,
		.height = state.target_height,
	};
	VulkanFrameResources resources;
	defer render_vulkan_destroy_buffer_handles(state, &resources.vertex_buffer, &resources.vertex_memory);
	if (!render_vulkan_record_frame(
		state,
		commands,
		&state.pending_text_glyphs,
		&state.pending_quads,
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
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan frame submission failed");
		return false;
	}
	state.resources.material_draws += resources.material_draws;
	return true;
}