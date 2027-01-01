module yun::render;

import vulkan;

import std::core::mem;
import std::core::mem::alloc;
import std::math;

const int RENDER_VULKAN_PRESENT_MAX_ATTEMPTS = 4;
const ulong RENDER_VULKAN_ACQUIRE_TIMEOUT_NS = 1_000_000_000;

fn bool render_vulkan_format_is_bgra(VkFormat format)
{
	return format == VkFormat.B8G8R8A8_UNORM || format == VkFormat.B8G8R8A8_SRGB;
}

fn bool render_vulkan_format_is_srgb(VkFormat format)
{
	return format == VkFormat.R8G8B8A8_SRGB || format == VkFormat.B8G8R8A8_SRGB;
}

fn int render_vulkan_srgb_to_linear_byte(int value)
{
	if (value <= 0) return 0;
	if (value >= 255) return 255;
	float c      = (float)value / 255.0f;
	float linear = c <= 0.04045f ? c / 12.92f : math::pow((c + 0.055f) / 1.055f, 2.4f);
	int result   = (int)(linear * 255.0f + 0.5f);
	if (result < 0) result = 0;
	if (result > 255) result = 255;
	return result;
}

fn void render_vulkan_convert_window_pixels(VkFormat format, char[] pixels)
{
	bool bgra = render_vulkan_format_is_bgra(format);
	bool srgb = render_vulkan_format_is_srgb(format);
	for (sz i = 0; i + 3 < pixels.len; i += 4)
	{
		int r = (int)pixels[i] & 0xFF;
		int g = (int)pixels[i + 1] & 0xFF;
		int b = (int)pixels[i + 2] & 0xFF;
		int a = (int)pixels[i + 3] & 0xFF;
		if (bgra)
		{
			int swap = r;
			r = b;
			b = swap;
		}
		if (srgb)
		{
			r = render_vulkan_srgb_to_linear_byte(r);
			g = render_vulkan_srgb_to_linear_byte(g);
			b = render_vulkan_srgb_to_linear_byte(b);
		}
		pixels[i] = (char)r;
		pixels[i + 1] = (char)g;
		pixels[i + 2] = (char)b;
		pixels[i + 3] = (char)a;
	}
}

fn bool render_vulkan_window_readback(
	VulkanOffscreenState* state,
	RenderPixelFormat format,
	Allocator allocator,
	char[]* out_pixels,
	RenderError* error
)
{
	VulkanWindowState* window = &state.window;
	if (format != RenderPixelFormat.RGBA8)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan window readback only supports RGBA8");
		return false;
	}
	if (!window.readback_available)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan window readback is unavailable for this surface");
		return false;
	}
	if (!window.readback_frame_valid || window.readback_size == 0 || window.readback_memory == (VkDeviceMemory)0)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "no Vulkan window frame is available for readback");
		return false;
	}
	void* mapped;
	if (g_vk.map_memory(
		state.device,
		window.readback_memory,
		0,
		window.readback_size,
		(VkMemoryMapFlags)0,
		&mapped
	) != VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan window readback memory map failed");
		return false;
	}
	char[] pixels = alloc::alloc_array(allocator, char, (sz)window.readback_size);
	mem::copy(pixels.ptr, mapped, (sz)window.readback_size);
	g_vk.unmap_memory(state.device, window.readback_memory);
	render_vulkan_convert_window_pixels(window.format, pixels);
	*out_pixels = pixels;
	return true;
}

fn bool render_vulkan_window_end_frame(VulkanOffscreenState* state, RenderError* error)
{
	VulkanWindowState* window = &state.window;
	if (!window.windowed)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "Vulkan window backend is not initialized");
		return false;
	}
	RenderSurfaceInfo current;
	if (render_vulkan_window_query_platform_surface(state, &current))
	{
		if (current.width <= 0 || current.height <= 0)
		{
			render_vulkan_window_defer_frame(window);
			return render_vulkan_window_frame_deferred(error);
		}
		if (window.width != current.width || window.height != current.height)
		{
			window.width = current.width;
			window.height = current.height;
			window.recreate_pending = true;
		}
		window.logical_width = current.logical_width;
		window.logical_height = current.logical_height;
		window.scale = current.scale;
	}
	if (window.recreate_pending || window.sync_lost || !window.swapchain_ready)
	{
		VulkanWindowRecreateStatus status = render_vulkan_window_recreate_swapchain(state, error);
		if (status == VulkanWindowRecreateStatus.DEFERRED) return render_vulkan_window_frame_deferred(error);
		if (status == VulkanWindowRecreateStatus.FAILED) return false;
	}
	for (int attempt = 0; attempt < RENDER_VULKAN_PRESENT_MAX_ATTEMPTS; attempt++)
	{
		uint image_index = 0;
		VkResult acquire = g_vk_wsi.acquire_next_image(
			state.device,
			window.swapchain,
			RENDER_VULKAN_ACQUIRE_TIMEOUT_NS,
			window.image_available,
			(VkFence)0,
			&image_index
		);
		VulkanSwapchainStatus acquire_status = render_vulkan_classify_acquire_result(acquire);
		if (acquire_status == VulkanSwapchainStatus.RECREATE_NOW)
		{
			window.out_of_date_count++;
			VulkanWindowRecreateStatus status = render_vulkan_window_recreate_swapchain(state, error);
			if (status == VulkanWindowRecreateStatus.DEFERRED) return render_vulkan_window_frame_deferred(error);
			if (status == VulkanWindowRecreateStatus.FAILED) return false;
			continue;
		}
		if (acquire_status == VulkanSwapchainStatus.DEVICE_LOST)
		{
			render_vulkan_window_mark_sync_lost(window);
			render_error_set(
				error,
				RenderErrorKind.BACKEND_FAILURE,
				"Vulkan device was lost while acquiring a swapchain image"
			);
			return false;
		}
		if (acquire_status == VulkanSwapchainStatus.SURFACE_LOST)
		{
			render_vulkan_window_mark_sync_lost(window);
			render_error_set(
				error,
				RenderErrorKind.UNSUPPORTED,
				"Vulkan window surface was lost while acquiring a swapchain image"
			);
			return false;
		}
		if (acquire_status == VulkanSwapchainStatus.FAILED)
		{
			render_vulkan_window_mark_sync_lost(window);
			if (acquire == VkResult.TIMEOUT)
			{
				render_error_set(
					error,
					RenderErrorKind.BACKEND_FAILURE,
					"Vulkan swapchain image acquisition timed out"
				);
			}
			else
			{
				render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan swapchain image acquisition failed");
			}
			return false;
		}
		bool recreate_after = acquire_status == VulkanSwapchainStatus.RECREATE_AFTER_PRESENT;
		if (recreate_after) window.suboptimal_count++;
		if (image_index >= window.image_count)
		{
			render_vulkan_window_mark_sync_lost(window);
			render_error_set(
				error,
				RenderErrorKind.BACKEND_FAILURE,
				"Vulkan swapchain returned an invalid image index"
			);
			return false;
		}
		VulkanFrameTarget target = {
			.framebuffer = window.framebuffers[image_index],
			.render_pass = window.render_pass,
			.pipeline = window.pipeline,
			.line_pipeline = window.line_pipeline,
			.textured_pipeline = window.textured_pipeline,
			.text_pipeline = window.text_pipeline,
			.material_rounded_pipeline = window.material_rounded_pipeline,
			.material_inner_shadow_pipeline = window.material_inner_shadow_pipeline,
			.material_glass_pipeline = window.material_glass_pipeline,
			.width = window.extent_width,
			.height = window.extent_height,
		};
		VulkanFrameReadback readback;
		VulkanFrameReadback* readback_ptr = null;
		if (window.readback_available)
		{
			readback = {
				.image = window.images[image_index],
				.buffer = window.readback_buffer,
			};
			readback_ptr = &readback;
		}
		VulkanFrameResources resources;
		window.readback_frame_valid = false;
		if (!render_vulkan_record_frame(
			state,
			&state.pending_commands,
			&state.pending_text_glyphs,
			&state.pending_quads,
			target,
			readback_ptr,
			&resources,
			error
		))
		{
			render_vulkan_destroy_buffer_handles(state, &resources.vertex_buffer, &resources.vertex_memory);
			if (error.kind == RenderErrorKind.BACKEND_FAILURE)
			{
				render_vulkan_window_mark_sync_lost(window);
			}
			else
			{
				render_vulkan_window_mark_recreate_needed(window);
			}
			return false;
		}
		VkSemaphore[1] wait_semaphores      = { window.image_available };
		VkPipelineStageFlags[1] wait_stages = { RENDER_VK_STAGE_COLOR_OUTPUT };
		VkSemaphore[1] signal_semaphores    = { window.render_finished };
		VkSubmitInfo submit_info = {
			.sType = VkStructureType.SUBMIT_INFO,
			.pNext = null,
			.waitSemaphoreCount = 1,
			.pWaitSemaphores = &wait_semaphores[0],
			.pWaitDstStageMask = &wait_stages[0],
			.commandBufferCount = 1,
			.pCommandBuffers = &state.command_buffer,
			.signalSemaphoreCount = 1,
			.pSignalSemaphores = &signal_semaphores[0],
		};
		if (g_vk.queue_submit(state.queue, 1, &submit_info, (VkFence)0) != VkResult.SUCCESS)
		{
			render_vulkan_destroy_buffer_handles(state, &resources.vertex_buffer, &resources.vertex_memory);
			render_vulkan_window_mark_sync_lost(window);
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan window frame submission failed");
			return false;
		}
		VkSwapchainKHR[1] present_swapchains = { window.swapchain };
		uint[1] present_indices              = { image_index };
		VkPresentInfoKHR present_info = {
			.sType = RENDER_VK_STRUCTURE_TYPE_PRESENT_INFO_KHR,
			.pNext = null,
			.waitSemaphoreCount = 1,
			.pWaitSemaphores = &signal_semaphores[0],
			.swapchainCount = 1,
			.pSwapchains = &present_swapchains[0],
			.pImageIndices = &present_indices[0],
			.pResults = null,
		};
		VkResult present = g_vk_wsi.queue_present(state.queue, &present_info);
		window.last_present_result = present;
		if (g_vk.queue_wait_idle(state.queue) != VkResult.SUCCESS)
		{
			(void)g_vk.device_wait_idle(state.device);
			render_vulkan_destroy_buffer_handles(state, &resources.vertex_buffer, &resources.vertex_memory);
			render_vulkan_window_mark_sync_lost(window);
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan presentation queue idle wait failed");
			return false;
		}
		render_vulkan_destroy_buffer_handles(state, &resources.vertex_buffer, &resources.vertex_memory);
		VulkanSwapchainStatus present_status = render_vulkan_classify_present_result(present);
		if (present_status == VulkanSwapchainStatus.OK
			|| present_status == VulkanSwapchainStatus.RECREATE_AFTER_PRESENT)
		{
			if (present_status == VulkanSwapchainStatus.RECREATE_AFTER_PRESENT)
			{
				window.suboptimal_count++;
				recreate_after = true;
			}
			window.frames_presented++;
			window.readback_frame_valid = window.readback_available;
			if (recreate_after) window.recreate_pending = true;
			state.resources.material_draws += resources.material_draws;
			return true;
		}
		if (present_status == VulkanSwapchainStatus.RECREATE_NOW)
		{
			window.out_of_date_count++;
			VulkanWindowRecreateStatus status = render_vulkan_window_recreate_swapchain(state, error);
			if (status == VulkanWindowRecreateStatus.DEFERRED) return render_vulkan_window_frame_deferred(error);
			if (status == VulkanWindowRecreateStatus.FAILED) return false;
			continue;
		}
		if (present_status == VulkanSwapchainStatus.DEVICE_LOST)
		{
			render_vulkan_window_mark_sync_lost(window);
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan device was lost during presentation");
			return false;
		}
		if (present_status == VulkanSwapchainStatus.SURFACE_LOST)
		{
			render_vulkan_window_mark_sync_lost(window);
			render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan window surface was lost during presentation");
			return false;
		}
		render_vulkan_window_mark_sync_lost(window);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan frame presentation failed");
		return false;
	}
	render_vulkan_window_mark_sync_lost(window);
	render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan swapchain remained out of date after retries");
	return false;
}