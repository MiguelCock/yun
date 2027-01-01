module yun::render;

import vulkan;

fn bool render_vulkan_find_memory_type(
	VulkanOffscreenState* state,
	uint type_bits,
	uint required_flags,
	uint* out_index
)
{
	for (uint i = 0; i < state.memory_properties.memoryTypeCount; i++)
	{
		if ((type_bits & (((uint)1) << i)) == 0) continue;
		if ((state.memory_properties.memoryTypes[i].propertyFlags & required_flags) != required_flags)
		{
			continue;
		}
		*out_index = i;
		return true;
	}
	return false;
}

fn void render_vulkan_destroy_buffer_handles(
	VulkanOffscreenState* state,
	vk::VkBuffer* buffer,
	vk::VkDeviceMemory* memory
)
{
	if (*buffer != (vk::VkBuffer)0 && g_vk.destroy_buffer != null)
	{
		g_vk.destroy_buffer(state.device, *buffer, null);
	}
	if (*memory != (vk::VkDeviceMemory)0 && g_vk.free_memory != null)
	{
		g_vk.free_memory(state.device, *memory, null);
	}
	*buffer = (vk::VkBuffer)0;
	*memory = (vk::VkDeviceMemory)0;
}

fn bool render_vulkan_create_buffer(
	VulkanOffscreenState* state,
	ulong size,
	uint usage,
	uint memory_flags,
	vk::VkBuffer* out_buffer,
	vk::VkDeviceMemory* out_memory,
	RenderError* error
)
{
	*out_buffer = (vk::VkBuffer)0;
	*out_memory = (vk::VkDeviceMemory)0;
	vk::VkBufferCreateInfo info = {
		.sType = vk::VkStructureType.BUFFER_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.size = size,
		.usage = usage,
		.sharingMode = vk::VkSharingMode.EXCLUSIVE,
		.queueFamilyIndexCount = 0,
		.pQueueFamilyIndices = null,
	};
	vk::VkBuffer buffer;
	if (g_vk.create_buffer(state.device, &info, null, &buffer) != vk::VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan buffer creation failed");
		return false;
	}
	vk::VkMemoryRequirements requirements;
	g_vk.get_buffer_memory_requirements(state.device, buffer, &requirements);
	uint type_index;
	if (!render_vulkan_find_memory_type(state, requirements.memoryTypeBits, memory_flags, &type_index))
	{
		g_vk.destroy_buffer(state.device, buffer, null);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan buffer memory type is unavailable");
		return false;
	}
	vk::VkMemoryAllocateInfo allocate_info = {
		.sType = vk::VkStructureType.MEMORY_ALLOCATE_INFO,
		.pNext = null,
		.allocationSize = requirements.size,
		.memoryTypeIndex = type_index,
	};
	vk::VkDeviceMemory memory;
	if (g_vk.allocate_memory(state.device, &allocate_info, null, &memory) != vk::VkResult.SUCCESS)
	{
		g_vk.destroy_buffer(state.device, buffer, null);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan buffer memory allocation failed");
		return false;
	}
	if (g_vk.bind_buffer_memory(state.device, buffer, memory, 0) != vk::VkResult.SUCCESS)
	{
		g_vk.free_memory(state.device, memory, null);
		g_vk.destroy_buffer(state.device, buffer, null);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan buffer memory bind failed");
		return false;
	}
	*out_buffer = buffer;
	*out_memory = memory;
	return true;
}

fn void render_vulkan_destroy_target(VulkanOffscreenState* state)
{
	if (state.readback_buffer != (vk::VkBuffer)0 && g_vk.destroy_buffer != null)
	{
		g_vk.destroy_buffer(state.device, state.readback_buffer, null);
	}
	if (state.readback_memory != (vk::VkDeviceMemory)0 && g_vk.free_memory != null)
	{
		g_vk.free_memory(state.device, state.readback_memory, null);
	}
	if (state.framebuffer != (vk::VkFramebuffer)0 && g_vk.destroy_framebuffer != null)
	{
		g_vk.destroy_framebuffer(state.device, state.framebuffer, null);
	}
	if (state.image_view != (vk::VkImageView)0 && g_vk.destroy_image_view != null)
	{
		g_vk.destroy_image_view(state.device, state.image_view, null);
	}
	if (state.image != (vk::VkImage)0 && g_vk.destroy_image != null)
	{
		g_vk.destroy_image(state.device, state.image, null);
	}
	if (state.image_memory != (vk::VkDeviceMemory)0 && g_vk.free_memory != null)
	{
		g_vk.free_memory(state.device, state.image_memory, null);
	}
	state.readback_buffer = (vk::VkBuffer)0;
	state.readback_memory = (vk::VkDeviceMemory)0;
	state.framebuffer = (vk::VkFramebuffer)0;
	state.image_view = (vk::VkImageView)0;
	state.image = (vk::VkImage)0;
	state.image_memory = (vk::VkDeviceMemory)0;
	state.readback_size = 0;
	state.target_configured = false;
	state.has_frame = false;
}

fn bool render_vulkan_configure_target(void* ctx, int width, int height, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	render_error_clear(error);
	if (state.device == (vk::VkDevice)0)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "Vulkan backend is not initialized");
		return false;
	}
	if (width <= 0 || height <= 0 || (uint)width > state.max_target_dimension
		|| (uint)height > state.max_target_dimension)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "Vulkan target dimensions are out of range");
		return false;
	}
	render_vulkan_destroy_target(state);
	state.target_width = width;
	state.target_height = height;
	state.readback_size = (ulong)width * (ulong)height * 4;
	vk::VkImageCreateInfo image_info = {
		.sType = vk::VkStructureType.IMAGE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.imageType = vk::VkImageType.TYPE_2D,
		.format = vk::VkFormat.R8G8B8A8_UNORM,
		.extent = { .width = (uint)width, .height = (uint)height, .depth = 1 },
		.mipLevels = 1,
		.arrayLayers = 1,
		.samples = vk::VkSampleCountFlagBits.COUNT_1_BIT,
		.tiling = vk::VkImageTiling.OPTIMAL,
		.usage = RENDER_VK_IMAGE_USAGE_TARGET,
		.sharingMode = vk::VkSharingMode.EXCLUSIVE,
		.queueFamilyIndexCount = 0,
		.pQueueFamilyIndices = null,
		.initialLayout = vk::VkImageLayout.UNDEFINED,
	};
	if (g_vk.create_image(state.device, &image_info, null, &state.image) != vk::VkResult.SUCCESS)
	{
		state.image = (vk::VkImage)0;
		render_vulkan_destroy_target(state);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan target image creation failed");
		return false;
	}
	vk::VkMemoryRequirements requirements;
	g_vk.get_image_memory_requirements(state.device, state.image, &requirements);
	uint type_index;
	if (!render_vulkan_find_memory_type(
		state,
		requirements.memoryTypeBits,
		RENDER_VK_MEMORY_DEVICE_LOCAL,
		&type_index
	) && !render_vulkan_find_memory_type(state, requirements.memoryTypeBits, (vk::VkMemoryPropertyFlags)0, &type_index))
	{
		render_vulkan_destroy_target(state);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan target memory type is unavailable");
		return false;
	}
	vk::VkMemoryAllocateInfo allocate_info = {
		.sType = vk::VkStructureType.MEMORY_ALLOCATE_INFO,
		.pNext = null,
		.allocationSize = requirements.size,
		.memoryTypeIndex = type_index,
	};
	if (g_vk.allocate_memory(state.device, &allocate_info, null, &state.image_memory) != vk::VkResult.SUCCESS)
	{
		state.image_memory = (vk::VkDeviceMemory)0;
		render_vulkan_destroy_target(state);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan target memory allocation failed");
		return false;
	}
	if (g_vk.bind_image_memory(state.device, state.image, state.image_memory, 0) != vk::VkResult.SUCCESS)
	{
		render_vulkan_destroy_target(state);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan target memory bind failed");
		return false;
	}
	vk::VkImageViewCreateInfo view_info = {
		.sType = vk::VkStructureType.IMAGE_VIEW_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.image = state.image,
		.viewType = vk::VkImageViewType.TYPE_2D,
		.format = vk::VkFormat.R8G8B8A8_UNORM,
		.components = {
			.r = vk::VkComponentSwizzle.IDENTITY,
			.g = vk::VkComponentSwizzle.IDENTITY,
			.b = vk::VkComponentSwizzle.IDENTITY,
			.a = vk::VkComponentSwizzle.IDENTITY,
		},
		.subresourceRange = {
			.aspectMask = RENDER_VK_ASPECT_COLOR,
			.baseMipLevel = 0,
			.levelCount = 1,
			.baseArrayLayer = 0,
			.layerCount = 1,
		},
	};
	if (g_vk.create_image_view(state.device, &view_info, null, &state.image_view) != vk::VkResult.SUCCESS)
	{
		state.image_view = (vk::VkImageView)0;
		render_vulkan_destroy_target(state);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan target image view creation failed");
		return false;
	}
	vk::VkFramebufferCreateInfo framebuffer_info = {
		.sType = vk::VkStructureType.FRAMEBUFFER_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.renderPass = state.renderPass,
		.attachmentCount = 1,
		.pAttachments = &state.image_view,
		.width = (uint)width,
		.height = (uint)height,
		.layers = 1,
	};
	if (g_vk.create_framebuffer(state.device, &framebuffer_info, null, &state.framebuffer) != vk::VkResult.SUCCESS)
	{
		state.framebuffer = (vk::VkFramebuffer)0;
		render_vulkan_destroy_target(state);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan target framebuffer creation failed");
		return false;
	}
	if (!render_vulkan_create_buffer(
		state,
		state.readback_size,
		RENDER_VK_BUFFER_USAGE_TRANSFER_DST,
		RENDER_VK_MEMORY_HOST_VISIBLE,
		&state.readback_buffer,
		&state.readback_memory,
		error
	))
	{
		render_vulkan_destroy_target(state);
		return false;
	}
	state.target_configured = true;
	return true;
}