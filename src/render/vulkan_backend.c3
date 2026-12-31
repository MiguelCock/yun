module yun::render;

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
	VulkanInstance instance;
	VulkanPhysicalDevice physical_device;
	VulkanDevice device;
	VulkanQueue queue;
	uint queue_family;
	VulkanPhysicalDeviceMemoryProperties memory_properties;
	VulkanImage image;
	VulkanImageView image_view;
	VulkanDeviceMemory image_memory;
	VulkanBuffer readback_buffer;
	VulkanDeviceMemory readback_memory;
	ulong readback_size;
	VulkanRenderPass render_pass;
	VulkanFramebuffer framebuffer;
	VulkanPipelineLayout pipeline_layout;
	VulkanPipeline pipeline;
	VulkanCommandPool command_pool;
	VulkanCommandBuffer command_buffer;
}

VulkanOffscreenState g_vulkan;

fn bool render_vulkan_find_queue_family(VulkanPhysicalDevice device, uint* out_family)
{
	uint count = 0;
	g_vk.get_physical_device_queue_family_properties(device, &count, null);
	if (count == 0) return false;
	uint limit = count < 16 ? count : 16;
	VulkanQueueFamilyProperties[16] properties;
	count = limit;
	g_vk.get_physical_device_queue_family_properties(device, &count, &properties[0]);
	for (uint i = 0; i < count; i++)
	{
		if ((properties[i].queue_flags & VK_QUEUE_GRAPHICS_BIT) != 0 && properties[i].queue_count > 0)
		{
			*out_family = i;
			return true;
		}
	}
	return false;
}

fn void render_vulkan_cleanup(VulkanOffscreenState* state)
{
	if (state.device != null && g_vk.device_wait_idle != null)
	{
		(void)g_vk.device_wait_idle(state.device);
	}
	render_vulkan_destroy_target(state);
	if (state.commands_initialized)
	{
		state.pending_commands.free();
		state.commands_initialized = false;
	}
	if (state.pipeline != 0 && g_vk.destroy_pipeline != null)
	{
		g_vk.destroy_pipeline(state.device, state.pipeline, null);
	}
	if (state.pipeline_layout != 0 && g_vk.destroy_pipeline_layout != null)
	{
		g_vk.destroy_pipeline_layout(state.device, state.pipeline_layout, null);
	}
	if (state.render_pass != 0 && g_vk.destroy_render_pass != null)
	{
		g_vk.destroy_render_pass(state.device, state.render_pass, null);
	}
	if (state.command_pool != 0 && g_vk.destroy_command_pool != null)
	{
		g_vk.destroy_command_pool(state.device, state.command_pool, null);
	}
	if (state.device != null && g_vk.destroy_device != null)
	{
		g_vk.destroy_device(state.device, null);
	}
	if (state.instance != null && g_vk.destroy_instance != null)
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
	VulkanApplicationInfo application = {
		.s_type = VK_STRUCTURE_TYPE_APPLICATION_INFO,
		.p_next = null,
		.application_name = "Yun",
		.application_version = 1,
		.engine_name = "Yun",
		.engine_version = 1,
		.api_version = 0x00400000,
	};
	VulkanInstanceCreateInfo instance_info = {
		.s_type = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO,
		.p_next = null,
		.flags = 0,
		.application_info = &application,
		.enabled_layer_count = 0,
		.enabled_layer_names = null,
		.enabled_extension_count = 0,
		.enabled_extension_names = null,
	};
	VulkanResult instance_result = g_vk.create_instance(&instance_info, null, &state.instance);
	if (instance_result != VK_SUCCESS)
	{
		state.instance = null;
		bool unavailable = instance_result == -9 || instance_result == -3 || instance_result == -7;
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
	uint device_count        = 0;
	VulkanResult enum_result = g_vk.enumerate_physical_devices(state.instance, &device_count, null);
	if (enum_result != VK_SUCCESS)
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
	VulkanPhysicalDevice[8] devices;
	uint limit = device_count < 8 ? device_count : 8;
	device_count = limit;
	VulkanResult enumerate_result = g_vk.enumerate_physical_devices(state.instance, &device_count, &devices[0]);
	if (enumerate_result != VK_SUCCESS && enumerate_result != 5)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan physical device enumeration failed");
		render_vulkan_cleanup(state);
		return false;
	}
	VulkanPhysicalDevice chosen = null;
	uint chosen_family          = 0;
	bool chosen_software        = false;
	uint chosen_max_dimension   = 0;
	for (uint i = 0; i < device_count; i++)
	{
		uint family;
		if (!render_vulkan_find_queue_family(devices[i], &family)) continue;
		VulkanPhysicalDeviceProperties properties;
		g_vk.get_physical_device_properties(devices[i], &properties);
		bool software = properties.device_type == VK_PHYSICAL_DEVICE_TYPE_CPU;
		if (chosen == null || (!software && chosen_software))
		{
			chosen = devices[i];
			chosen_family = family;
			chosen_software = software;
			chosen_max_dimension = properties.max_image_dimension_2d;
			if (!software) break;
		}
	}
	if (chosen == null)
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
	VulkanDeviceQueueCreateInfo queue_info = {
		.s_type = VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO,
		.p_next = null,
		.flags = 0,
		.queue_family_index = chosen_family,
		.queue_count = 1,
		.queue_priorities = &priority,
	};
	VulkanDeviceCreateInfo device_info = {
		.s_type = VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO,
		.p_next = null,
		.flags = 0,
		.queue_create_info_count = 1,
		.queue_create_infos = &queue_info,
		.enabled_layer_count = 0,
		.enabled_layer_names = null,
		.enabled_extension_count = 0,
		.enabled_extension_names = null,
		.enabled_features = null,
	};
	if (g_vk.create_device(chosen, &device_info, null, &state.device) != VK_SUCCESS)
	{
		state.device = null;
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
	VulkanCommandPoolCreateInfo pool_info = {
		.s_type = VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO,
		.p_next = null,
		.flags = VK_COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER_BIT,
		.queue_family_index = chosen_family,
	};
	if (g_vk.create_command_pool(state.device, &pool_info, null, &state.command_pool) != VK_SUCCESS)
	{
		state.command_pool = 0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan command pool creation failed");
		render_vulkan_cleanup(state);
		return false;
	}
	VulkanCommandBufferAllocateInfo allocate_info = {
		.s_type = VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO,
		.p_next = null,
		.command_pool = state.command_pool,
		.level = VK_COMMAND_BUFFER_LEVEL_PRIMARY,
		.command_buffer_count = 1,
	};
	if (g_vk.allocate_command_buffers(state.device, &allocate_info, &state.command_buffer) != VK_SUCCESS)
	{
		state.command_buffer = null;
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
	return {
		.kind = RenderBackendKind.VULKAN,
		.name = "Vulkan offscreen",
		.api_version = "Vulkan 1.0",
		.capabilities = {
			.mask = RENDER_CAPABILITY_OFFSCREEN_CAPTURE,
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
		.shutdown = &render_vulkan_shutdown,
		.device_info = &render_vulkan_device_info,
		.begin_frame = &render_vulkan_begin_frame,
		.submit = &render_vulkan_submit,
		.end_frame = &render_vulkan_end_frame,
		.configure_target = &render_vulkan_configure_target,
		.readback = &render_vulkan_readback,
		.texture_create = &render_vulkan_texture_create,
		.texture_destroy = &render_vulkan_texture_destroy,
		.texture_upload = &render_vulkan_texture_upload,
	};
}