module yun::render;

import std::core::mem;
import std::core::mem::alloc;

fn bool render_vulkan_begin_frame(void* ctx, RenderColor clear, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	render_error_clear(error);
	if (!state.target_configured)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "Vulkan offscreen target is not configured");
		return false;
	}
	state.pending_commands.clear();
	state.clear_color = clear;
	state.frame_submitted = false;
	state.has_frame = false;
	state.in_frame = true;
	return true;
}

fn bool render_vulkan_submit(void* ctx, RenderDrawList* list, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	render_error_clear(error);
	if (state.frame_submitted)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan offscreen slice supports one draw list per frame");
		return false;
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
	bool ok = render_vulkan_render_frame(state, &state.pending_commands, error);
	state.pending_commands.clear();
	state.in_frame = false;
	if (!ok) return false;
	state.frame_submitted = false;
	state.has_frame = true;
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
	if (g_vk.reset_command_buffer(state.command_buffer, 0) != VK_SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan readback command buffer reset failed");
		return false;
	}
	VulkanCommandBufferBeginInfo begin_info = {
		.s_type = VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO,
		.p_next = null,
		.flags = VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT,
		.inheritance_info = null,
	};
	if (g_vk.begin_command_buffer(state.command_buffer, &begin_info) != VK_SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan readback command buffer begin failed");
		return false;
	}
	VulkanBufferImageCopy region = {
		.buffer_offset = 0,
		.buffer_row_length = 0,
		.buffer_image_height = 0,
		.image_subresource = {
			.aspect_mask = VK_IMAGE_ASPECT_COLOR_BIT,
			.mip_level = 0,
			.base_array_layer = 0,
			.layer_count = 1,
		},
		.image_offset = { .x = 0, .y = 0, .z = 0 },
		.image_extent = {
			.width = (uint)state.target_width,
			.height = (uint)state.target_height,
			.depth = 1,
		},
	};
	g_vk.cmd_copy_image_to_buffer(
		state.command_buffer,
		state.image,
		VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
		state.readback_buffer,
		1,
		&region
	);
	if (g_vk.end_command_buffer(state.command_buffer) != VK_SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan readback command buffer end failed");
		return false;
	}
	VulkanSubmitInfo submit_info = {
		.s_type = VK_STRUCTURE_TYPE_SUBMIT_INFO,
		.p_next = null,
		.wait_semaphore_count = 0,
		.wait_semaphores = null,
		.wait_dst_stage_mask = null,
		.command_buffer_count = 1,
		.command_buffers = &state.command_buffer,
		.signal_semaphore_count = 0,
		.signal_semaphores = null,
	};
	if (g_vk.queue_submit(
		state.queue,
		1,
		&submit_info,
		0
	) != VK_SUCCESS || g_vk.queue_wait_idle(state.queue) != VK_SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan readback submission failed");
		return false;
	}
	char[] pixels = alloc::alloc_array(allocator, char, (sz)state.readback_size);
	void* mapped;
	if (g_vk.map_memory(state.device, state.readback_memory, 0, state.readback_size, 0, &mapped) != VK_SUCCESS)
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

fn RenderTexture render_vulkan_texture_create(void* ctx, RenderTextureDesc desc, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	if (state == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "missing renderer context");
		return 0;
	}
	render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan texture resources are not implemented yet");
	return 0;
}

fn void render_vulkan_texture_destroy(void* ctx, RenderTexture texture)
{
	(void)ctx;
	(void)texture;
}

fn bool render_vulkan_texture_upload(void* ctx, RenderTexture texture, RenderTextureUpload upload, RenderError* error)
{
	(void)ctx;
	(void)texture;
	(void)upload;
	render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan texture resources are not implemented yet");
	return false;
}