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

fn void render_vulkan_destroy_buffer_handles(VulkanOffscreenState* state, VkBuffer* buffer, VkDeviceMemory* memory)
{
	if (*buffer != (VkBuffer)0 && g_vk.destroy_buffer != null)
	{
		g_vk.destroy_buffer(state.device, *buffer, null);
	}
	if (*memory != (VkDeviceMemory)0 && g_vk.free_memory != null)
	{
		g_vk.free_memory(state.device, *memory, null);
	}
	*buffer = (VkBuffer)0;
	*memory = (VkDeviceMemory)0;
}

fn bool render_vulkan_create_buffer(
	VulkanOffscreenState* state,
	ulong size,
	uint usage,
	uint memory_flags,
	VkBuffer* out_buffer,
	VkDeviceMemory* out_memory,
	RenderError* error
)
{
	*out_buffer = (VkBuffer)0;
	*out_memory = (VkDeviceMemory)0;
	VkBufferCreateInfo info = {
		.sType = VkStructureType.BUFFER_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.size = size,
		.usage = usage,
		.sharingMode = VkSharingMode.EXCLUSIVE,
		.queueFamilyIndexCount = 0,
		.pQueueFamilyIndices = null,
	};
	VkBuffer buffer;
	if (g_vk.create_buffer(state.device, &info, null, &buffer) != VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan buffer creation failed");
		return false;
	}
	VkMemoryRequirements requirements;
	g_vk.get_buffer_memory_requirements(state.device, buffer, &requirements);
	uint type_index;
	if (!render_vulkan_find_memory_type(state, requirements.memoryTypeBits, memory_flags, &type_index))
	{
		g_vk.destroy_buffer(state.device, buffer, null);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan buffer memory type is unavailable");
		return false;
	}
	VkMemoryAllocateInfo allocate_info = {
		.sType = VkStructureType.MEMORY_ALLOCATE_INFO,
		.pNext = null,
		.allocationSize = requirements.size,
		.memoryTypeIndex = type_index,
	};
	VkDeviceMemory memory;
	if (g_vk.allocate_memory(state.device, &allocate_info, null, &memory) != VkResult.SUCCESS)
	{
		g_vk.destroy_buffer(state.device, buffer, null);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan buffer memory allocation failed");
		return false;
	}
	if (g_vk.bind_buffer_memory(state.device, buffer, memory, 0) != VkResult.SUCCESS)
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
	if (state.readback_buffer != (VkBuffer)0 && g_vk.destroy_buffer != null)
	{
		g_vk.destroy_buffer(state.device, state.readback_buffer, null);
	}
	if (state.readback_memory != (VkDeviceMemory)0 && g_vk.free_memory != null)
	{
		g_vk.free_memory(state.device, state.readback_memory, null);
	}
	if (state.framebuffer != (VkFramebuffer)0 && g_vk.destroy_framebuffer != null)
	{
		g_vk.destroy_framebuffer(state.device, state.framebuffer, null);
	}
	if (state.image_view != (VkImageView)0 && g_vk.destroy_image_view != null)
	{
		g_vk.destroy_image_view(state.device, state.image_view, null);
	}
	if (state.image != (VkImage)0 && g_vk.destroy_image != null)
	{
		g_vk.destroy_image(state.device, state.image, null);
	}
	if (state.image_memory != (VkDeviceMemory)0 && g_vk.free_memory != null)
	{
		g_vk.free_memory(state.device, state.image_memory, null);
	}
	state.readback_buffer = (VkBuffer)0;
	state.readback_memory = (VkDeviceMemory)0;
	state.framebuffer = (VkFramebuffer)0;
	state.image_view = (VkImageView)0;
	state.image = (VkImage)0;
	state.image_memory = (VkDeviceMemory)0;
	state.readback_size = 0;
	state.target_configured = false;
	state.has_frame = false;
}

fn bool render_vulkan_configure_target(void* ctx, int width, int height, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	render_error_clear(error);
	if (state.device == (VkDevice)0)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "Vulkan backend is not initialized");
		return false;
	}
	if (state.window.windowed)
	{
		render_error_set(
			error,
			RenderErrorKind.UNSUPPORTED,
			"Vulkan offscreen targets are unavailable in windowed mode"
		);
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
	VkImageCreateInfo image_info = {
		.sType = VkStructureType.IMAGE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.imageType = VkImageType.TYPE_2D,
		.format = VkFormat.R8G8B8A8_UNORM,
		.extent = { .width = (uint)width, .height = (uint)height, .depth = 1 },
		.mipLevels = 1,
		.arrayLayers = 1,
		.samples = VkSampleCountFlagBits.COUNT_1_BIT,
		.tiling = VkImageTiling.OPTIMAL,
		.usage = RENDER_VK_IMAGE_USAGE_TARGET,
		.sharingMode = VkSharingMode.EXCLUSIVE,
		.queueFamilyIndexCount = 0,
		.pQueueFamilyIndices = null,
		.initialLayout = VkImageLayout.UNDEFINED,
	};
	if (g_vk.create_image(state.device, &image_info, null, &state.image) != VkResult.SUCCESS)
	{
		state.image = (VkImage)0;
		render_vulkan_destroy_target(state);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan target image creation failed");
		return false;
	}
	VkMemoryRequirements requirements;
	g_vk.get_image_memory_requirements(state.device, state.image, &requirements);
	uint type_index;
	if (!render_vulkan_find_memory_type(
		state,
		requirements.memoryTypeBits,
		RENDER_VK_MEMORY_DEVICE_LOCAL,
		&type_index
	) && !render_vulkan_find_memory_type(state, requirements.memoryTypeBits, (VkMemoryPropertyFlags)0, &type_index))
	{
		render_vulkan_destroy_target(state);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan target memory type is unavailable");
		return false;
	}
	VkMemoryAllocateInfo allocate_info = {
		.sType = VkStructureType.MEMORY_ALLOCATE_INFO,
		.pNext = null,
		.allocationSize = requirements.size,
		.memoryTypeIndex = type_index,
	};
	if (g_vk.allocate_memory(state.device, &allocate_info, null, &state.image_memory) != VkResult.SUCCESS)
	{
		state.image_memory = (VkDeviceMemory)0;
		render_vulkan_destroy_target(state);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan target memory allocation failed");
		return false;
	}
	if (g_vk.bind_image_memory(state.device, state.image, state.image_memory, 0) != VkResult.SUCCESS)
	{
		render_vulkan_destroy_target(state);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan target memory bind failed");
		return false;
	}
	VkImageViewCreateInfo view_info = {
		.sType = VkStructureType.IMAGE_VIEW_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.image = state.image,
		.viewType = VkImageViewType.TYPE_2D,
		.format = VkFormat.R8G8B8A8_UNORM,
		.components = {
			.r = VkComponentSwizzle.IDENTITY,
			.g = VkComponentSwizzle.IDENTITY,
			.b = VkComponentSwizzle.IDENTITY,
			.a = VkComponentSwizzle.IDENTITY,
		},
		.subresourceRange = {
			.aspectMask = RENDER_VK_ASPECT_COLOR,
			.baseMipLevel = 0,
			.levelCount = 1,
			.baseArrayLayer = 0,
			.layerCount = 1,
		},
	};
	if (g_vk.create_image_view(state.device, &view_info, null, &state.image_view) != VkResult.SUCCESS)
	{
		state.image_view = (VkImageView)0;
		render_vulkan_destroy_target(state);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan target image view creation failed");
		return false;
	}
	VkFramebufferCreateInfo framebuffer_info = {
		.sType = VkStructureType.FRAMEBUFFER_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.renderPass = state.renderPass,
		.attachmentCount = 1,
		.pAttachments = &state.image_view,
		.width = (uint)width,
		.height = (uint)height,
		.layers = 1,
	};
	if (g_vk.create_framebuffer(state.device, &framebuffer_info, null, &state.framebuffer) != VkResult.SUCCESS)
	{
		state.framebuffer = (VkFramebuffer)0;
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

fn bool render_vulkan_create_render_pass(VulkanOffscreenState* state, RenderError* error)
{
	VkAttachmentDescription attachment = {
		.flags = 0,
		.format = VkFormat.R8G8B8A8_UNORM,
		.samples = VkSampleCountFlagBits.COUNT_1_BIT,
		.loadOp = VkAttachmentLoadOp.CLEAR,
		.storeOp = VkAttachmentStoreOp.STORE,
		.stencilLoadOp = VkAttachmentLoadOp.DONT_CARE,
		.stencilStoreOp = VkAttachmentStoreOp.DONT_CARE,
		.initialLayout = VkImageLayout.UNDEFINED,
		.finalLayout = VkImageLayout.TRANSFER_SRC_OPTIMAL,
	};
	VkAttachmentReference color_reference = {
		.attachment = 0,
		.layout = VkImageLayout.COLOR_ATTACHMENT_OPTIMAL,
	};
	VkSubpassDescription subpass = {
		.flags = 0,
		.pipelineBindPoint = VkPipelineBindPoint.GRAPHICS,
		.inputAttachmentCount = 0,
		.pInputAttachments = null,
		.colorAttachmentCount = 1,
		.pColorAttachments = &color_reference,
		.pResolveAttachments = null,
		.pDepthStencilAttachment = null,
		.preserveAttachmentCount = 0,
		.pPreserveAttachments = null,
	};
	VkSubpassDependency[2] dependencies = {
		{
			.srcSubpass = vk::VK_SUBPASS_EXTERNAL,
			.dstSubpass = 0,
			.srcStageMask = RENDER_VK_STAGE_TOP,
			.dstStageMask = RENDER_VK_STAGE_COLOR_OUTPUT,
			.srcAccessMask = (VkAccessFlags)0,
			.dstAccessMask = RENDER_VK_ACCESS_COLOR_WRITE,
			.dependencyFlags = 0,
		},
		{
			.srcSubpass = 0,
			.dstSubpass = vk::VK_SUBPASS_EXTERNAL,
			.srcStageMask = RENDER_VK_STAGE_COLOR_OUTPUT,
			.dstStageMask = RENDER_VK_STAGE_TRANSFER,
			.srcAccessMask = RENDER_VK_ACCESS_COLOR_WRITE,
			.dstAccessMask = RENDER_VK_ACCESS_TRANSFER_READ,
			.dependencyFlags = 0,
		},
	};
	VkRenderPassCreateInfo info = {
		.sType = VkStructureType.RENDER_PASS_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.attachmentCount = 1,
		.pAttachments = &attachment,
		.subpassCount = 1,
		.pSubpasses = &subpass,
		.dependencyCount = 2,
		.pDependencies = &dependencies[0],
	};
	VkResult result = g_vk.create_render_pass(state.device, &info, null, &state.renderPass);
	if (result != VkResult.SUCCESS)
	{
		state.renderPass = (VkRenderPass)0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan render pass creation failed");
		return false;
	}
	return true;
}

fn void render_vulkan_target_slot_destroy(VulkanOffscreenState* state, VulkanTargetSlot* slot)
{
	if (slot.pipeline != (VkPipeline)0 && g_vk.destroy_pipeline != null)
	{
		g_vk.destroy_pipeline(state.device, slot.pipeline, null);
	}
	render_vulkan_destroy_material_pipelines(
		state,
		&slot.material_rounded_pipeline,
		&slot.material_inner_shadow_pipeline,
		&slot.material_glass_pipeline
	);
	render_vulkan_destroy_pipeline_handle(state, &slot.line_pipeline);
	render_vulkan_destroy_pipeline_handle(state, &slot.textured_pipeline);
	render_vulkan_destroy_pipeline_handle(state, &slot.text_pipeline);
	if (slot.framebuffer != (VkFramebuffer)0 && g_vk.destroy_framebuffer != null)
	{
		g_vk.destroy_framebuffer(state.device, slot.framebuffer, null);
	}
	if (slot.render_pass != (VkRenderPass)0 && g_vk.destroy_render_pass != null)
	{
		g_vk.destroy_render_pass(state.device, slot.render_pass, null);
	}
	if (slot.view != (VkImageView)0 && g_vk.destroy_image_view != null)
	{
		g_vk.destroy_image_view(state.device, slot.view, null);
	}
	if (slot.depth_view != (VkImageView)0 && g_vk.destroy_image_view != null)
	{
		g_vk.destroy_image_view(state.device, slot.depth_view, null);
	}
	if (slot.image != (VkImage)0 && g_vk.destroy_image != null)
	{
		g_vk.destroy_image(state.device, slot.image, null);
	}
	if (slot.depth_image != (VkImage)0 && g_vk.destroy_image != null)
	{
		g_vk.destroy_image(state.device, slot.depth_image, null);
	}
	if (slot.memory != (VkDeviceMemory)0 && g_vk.free_memory != null)
	{
		g_vk.free_memory(state.device, slot.memory, null);
	}
	if (slot.depth_memory != (VkDeviceMemory)0 && g_vk.free_memory != null)
	{
		g_vk.free_memory(state.device, slot.depth_memory, null);
	}
	*slot = { };
}