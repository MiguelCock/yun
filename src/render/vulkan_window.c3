module yun::render;

import vulkan;

import std::collections::list;
import std::core::mem::alloc;

fn bool render_vulkan_init_windowed(void* ctx, void* window, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	render_error_clear(error);
	*state = { };
	state.pending_commands.init(mem);
	state.pending_text_glyphs.init(mem);
	state.pending_quads.init(mem);
	state.commands_initialized = true;
	if (!vulkan_api_begin_load(error))
	{
		render_vulkan_cleanup(state);
		return false;
	}
	String[] platform_required = render_platform_vulkan_extensions();
	String active_extension    = render_platform_active_vulkan_extension(window);
	String[2] required_names;
	uint required_count = render_vulkan_build_required_extensions(
		platform_required,
		active_extension,
		required_names[0:2]
	);
	if (required_count == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "active Vulkan window surface extension is unavailable");
		render_vulkan_cleanup(state);
		return false;
	}
	String[] required = required_names[0:required_count];
	VkExtensionProperties[] extension_properties;
	if (!render_vulkan_query_instance_extensions(mem, &extension_properties, error))
	{
		render_vulkan_cleanup(state);
		return false;
	}
	String[2] filtered_extensions;
	uint filtered_count = render_vulkan_filter_extensions_from_properties(
		required,
		extension_properties,
		filtered_extensions[0:2]
	);
	if (extension_properties.ptr != null) alloc::free(mem, extension_properties.ptr);
	if (filtered_count != required_count || !render_vulkan_instance_extensions_valid(
		required,
		filtered_extensions[0:filtered_count]
	))
	{
		render_error_set(
			error,
			RenderErrorKind.UNSUPPORTED,
			"required Vulkan window surface extensions are unavailable"
		);
		render_vulkan_cleanup(state);
		return false;
	}
	VkResult instance_result;
	@pool()
	{
		ZString[8] extension_names;
		for (uint i = 0; i < filtered_count; i++)
		{
			extension_names[i] = filtered_extensions[i].zstr_tcopy();
		}
		VkApplicationInfo application = {
			.sType = VkStructureType.APPLICATION_INFO,
			.pNext = null,
			.pApplicationName = "Yun",
			.applicationVersion = 1,
			.pEngineName = "Yun",
			.engineVersion = 1,
			.apiVersion = 0x00400000,
		};
		VkInstanceCreateInfo instance_info = {
			.sType = VkStructureType.INSTANCE_CREATE_INFO,
			.pNext = null,
			.flags = 0,
			.pApplicationInfo = &application,
			.enabledLayerCount = 0,
			.ppEnabledLayerNames = null,
			.enabledExtensionCount = filtered_count,
			.ppEnabledExtensionNames = (ZString)&extension_names[0],
		};
		instance_result = g_vk.create_instance(&instance_info, null, &state.instance);
	};
	if (instance_result != VkResult.SUCCESS)
	{
		state.instance = (VkInstance)0;
		if (instance_result == VkResult.ERROR_EXTENSION_NOT_PRESENT)
		{
			render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan window surface extensions are unavailable");
		}
		else if (instance_result == VkResult.ERROR_INCOMPATIBLE_DRIVER
			|| instance_result == VkResult.ERROR_INITIALIZATION_FAILED)
		{
			render_error_set(
				error,
				RenderErrorKind.UNSUPPORTED,
				"no usable Vulkan driver is available for window presentation"
			);
		}
		else
		{
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan window instance creation failed");
		}
		render_vulkan_cleanup(state);
		return false;
	}
	if (!vulkan_api_resolve_instance(state.instance, error))
	{
		render_vulkan_cleanup(state);
		return false;
	}
	if (!vulkan_wsi_resolve_instance(state.instance, error))
	{
		render_vulkan_cleanup(state);
		return false;
	}
	uptr surface_handle;
	if (!render_platform_vulkan_surface(window, state.instance, &surface_handle, error))
	{
		render_vulkan_cleanup(state);
		return false;
	}
	state.window.surface = (VkSurfaceKHR)surface_handle;
	state.window.windowed = true;
	state.window.platform_window = window;
	uint device_count    = 0;
	VkResult enum_result = g_vk.enumerate_physical_devices(state.instance, &device_count, null);
	if (enum_result != VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan physical device enumeration failed");
		render_vulkan_cleanup(state);
		return false;
	}
	if (device_count == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "no Vulkan physical device is available");
		render_vulkan_cleanup(state);
		return false;
	}
	VkPhysicalDevice[8] devices;
	uint limit = device_count < 8 ? device_count : 8;
	device_count = limit;
	VkResult enumerate_result = g_vk.enumerate_physical_devices(state.instance, &device_count, &devices[0]);
	if (enumerate_result != VkResult.SUCCESS && enumerate_result != VkResult.INCOMPLETE)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan physical device enumeration failed");
		render_vulkan_cleanup(state);
		return false;
	}
	VkPhysicalDevice chosen   = (VkPhysicalDevice)0;
	uint chosen_family        = 0;
	bool chosen_software      = false;
	uint chosen_max_dimension = 0;
	for (uint i = 0; i < device_count; i++)
	{
		uint family_count = 0;
		g_vk.get_physical_device_queue_family_properties(devices[i], &family_count, null);
		if (family_count == 0) continue;
		uint family_limit = family_count < 16 ? family_count : 16;
		VkQueueFamilyProperties[16] properties;
		family_count = family_limit;
		g_vk.get_physical_device_queue_family_properties(devices[i], &family_count, &properties[0]);
		uint[16] flags;
		uint[16] counts;
		bool[16] present;
		for (uint j = 0; j < family_count; j++)
		{
			flags[j] = (uint)properties[j].queueFlags;
			counts[j] = properties[j].queueCount;
			present[j] = false;
			if ((flags[j] & (uint)RENDER_VK_QUEUE_GRAPHICS) == 0 || counts[j] == 0) continue;
			VkBool32 supported      = 0;
			VkResult support_result = g_vk_wsi.get_surface_support(devices[i], j, state.window.surface, &supported);
			if (support_result == VkResult.SUCCESS && supported != 0) present[j] = true;
		}
		uint family = 0;
		if (!render_vulkan_select_queue_family(
			flags[0:family_count],
			counts[0:family_count],
			present[0:family_count],
			&family
		)) continue;
		VkPhysicalDeviceProperties device_properties;
		g_vk.get_physical_device_properties(devices[i], &device_properties);
		bool software = device_properties.deviceType == VkPhysicalDeviceType.CPU;
		if (chosen == (VkPhysicalDevice)0 || (!software && chosen_software))
		{
			chosen = devices[i];
			chosen_family = family;
			chosen_software = software;
			chosen_max_dimension = device_properties.limits.maxImageDimension2D;
			if (!software) break;
		}
	}
	if (chosen == (VkPhysicalDevice)0)
	{
		render_error_set(
			error,
			RenderErrorKind.UNSUPPORTED,
			"no Vulkan device with graphics and presentation support is available"
		);
		render_vulkan_cleanup(state);
		return false;
	}
	state.physical_device = chosen;
	state.queue_family = chosen_family;
	state.software = chosen_software;
	render_vulkan_store_device_name(state, chosen);
	uint target_limit = chosen_max_dimension == 0 ? 4096 : chosen_max_dimension;
	if (target_limit > VULKAN_OFFSCREEN_MAX_DIMENSION) target_limit = VULKAN_OFFSCREEN_MAX_DIMENSION;
	state.max_target_dimension = target_limit;
	g_vk.get_physical_device_memory_properties(chosen, &state.memory_properties);
	float priority = 1.0f;
	VkDeviceQueueCreateInfo queue_info = {
		.sType = VkStructureType.DEVICE_QUEUE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.queueFamilyIndex = chosen_family,
		.queueCount = 1,
		.pQueuePriorities = &priority,
	};
	ZString[1] device_extensions = { "VK_KHR_swapchain" };
	VkDeviceCreateInfo device_info = {
		.sType = VkStructureType.DEVICE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.queueCreateInfoCount = 1,
		.pQueueCreateInfos = &queue_info,
		.enabledLayerCount = 0,
		.ppEnabledLayerNames = null,
		.enabledExtensionCount = 1,
		.ppEnabledExtensionNames = (ZString)&device_extensions[0],
		.pEnabledFeatures = null,
	};
	VkResult device_result = g_vk.create_device(chosen, &device_info, null, &state.device);
	if (device_result != VkResult.SUCCESS)
	{
		state.device = (VkDevice)0;
		if (device_result == VkResult.ERROR_EXTENSION_NOT_PRESENT)
		{
			render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan swapchain device extension is unavailable");
		}
		else
		{
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan window device creation failed");
		}
		render_vulkan_cleanup(state);
		return false;
	}
	if (!vulkan_api_resolve_device(state.device, error))
	{
		render_vulkan_cleanup(state);
		return false;
	}
	if (!vulkan_wsi_resolve_device(state.device, error))
	{
		render_vulkan_cleanup(state);
		return false;
	}
	g_vk.get_device_queue(state.device, chosen_family, 0, &state.queue);
	if (!render_vulkan_create_pipeline_layout(state, error) || !render_vulkan_create_texture_layouts(state, error))
	{
		render_vulkan_cleanup(state);
		return false;
	}
	VkCommandPoolCreateInfo pool_info = {
		.sType = VkStructureType.COMMAND_POOL_CREATE_INFO,
		.pNext = null,
		.flags = RENDER_VK_COMMAND_POOL_RESET,
		.queueFamilyIndex = chosen_family,
	};
	if (g_vk.create_command_pool(state.device, &pool_info, null, &state.commandPool) != VkResult.SUCCESS)
	{
		state.commandPool = (VkCommandPool)0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan command pool creation failed");
		render_vulkan_cleanup(state);
		return false;
	}
	VkCommandBufferAllocateInfo allocate_info = {
		.sType = VkStructureType.COMMAND_BUFFER_ALLOCATE_INFO,
		.pNext = null,
		.commandPool = state.commandPool,
		.level = VkCommandBufferLevel.PRIMARY,
		.commandBufferCount = 1,
	};
	if (g_vk.allocate_command_buffers(state.device, &allocate_info, &state.command_buffer) != VkResult.SUCCESS)
	{
		state.command_buffer = (VkCommandBuffer)0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan command buffer allocation failed");
		render_vulkan_cleanup(state);
		return false;
	}
	RenderSurfaceInfo surface_info;
	if (!render_platform_query_surface(window, &surface_info, error))
	{
		render_vulkan_cleanup(state);
		return false;
	}
	if (surface_info.width > 0 && surface_info.height > 0)
	{
		if (!render_vulkan_window_apply_surface(state, surface_info, error))
		{
			render_vulkan_cleanup(state);
			return false;
		}
	}
	else
	{
		state.window.width = 0;
		state.window.height = 0;
		state.window.logical_width = surface_info.logical_width;
		state.window.logical_height = surface_info.logical_height;
		state.window.scale = surface_info.scale > 0.0f ? surface_info.scale : 1.0f;
		state.window.recreate_pending = true;
	}
	return true;
}

fn bool render_vulkan_configure_surface(void* ctx, RenderSurfaceInfo info, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	render_error_clear(error);
	return render_vulkan_window_apply_surface(state, info, error);
}

fn RenderPresentationInfo render_vulkan_presentation_info(void* ctx)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	if (state == null || !state.window.windowed) return { };
	VulkanWindowState* window = &state.window;
	return {
		.windowed = true,
		.width = window.extent_width,
		.height = window.extent_height,
		.logical_width = window.logical_width,
		.logical_height = window.logical_height,
		.scale = window.scale,
		.swapchain_images = window.swapchain_ready ? window.image_count : 0,
		.frames_presented = window.frames_presented,
		.swapchain_recreations = window.swapchain_recreations,
		.out_of_date_count = window.out_of_date_count,
		.suboptimal_count = window.suboptimal_count,
		.readback_available = window.readback_available,
	};
}

fn void render_vulkan_window_cleanup(VulkanOffscreenState* state)
{
	VulkanWindowState* window = &state.window;
	if (state.device != (VkDevice)0 && g_vk.device_wait_idle != null)
	{
		(void)g_vk.device_wait_idle(state.device);
	}
	render_vulkan_window_destroy_swapchain(state);
	if (window.surface != (VkSurfaceKHR)0)
	{
		if (g_vk_wsi.destroy_surface != null && state.instance != (VkInstance)0)
		{
			g_vk_wsi.destroy_surface(state.instance, window.surface, null);
		}
		window.surface = (VkSurfaceKHR)0;
	}
	window.platform_window = null;
	window.windowed = false;
	vulkan_wsi_reset();
}