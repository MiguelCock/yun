module yun::render;

import vulkan;

alias VkSurfaceKHR = uptr;
alias VkSwapchainKHR = uptr;
alias VkSwapchainCreateFlagsKHR = VkFlags;
alias VkSurfaceTransformFlagsKHR = VkFlags;
alias VkCompositeAlphaFlagsKHR = VkFlags;

const VkStructureType RENDER_VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR = (VkStructureType)1000001000;
const VkStructureType RENDER_VK_STRUCTURE_TYPE_PRESENT_INFO_KHR          = (VkStructureType)1000001001;
const VkImageLayout RENDER_VK_IMAGE_LAYOUT_PRESENT_SRC                   = (VkImageLayout)1000001002;
const VkResult RENDER_VK_SUBOPTIMAL_KHR                                  = (VkResult)1000001003;
const VkResult RENDER_VK_ERROR_OUT_OF_DATE_KHR                           = (VkResult)(-1000001004);
const VkResult RENDER_VK_ERROR_SURFACE_LOST_KHR                          = (VkResult)(-1000000000);

constdef VkColorSpaceKHR : int
{
	SRGB_NONLINEAR = 0,
	MAX_ENUM       = 0x7FFFFFFF
}

constdef VkPresentModeKHR : int
{
	IMMEDIATE    = 0,
	MAILBOX      = 1,
	FIFO         = 2,
	FIFO_RELAXED = 3,
	MAX_ENUM     = 0x7FFFFFFF
}

constdef VkSurfaceTransformFlagBitsKHR : int
{
	IDENTITY_BIT                     = 0x00000001,
	ROTATE_90_BIT                    = 0x00000002,
	ROTATE_180_BIT                   = 0x00000004,
	ROTATE_270_BIT                   = 0x00000008,
	HORIZONTAL_MIRROR_BIT            = 0x00000010,
	HORIZONTAL_MIRROR_ROTATE_90_BIT  = 0x00000020,
	HORIZONTAL_MIRROR_ROTATE_180_BIT = 0x00000040,
	HORIZONTAL_MIRROR_ROTATE_270_BIT = 0x00000080,
	INHERIT_BIT                      = 0x00000100,
	MAX_ENUM                         = 0x7FFFFFFF
}

constdef VkCompositeAlphaFlagBitsKHR : int
{
	OPAQUE_BIT          = 0x00000001,
	PRE_MULTIPLIED_BIT  = 0x00000002,
	POST_MULTIPLIED_BIT = 0x00000004,
	INHERIT_BIT         = 0x00000008,
	MAX_ENUM            = 0x7FFFFFFF
}

struct VkSurfaceCapabilitiesKHR
{
	uint minImageCount;
	uint maxImageCount;
	VkExtent2D currentExtent;
	VkExtent2D minImageExtent;
	VkExtent2D maxImageExtent;
	uint maxImageArrayLayers;
	VkSurfaceTransformFlagsKHR supportedTransforms;
	VkSurfaceTransformFlagBitsKHR currentTransform;
	VkCompositeAlphaFlagsKHR supportedCompositeAlpha;
	VkImageUsageFlags supportedUsageFlags;
}

struct VkSurfaceFormatKHR
{
	VkFormat format;
	VkColorSpaceKHR colorSpace;
}

struct VkSwapchainCreateInfoKHR
{
	VkStructureType sType;
	void* pNext;
	VkSwapchainCreateFlagsKHR flags;
	VkSurfaceKHR surface;
	uint minImageCount;
	VkFormat imageFormat;
	VkColorSpaceKHR imageColorSpace;
	VkExtent2D imageExtent;
	uint imageArrayLayers;
	VkImageUsageFlags imageUsage;
	VkSharingMode imageSharingMode;
	uint queueFamilyIndexCount;
	uint* pQueueFamilyIndices;
	VkSurfaceTransformFlagBitsKHR preTransform;
	VkCompositeAlphaFlagBitsKHR compositeAlpha;
	VkPresentModeKHR presentMode;
	VkBool32 clipped;
	VkSwapchainKHR oldSwapchain;
}

struct VkPresentInfoKHR
{
	VkStructureType sType;
	void* pNext;
	uint waitSemaphoreCount;
	VkSemaphore* pWaitSemaphores;
	uint swapchainCount;
	VkSwapchainKHR* pSwapchains;
	uint* pImageIndices;
	VkResult* pResults;
}

enum VulkanSwapchainStatus : int
{
	OK,
	RECREATE_AFTER_PRESENT,
	RECREATE_NOW,
	DEVICE_LOST,
	SURFACE_LOST,
	FAILED,
}

alias VkDestroySurfaceKHRFn = fn void(VkInstance instance, VkSurfaceKHR surface, VkAllocationCallbacks* allocator);
alias VkGetPhysicalDeviceSurfaceSupportKHRFn = fn VkResult(
	VkPhysicalDevice physical_device,
	uint queue_family_index,
	VkSurfaceKHR surface,
	VkBool32* supported
);
alias VkGetPhysicalDeviceSurfaceCapabilitiesKHRFn = fn VkResult(
	VkPhysicalDevice physical_device,
	VkSurfaceKHR surface,
	VkSurfaceCapabilitiesKHR* caps
);
alias VkGetPhysicalDeviceSurfaceFormatsKHRFn = fn VkResult(
	VkPhysicalDevice physical_device,
	VkSurfaceKHR surface,
	uint* count,
	VkSurfaceFormatKHR* formats
);
alias VkGetPhysicalDeviceSurfacePresentModesKHRFn = fn VkResult(
	VkPhysicalDevice physical_device,
	VkSurfaceKHR surface,
	uint* count,
	VkPresentModeKHR* modes
);
alias VkCreateSwapchainKHRFn = fn VkResult(
	VkDevice device,
	VkSwapchainCreateInfoKHR* info,
	VkAllocationCallbacks* allocator,
	VkSwapchainKHR* swapchain
);
alias VkDestroySwapchainKHRFn = fn void(VkDevice device, VkSwapchainKHR swapchain, VkAllocationCallbacks* allocator);
alias VkGetSwapchainImagesKHRFn = fn VkResult(VkDevice device, VkSwapchainKHR swapchain, uint* count, VkImage* images);
alias VkAcquireNextImageKHRFn = fn VkResult(
	VkDevice device,
	VkSwapchainKHR swapchain,
	ulong timeout,
	VkSemaphore semaphore,
	VkFence fence,
	uint* image_index
);
alias VkQueuePresentKHRFn = fn VkResult(VkQueue queue, VkPresentInfoKHR* present_info);
alias VkCreateSemaphoreFn = fn VkResult(
	VkDevice device,
	VkSemaphoreCreateInfo* info,
	VkAllocationCallbacks* allocator,
	VkSemaphore* semaphore
);
alias VkDestroySemaphoreFn = fn void(VkDevice device, VkSemaphore semaphore, VkAllocationCallbacks* allocator);
alias VkCmdPipelineBarrierFn = fn void(
	VkCommandBuffer command_buffer,
	VkPipelineStageFlags src_stage,
	VkPipelineStageFlags dst_stage,
	VkDependencyFlags dependency_flags,
	uint memory_barrier_count,
	VkMemoryBarrier* memory_barriers,
	uint buffer_memory_barrier_count,
	VkBufferMemoryBarrier* buffer_memory_barriers,
	uint image_memory_barrier_count,
	VkImageMemoryBarrier* image_memory_barriers
);

struct VulkanWsiApi
{
	VkDestroySurfaceKHRFn destroy_surface;
	VkGetPhysicalDeviceSurfaceSupportKHRFn get_surface_support;
	VkGetPhysicalDeviceSurfaceCapabilitiesKHRFn get_surface_capabilities;
	VkGetPhysicalDeviceSurfaceFormatsKHRFn get_surface_formats;
	VkGetPhysicalDeviceSurfacePresentModesKHRFn get_surface_present_modes;
	VkCreateSwapchainKHRFn create_swapchain;
	VkDestroySwapchainKHRFn destroy_swapchain;
	VkGetSwapchainImagesKHRFn get_swapchain_images;
	VkAcquireNextImageKHRFn acquire_next_image;
	VkQueuePresentKHRFn queue_present;
	VkCreateSemaphoreFn create_semaphore;
	VkDestroySemaphoreFn destroy_semaphore;
	VkCmdPipelineBarrierFn cmd_pipeline_barrier;
}

VulkanWsiApi g_vk_wsi;

fn void vulkan_wsi_reset()
{
	g_vk_wsi = { };
}

fn bool vulkan_wsi_resolve_instance(VkInstance instance, RenderError* error)
{
	g_vk_wsi = { };
	void* proc;
	proc = g_vk.get_instance_proc(instance, "vkDestroySurfaceKHR");
	g_vk_wsi.destroy_surface = (VkDestroySurfaceKHRFn)proc;
	proc = g_vk.get_instance_proc(instance, "vkGetPhysicalDeviceSurfaceSupportKHR");
	g_vk_wsi.get_surface_support = (VkGetPhysicalDeviceSurfaceSupportKHRFn)proc;
	proc = g_vk.get_instance_proc(instance, "vkGetPhysicalDeviceSurfaceCapabilitiesKHR");
	g_vk_wsi.get_surface_capabilities = (VkGetPhysicalDeviceSurfaceCapabilitiesKHRFn)proc;
	proc = g_vk.get_instance_proc(instance, "vkGetPhysicalDeviceSurfaceFormatsKHR");
	g_vk_wsi.get_surface_formats = (VkGetPhysicalDeviceSurfaceFormatsKHRFn)proc;
	proc = g_vk.get_instance_proc(instance, "vkGetPhysicalDeviceSurfacePresentModesKHR");
	g_vk_wsi.get_surface_present_modes = (VkGetPhysicalDeviceSurfacePresentModesKHRFn)proc;
	if (g_vk_wsi.destroy_surface == null || g_vk_wsi.get_surface_support == null
		|| g_vk_wsi.get_surface_capabilities == null
		|| g_vk_wsi.get_surface_formats == null
		|| g_vk_wsi.get_surface_present_modes == null)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan surface extension commands are missing");
		g_vk_wsi = { };
		return false;
	}
	return true;
}

fn bool vulkan_wsi_resolve_device(VkDevice device, RenderError* error)
{
	void* proc;
	proc = vulkan_device_proc(device, "vkCreateSwapchainKHR");
	g_vk_wsi.create_swapchain = (VkCreateSwapchainKHRFn)proc;
	proc = vulkan_device_proc(device, "vkDestroySwapchainKHR");
	g_vk_wsi.destroy_swapchain = (VkDestroySwapchainKHRFn)proc;
	proc = vulkan_device_proc(device, "vkGetSwapchainImagesKHR");
	g_vk_wsi.get_swapchain_images = (VkGetSwapchainImagesKHRFn)proc;
	proc = vulkan_device_proc(device, "vkAcquireNextImageKHR");
	g_vk_wsi.acquire_next_image = (VkAcquireNextImageKHRFn)proc;
	proc = vulkan_device_proc(device, "vkQueuePresentKHR");
	g_vk_wsi.queue_present = (VkQueuePresentKHRFn)proc;
	proc = vulkan_device_proc(device, "vkCreateSemaphore");
	g_vk_wsi.create_semaphore = (VkCreateSemaphoreFn)proc;
	proc = vulkan_device_proc(device, "vkDestroySemaphore");
	g_vk_wsi.destroy_semaphore = (VkDestroySemaphoreFn)proc;
	proc = vulkan_device_proc(device, "vkCmdPipelineBarrier");
	g_vk_wsi.cmd_pipeline_barrier = (VkCmdPipelineBarrierFn)proc;
	if (g_vk_wsi.create_swapchain == null || g_vk_wsi.destroy_swapchain == null
		|| g_vk_wsi.get_swapchain_images == null
		|| g_vk_wsi.acquire_next_image == null
		|| g_vk_wsi.queue_present == null
		|| g_vk_wsi.create_semaphore == null
		|| g_vk_wsi.destroy_semaphore == null
		|| g_vk_wsi.cmd_pipeline_barrier == null)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan swapchain extension commands are missing");
		return false;
	}
	return true;
}

fn int render_vulkan_surface_format_rank(VkFormat format)
{
	if (format == VkFormat.R8G8B8A8_UNORM) return 4;
	if (format == VkFormat.B8G8R8A8_UNORM) return 3;
	if (format == VkFormat.R8G8B8A8_SRGB) return 2;
	if (format == VkFormat.B8G8R8A8_SRGB) return 1;
	return 0;
}

fn bool render_vulkan_format_supports_window_readback(VkFormat format)
{
	return render_vulkan_surface_format_rank(format) > 0;
}

fn bool render_vulkan_select_surface_format(VkSurfaceFormatKHR[] formats, uint* out_index)
{
	if (formats.len == 0 || out_index == null) return false;
	uint best      = 0;
	int best_rank  = render_vulkan_surface_format_rank(formats[0].format);
	int best_color = formats[0].colorSpace == VkColorSpaceKHR.SRGB_NONLINEAR ? 1 : 0;
	for (usz i = 1; i < formats.len; i++)
	{
		int rank  = render_vulkan_surface_format_rank(formats[i].format);
		int color = formats[i].colorSpace == VkColorSpaceKHR.SRGB_NONLINEAR ? 1 : 0;
		if (rank > best_rank || (rank == best_rank && color > best_color))
		{
			best = (uint)i;
			best_rank = rank;
			best_color = color;
		}
	}
	*out_index = best;
	return true;
}

fn bool render_vulkan_select_present_mode(VkPresentModeKHR[] modes, VkPresentModeKHR* out_mode)
{
	if (modes.len == 0 || out_mode == null) return false;
	for (usz i = 0; i < modes.len; i++)
	{
		if (modes[i] == VkPresentModeKHR.FIFO)
		{
			*out_mode = modes[i];
			return true;
		}
	}
	*out_mode = modes[0];
	return true;
}

fn bool render_vulkan_select_composite_alpha(VkCompositeAlphaFlagsKHR supported, VkCompositeAlphaFlagBitsKHR* out_alpha)
{
	if (out_alpha == null) return false;
	if ((supported & (VkCompositeAlphaFlagsKHR)VkCompositeAlphaFlagBitsKHR.OPAQUE_BIT) != 0)
	{
		*out_alpha = VkCompositeAlphaFlagBitsKHR.OPAQUE_BIT;
		return true;
	}
	if ((supported & (VkCompositeAlphaFlagsKHR)VkCompositeAlphaFlagBitsKHR.PRE_MULTIPLIED_BIT) != 0)
	{
		*out_alpha = VkCompositeAlphaFlagBitsKHR.PRE_MULTIPLIED_BIT;
		return true;
	}
	if ((supported & (VkCompositeAlphaFlagsKHR)VkCompositeAlphaFlagBitsKHR.POST_MULTIPLIED_BIT) != 0)
	{
		*out_alpha = VkCompositeAlphaFlagBitsKHR.POST_MULTIPLIED_BIT;
		return true;
	}
	if ((supported & (VkCompositeAlphaFlagsKHR)VkCompositeAlphaFlagBitsKHR.INHERIT_BIT) != 0)
	{
		*out_alpha = VkCompositeAlphaFlagBitsKHR.INHERIT_BIT;
		return true;
	}
	return false;
}

fn bool render_vulkan_select_surface_transform(
	VkSurfaceTransformFlagsKHR supported,
	VkSurfaceTransformFlagBitsKHR current,
	VkSurfaceTransformFlagBitsKHR* out_transform
)
{
	if (out_transform == null) return false;
	if ((supported & (VkSurfaceTransformFlagsKHR)VkSurfaceTransformFlagBitsKHR.IDENTITY_BIT) != 0)
	{
		*out_transform = VkSurfaceTransformFlagBitsKHR.IDENTITY_BIT;
		return true;
	}
	if (current != (VkSurfaceTransformFlagBitsKHR)0)
	{
		*out_transform = current;
		return true;
	}
	return false;
}

fn bool render_vulkan_select_queue_family(uint[] flags, uint[] counts, bool[] present, uint* out_family)
{
	if (out_family == null) return false;
	usz len = flags.len;
	if (counts.len < len) len = counts.len;
	if (present.len < len) len = present.len;
	for (usz i = 0; i < len; i++)
	{
		if ((flags[i] & RENDER_VK_QUEUE_GRAPHICS) == 0) continue;
		if (counts[i] == 0) continue;
		if (!present[i]) continue;
		*out_family = (uint)i;
		return true;
	}
	return false;
}

fn bool render_vulkan_choose_extent(
	VkSurfaceCapabilitiesKHR* caps,
	int width,
	int height,
	uint* out_width,
	uint* out_height
)
{
	if (caps == null || out_width == null || out_height == null) return false;
	if (width <= 0 || height <= 0) return false;
	const uint UNDEFINED = 0xFFFFFFFF;
	if (caps.currentExtent.width != UNDEFINED && caps.currentExtent.height != UNDEFINED)
	{
		if (caps.currentExtent.width == 0 || caps.currentExtent.height == 0) return false;
		*out_width = caps.currentExtent.width;
		*out_height = caps.currentExtent.height;
		return true;
	}
	if (caps.minImageExtent.width > caps.maxImageExtent.width
		|| caps.minImageExtent.height > caps.maxImageExtent.height)
	{
		return false;
	}
	uint w = (uint)width;
	uint h = (uint)height;
	if (w < caps.minImageExtent.width) w = caps.minImageExtent.width;
	if (w > caps.maxImageExtent.width) w = caps.maxImageExtent.width;
	if (h < caps.minImageExtent.height) h = caps.minImageExtent.height;
	if (h > caps.maxImageExtent.height) h = caps.maxImageExtent.height;
	if (w == 0 || h == 0) return false;
	*out_width = w;
	*out_height = h;
	return true;
}

fn bool render_vulkan_choose_image_count(VkSurfaceCapabilitiesKHR* caps, uint max_supported, uint* out_count)
{
	if (caps == null || out_count == null || max_supported == 0) return false;
	if (caps.minImageCount == 0) return false;
	uint count = caps.minImageCount;
	if (count < uint::max) count++;
	if (caps.maxImageCount > 0 && count > caps.maxImageCount) count = caps.maxImageCount;
	if (count == 0 || count > max_supported) return false;
	*out_count = count;
	return true;
}

fn VulkanSwapchainStatus render_vulkan_classify_acquire_result(VkResult result)
{
	if (result == VkResult.SUCCESS) return VulkanSwapchainStatus.OK;
	if (result == RENDER_VK_SUBOPTIMAL_KHR) return VulkanSwapchainStatus.RECREATE_AFTER_PRESENT;
	if (result == RENDER_VK_ERROR_OUT_OF_DATE_KHR) return VulkanSwapchainStatus.RECREATE_NOW;
	if (result == VkResult.ERROR_DEVICE_LOST) return VulkanSwapchainStatus.DEVICE_LOST;
	if (result == RENDER_VK_ERROR_SURFACE_LOST_KHR) return VulkanSwapchainStatus.SURFACE_LOST;
	return VulkanSwapchainStatus.FAILED;
}

fn VulkanSwapchainStatus render_vulkan_classify_present_result(VkResult result)
{
	if (result == VkResult.SUCCESS) return VulkanSwapchainStatus.OK;
	if (result == RENDER_VK_SUBOPTIMAL_KHR) return VulkanSwapchainStatus.RECREATE_AFTER_PRESENT;
	if (result == RENDER_VK_ERROR_OUT_OF_DATE_KHR) return VulkanSwapchainStatus.RECREATE_NOW;
	if (result == VkResult.ERROR_DEVICE_LOST) return VulkanSwapchainStatus.DEVICE_LOST;
	if (result == RENDER_VK_ERROR_SURFACE_LOST_KHR) return VulkanSwapchainStatus.SURFACE_LOST;
	return VulkanSwapchainStatus.FAILED;
}