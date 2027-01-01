module yun::render;

import vulkan;

const int VULKAN_MAX_TEXTURES       = 64;
const int VULKAN_MAX_SAMPLERS       = 32;
const int VULKAN_MAX_BUFFERS        = 32;
const int VULKAN_MAX_RENDER_TARGETS = 16;
const usz VULKAN_MAX_BUFFER_SIZE    = 64 * 1024 * 1024;

struct VulkanTextureSlot
{
	uint generation;
	bool in_use;
	bool has_upload;
	int width;
	int height;
	int mip_levels;
	RenderPixelFormat format;
	uint usage;
	bool filter_linear;
	bool clamp_to_edge;
	ulong uploads;
	VkImage image;
	VkImageView view;
	VkDeviceMemory memory;
	VkSampler sampler;
	VkImageLayout layout;
}

struct VulkanSamplerSlot
{
	uint generation;
	bool in_use;
	RenderSamplerDesc desc;
	VkSampler sampler;
}

struct VulkanBufferSlot
{
	uint generation;
	bool in_use;
	usz size;
	RenderBufferKind kind;
	RenderMemoryKind memory;
	VkBuffer buffer;
	VkDeviceMemory memory_handle;
	ulong writes;
}

struct VulkanMaterialSlot
{
	uint generation;
	bool in_use;
	RenderMaterialKind kind;
	RenderMaterialParams params;
}

struct VulkanTargetSlot
{
	uint generation;
	bool in_use;
	bool has_frame;
	RenderTargetDesc desc;
	RenderPixelFormat color_format;
	VkFormat format;
	VkImage image;
	VkDeviceMemory memory;
	VkImageView view;
	VkImage depth_image;
	VkDeviceMemory depth_memory;
	VkImageView depth_view;
	VkRenderPass render_pass;
	VkFramebuffer framebuffer;
	VkPipeline pipeline;
	VkPipeline line_pipeline;
	VkPipeline textured_pipeline;
	VkPipeline text_pipeline;
	VkPipeline material_rounded_pipeline;
	VkPipeline material_inner_shadow_pipeline;
	VkPipeline material_glass_pipeline;
	VkImageLayout layout;
	ulong frames;
}

struct VulkanResources
{
	VulkanTextureSlot[VULKAN_MAX_TEXTURES] textures;
	VulkanSamplerSlot[VULKAN_MAX_SAMPLERS] samplers;
	VulkanBufferSlot[VULKAN_MAX_BUFFERS] buffers;
	VulkanTargetSlot[VULKAN_MAX_RENDER_TARGETS] targets;
	VulkanMaterialSlot[RENDER_MAX_MATERIALS] materials;
	ulong uploads;
	ulong texture_readbacks;
	ulong buffer_writes;
	ulong target_readbacks;
	ulong material_created;
	ulong material_destroyed;
	ulong material_updates;
	ulong material_draws;
	ulong material_glass_failures;
}

fn bool render_vulkan_lookup_texture(VulkanResources* resources, RenderTexture handle, uint* out_index)
{
	if (handle == 0 || render_handle_kind(handle) != RENDER_HANDLE_KIND_TEXTURE) return false;
	if (render_handle_backend(handle) != RENDER_BACKEND_TAG_VULKAN) return false;
	uint index = render_handle_index(handle);
	if (index >= (uint)VULKAN_MAX_TEXTURES) return false;
	VulkanTextureSlot* slot = &resources.textures[index];
	if (!slot.in_use || slot.generation != render_handle_generation(handle)) return false;
	if (out_index != null) *out_index = index;
	return true;
}

fn bool render_vulkan_lookup_sampler(VulkanResources* resources, RenderSampler handle, uint* out_index)
{
	if (handle == 0 || render_handle_kind(handle) != RENDER_HANDLE_KIND_SAMPLER) return false;
	if (render_handle_backend(handle) != RENDER_BACKEND_TAG_VULKAN) return false;
	uint index = render_handle_index(handle);
	if (index >= (uint)VULKAN_MAX_SAMPLERS) return false;
	VulkanSamplerSlot* slot = &resources.samplers[index];
	if (!slot.in_use || slot.generation != render_handle_generation(handle)) return false;
	if (out_index != null) *out_index = index;
	return true;
}

fn bool render_vulkan_lookup_buffer(VulkanResources* resources, RenderBuffer handle, uint* out_index)
{
	if (handle == 0 || render_handle_kind(handle) != RENDER_HANDLE_KIND_BUFFER) return false;
	if (render_handle_backend(handle) != RENDER_BACKEND_TAG_VULKAN) return false;
	uint index = render_handle_index(handle);
	if (index >= (uint)VULKAN_MAX_BUFFERS) return false;
	VulkanBufferSlot* slot = &resources.buffers[index];
	if (!slot.in_use || slot.generation != render_handle_generation(handle)) return false;
	if (out_index != null) *out_index = index;
	return true;
}

fn bool render_vulkan_lookup_target(VulkanResources* resources, RenderTarget handle, uint* out_index)
{
	if (handle == 0 || render_handle_kind(handle) != RENDER_HANDLE_KIND_TARGET) return false;
	if (render_handle_backend(handle) != RENDER_BACKEND_TAG_VULKAN) return false;
	uint index = render_handle_index(handle);
	if (index >= (uint)VULKAN_MAX_RENDER_TARGETS) return false;
	VulkanTargetSlot* slot = &resources.targets[index];
	if (!slot.in_use || slot.generation != render_handle_generation(handle)) return false;
	if (out_index != null) *out_index = index;
	return true;
}

fn void render_vulkan_texture_slot_destroy(VulkanOffscreenState* state, VulkanTextureSlot* slot)
{
	if (slot.sampler != (VkSampler)0 && g_vk.destroy_sampler != null)
	{
		g_vk.destroy_sampler(state.device, slot.sampler, null);
	}
	if (slot.view != (VkImageView)0 && g_vk.destroy_image_view != null)
	{
		g_vk.destroy_image_view(state.device, slot.view, null);
	}
	if (slot.image != (VkImage)0 && g_vk.destroy_image != null)
	{
		g_vk.destroy_image(state.device, slot.image, null);
	}
	if (slot.memory != (VkDeviceMemory)0 && g_vk.free_memory != null)
	{
		g_vk.free_memory(state.device, slot.memory, null);
	}
	*slot = { };
}

fn void render_vulkan_sampler_slot_destroy(VulkanOffscreenState* state, VulkanSamplerSlot* slot)
{
	if (slot.sampler != (VkSampler)0 && g_vk.destroy_sampler != null)
	{
		g_vk.destroy_sampler(state.device, slot.sampler, null);
	}
	*slot = { };
}

fn void render_vulkan_buffer_slot_destroy(VulkanOffscreenState* state, VulkanBufferSlot* slot)
{
	if (slot.buffer != (VkBuffer)0 && g_vk.destroy_buffer != null)
	{
		g_vk.destroy_buffer(state.device, slot.buffer, null);
	}
	if (slot.memory_handle != (VkDeviceMemory)0 && g_vk.free_memory != null)
	{
		g_vk.free_memory(state.device, slot.memory_handle, null);
	}
	*slot = { };
}

fn void render_vulkan_resources_cleanup(VulkanOffscreenState* state)
{
	for (int i = 0; i < VULKAN_MAX_TEXTURES; i++)
	{
		if (state.resources.textures[i].in_use) render_vulkan_texture_slot_destroy(state, &state.resources.textures[i]);
	}
	for (int i = 0; i < VULKAN_MAX_SAMPLERS; i++)
	{
		if (state.resources.samplers[i].in_use) render_vulkan_sampler_slot_destroy(state, &state.resources.samplers[i]);
	}
	for (int i = 0; i < VULKAN_MAX_BUFFERS; i++)
	{
		if (state.resources.buffers[i].in_use) render_vulkan_buffer_slot_destroy(state, &state.resources.buffers[i]);
	}
	for (int i = 0; i < VULKAN_MAX_RENDER_TARGETS; i++)
	{
		if (state.resources.targets[i].in_use) render_vulkan_target_slot_destroy(state, &state.resources.targets[i]);
	}
	state.resources = { };
}

fn bool render_vulkan_make_sampler(
	VulkanOffscreenState* state,
	bool filter_linear,
	bool clamp_to_edge,
	uint mip_levels,
	VkSampler* out_sampler,
	RenderError* error
)
{
	VkFilter filter           = filter_linear ? VkFilter.LINEAR : VkFilter.NEAREST;
	VkSamplerAddressMode mode = clamp_to_edge ? VkSamplerAddressMode.CLAMP_TO_EDGE : VkSamplerAddressMode.REPEAT;
	VkSamplerCreateInfo info = {
		.sType = VkStructureType.SAMPLER_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.magFilter = filter,
		.minFilter = filter,
		.mipmapMode = filter_linear ? VkSamplerMipmapMode.LINEAR : VkSamplerMipmapMode.NEAREST,
		.addressModeU = mode,
		.addressModeV = mode,
		.addressModeW = mode,
		.mipLodBias = 0.0f,
		.anisotropyEnable = 0,
		.maxAnisotropy = 1.0f,
		.compareEnable = 0,
		.compareOp = VkCompareOp.ALWAYS,
		.minLod = 0.0f,
		.maxLod = (float)mip_levels,
		.borderColor = VkBorderColor.FLOAT_OPAQUE_BLACK,
		.unnormalizedCoordinates = 0,
	};
	VkSampler sampler;
	if (g_vk.create_sampler(state.device, &info, null, &sampler) != VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan sampler creation failed");
		return false;
	}
	*out_sampler = sampler;
	return true;
}