module yun::render;

import vulkan;

fn RenderTexture render_vulkan_texture_create(void* ctx, RenderTextureDesc desc, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	if (state.device == (VkDevice)0)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "Vulkan backend is not initialized");
		return 0;
	}
	if (desc.format == RenderPixelFormat.RGBA16F)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan RGBA16F textures are not implemented yet");
		return 0;
	}
	if (desc.format != RenderPixelFormat.RGBA8 && desc.format != RenderPixelFormat.BGRA8
		&& desc.format != RenderPixelFormat.R8)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan texture format is unsupported");
		return 0;
	}
	VkFormat format = render_vulkan_pixel_format(desc.format);
	for (uint i = 0; i < (uint)VULKAN_MAX_TEXTURES; i++)
	{
		if (state.resources.textures[i].in_use) continue;
		VkImageUsageFlags usage = (VkImageUsageFlags)0;
		if ((desc.usage & RENDER_TEXTURE_USAGE_SAMPLED) != 0) usage |= RENDER_VK_IMAGE_USAGE_SAMPLED;
		if ((desc.usage & RENDER_TEXTURE_USAGE_TRANSFER_SRC) != 0) usage |= RENDER_VK_IMAGE_USAGE_TRANSFER_SRC;
		if ((desc.usage & RENDER_TEXTURE_USAGE_TRANSFER_DST) != 0) usage |= RENDER_VK_IMAGE_USAGE_TRANSFER_DST;
		if ((desc.usage & RENDER_TEXTURE_USAGE_RENDER_TARGET) != 0) usage |= RENDER_VK_IMAGE_USAGE_COLOR_ATTACHMENT;
		VkImageCreateInfo image_info = {
			.sType = VkStructureType.IMAGE_CREATE_INFO,
			.pNext = null,
			.flags = 0,
			.imageType = VkImageType.TYPE_2D,
			.format = format,
			.extent = { .width = (uint)desc.width, .height = (uint)desc.height, .depth = 1 },
			.mipLevels = (uint)desc.mip_levels,
			.arrayLayers = 1,
			.samples = VkSampleCountFlagBits.COUNT_1_BIT,
			.tiling = VkImageTiling.OPTIMAL,
			.usage = usage,
			.sharingMode = VkSharingMode.EXCLUSIVE,
			.queueFamilyIndexCount = 0,
			.pQueueFamilyIndices = null,
			.initialLayout = VkImageLayout.UNDEFINED,
		};
		VulkanTextureSlot slot = {
			.generation = render_next_resource_generation(),
			.in_use = true,
			.width = desc.width,
			.height = desc.height,
			.mip_levels = desc.mip_levels,
			.format = desc.format,
			.usage = desc.usage,
			.filter_linear = desc.filter_linear,
			.clamp_to_edge = desc.clamp_to_edge,
			.layout = VkImageLayout.UNDEFINED,
		};
		if (g_vk.create_image(state.device, &image_info, null, &slot.image) != VkResult.SUCCESS)
		{
			slot.image = (VkImage)0;
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan texture image creation failed");
			return 0;
		}
		VkMemoryRequirements requirements;
		g_vk.get_image_memory_requirements(state.device, slot.image, &requirements);
		uint type_index;
		if (!render_vulkan_find_memory_type(
			state,
			requirements.memoryTypeBits,
			RENDER_VK_MEMORY_DEVICE_LOCAL,
			&type_index
		) && !render_vulkan_find_memory_type(state, requirements.memoryTypeBits, (VkMemoryPropertyFlags)0, &type_index))
		{
			render_vulkan_texture_slot_destroy(state, &slot);
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan texture memory type is unavailable");
			return 0;
		}
		VkMemoryAllocateInfo allocate_info = {
			.sType = VkStructureType.MEMORY_ALLOCATE_INFO,
			.pNext = null,
			.allocationSize = requirements.size,
			.memoryTypeIndex = type_index,
		};
		if (g_vk.allocate_memory(state.device, &allocate_info, null, &slot.memory) != VkResult.SUCCESS)
		{
			slot.memory = (VkDeviceMemory)0;
			render_vulkan_texture_slot_destroy(state, &slot);
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan texture memory allocation failed");
			return 0;
		}
		if (g_vk.bind_image_memory(state.device, slot.image, slot.memory, 0) != VkResult.SUCCESS)
		{
			render_vulkan_texture_slot_destroy(state, &slot);
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan texture memory bind failed");
			return 0;
		}
		VkImageViewCreateInfo view_info = {
			.sType = VkStructureType.IMAGE_VIEW_CREATE_INFO,
			.pNext = null,
			.flags = 0,
			.image = slot.image,
			.viewType = VkImageViewType.TYPE_2D,
			.format = format,
			.components = {
				.r = VkComponentSwizzle.IDENTITY,
				.g = VkComponentSwizzle.IDENTITY,
				.b = VkComponentSwizzle.IDENTITY,
				.a = VkComponentSwizzle.IDENTITY,
			},
			.subresourceRange = {
				.aspectMask = RENDER_VK_ASPECT_COLOR,
				.baseMipLevel = 0,
				.levelCount = (uint)desc.mip_levels,
				.baseArrayLayer = 0,
				.layerCount = 1,
			},
		};
		if (g_vk.create_image_view(state.device, &view_info, null, &slot.view) != VkResult.SUCCESS)
		{
			slot.view = (VkImageView)0;
			render_vulkan_texture_slot_destroy(state, &slot);
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan texture image view creation failed");
			return 0;
		}
		if (!render_vulkan_make_sampler(
			state,
			desc.filter_linear,
			desc.clamp_to_edge,
			(uint)desc.mip_levels,
			&slot.sampler,
			error
		))
		{
			render_vulkan_texture_slot_destroy(state, &slot);
			return 0;
		}
		state.resources.textures[i] = slot;
		return render_handle_make(RENDER_HANDLE_KIND_TEXTURE, RENDER_BACKEND_TAG_VULKAN, slot.generation, i);
	}
	render_error_set(error, RenderErrorKind.LIMIT, "Vulkan texture table is full");
	return 0;
}

fn bool render_vulkan_texture_destroy(void* ctx, RenderTexture texture)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	uint index;
	if (!render_vulkan_lookup_texture(&state.resources, texture, &index)) return false;
	render_vulkan_texture_slot_destroy(state, &state.resources.textures[index]);
	return true;
}

fn bool render_vulkan_texture_upload(void* ctx, RenderTexture texture, RenderTextureUpload upload, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	if (state.device == (VkDevice)0)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "Vulkan backend is not initialized");
		return false;
	}
	uint index;
	if (!render_vulkan_lookup_texture(&state.resources, texture, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle");
		return false;
	}
	VulkanTextureSlot* slot = &state.resources.textures[index];
	if ((slot.usage & RENDER_TEXTURE_USAGE_TRANSFER_DST) == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan texture was not created for uploads");
		return false;
	}
	if (slot.mip_levels > 1 && (slot.usage & RENDER_TEXTURE_USAGE_TRANSFER_SRC) == 0)
	{
		render_error_set(
			error,
			RenderErrorKind.UNSUPPORTED,
			"Vulkan texture mip generation requires transfer source usage"
		);
		return false;
	}
	if (upload.x > slot.width - upload.width || upload.y > slot.height - upload.height)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "texture upload is out of bounds");
		return false;
	}
	if (!render_vulkan_upload_image(
		state,
		slot.image,
		&slot.layout,
		upload.x,
		upload.y,
		upload.width,
		upload.height,
		slot.width,
		slot.height,
		slot.mip_levels,
		render_vulkan_texture_rest_layout(slot.usage),
		slot.format,
		upload.pixels,
		upload.row_stride,
		error
	)) return false;
	slot.has_upload = true;
	slot.uploads++;
	state.resources.uploads++;
	return true;
}

fn bool render_vulkan_texture_readback(
	void* ctx,
	RenderTexture texture,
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
	if (!render_vulkan_lookup_texture(&state.resources, texture, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle");
		return false;
	}
	VulkanTextureSlot* slot = &state.resources.textures[index];
	if ((slot.usage & RENDER_TEXTURE_USAGE_TRANSFER_SRC) == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan texture was not created for readback");
		return false;
	}
	if (!render_vulkan_readback_image(
		state,
		slot.image,
		&slot.layout,
		slot.width,
		slot.height,
		slot.format,
		format,
		slot.has_upload,
		allocator,
		out_pixels,
		error
	)) return false;
	state.resources.texture_readbacks++;
	return true;
}

fn RenderSampler render_vulkan_sampler_create(void* ctx, RenderSamplerDesc desc, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	if (state.device == (VkDevice)0)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "Vulkan backend is not initialized");
		return 0;
	}
	for (uint i = 0; i < (uint)VULKAN_MAX_SAMPLERS; i++)
	{
		if (state.resources.samplers[i].in_use) continue;
		VkSampler sampler;
		if (!render_vulkan_make_sampler(state, desc.filter_linear, desc.clamp_to_edge, 1, &sampler, error)) return 0;
		VulkanSamplerSlot slot = {
			.generation = render_next_resource_generation(),
			.in_use = true,
			.desc = desc,
			.sampler = sampler,
		};
		state.resources.samplers[i] = slot;
		return render_handle_make(RENDER_HANDLE_KIND_SAMPLER, RENDER_BACKEND_TAG_VULKAN, slot.generation, i);
	}
	render_error_set(error, RenderErrorKind.LIMIT, "Vulkan sampler table is full");
	return 0;
}

fn bool render_vulkan_sampler_destroy(void* ctx, RenderSampler sampler)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	uint index;
	if (!render_vulkan_lookup_sampler(&state.resources, sampler, &index)) return false;
	render_vulkan_sampler_slot_destroy(state, &state.resources.samplers[index]);
	return true;
}

fn bool render_vulkan_allocate_texture_descriptor(
	VulkanOffscreenState* state,
	RenderTexture texture,
	VkDescriptorSet* out_set,
	RenderError* error
)
{
	uint index;
	if (!render_vulkan_lookup_texture(&state.resources, texture, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle in draw list");
		return false;
	}
	VulkanTextureSlot* slot = &state.resources.textures[index];
	if ((slot.usage & RENDER_TEXTURE_USAGE_SAMPLED) == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan texture was not created for sampling");
		return false;
	}
	if (!slot.has_upload || slot.layout != VkImageLayout.SHADER_READ_ONLY_OPTIMAL)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "texture has no uploaded data to sample");
		return false;
	}
	if (state.descriptor_pool == (VkDescriptorPool)0 || state.texture_set_layout == (VkDescriptorSetLayout)0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan texture descriptors are unavailable");
		return false;
	}
	VkDescriptorSetAllocateInfo allocate_info = {
		.sType = VkStructureType.DESCRIPTOR_SET_ALLOCATE_INFO,
		.pNext = null,
		.descriptorPool = state.descriptor_pool,
		.descriptorSetCount = 1,
		.pSetLayouts = &state.texture_set_layout,
	};
	VkDescriptorSet set;
	if (g_vk.allocate_descriptor_sets(state.device, &allocate_info, &set) != VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.LIMIT, "Vulkan texture descriptor set allocation failed");
		return false;
	}
	VkDescriptorImageInfo image_info = {
		.sampler = slot.sampler,
		.imageView = slot.view,
		.imageLayout = VkImageLayout.SHADER_READ_ONLY_OPTIMAL,
	};
	VkWriteDescriptorSet write = {
		.sType = VkStructureType.WRITE_DESCRIPTOR_SET,
		.pNext = null,
		.dstSet = set,
		.dstBinding = 0,
		.dstArrayElement = 0,
		.descriptorCount = 1,
		.descriptorType = VkDescriptorType.COMBINED_IMAGE_SAMPLER,
		.pImageInfo = &image_info,
		.pBufferInfo = null,
		.pTexelBufferView = null,
	};
	g_vk.update_descriptor_sets(state.device, 1, &write, 0, null);
	*out_set = set;
	return true;
}
fn bool render_vulkan_texture_live(void* ctx, RenderTexture texture)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	uint index;
	return render_vulkan_lookup_texture(&state.resources, texture, &index);
}