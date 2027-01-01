module yun::render;

import vulkan;

const uint VULKAN_WINDOW_MAX_IMAGES = 8;

struct VulkanWindowState
{
	bool windowed;
	int width;
	int height;
	int extent_width;
	int extent_height;
	int logical_width;
	int logical_height;
	float scale;
	VkSurfaceKHR surface;
	VkSwapchainKHR swapchain;
	VkFormat format;
	bool readback_available;
	bool readback_frame_valid;
	bool swapchain_ready;
	bool recreate_pending;
	bool sync_lost;
	void* platform_window;
	uint image_count;
	VkImage[VULKAN_WINDOW_MAX_IMAGES] images;
	VkImageView[VULKAN_WINDOW_MAX_IMAGES] image_views;
	VkFramebuffer[VULKAN_WINDOW_MAX_IMAGES] framebuffers;
	VkRenderPass render_pass;
	VkPipeline pipeline;
	VkPipeline line_pipeline;
	VkPipeline textured_pipeline;
	VkPipeline text_pipeline;
	VkPipeline material_rounded_pipeline;
	VkPipeline material_inner_shadow_pipeline;
	VkPipeline material_glass_pipeline;
	VkSemaphore image_available;
	VkSemaphore render_finished;
	VkBuffer readback_buffer;
	VkDeviceMemory readback_memory;
	ulong readback_size;
	VkResult last_present_result;
	ulong frames_presented;
	ulong swapchain_recreations;
	ulong out_of_date_count;
	ulong suboptimal_count;
}

fn void render_vulkan_window_destroy_swapchain(VulkanOffscreenState* state)
{
	VulkanWindowState* window = &state.window;
	if (state.device != (VkDevice)0 && g_vk.device_wait_idle != null)
	{
		(void)g_vk.device_wait_idle(state.device);
	}
	render_vulkan_destroy_material_pipelines(
		state,
		&window.material_rounded_pipeline,
		&window.material_inner_shadow_pipeline,
		&window.material_glass_pipeline
	);
	render_vulkan_destroy_pipeline_handle(state, &window.text_pipeline);
	render_vulkan_destroy_pipeline_handle(state, &window.line_pipeline);
	render_vulkan_destroy_pipeline_handle(state, &window.textured_pipeline);
	render_vulkan_destroy_pipeline_handle(state, &window.pipeline);
	for (uint i = 0; i < window.image_count && i < VULKAN_WINDOW_MAX_IMAGES; i++)
	{
		if (window.framebuffers[i] != (VkFramebuffer)0 && g_vk.destroy_framebuffer != null)
		{
			g_vk.destroy_framebuffer(state.device, window.framebuffers[i], null);
		}
		window.framebuffers[i] = (VkFramebuffer)0;
		if (window.image_views[i] != (VkImageView)0 && g_vk.destroy_image_view != null)
		{
			g_vk.destroy_image_view(state.device, window.image_views[i], null);
		}
		window.image_views[i] = (VkImageView)0;
		window.images[i] = (VkImage)0;
	}
	window.image_count = 0;
	if (window.render_pass != (VkRenderPass)0 && g_vk.destroy_render_pass != null)
	{
		g_vk.destroy_render_pass(state.device, window.render_pass, null);
	}
	window.render_pass = (VkRenderPass)0;
	if (window.swapchain != (VkSwapchainKHR)0 && g_vk_wsi.destroy_swapchain != null)
	{
		g_vk_wsi.destroy_swapchain(state.device, window.swapchain, null);
	}
	window.swapchain = (VkSwapchainKHR)0;
	if (window.image_available != (VkSemaphore)0 && g_vk_wsi.destroy_semaphore != null)
	{
		g_vk_wsi.destroy_semaphore(state.device, window.image_available, null);
	}
	window.image_available = (VkSemaphore)0;
	if (window.render_finished != (VkSemaphore)0 && g_vk_wsi.destroy_semaphore != null)
	{
		g_vk_wsi.destroy_semaphore(state.device, window.render_finished, null);
	}
	window.render_finished = (VkSemaphore)0;
	if (window.readback_buffer != (VkBuffer)0 && g_vk.destroy_buffer != null)
	{
		g_vk.destroy_buffer(state.device, window.readback_buffer, null);
	}
	if (window.readback_memory != (VkDeviceMemory)0 && g_vk.free_memory != null)
	{
		g_vk.free_memory(state.device, window.readback_memory, null);
	}
	window.readback_buffer = (VkBuffer)0;
	window.readback_memory = (VkDeviceMemory)0;
	window.readback_size = 0;
	window.readback_available = false;
	window.readback_frame_valid = false;
	window.swapchain_ready = false;
	window.recreate_pending = false;
	window.sync_lost = false;
	window.extent_width = 0;
	window.extent_height = 0;
}

enum VulkanWindowRecreateStatus : int
{
	OK,
	DEFERRED,
	FAILED,
}

fn void render_vulkan_window_mark_sync_lost(VulkanWindowState* window)
{
	if (window == null) return;
	window.sync_lost = true;
	window.recreate_pending = true;
	window.readback_frame_valid = false;
}

fn void render_vulkan_window_mark_recreate_needed(VulkanWindowState* window)
{
	if (window == null) return;
	window.recreate_pending = true;
	window.readback_frame_valid = false;
}

fn void render_vulkan_window_defer_frame(VulkanWindowState* window)
{
	if (window == null) return;
	window.recreate_pending = true;
}

fn bool render_vulkan_window_ready_for_frame(VulkanWindowState* window)
{
	if (window == null) return false;
	return window.swapchain_ready || window.recreate_pending || window.sync_lost;
}

fn bool render_vulkan_window_frame_deferred(RenderError* error)
{
	render_error_set(error, RenderErrorKind.DEFERRED, "Vulkan window frame is deferred");
	return false;
}

fn bool render_vulkan_window_needs_recreate(VulkanWindowState* window, RenderSurfaceInfo* info)
{
	if (window == null) return true;
	if (!window.swapchain_ready || window.sync_lost || window.recreate_pending) return true;
	if (info == null) return false;
	return window.width != info.width || window.height != info.height;
}

fn bool render_vulkan_window_query_platform_surface(VulkanOffscreenState* state, RenderSurfaceInfo* out)
{
	if (state == null || out == null) return false;
	VulkanWindowState* window = &state.window;
	if (window.platform_window == null) return false;
	RenderError probe_error;
	return render_platform_query_surface(window.platform_window, out, &probe_error);
}

fn bool render_vulkan_window_create_swapchain_resources_internal(
	VulkanOffscreenState* state,
	int width,
	int height,
	RenderError* error
)
{
	VulkanWindowState* window = &state.window;
	bool had_swapchain        = window.swapchain_ready;
	render_vulkan_window_destroy_swapchain(state);
	VkSurfaceCapabilitiesKHR caps;
	VkResult result = g_vk_wsi.get_surface_capabilities(state.physical_device, window.surface, &caps);
	if (result != VkResult.SUCCESS)
	{
		if (result == VkResult.ERROR_DEVICE_LOST)
		{
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan device was lost during surface query");
		}
		else if (result == RENDER_VK_ERROR_SURFACE_LOST_KHR)
		{
			render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan window surface was lost");
		}
		else
		{
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan surface capabilities query failed");
		}
		return false;
	}
	uint extent_width;
	uint extent_height;
	if (!render_vulkan_choose_extent(&caps, width, height, &extent_width, &extent_height))
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "Vulkan surface extent is invalid");
		return false;
	}
	if ((caps.supportedUsageFlags & RENDER_VK_IMAGE_USAGE_COLOR_ATTACHMENT) == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan surface does not support color attachment images");
		return false;
	}
	uint format_count = 0;
	if (g_vk_wsi.get_surface_formats(state.physical_device, window.surface, &format_count, null) != VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan surface format query failed");
		return false;
	}
	if (format_count == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan surface reports no formats");
		return false;
	}
	VkSurfaceFormatKHR[32] formats;
	format_count = format_count < 32 ? format_count : 32;
	result = g_vk_wsi.get_surface_formats(state.physical_device, window.surface, &format_count, &formats[0]);
	if (result != VkResult.SUCCESS && result != VkResult.INCOMPLETE)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan surface format query failed");
		return false;
	}
	uint format_index;
	if (!render_vulkan_select_surface_format(formats[0:format_count], &format_index))
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan surface formats are unavailable");
		return false;
	}
	VkSurfaceFormatKHR chosen_format = formats[format_index];
	uint mode_count                  = 0;
	if (g_vk_wsi.get_surface_present_modes(
		state.physical_device,
		window.surface,
		&mode_count,
		null
	) != VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan surface present mode query failed");
		return false;
	}
	if (mode_count == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan surface reports no present modes");
		return false;
	}
	VkPresentModeKHR[16] modes;
	mode_count = mode_count < 16 ? mode_count : 16;
	result = g_vk_wsi.get_surface_present_modes(state.physical_device, window.surface, &mode_count, &modes[0]);
	if (result != VkResult.SUCCESS && result != VkResult.INCOMPLETE)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan surface present mode query failed");
		return false;
	}
	VkPresentModeKHR present_mode;
	if (!render_vulkan_select_present_mode(modes[0:mode_count], &present_mode))
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan surface present modes are unavailable");
		return false;
	}
	VkCompositeAlphaFlagBitsKHR composite_alpha;
	if (!render_vulkan_select_composite_alpha(caps.supportedCompositeAlpha, &composite_alpha))
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan surface supports no composite alpha mode");
		return false;
	}
	VkSurfaceTransformFlagBitsKHR transform;
	if (!render_vulkan_select_surface_transform(caps.supportedTransforms, caps.currentTransform, &transform))
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan surface supports no usable transform");
		return false;
	}
	uint min_images;
	if (!render_vulkan_choose_image_count(&caps, VULKAN_WINDOW_MAX_IMAGES, &min_images))
	{
		render_error_set(error, RenderErrorKind.LIMIT, "Vulkan swapchain requires an unsupported image count");
		return false;
	}
	bool readback           = (caps.supportedUsageFlags & RENDER_VK_IMAGE_USAGE_TRANSFER_SRC) != 0
		&& render_vulkan_format_supports_window_readback(
		chosen_format.format
	);
	VkImageUsageFlags usage = RENDER_VK_IMAGE_USAGE_COLOR_ATTACHMENT;
	if (readback) usage = (VkImageUsageFlags)(usage | RENDER_VK_IMAGE_USAGE_TRANSFER_SRC);
	VkSwapchainCreateInfoKHR create_info = {
		.sType = RENDER_VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR,
		.pNext = null,
		.flags = 0,
		.surface = window.surface,
		.minImageCount = min_images,
		.imageFormat = chosen_format.format,
		.imageColorSpace = chosen_format.colorSpace,
		.imageExtent = { .width = extent_width, .height = extent_height },
		.imageArrayLayers = 1,
		.imageUsage = usage,
		.imageSharingMode = VkSharingMode.EXCLUSIVE,
		.queueFamilyIndexCount = 0,
		.pQueueFamilyIndices = null,
		.preTransform = transform,
		.compositeAlpha = composite_alpha,
		.presentMode = present_mode,
		.clipped = 1,
		.oldSwapchain = (VkSwapchainKHR)0,
	};
	result = g_vk_wsi.create_swapchain(state.device, &create_info, null, &window.swapchain);
	if (result != VkResult.SUCCESS)
	{
		window.swapchain = (VkSwapchainKHR)0;
		if (result == RENDER_VK_ERROR_SURFACE_LOST_KHR)
		{
			render_error_set(
				error,
				RenderErrorKind.UNSUPPORTED,
				"Vulkan window surface was lost during swapchain creation"
			);
		}
		else if (result == VkResult.ERROR_DEVICE_LOST)
		{
			render_error_set(
				error,
				RenderErrorKind.BACKEND_FAILURE,
				"Vulkan device was lost during swapchain creation"
			);
		}
		else
		{
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan swapchain creation failed");
		}
		return false;
	}
	window.format = chosen_format.format;
	uint image_count = 0;
	result = g_vk_wsi.get_swapchain_images(state.device, window.swapchain, &image_count, null);
	if (result != VkResult.SUCCESS)
	{
		if (result == VkResult.ERROR_DEVICE_LOST)
		{
			render_error_set(
				error,
				RenderErrorKind.BACKEND_FAILURE,
				"Vulkan device was lost while querying swapchain images"
			);
		}
		else
		{
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan swapchain image query failed");
		}
		render_vulkan_window_destroy_swapchain(state);
		return false;
	}
	if (image_count == 0 || image_count > VULKAN_WINDOW_MAX_IMAGES)
	{
		render_error_set(error, RenderErrorKind.LIMIT, "Vulkan swapchain returned an unsupported image count");
		render_vulkan_window_destroy_swapchain(state);
		return false;
	}
	VkImage[VULKAN_WINDOW_MAX_IMAGES] images;
	result = g_vk_wsi.get_swapchain_images(state.device, window.swapchain, &image_count, &images[0]);
	if (result != VkResult.SUCCESS && result != VkResult.INCOMPLETE)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan swapchain image query failed");
		render_vulkan_window_destroy_swapchain(state);
		return false;
	}
	window.image_count = image_count;
	for (uint i = 0; i < image_count; i++)
	{
		window.images[i] = images[i];
		VkImageViewCreateInfo view_info = {
			.sType = VkStructureType.IMAGE_VIEW_CREATE_INFO,
			.pNext = null,
			.flags = 0,
			.image = window.images[i],
			.viewType = VkImageViewType.TYPE_2D,
			.format = window.format,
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
		if (g_vk.create_image_view(state.device, &view_info, null, &window.image_views[i]) != VkResult.SUCCESS)
		{
			window.image_views[i] = (VkImageView)0;
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan swapchain image view creation failed");
			render_vulkan_window_destroy_swapchain(state);
			return false;
		}
	}
	if (!render_vulkan_swapchain_create_targets(state, extent_width, extent_height, readback, error))
	{
		render_vulkan_window_destroy_swapchain(state);
		return false;
	}
	window.extent_width = (int)extent_width;
	window.extent_height = (int)extent_height;
	window.readback_size = readback ? (ulong)extent_width * (ulong)extent_height * 4 : 0;
	window.readback_available = readback;
	window.readback_frame_valid = false;
	window.swapchain_ready = true;
	window.recreate_pending = false;
	window.sync_lost = false;
	if (had_swapchain) window.swapchain_recreations++;
	return true;
}

fn bool render_vulkan_window_create_swapchain_resources(
	VulkanOffscreenState* state,
	int width,
	int height,
	RenderError* error
)
{
	if (!render_vulkan_window_create_swapchain_resources_internal(state, width, height, error))
	{
		render_vulkan_window_mark_recreate_needed(&state.window);
		return false;
	}
	return true;
}

fn bool render_vulkan_window_apply_surface(VulkanOffscreenState* state, RenderSurfaceInfo info, RenderError* error)
{
	VulkanWindowState* window = &state.window;
	if (!window.windowed)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan backend was not initialized for a window");
		return false;
	}
	if (!render_vulkan_window_needs_recreate(window, &info))
	{
		window.logical_width = info.logical_width;
		window.logical_height = info.logical_height;
		window.scale = info.scale;
		return true;
	}
	if (!render_vulkan_window_create_swapchain_resources(state, info.width, info.height, error))
	{
		return false;
	}
	window.width = info.width;
	window.height = info.height;
	window.logical_width = info.logical_width;
	window.logical_height = info.logical_height;
	window.scale = info.scale;
	return true;
}

fn VulkanWindowRecreateStatus render_vulkan_window_recreate_swapchain(VulkanOffscreenState* state, RenderError* error)
{
	VulkanWindowState* window = &state.window;
	if (!window.windowed) return VulkanWindowRecreateStatus.FAILED;
	RenderSurfaceInfo current;
	if (render_vulkan_window_query_platform_surface(state, &current))
	{
		if (current.width <= 0 || current.height <= 0)
		{
			window.recreate_pending = true;
			return VulkanWindowRecreateStatus.DEFERRED;
		}
		window.width = current.width;
		window.height = current.height;
		window.logical_width = current.logical_width;
		window.logical_height = current.logical_height;
		window.scale = current.scale;
	}
	if (window.width <= 0 || window.height <= 0)
	{
		render_vulkan_window_mark_recreate_needed(window);
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "Vulkan window surface is not configured");
		return VulkanWindowRecreateStatus.FAILED;
	}
	if (!render_vulkan_window_create_swapchain_resources(state, window.width, window.height, error))
	{
		return VulkanWindowRecreateStatus.FAILED;
	}
	return VulkanWindowRecreateStatus.OK;
}