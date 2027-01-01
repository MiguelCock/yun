module yun::render;

import vulkan;

import std::core::mem;
import std::core::mem::alloc;

fn VkFormat render_vulkan_pixel_format(RenderPixelFormat format)
{
	if (format == RenderPixelFormat.RGBA8) return VkFormat.R8G8B8A8_UNORM;
	if (format == RenderPixelFormat.BGRA8) return VkFormat.B8G8R8A8_UNORM;
	if (format == RenderPixelFormat.R8) return VkFormat.R8_UNORM;
	if (format == RenderPixelFormat.RGBA16F) return VkFormat.R16G16B16A16_SFLOAT;
	if (format == RenderPixelFormat.DEPTH24_STENCIL8) return VkFormat.D24_UNORM_S8_UINT;
	return VkFormat.UNDEFINED;
}

fn bool render_vulkan_begin_transient(VulkanOffscreenState* state, RenderError* error)
{
	if (state.command_buffer == (VkCommandBuffer)0)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "Vulkan command buffer is not available");
		return false;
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
	return true;
}

fn bool render_vulkan_end_transient(VulkanOffscreenState* state, RenderError* error)
{
	if (g_vk.end_command_buffer(state.command_buffer) != VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan command buffer end failed");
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
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan transient submission failed");
		return false;
	}
	return true;
}

fn void render_vulkan_cmd_memory_barrier(
	VulkanOffscreenState* state,
	VkPipelineStageFlags src_stage,
	VkPipelineStageFlags dst_stage,
	VkAccessFlags src_access,
	VkAccessFlags dst_access
)
{
	VkMemoryBarrier barrier = {
		.sType = VkStructureType.MEMORY_BARRIER,
		.pNext = null,
		.srcAccessMask = src_access,
		.dstAccessMask = dst_access,
	};
	g_vk.cmd_pipeline_barrier(
		state.command_buffer,
		src_stage,
		dst_stage,
		(VkDependencyFlags)0,
		1,
		&barrier,
		0,
		null,
		0,
		null
	);
}

fn void render_vulkan_cmd_image_barrier(
	VulkanOffscreenState* state,
	VkImage image,
	VkImageAspectFlags aspect,
	VkImageLayout old_layout,
	VkImageLayout new_layout,
	VkAccessFlags src_access,
	VkAccessFlags dst_access,
	VkPipelineStageFlags src_stage,
	VkPipelineStageFlags dst_stage,
	uint base_mip,
	uint mip_count
)
{
	VkImageMemoryBarrier barrier = {
		.sType = VkStructureType.IMAGE_MEMORY_BARRIER,
		.pNext = null,
		.srcAccessMask = src_access,
		.dstAccessMask = dst_access,
		.oldLayout = old_layout,
		.newLayout = new_layout,
		.srcQueueFamilyIndex = vulkan::vk::VK_QUEUE_FAMILY_IGNORED,
		.dstQueueFamilyIndex = vulkan::vk::VK_QUEUE_FAMILY_IGNORED,
		.image = image,
		.subresourceRange = {
			.aspectMask = aspect,
			.baseMipLevel = base_mip,
			.levelCount = mip_count,
			.baseArrayLayer = 0,
			.layerCount = 1,
		},
	};
	g_vk.cmd_pipeline_barrier(
		state.command_buffer,
		src_stage,
		dst_stage,
		(VkDependencyFlags)0,
		0,
		null,
		0,
		null,
		1,
		&barrier
	);
}


fn void render_vulkan_layout_src_scope(VkImageLayout layout, VkPipelineStageFlags* out_stage, VkAccessFlags* out_access)
{
	if (layout == VkImageLayout.UNDEFINED)
	{
		*out_stage = RENDER_VK_STAGE_TOP;
		*out_access = RENDER_VK_ACCESS_NONE;
	}
	else if (layout == VkImageLayout.TRANSFER_DST_OPTIMAL)
	{
		*out_stage = RENDER_VK_STAGE_TRANSFER;
		*out_access = RENDER_VK_ACCESS_TRANSFER_WRITE;
	}
	else if (layout == VkImageLayout.TRANSFER_SRC_OPTIMAL)
	{
		*out_stage = RENDER_VK_STAGE_TRANSFER;
		*out_access = RENDER_VK_ACCESS_TRANSFER_READ;
	}
	else if (layout == VkImageLayout.SHADER_READ_ONLY_OPTIMAL)
	{
		*out_stage = RENDER_VK_STAGE_FRAGMENT;
		*out_access = RENDER_VK_ACCESS_SHADER_READ;
	}
	else if (layout == VkImageLayout.COLOR_ATTACHMENT_OPTIMAL)
	{
		*out_stage = RENDER_VK_STAGE_COLOR_OUTPUT;
		*out_access = RENDER_VK_ACCESS_COLOR_WRITE;
	}
	else if (layout == VkImageLayout.DEPTH_STENCIL_ATTACHMENT_OPTIMAL)
	{
		*out_stage = RENDER_VK_STAGE_EARLY_DEPTH | RENDER_VK_STAGE_LATE_DEPTH;
		*out_access = RENDER_VK_ACCESS_DEPTH_WRITE;
	}
	else
	{
		*out_stage = RENDER_VK_STAGE_ALL_COMMANDS;
		*out_access = RENDER_VK_ACCESS_MEMORY_READ | RENDER_VK_ACCESS_MEMORY_WRITE;
	}
}

fn VkImageLayout render_vulkan_texture_rest_layout(uint usage)
{
	if ((usage & RENDER_TEXTURE_USAGE_SAMPLED) != 0) return VkImageLayout.SHADER_READ_ONLY_OPTIMAL;
	if ((usage & RENDER_TEXTURE_USAGE_TRANSFER_SRC) != 0) return VkImageLayout.TRANSFER_SRC_OPTIMAL;
	return VkImageLayout.TRANSFER_DST_OPTIMAL;
}

fn bool render_vulkan_upload_image(
	VulkanOffscreenState* state,
	VkImage image,
	VkImageLayout* layout,
	int x,
	int y,
	int width,
	int height,
	int full_width,
	int full_height,
	int mip_levels,
	VkImageLayout rest_layout,
	RenderPixelFormat format,
	void* pixels,
	usz row_stride,
	RenderError* error
)
{
	int bpp = render_pixel_format_bytes(format);
	if (bpp <= 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan texture format is unsupported");
		return false;
	}
	usz row_bytes = (usz)width * (usz)bpp;
	usz stride    = row_stride == 0 ? row_bytes : row_stride;
	if (stride < row_bytes)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "texture upload row stride is too small");
		return false;
	}
	ulong staging_size = (ulong)row_bytes * (ulong)height;
	VkBuffer staging_buffer;
	VkDeviceMemory staging_memory;
	if (!render_vulkan_create_buffer(
		state,
		staging_size,
		RENDER_VK_BUFFER_USAGE_TRANSFER_SRC,
		RENDER_VK_MEMORY_HOST_VISIBLE,
		&staging_buffer,
		&staging_memory,
		error
	)) return false;
	void* mapped;
	if (g_vk.map_memory(
		state.device,
		staging_memory,
		0,
		staging_size,
		(VkMemoryMapFlags)0,
		&mapped
	) != VkResult.SUCCESS)
	{
		render_vulkan_destroy_buffer_handles(state, &staging_buffer, &staging_memory);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan staging buffer map failed");
		return false;
	}
	for (int row = 0; row < height; row++)
	{
		mem::copy((char*)mapped + (usz)row * row_bytes, (char*)pixels + (usz)row * stride, (sz)row_bytes);
	}
	g_vk.unmap_memory(state.device, staging_memory);
	if (!render_vulkan_begin_transient(state, error))
	{
		render_vulkan_destroy_buffer_handles(state, &staging_buffer, &staging_memory);
		return false;
	}
	render_vulkan_cmd_memory_barrier(
		state,
		RENDER_VK_STAGE_HOST,
		RENDER_VK_STAGE_TRANSFER,
		RENDER_VK_ACCESS_HOST_WRITE,
		RENDER_VK_ACCESS_TRANSFER_READ
	);
	VkImageLayout old_layout       = *layout;
	VkPipelineStageFlags src_stage = RENDER_VK_STAGE_TOP;
	VkAccessFlags src_access       = RENDER_VK_ACCESS_NONE;
	render_vulkan_layout_src_scope(old_layout, &src_stage, &src_access);
	render_vulkan_cmd_image_barrier(
		state,
		image,
		RENDER_VK_ASPECT_COLOR,
		old_layout,
		VkImageLayout.TRANSFER_DST_OPTIMAL,
		src_access,
		RENDER_VK_ACCESS_TRANSFER_WRITE,
		src_stage,
		RENDER_VK_STAGE_TRANSFER,
		0,
		1
	);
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
		.imageOffset = { .x = x, .y = y, .z = 0 },
		.imageExtent = { .width = (uint)width, .height = (uint)height, .depth = 1 },
	};
	g_vk.cmd_copy_buffer_to_image(
		state.command_buffer,
		staging_buffer,
		image,
		VkImageLayout.TRANSFER_DST_OPTIMAL,
		1,
		&region
	);
	if (mip_levels > 1)
	{
		render_vulkan_cmd_image_barrier(
			state,
			image,
			RENDER_VK_ASPECT_COLOR,
			VkImageLayout.TRANSFER_DST_OPTIMAL,
			VkImageLayout.TRANSFER_SRC_OPTIMAL,
			RENDER_VK_ACCESS_TRANSFER_WRITE,
			RENDER_VK_ACCESS_TRANSFER_READ,
			RENDER_VK_STAGE_TRANSFER,
			RENDER_VK_STAGE_TRANSFER,
			0,
			1
		);
		for (int level = 1; level < mip_levels; level++)
		{
			int src_w = full_width >> (level - 1);
			int src_h = full_height >> (level - 1);
			int dst_w = full_width >> level;
			int dst_h = full_height >> level;
			if (src_w < 1) src_w = 1;
			if (src_h < 1) src_h = 1;
			if (dst_w < 1) dst_w = 1;
			if (dst_h < 1) dst_h = 1;
			render_vulkan_cmd_image_barrier(
				state,
				image,
				RENDER_VK_ASPECT_COLOR,
				VkImageLayout.UNDEFINED,
				VkImageLayout.TRANSFER_DST_OPTIMAL,
				RENDER_VK_ACCESS_NONE,
				RENDER_VK_ACCESS_TRANSFER_WRITE,
				RENDER_VK_STAGE_TOP,
				RENDER_VK_STAGE_TRANSFER,
				(uint)level,
				1
			);
			VkImageBlit blit = {
				.srcSubresource = {
					.aspectMask = RENDER_VK_ASPECT_COLOR,
					.mipLevel = (uint)(level - 1),
					.baseArrayLayer = 0,
					.layerCount = 1,
				},
				.srcOffsets = { { .x = 0, .y = 0, .z = 0 }, { .x = src_w, .y = src_h, .z = 1 } },
				.dstSubresource = {
					.aspectMask = RENDER_VK_ASPECT_COLOR,
					.mipLevel = (uint)level,
					.baseArrayLayer = 0,
					.layerCount = 1,
				},
				.dstOffsets = { { .x = 0, .y = 0, .z = 0 }, { .x = dst_w, .y = dst_h, .z = 1 } },
			};
			g_vk.cmd_blit_image(
				state.command_buffer,
				image,
				VkImageLayout.TRANSFER_SRC_OPTIMAL,
				image,
				VkImageLayout.TRANSFER_DST_OPTIMAL,
				1,
				&blit,
				VkFilter.LINEAR
			);
			render_vulkan_cmd_image_barrier(
				state,
				image,
				RENDER_VK_ASPECT_COLOR,
				VkImageLayout.TRANSFER_DST_OPTIMAL,
				VkImageLayout.TRANSFER_SRC_OPTIMAL,
				RENDER_VK_ACCESS_TRANSFER_WRITE,
				RENDER_VK_ACCESS_TRANSFER_READ,
				RENDER_VK_STAGE_TRANSFER,
				RENDER_VK_STAGE_TRANSFER,
				(uint)level,
				1
			);
		}
		if (rest_layout != VkImageLayout.TRANSFER_SRC_OPTIMAL)
		{
			bool shader_read = rest_layout == VkImageLayout.SHADER_READ_ONLY_OPTIMAL;
			render_vulkan_cmd_image_barrier(
				state,
				image,
				RENDER_VK_ASPECT_COLOR,
				VkImageLayout.TRANSFER_SRC_OPTIMAL,
				rest_layout,
				RENDER_VK_ACCESS_TRANSFER_READ,
				shader_read ? RENDER_VK_ACCESS_SHADER_READ : RENDER_VK_ACCESS_TRANSFER_WRITE,
				RENDER_VK_STAGE_TRANSFER,
				shader_read ? RENDER_VK_STAGE_FRAGMENT : RENDER_VK_STAGE_TRANSFER,
				0,
				(uint)mip_levels
			);
		}
	}
	else if (rest_layout != VkImageLayout.TRANSFER_DST_OPTIMAL)
	{
		bool shader_read = rest_layout == VkImageLayout.SHADER_READ_ONLY_OPTIMAL;
		render_vulkan_cmd_image_barrier(
			state,
			image,
			RENDER_VK_ASPECT_COLOR,
			VkImageLayout.TRANSFER_DST_OPTIMAL,
			rest_layout,
			RENDER_VK_ACCESS_TRANSFER_WRITE,
			shader_read ? RENDER_VK_ACCESS_SHADER_READ : RENDER_VK_ACCESS_TRANSFER_READ,
			RENDER_VK_STAGE_TRANSFER,
			shader_read ? RENDER_VK_STAGE_FRAGMENT : RENDER_VK_STAGE_TRANSFER,
			0,
			1
		);
	}
	bool ok = render_vulkan_end_transient(state, error);
	render_vulkan_destroy_buffer_handles(state, &staging_buffer, &staging_memory);
	if (!ok) return false;
	*layout = rest_layout;
	return true;
}