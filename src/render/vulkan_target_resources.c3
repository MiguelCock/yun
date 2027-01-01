module yun::render;

import vulkan;

fn void render_vulkan_target_slot_destroy(VulkanOffscreenState* state, VulkanTargetSlot* slot)
{
	if (slot.pipeline != (VkPipeline)0 && g_vk.destroy_pipeline != null)
	{
		g_vk.destroy_pipeline(state.device, slot.pipeline, null);
	}
	render_vulkan_destroy_material_pipelines(
		state,
		&slot.material_rounded_pipeline,
		&slot.material_inner_shadow_pipeline
	);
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

fn bool render_vulkan_alloc_image_memory(
	VulkanOffscreenState* state,
	VkImage image,
	VkDeviceMemory* out_memory,
	RenderError* error
)
{
	VkMemoryRequirements requirements;
	g_vk.get_image_memory_requirements(state.device, image, &requirements);
	uint type_index;
	if (!render_vulkan_find_memory_type(
		state,
		requirements.memoryTypeBits,
		RENDER_VK_MEMORY_DEVICE_LOCAL,
		&type_index
	) && !render_vulkan_find_memory_type(state, requirements.memoryTypeBits, (VkMemoryPropertyFlags)0, &type_index))
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan image memory type is unavailable");
		return false;
	}
	VkMemoryAllocateInfo allocate_info = {
		.sType = VkStructureType.MEMORY_ALLOCATE_INFO,
		.pNext = null,
		.allocationSize = requirements.size,
		.memoryTypeIndex = type_index,
	};
	if (g_vk.allocate_memory(state.device, &allocate_info, null, out_memory) != VkResult.SUCCESS)
	{
		*out_memory = (VkDeviceMemory)0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan image memory allocation failed");
		return false;
	}
	if (g_vk.bind_image_memory(state.device, image, *out_memory, 0) != VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan image memory bind failed");
		return false;
	}
	return true;
}

fn bool render_vulkan_create_target_pass(
	VulkanOffscreenState* state,
	RenderTargetDesc desc,
	VkRenderPass* out_pass,
	RenderError* error
)
{
	bool has_depth = desc.depth_format == RenderPixelFormat.DEPTH24_STENCIL8;
	VkAttachmentDescription[2] attachments;
	attachments[0] = {
		.flags = 0,
		.format = render_vulkan_pixel_format(desc.color_format),
		.samples = VkSampleCountFlagBits.COUNT_1_BIT,
		.loadOp = VkAttachmentLoadOp.CLEAR,
		.storeOp = VkAttachmentStoreOp.STORE,
		.stencilLoadOp = VkAttachmentLoadOp.DONT_CARE,
		.stencilStoreOp = VkAttachmentStoreOp.DONT_CARE,
		.initialLayout = VkImageLayout.UNDEFINED,
		.finalLayout = VkImageLayout.TRANSFER_SRC_OPTIMAL,
	};
	if (has_depth)
	{
		attachments[1] = {
			.flags = 0,
			.format = VkFormat.D24_UNORM_S8_UINT,
			.samples = VkSampleCountFlagBits.COUNT_1_BIT,
			.loadOp = VkAttachmentLoadOp.CLEAR,
			.storeOp = VkAttachmentStoreOp.DONT_CARE,
			.stencilLoadOp = VkAttachmentLoadOp.DONT_CARE,
			.stencilStoreOp = VkAttachmentStoreOp.DONT_CARE,
			.initialLayout = VkImageLayout.UNDEFINED,
			.finalLayout = VkImageLayout.DEPTH_STENCIL_ATTACHMENT_OPTIMAL,
		};
	}
	VkAttachmentReference color_reference = {
		.attachment = 0,
		.layout = VkImageLayout.COLOR_ATTACHMENT_OPTIMAL,
	};
	VkAttachmentReference depth_reference = {
		.attachment = 1,
		.layout = VkImageLayout.DEPTH_STENCIL_ATTACHMENT_OPTIMAL,
	};
	VkSubpassDescription subpass = {
		.flags = 0,
		.pipelineBindPoint = VkPipelineBindPoint.GRAPHICS,
		.inputAttachmentCount = 0,
		.pInputAttachments = null,
		.colorAttachmentCount = 1,
		.pColorAttachments = &color_reference,
		.pResolveAttachments = null,
		.pDepthStencilAttachment = has_depth ? &depth_reference : null,
		.preserveAttachmentCount = 0,
		.pPreserveAttachments = null,
	};
	VkSubpassDependency[2] dependencies = {
		{
			.srcSubpass = vulkan::vk::VK_SUBPASS_EXTERNAL,
			.dstSubpass = 0,
			.srcStageMask = RENDER_VK_STAGE_TOP,
			.dstStageMask = RENDER_VK_STAGE_COLOR_OUTPUT | RENDER_VK_STAGE_EARLY_DEPTH,
			.srcAccessMask = RENDER_VK_ACCESS_NONE,
			.dstAccessMask = RENDER_VK_ACCESS_COLOR_WRITE | RENDER_VK_ACCESS_DEPTH_WRITE,
			.dependencyFlags = 0,
		},
		{
			.srcSubpass = 0,
			.dstSubpass = vulkan::vk::VK_SUBPASS_EXTERNAL,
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
		.attachmentCount = has_depth ? 2u : 1u,
		.pAttachments = &attachments[0],
		.subpassCount = 1,
		.pSubpasses = &subpass,
		.dependencyCount = 2,
		.pDependencies = &dependencies[0],
	};
	if (g_vk.create_render_pass(state.device, &info, null, out_pass) != VkResult.SUCCESS)
	{
		*out_pass = (VkRenderPass)0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan render target render pass creation failed");
		return false;
	}
	return true;
}

fn bool render_vulkan_target_build(
	VulkanOffscreenState* state,
	RenderTargetDesc desc,
	VulkanTargetSlot* out_slot,
	RenderError* error
)
{
	*out_slot = { };
	out_slot.desc = desc;
	out_slot.color_format = desc.color_format;
	out_slot.format = render_vulkan_pixel_format(desc.color_format);
	out_slot.layout = VkImageLayout.UNDEFINED;
	VkImageCreateInfo image_info = {
		.sType = VkStructureType.IMAGE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.imageType = VkImageType.TYPE_2D,
		.format = out_slot.format,
		.extent = { .width = (uint)desc.width, .height = (uint)desc.height, .depth = 1 },
		.mipLevels = 1,
		.arrayLayers = 1,
		.samples = VkSampleCountFlagBits.COUNT_1_BIT,
		.tiling = VkImageTiling.OPTIMAL,
		.usage = RENDER_VK_IMAGE_USAGE_TARGET_TEXTURE,
		.sharingMode = VkSharingMode.EXCLUSIVE,
		.queueFamilyIndexCount = 0,
		.pQueueFamilyIndices = null,
		.initialLayout = VkImageLayout.UNDEFINED,
	};
	if (g_vk.create_image(state.device, &image_info, null, &out_slot.image) != VkResult.SUCCESS)
	{
		out_slot.image = (VkImage)0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan render target image creation failed");
		render_vulkan_target_slot_destroy(state, out_slot);
		return false;
	}
	if (!render_vulkan_alloc_image_memory(state, out_slot.image, &out_slot.memory, error))
	{
		render_vulkan_target_slot_destroy(state, out_slot);
		return false;
	}
	VkImageViewCreateInfo view_info = {
		.sType = VkStructureType.IMAGE_VIEW_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.image = out_slot.image,
		.viewType = VkImageViewType.TYPE_2D,
		.format = out_slot.format,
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
	if (g_vk.create_image_view(state.device, &view_info, null, &out_slot.view) != VkResult.SUCCESS)
	{
		out_slot.view = (VkImageView)0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan render target image view creation failed");
		render_vulkan_target_slot_destroy(state, out_slot);
		return false;
	}
	bool has_depth = desc.depth_format == RenderPixelFormat.DEPTH24_STENCIL8;
	if (has_depth)
	{
		VkImageCreateInfo depth_info = {
			.sType = VkStructureType.IMAGE_CREATE_INFO,
			.pNext = null,
			.flags = 0,
			.imageType = VkImageType.TYPE_2D,
			.format = VkFormat.D24_UNORM_S8_UINT,
			.extent = { .width = (uint)desc.width, .height = (uint)desc.height, .depth = 1 },
			.mipLevels = 1,
			.arrayLayers = 1,
			.samples = VkSampleCountFlagBits.COUNT_1_BIT,
			.tiling = VkImageTiling.OPTIMAL,
			.usage = RENDER_VK_IMAGE_USAGE_DEPTH_STENCIL,
			.sharingMode = VkSharingMode.EXCLUSIVE,
			.queueFamilyIndexCount = 0,
			.pQueueFamilyIndices = null,
			.initialLayout = VkImageLayout.UNDEFINED,
		};
		if (g_vk.create_image(state.device, &depth_info, null, &out_slot.depth_image) != VkResult.SUCCESS)
		{
			out_slot.depth_image = (VkImage)0;
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan depth target image creation failed");
			render_vulkan_target_slot_destroy(state, out_slot);
			return false;
		}
		if (!render_vulkan_alloc_image_memory(state, out_slot.depth_image, &out_slot.depth_memory, error))
		{
			render_vulkan_target_slot_destroy(state, out_slot);
			return false;
		}
		VkImageViewCreateInfo depth_view_info = {
			.sType = VkStructureType.IMAGE_VIEW_CREATE_INFO,
			.pNext = null,
			.flags = 0,
			.image = out_slot.depth_image,
			.viewType = VkImageViewType.TYPE_2D,
			.format = VkFormat.D24_UNORM_S8_UINT,
			.components = {
				.r = VkComponentSwizzle.IDENTITY,
				.g = VkComponentSwizzle.IDENTITY,
				.b = VkComponentSwizzle.IDENTITY,
				.a = VkComponentSwizzle.IDENTITY,
			},
			.subresourceRange = {
				.aspectMask = RENDER_VK_ASPECT_DEPTH_STENCIL,
				.baseMipLevel = 0,
				.levelCount = 1,
				.baseArrayLayer = 0,
				.layerCount = 1,
			},
		};
		if (g_vk.create_image_view(state.device, &depth_view_info, null, &out_slot.depth_view) != VkResult.SUCCESS)
		{
			out_slot.depth_view = (VkImageView)0;
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan depth target view creation failed");
			render_vulkan_target_slot_destroy(state, out_slot);
			return false;
		}
	}
	if (!render_vulkan_create_target_pass(state, desc, &out_slot.render_pass, error))
	{
		render_vulkan_target_slot_destroy(state, out_slot);
		return false;
	}
	VkImageView[2] attachments = { out_slot.view, out_slot.depth_view };
	VkFramebufferCreateInfo framebuffer_info = {
		.sType = VkStructureType.FRAMEBUFFER_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.renderPass = out_slot.render_pass,
		.attachmentCount = has_depth ? 2u : 1u,
		.pAttachments = &attachments[0],
		.width = (uint)desc.width,
		.height = (uint)desc.height,
		.layers = 1,
	};
	if (g_vk.create_framebuffer(state.device, &framebuffer_info, null, &out_slot.framebuffer) != VkResult.SUCCESS)
	{
		out_slot.framebuffer = (VkFramebuffer)0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan render target framebuffer creation failed");
		render_vulkan_target_slot_destroy(state, out_slot);
		return false;
	}
	if (!render_vulkan_create_graphics_pipeline(state, out_slot.render_pass, has_depth, &out_slot.pipeline, error))
	{
		render_vulkan_target_slot_destroy(state, out_slot);
		return false;
	}
	if (!render_vulkan_create_textured_pipeline(
		state,
		out_slot.render_pass,
		has_depth,
		&out_slot.textured_pipeline,
		error
	))
	{
		render_vulkan_target_slot_destroy(state, out_slot);
		return false;
	}
	if (!render_vulkan_create_text_pipeline(state, out_slot.render_pass, has_depth, &out_slot.text_pipeline, error))
	{
		render_vulkan_target_slot_destroy(state, out_slot);
		return false;
	}
	if (!render_vulkan_create_material_pipelines(
		state,
		out_slot.render_pass,
		has_depth,
		&out_slot.material_rounded_pipeline,
		&out_slot.material_inner_shadow_pipeline,
		error
	))
	{
		render_vulkan_target_slot_destroy(state, out_slot);
		return false;
	}
	return true;
}

fn bool render_vulkan_validate_target_desc(RenderTargetDesc desc, RenderError* error)
{
	if (desc.color_format != RenderPixelFormat.RGBA8 && desc.color_format != RenderPixelFormat.BGRA8)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan render target color format is unsupported");
		return false;
	}
	return true;
}

fn RenderTarget render_vulkan_target_create(void* ctx, RenderTargetDesc desc, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	if (state.device == (VkDevice)0)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "Vulkan backend is not initialized");
		return 0;
	}
	if (!render_vulkan_validate_target_desc(desc, error)) return 0;
	for (uint i = 0; i < (uint)VULKAN_MAX_RENDER_TARGETS; i++)
	{
		if (state.resources.targets[i].in_use) continue;
		VulkanTargetSlot slot;
		if (!render_vulkan_target_build(state, desc, &slot, error)) return 0;
		slot.generation = render_next_resource_generation();
		slot.in_use = true;
		state.resources.targets[i] = slot;
		return render_handle_make(RENDER_HANDLE_KIND_TARGET, RENDER_BACKEND_TAG_VULKAN, slot.generation, i);
	}
	render_error_set(error, RenderErrorKind.LIMIT, "Vulkan render target table is full");
	return 0;
}

fn bool render_vulkan_target_destroy(void* ctx, RenderTarget target)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	uint index;
	if (!render_vulkan_lookup_target(&state.resources, target, &index)) return false;
	render_vulkan_target_slot_destroy(state, &state.resources.targets[index]);
	return true;
}

fn bool render_vulkan_target_reconfigure(void* ctx, RenderTarget target, RenderTargetDesc desc, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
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
	if (!render_vulkan_validate_target_desc(desc, error)) return false;
	VulkanTargetSlot replacement;
	if (!render_vulkan_target_build(state, desc, &replacement, error)) return false;
	VulkanTargetSlot* slot = &state.resources.targets[index];
	uint generation        = slot.generation;
	render_vulkan_target_slot_destroy(state, slot);
	replacement.generation = generation;
	replacement.in_use = true;
	*slot = replacement;
	return true;
}

fn bool render_vulkan_target_resize(void* ctx, RenderTarget target, int width, int height, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	uint index;
	if (!render_vulkan_lookup_target(&state.resources, target, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid render target handle");
		return false;
	}
	RenderTargetDesc desc = state.resources.targets[index].desc;
	desc.width = width;
	desc.height = height;
	return render_vulkan_target_reconfigure(ctx, target, desc, error);
}

fn bool render_vulkan_target_readback(
	void* ctx,
	RenderTarget target,
	RenderPixelFormat format,
	Allocator allocator,
	char[]* out_pixels,
	RenderError* error
)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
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
	VulkanTargetSlot* slot = &state.resources.targets[index];
	if (!render_vulkan_readback_image(
		state,
		slot.image,
		&slot.layout,
		slot.desc.width,
		slot.desc.height,
		slot.color_format,
		format,
		slot.has_frame,
		allocator,
		out_pixels,
		error
	)) return false;
	state.resources.target_readbacks++;
	return true;
}