module yun::render;

import vulkan;

import std::collections::list;

const uint VULKAN_OFFSCREEN_MAX_DIMENSION = 8192;

struct VulkanOffscreenState
{
	List{RenderDrawCommand} pending_commands;
	bool commands_initialized;
	bool in_frame;
	bool frame_submitted;
	bool has_frame;
	bool target_configured;
	bool software;
	uint max_target_dimension;
	int target_width;
	int target_height;
	RenderColor clear_color;
	VkInstance instance;
	VkPhysicalDevice physical_device;
	VkDevice device;
	VkQueue queue;
	uint queue_family;
	VkPhysicalDeviceMemoryProperties memory_properties;
	VkImage image;
	VkImageView image_view;
	VkDeviceMemory image_memory;
	VkBuffer readback_buffer;
	VkDeviceMemory readback_memory;
	ulong readback_size;
	VkRenderPass renderPass;
	VkFramebuffer framebuffer;
	VkPipelineLayout pipeline_layout;
	VkPipeline pipeline;
	VkCommandPool commandPool;
	VkCommandBuffer command_buffer;
	VulkanWindowState window;
}

VulkanOffscreenState g_vulkan;

fn bool render_vulkan_find_queue_family(VkPhysicalDevice device, uint* out_family)
{
	uint count = 0;
	g_vk.get_physical_device_queue_family_properties(device, &count, null);
	if (count == 0) return false;
	uint limit = count < 16 ? count : 16;
	VkQueueFamilyProperties[16] properties;
	count = limit;
	g_vk.get_physical_device_queue_family_properties(device, &count, &properties[0]);
	for (uint i = 0; i < count; i++)
	{
		if ((properties[i].queueFlags & RENDER_VK_QUEUE_GRAPHICS) != 0 && properties[i].queueCount > 0)
		{
			*out_family = i;
			return true;
		}
	}
	return false;
}

fn void render_vulkan_cleanup(VulkanOffscreenState* state)
{
	if (state.device != (VkDevice)0 && g_vk.device_wait_idle != null)
	{
		(void)g_vk.device_wait_idle(state.device);
	}
	render_vulkan_destroy_target(state);
	render_vulkan_window_cleanup(state);
	if (state.commands_initialized)
	{
		state.pending_commands.free();
		state.commands_initialized = false;
	}
	if (state.pipeline != (VkPipeline)0 && g_vk.destroy_pipeline != null)
	{
		g_vk.destroy_pipeline(state.device, state.pipeline, null);
	}
	if (state.pipeline_layout != (VkPipelineLayout)0 && g_vk.destroy_pipeline_layout != null)
	{
		g_vk.destroy_pipeline_layout(state.device, state.pipeline_layout, null);
	}
	if (state.renderPass != (VkRenderPass)0 && g_vk.destroy_render_pass != null)
	{
		g_vk.destroy_render_pass(state.device, state.renderPass, null);
	}
	if (state.commandPool != (VkCommandPool)0 && g_vk.destroy_command_pool != null)
	{
		g_vk.destroy_command_pool(state.device, state.commandPool, null);
	}
	if (state.device != (VkDevice)0 && g_vk.destroy_device != null)
	{
		g_vk.destroy_device(state.device, null);
	}
	if (state.instance != (VkInstance)0 && g_vk.destroy_instance != null)
	{
		g_vk.destroy_instance(state.instance, null);
	}
	vulkan_api_end_load();
	*state = { };
}

fn bool render_vulkan_init(void* ctx, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	render_error_clear(error);
	*state = { };
	state.pending_commands.init(mem);
	state.commands_initialized = true;
	if (!vulkan_api_begin_load(error))
	{
		render_vulkan_cleanup(state);
		return false;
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
		.enabledExtensionCount = 0,
		.ppEnabledExtensionNames = null,
	};
	VkResult instance_result = g_vk.create_instance(&instance_info, null, &state.instance);
	if (instance_result != VkResult.SUCCESS)
	{
		state.instance = (VkInstance)0;
		bool unavailable = instance_result == VkResult.ERROR_INCOMPATIBLE_DRIVER
			|| instance_result == VkResult.ERROR_INITIALIZATION_FAILED
			|| instance_result == VkResult.ERROR_EXTENSION_NOT_PRESENT;
		render_error_set(
			error,
			unavailable ? RenderErrorKind.UNSUPPORTED : RenderErrorKind.BACKEND_FAILURE,
			unavailable ? "no usable Vulkan driver is available" : "Vulkan instance creation failed"
		);
		render_vulkan_cleanup(state);
		return false;
	}
	if (!vulkan_api_resolve_instance(state.instance, error))
	{
		render_vulkan_cleanup(state);
		return false;
	}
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
		uint family;
		if (!render_vulkan_find_queue_family(devices[i], &family)) continue;
		VkPhysicalDeviceProperties properties;
		g_vk.get_physical_device_properties(devices[i], &properties);
		bool software = properties.deviceType == VkPhysicalDeviceType.CPU;
		if (chosen == (VkPhysicalDevice)0 || (!software && chosen_software))
		{
			chosen = devices[i];
			chosen_family = family;
			chosen_software = software;
			chosen_max_dimension = properties.limits.maxImageDimension2D;
			if (!software) break;
		}
	}
	if (chosen == (VkPhysicalDevice)0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "no Vulkan device with a graphics queue is available");
		render_vulkan_cleanup(state);
		return false;
	}
	state.physical_device = chosen;
	state.queue_family = chosen_family;
	state.software = chosen_software;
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
	VkDeviceCreateInfo device_info = {
		.sType = VkStructureType.DEVICE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.queueCreateInfoCount = 1,
		.pQueueCreateInfos = &queue_info,
		.enabledLayerCount = 0,
		.ppEnabledLayerNames = null,
		.enabledExtensionCount = 0,
		.ppEnabledExtensionNames = null,
		.pEnabledFeatures = null,
	};
	if (g_vk.create_device(chosen, &device_info, null, &state.device) != VkResult.SUCCESS)
	{
		state.device = (VkDevice)0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan logical device creation failed");
		render_vulkan_cleanup(state);
		return false;
	}
	if (!vulkan_api_resolve_device(state.device, error))
	{
		render_vulkan_cleanup(state);
		return false;
	}
	g_vk.get_device_queue(state.device, chosen_family, 0, &state.queue);
	if (!render_vulkan_create_render_pass(state, error) || !render_vulkan_create_pipeline(state, error))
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
	return true;
}

fn void render_vulkan_shutdown(void* ctx)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	render_vulkan_cleanup(state);
}

fn RenderDeviceInfo render_vulkan_device_info(void* ctx)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	bool windowed               = state != null && state.window.windowed;
	uint mask                   = RENDER_CAPABILITY_OFFSCREEN_CAPTURE;
	if (windowed)
	{
		mask = RENDER_CAPABILITY_PRESENTATION;
		if (state.window.readback_available) mask |= RENDER_CAPABILITY_OFFSCREEN_CAPTURE;
	}
	return {
		.kind = RenderBackendKind.VULKAN,
		.name = windowed ? "Vulkan windowed" : "Vulkan offscreen",
		.api_version = "Vulkan 1.0",
		.capabilities = {
			.mask = mask,
			.max_texture_size = 0,
			.max_render_targets = 0,
			.prefers_fallback = false,
		},
		.software = state != null && state.software,
	};
}

fn RenderBackendTable render_vulkan_backend_table()
{
	return {
		.ctx = &g_vulkan,
		.init = &render_vulkan_init,
		.init_windowed = &render_vulkan_init_windowed,
		.shutdown = &render_vulkan_shutdown,
		.device_info = &render_vulkan_device_info,
		.begin_frame = &render_vulkan_begin_frame,
		.submit = &render_vulkan_submit,
		.end_frame = &render_vulkan_end_frame,
		.configure_target = &render_vulkan_configure_target,
		.configure_surface = &render_vulkan_configure_surface,
		.presentation_info = &render_vulkan_presentation_info,
		.readback = &render_vulkan_readback,
		.texture_create = &render_vulkan_texture_create,
		.texture_destroy = &render_vulkan_texture_destroy,
		.texture_upload = &render_vulkan_texture_upload,
	};
}