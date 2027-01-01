module yun::render;

import vulkan;

import std::core::mem;
import std::core::mem::alloc;

fn bool render_vulkan_readback_image(
	VulkanOffscreenState* state,
	VkImage image,
	VkImageLayout* layout,
	int width,
	int height,
	RenderPixelFormat source_format,
	RenderPixelFormat requested_format,
	bool has_data,
	Allocator allocator,
	char[]* out_pixels,
	RenderError* error
)
{
	if (requested_format != RenderPixelFormat.RGBA8)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan readback only supports RGBA8 output");
		return false;
	}
	usz pixel_count = (usz)width * (usz)height;
	if (!has_data)
	{
		char[] zeros = alloc::alloc_array(allocator, char, (sz)(pixel_count * 4));
		mem::set(zeros.ptr, 0, (sz)(pixel_count * 4));
		*out_pixels = zeros;
		return true;
	}
	int bpp = render_pixel_format_bytes(source_format);
	if (bpp <= 0
		|| (source_format != RenderPixelFormat.RGBA8 && source_format != RenderPixelFormat.BGRA8
			&& source_format != RenderPixelFormat.R8))
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan image format readback is unsupported");
		return false;
	}
	ulong readback_size = (ulong)width * (ulong)height * (ulong)bpp;
	VkBuffer readback_buffer;
	VkDeviceMemory readback_memory;
	if (!render_vulkan_create_buffer(
		state,
		readback_size,
		RENDER_VK_BUFFER_USAGE_TRANSFER_DST,
		RENDER_VK_MEMORY_HOST_VISIBLE,
		&readback_buffer,
		&readback_memory,
		error
	)) return false;
	if (!render_vulkan_begin_transient(state, error))
	{
		render_vulkan_destroy_buffer_handles(state, &readback_buffer, &readback_memory);
		return false;
	}
	VkImageLayout old_layout       = *layout;
	VkImageLayout next_layout      = (*layout == VkImageLayout.SHADER_READ_ONLY_OPTIMAL)
		? VkImageLayout.SHADER_READ_ONLY_OPTIMAL
		: VkImageLayout.TRANSFER_SRC_OPTIMAL;
	VkPipelineStageFlags src_stage = RENDER_VK_STAGE_TOP;
	VkAccessFlags src_access       = RENDER_VK_ACCESS_NONE;
	render_vulkan_layout_src_scope(old_layout, &src_stage, &src_access);
	render_vulkan_cmd_image_barrier(
		state,
		image,
		RENDER_VK_ASPECT_COLOR,
		old_layout,
		VkImageLayout.TRANSFER_SRC_OPTIMAL,
		src_access,
		RENDER_VK_ACCESS_TRANSFER_READ,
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
		.imageOffset = { .x = 0, .y = 0, .z = 0 },
		.imageExtent = { .width = (uint)width, .height = (uint)height, .depth = 1 },
	};
	g_vk.cmd_copy_image_to_buffer(
		state.command_buffer,
		image,
		VkImageLayout.TRANSFER_SRC_OPTIMAL,
		readback_buffer,
		1,
		&region
	);
	bool shader_read = next_layout == VkImageLayout.SHADER_READ_ONLY_OPTIMAL;
	render_vulkan_cmd_image_barrier(
		state,
		image,
		RENDER_VK_ASPECT_COLOR,
		VkImageLayout.TRANSFER_SRC_OPTIMAL,
		next_layout,
		RENDER_VK_ACCESS_TRANSFER_READ,
		shader_read ? RENDER_VK_ACCESS_SHADER_READ : RENDER_VK_ACCESS_TRANSFER_READ,
		RENDER_VK_STAGE_TRANSFER,
		shader_read ? RENDER_VK_STAGE_FRAGMENT : RENDER_VK_STAGE_TRANSFER,
		0,
		1
	);
	bool submitted = render_vulkan_end_transient(state, error);
	if (!submitted)
	{
		render_vulkan_destroy_buffer_handles(state, &readback_buffer, &readback_memory);
		return false;
	}
	*layout = next_layout;
	void* mapped;
	if (g_vk.map_memory(
		state.device,
		readback_memory,
		0,
		readback_size,
		(VkMemoryMapFlags)0,
		&mapped
	) != VkResult.SUCCESS)
	{
		render_vulkan_destroy_buffer_handles(state, &readback_buffer, &readback_memory);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan readback buffer map failed");
		return false;
	}
	char[] out = alloc::alloc_array(allocator, char, (sz)(pixel_count * 4));
	char* src  = (char*)mapped;
	for (usz i = 0; i < pixel_count; i++)
	{
		char* dst = out.ptr + (i * 4);
		if (source_format == RenderPixelFormat.BGRA8)
		{
			dst[0] = src[i * 4 + 2];
			dst[1] = src[i * 4 + 1];
			dst[2] = src[i * 4];
			dst[3] = src[i * 4 + 3];
		}
		else if (source_format == RenderPixelFormat.R8)
		{
			dst[0] = src[i];
			dst[1] = src[i];
			dst[2] = src[i];
			dst[3] = (char)255;
		}
		else
		{
			mem::copy(dst, src + (i * 4), 4);
		}
	}
	g_vk.unmap_memory(state.device, readback_memory);
	render_vulkan_destroy_buffer_handles(state, &readback_buffer, &readback_memory);
	*out_pixels = out;
	return true;
}