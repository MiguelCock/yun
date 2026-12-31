module yun::render;

const int VULKAN_OFFSCREEN_MAX_DIMENSION = 8192;

fn bool render_vulkan_find_memory_type(
	VulkanOffscreenState* state,
	uint type_bits,
	uint required_flags,
	uint* out_index
)
{
	for (uint i = 0; i < state.memory_properties.memory_type_count; i++)
	{
		if ((type_bits & (((uint)1) << i)) == 0) continue;
		if ((state.memory_properties.memory_types[i].property_flags & required_flags) != required_flags)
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
	VulkanBuffer* buffer,
	VulkanDeviceMemory* memory
)
{
	if (*buffer != 0 && g_vk.destroy_buffer != null)
	{
		g_vk.destroy_buffer(state.device, *buffer, null);
	}
	if (*memory != 0 && g_vk.free_memory != null)
	{
		g_vk.free_memory(state.device, *memory, null);
	}
	*buffer = 0;
	*memory = 0;
}

fn bool render_vulkan_create_buffer(
	VulkanOffscreenState* state,
	ulong size,
	uint usage,
	uint memory_flags,
	VulkanBuffer* out_buffer,
	VulkanDeviceMemory* out_memory,
	RenderError* error
)
{
	*out_buffer = 0;
	*out_memory = 0;
	VulkanBufferCreateInfo info = {
		.s_type = VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO,
		.p_next = null,
		.flags = 0,
		.size = size,
		.usage = usage,
		.sharing_mode = VK_SHARING_MODE_EXCLUSIVE,
		.queue_family_index_count = 0,
		.queue_family_indices = null,
	};
	VulkanBuffer buffer;
	if (g_vk.create_buffer(state.device, &info, null, &buffer) != VK_SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan buffer creation failed");
		return false;
	}
	VulkanMemoryRequirements requirements;
	g_vk.get_buffer_memory_requirements(state.device, buffer, &requirements);
	uint type_index;
	if (!render_vulkan_find_memory_type(state, requirements.memory_type_bits, memory_flags, &type_index))
	{
		g_vk.destroy_buffer(state.device, buffer, null);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan buffer memory type is unavailable");
		return false;
	}
	VulkanMemoryAllocateInfo allocate_info = {
		.s_type = VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
		.p_next = null,
		.allocation_size = requirements.size,
		.memory_type_index = type_index,
	};
	VulkanDeviceMemory memory;
	if (g_vk.allocate_memory(state.device, &allocate_info, null, &memory) != VK_SUCCESS)
	{
		g_vk.destroy_buffer(state.device, buffer, null);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan buffer memory allocation failed");
		return false;
	}
	if (g_vk.bind_buffer_memory(state.device, buffer, memory, 0) != VK_SUCCESS)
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
	if (state.readback_buffer != 0 && g_vk.destroy_buffer != null)
	{
		g_vk.destroy_buffer(state.device, state.readback_buffer, null);
	}
	if (state.readback_memory != 0 && g_vk.free_memory != null)
	{
		g_vk.free_memory(state.device, state.readback_memory, null);
	}
	if (state.framebuffer != 0 && g_vk.destroy_framebuffer != null)
	{
		g_vk.destroy_framebuffer(state.device, state.framebuffer, null);
	}
	if (state.image_view != 0 && g_vk.destroy_image_view != null)
	{
		g_vk.destroy_image_view(state.device, state.image_view, null);
	}
	if (state.image != 0 && g_vk.destroy_image != null)
	{
		g_vk.destroy_image(state.device, state.image, null);
	}
	if (state.image_memory != 0 && g_vk.free_memory != null)
	{
		g_vk.free_memory(state.device, state.image_memory, null);
	}
	state.readback_buffer = 0;
	state.readback_memory = 0;
	state.framebuffer = 0;
	state.image_view = 0;
	state.image = 0;
	state.image_memory = 0;
	state.readback_size = 0;
	state.target_configured = false;
	state.has_frame = false;
}

fn bool render_vulkan_configure_target(void* ctx, int width, int height, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	render_error_clear(error);
	if (state.device == null)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "Vulkan backend is not initialized");
		return false;
	}
	if (width <= 0 || height <= 0 || width > VULKAN_OFFSCREEN_MAX_DIMENSION || height > VULKAN_OFFSCREEN_MAX_DIMENSION)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "Vulkan target dimensions are out of range");
		return false;
	}
	render_vulkan_destroy_target(state);
	state.target_width = width;
	state.target_height = height;
	state.readback_size = (ulong)width * (ulong)height * 4;
	VulkanImageCreateInfo image_info = {
		.s_type = VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO,
		.p_next = null,
		.flags = 0,
		.image_type = VK_IMAGE_TYPE_2D,
		.format = VK_FORMAT_R8G8B8A8_UNORM,
		.extent = { .width = (uint)width, .height = (uint)height, .depth = 1 },
		.mip_levels = 1,
		.array_layers = 1,
		.samples = VK_SAMPLE_COUNT_1_BIT,
		.tiling = VK_IMAGE_TILING_OPTIMAL,
		.usage = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | VK_IMAGE_USAGE_TRANSFER_SRC_BIT,
		.sharing_mode = VK_SHARING_MODE_EXCLUSIVE,
		.queue_family_index_count = 0,
		.queue_family_indices = null,
		.initial_layout = VK_IMAGE_LAYOUT_UNDEFINED,
	};
	if (g_vk.create_image(state.device, &image_info, null, &state.image) != VK_SUCCESS)
	{
		state.image = 0;
		render_vulkan_destroy_target(state);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan target image creation failed");
		return false;
	}
	VulkanMemoryRequirements requirements;
	g_vk.get_image_memory_requirements(state.device, state.image, &requirements);
	uint type_index;
	if (!render_vulkan_find_memory_type(
		state,
		requirements.memory_type_bits,
		VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT,
		&type_index
	) && !render_vulkan_find_memory_type(state, requirements.memory_type_bits, 0, &type_index))
	{
		render_vulkan_destroy_target(state);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan target memory type is unavailable");
		return false;
	}
	VulkanMemoryAllocateInfo allocate_info = {
		.s_type = VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
		.p_next = null,
		.allocation_size = requirements.size,
		.memory_type_index = type_index,
	};
	if (g_vk.allocate_memory(state.device, &allocate_info, null, &state.image_memory) != VK_SUCCESS)
	{
		state.image_memory = 0;
		render_vulkan_destroy_target(state);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan target memory allocation failed");
		return false;
	}
	if (g_vk.bind_image_memory(state.device, state.image, state.image_memory, 0) != VK_SUCCESS)
	{
		render_vulkan_destroy_target(state);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan target memory bind failed");
		return false;
	}
	VulkanImageViewCreateInfo view_info = {
		.s_type = VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO,
		.p_next = null,
		.flags = 0,
		.image = state.image,
		.view_type = VK_IMAGE_VIEW_TYPE_2D,
		.format = VK_FORMAT_R8G8B8A8_UNORM,
		.components = {
			.r = VK_COMPONENT_SWIZZLE_IDENTITY,
			.g = VK_COMPONENT_SWIZZLE_IDENTITY,
			.b = VK_COMPONENT_SWIZZLE_IDENTITY,
			.a = VK_COMPONENT_SWIZZLE_IDENTITY,
		},
		.subresource_range = {
			.aspect_mask = VK_IMAGE_ASPECT_COLOR_BIT,
			.base_mip_level = 0,
			.level_count = 1,
			.base_array_layer = 0,
			.layer_count = 1,
		},
	};
	if (g_vk.create_image_view(state.device, &view_info, null, &state.image_view) != VK_SUCCESS)
	{
		state.image_view = 0;
		render_vulkan_destroy_target(state);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan target image view creation failed");
		return false;
	}
	VulkanFramebufferCreateInfo framebuffer_info = {
		.s_type = VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO,
		.p_next = null,
		.flags = 0,
		.render_pass = state.render_pass,
		.attachment_count = 1,
		.attachments = &state.image_view,
		.width = (uint)width,
		.height = (uint)height,
		.layers = 1,
	};
	if (g_vk.create_framebuffer(state.device, &framebuffer_info, null, &state.framebuffer) != VK_SUCCESS)
	{
		state.framebuffer = 0;
		render_vulkan_destroy_target(state);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan target framebuffer creation failed");
		return false;
	}
	if (!render_vulkan_create_buffer(
		state,
		state.readback_size,
		VK_BUFFER_USAGE_TRANSFER_DST_BIT,
		VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT,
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