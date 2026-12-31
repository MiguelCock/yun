module yun::render;

import std::gfx;
import std::os;
import std::os::env;

alias VulkanGetInstanceProcAddrFn = fn void*(void* instance, ZString name);
alias VulkanGetDeviceProcAddrFn = fn void*(void* device, ZString name);
alias VulkanCreateInstanceFn = fn int(VulkanInstanceCreateInfo* info, void* allocator, void** instance);
alias VulkanDestroyInstanceFn = fn void(void* instance, void* allocator);
alias VulkanEnumeratePhysicalDevicesFn = fn int(void* instance, uint* count, void** devices);
alias VulkanGetPhysicalDevicePropertiesFn = fn void(void* physical_device, VulkanPhysicalDeviceProperties* props);
alias VulkanGetPhysicalDeviceQueueFamilyPropertiesFn = fn void(
	void* physical_device,
	uint* count,
	VulkanQueueFamilyProperties* properties
);
alias VulkanGetPhysicalDeviceMemoryPropertiesFn = fn void(
	void* physical_device,
	VulkanPhysicalDeviceMemoryProperties* properties
);
alias VulkanCreateDeviceFn = fn int(
	void* physical_device,
	VulkanDeviceCreateInfo* info,
	void* allocator,
	void** device
);
alias VulkanDestroyDeviceFn = fn void(void* device, void* allocator);
alias VulkanGetDeviceQueueFn = fn void(void* device, uint queue_family_index, uint queue_index, void** queue);
alias VulkanQueueSubmitFn = fn int(void* queue, uint submit_count, VulkanSubmitInfo* submits, ulong fence);
alias VulkanQueueWaitIdleFn = fn int(void* queue);
alias VulkanDeviceWaitIdleFn = fn int(void* device);
alias VulkanCreateImageFn = fn int(void* device, VulkanImageCreateInfo* info, void* allocator, VulkanImage* image);
alias VulkanDestroyImageFn = fn void(void* device, VulkanImage image, void* allocator);
alias VulkanGetImageMemoryRequirementsFn = fn void(
	void* device,
	VulkanImage image,
	VulkanMemoryRequirements* requirements
);
alias VulkanCreateImageViewFn = fn int(
	void* device,
	VulkanImageViewCreateInfo* info,
	void* allocator,
	VulkanImageView* view
);
alias VulkanDestroyImageViewFn = fn void(void* device, VulkanImageView view, void* allocator);
alias VulkanCreateBufferFn = fn int(void* device, VulkanBufferCreateInfo* info, void* allocator, VulkanBuffer* buffer);
alias VulkanDestroyBufferFn = fn void(void* device, VulkanBuffer buffer, void* allocator);
alias VulkanGetBufferMemoryRequirementsFn = fn void(
	void* device,
	VulkanBuffer buffer,
	VulkanMemoryRequirements* requirements
);
alias VulkanAllocateMemoryFn = fn int(
	void* device,
	VulkanMemoryAllocateInfo* info,
	void* allocator,
	VulkanDeviceMemory* memory
);
alias VulkanFreeMemoryFn = fn void(void* device, VulkanDeviceMemory memory, void* allocator);
alias VulkanBindImageMemoryFn = fn int(void* device, VulkanImage image, VulkanDeviceMemory memory, ulong offset);
alias VulkanBindBufferMemoryFn = fn int(void* device, VulkanBuffer buffer, VulkanDeviceMemory memory, ulong offset);
alias VulkanMapMemoryFn = fn int(
	void* device,
	VulkanDeviceMemory memory,
	ulong offset,
	ulong size,
	uint flags,
	void** data
);
alias VulkanUnmapMemoryFn = fn void(void* device, VulkanDeviceMemory memory);
alias VulkanCreateRenderPassFn = fn int(
	void* device,
	VulkanRenderPassCreateInfo* info,
	void* allocator,
	VulkanRenderPass* pass
);
alias VulkanDestroyRenderPassFn = fn void(void* device, VulkanRenderPass pass, void* allocator);
alias VulkanCreateFramebufferFn = fn int(
	void* device,
	VulkanFramebufferCreateInfo* info,
	void* allocator,
	VulkanFramebuffer* fb
);
alias VulkanDestroyFramebufferFn = fn void(void* device, VulkanFramebuffer fb, void* allocator);
alias VulkanCreateShaderModuleFn = fn int(
	void* device,
	VulkanShaderModuleCreateInfo* info,
	void* allocator,
	VulkanShaderModule* out_module
);
alias VulkanDestroyShaderModuleFn = fn void(void* device, VulkanShaderModule shader_module, void* allocator);
alias VulkanCreatePipelineLayoutFn = fn int(
	void* device,
	VulkanPipelineLayoutCreateInfo* info,
	void* allocator,
	VulkanPipelineLayout* layout
);
alias VulkanDestroyPipelineLayoutFn = fn void(void* device, VulkanPipelineLayout layout, void* allocator);
alias VulkanCreateGraphicsPipelinesFn = fn int(
	void* device,
	ulong cache,
	uint count,
	VulkanGraphicsPipelineCreateInfo* infos,
	void* allocator,
	VulkanPipeline* pipelines
);
alias VulkanDestroyPipelineFn = fn void(void* device, VulkanPipeline pipeline, void* allocator);
alias VulkanCreateCommandPoolFn = fn int(
	void* device,
	VulkanCommandPoolCreateInfo* info,
	void* allocator,
	VulkanCommandPool* pool
);
alias VulkanDestroyCommandPoolFn = fn void(void* device, VulkanCommandPool pool, void* allocator);
alias VulkanAllocateCommandBuffersFn = fn int(
	void* device,
	VulkanCommandBufferAllocateInfo* info,
	VulkanCommandBuffer* buffers
);
alias VulkanResetCommandBufferFn = fn int(VulkanCommandBuffer buffer, uint flags);
alias VulkanBeginCommandBufferFn = fn int(VulkanCommandBuffer buffer, VulkanCommandBufferBeginInfo* info);
alias VulkanEndCommandBufferFn = fn int(VulkanCommandBuffer buffer);
alias VulkanCmdBeginRenderPassFn = fn void(VulkanCommandBuffer buffer, VulkanRenderPassBeginInfo* info, int contents);
alias VulkanCmdEndRenderPassFn = fn void(VulkanCommandBuffer buffer);
alias VulkanCmdBindPipelineFn = fn void(VulkanCommandBuffer buffer, int bind_point, VulkanPipeline pipeline);
alias VulkanCmdSetViewportFn = fn void(VulkanCommandBuffer buffer, uint first, uint count, VulkanViewport* viewports);
alias VulkanCmdSetScissorFn = fn void(VulkanCommandBuffer buffer, uint first, uint count, VulkanRect2D* scissors);
alias VulkanCmdBindVertexBuffersFn = fn void(
	VulkanCommandBuffer buffer,
	uint first_binding,
	uint binding_count,
	VulkanBuffer* buffers,
	ulong* offsets
);
alias VulkanCmdDrawFn = fn void(
	VulkanCommandBuffer buffer,
	uint vertex_count,
	uint instance_count,
	uint first_vertex,
	uint first_instance
);
alias VulkanCmdCopyImageToBufferFn = fn void(
	VulkanCommandBuffer buffer,
	VulkanImage image,
	int layout,
	VulkanBuffer dst_buffer,
	uint region_count,
	VulkanBufferImageCopy* regions
);

struct VulkanApi
{
	std::os::DylibHandle library;
	bool gfx_loaded;
	VulkanGetInstanceProcAddrFn get_instance_proc;
	VulkanGetDeviceProcAddrFn get_device_proc;
	VulkanCreateInstanceFn create_instance;
	VulkanDestroyInstanceFn destroy_instance;
	VulkanEnumeratePhysicalDevicesFn enumerate_physical_devices;
	VulkanGetPhysicalDevicePropertiesFn get_physical_device_properties;
	VulkanGetPhysicalDeviceQueueFamilyPropertiesFn get_physical_device_queue_family_properties;
	VulkanGetPhysicalDeviceMemoryPropertiesFn get_physical_device_memory_properties;
	VulkanCreateDeviceFn create_device;
	VulkanDestroyDeviceFn destroy_device;
	VulkanGetDeviceQueueFn get_device_queue;
	VulkanQueueSubmitFn queue_submit;
	VulkanQueueWaitIdleFn queue_wait_idle;
	VulkanDeviceWaitIdleFn device_wait_idle;
	VulkanCreateImageFn create_image;
	VulkanDestroyImageFn destroy_image;
	VulkanGetImageMemoryRequirementsFn get_image_memory_requirements;
	VulkanCreateImageViewFn create_image_view;
	VulkanDestroyImageViewFn destroy_image_view;
	VulkanCreateBufferFn create_buffer;
	VulkanDestroyBufferFn destroy_buffer;
	VulkanGetBufferMemoryRequirementsFn get_buffer_memory_requirements;
	VulkanAllocateMemoryFn allocate_memory;
	VulkanFreeMemoryFn free_memory;
	VulkanBindImageMemoryFn bind_image_memory;
	VulkanBindBufferMemoryFn bind_buffer_memory;
	VulkanMapMemoryFn map_memory;
	VulkanUnmapMemoryFn unmap_memory;
	VulkanCreateRenderPassFn create_render_pass;
	VulkanDestroyRenderPassFn destroy_render_pass;
	VulkanCreateFramebufferFn create_framebuffer;
	VulkanDestroyFramebufferFn destroy_framebuffer;
	VulkanCreateShaderModuleFn create_shader_module;
	VulkanDestroyShaderModuleFn destroy_shader_module;
	VulkanCreatePipelineLayoutFn create_pipeline_layout;
	VulkanDestroyPipelineLayoutFn destroy_pipeline_layout;
	VulkanCreateGraphicsPipelinesFn create_graphics_pipelines;
	VulkanDestroyPipelineFn destroy_pipeline;
	VulkanCreateCommandPoolFn create_command_pool;
	VulkanDestroyCommandPoolFn destroy_command_pool;
	VulkanAllocateCommandBuffersFn allocate_command_buffers;
	VulkanResetCommandBufferFn reset_command_buffer;
	VulkanBeginCommandBufferFn begin_command_buffer;
	VulkanEndCommandBufferFn end_command_buffer;
	VulkanCmdBeginRenderPassFn cmd_begin_render_pass;
	VulkanCmdEndRenderPassFn cmd_end_render_pass;
	VulkanCmdBindPipelineFn cmd_bind_pipeline;
	VulkanCmdSetViewportFn cmd_set_viewport;
	VulkanCmdSetScissorFn cmd_set_scissor;
	VulkanCmdBindVertexBuffersFn cmd_bind_vertex_buffers;
	VulkanCmdDrawFn cmd_draw;
	VulkanCmdCopyImageToBufferFn cmd_copy_image_to_buffer;
}

VulkanApi g_vk;

fn bool vulkan_api_begin_load(RenderError* error)
{
	g_vk = { };
	if (catch err = std::gfx::load_vulkan())
	{
		std::gfx::unload_vulkan();
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan loader is not available");
		return false;
	}
	g_vk.gfx_loaded = true;
	std::os::DylibHandle? library;
	$if env::WIN32:
		library = std::os::dlopen_any("vulkan-1.dll");
	$else
		$if env::DARWIN:
			library = std::os::dlopen_any("libvulkan.1.dylib", "libvulkan.dylib", "libMoltenVK.dylib");
		$else
			library = std::os::dlopen_any("libvulkan.so.1", "libvulkan.so", "libMoltenVK.so");
		$endif
	$endif
	if (catch err = library)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan library could not be loaded");
		vulkan_api_end_load();
		return false;
	}
	g_vk.library = library;
	void* proc = std::os::dlsym(g_vk.library, "vkGetInstanceProcAddr");
	if (proc == null)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "vkGetInstanceProcAddr is missing");
		vulkan_api_end_load();
		return false;
	}
	g_vk.get_instance_proc = (VulkanGetInstanceProcAddrFn)proc;
	void* create_instance = g_vk.get_instance_proc(null, "vkCreateInstance");
	if (create_instance == null)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "vkCreateInstance is missing");
		vulkan_api_end_load();
		return false;
	}
	g_vk.create_instance = (VulkanCreateInstanceFn)create_instance;
	return true;
}

fn bool vulkan_api_resolve_instance(VulkanInstance instance, RenderError* error)
{
	void* proc;
	proc = g_vk.get_instance_proc(instance, "vkDestroyInstance");
	g_vk.destroy_instance = (VulkanDestroyInstanceFn)proc;
	proc = g_vk.get_instance_proc(instance, "vkEnumeratePhysicalDevices");
	g_vk.enumerate_physical_devices = (VulkanEnumeratePhysicalDevicesFn)proc;
	proc = g_vk.get_instance_proc(instance, "vkGetPhysicalDeviceProperties");
	g_vk.get_physical_device_properties = (VulkanGetPhysicalDevicePropertiesFn)proc;
	proc = g_vk.get_instance_proc(instance, "vkGetPhysicalDeviceQueueFamilyProperties");
	g_vk.get_physical_device_queue_family_properties = (VulkanGetPhysicalDeviceQueueFamilyPropertiesFn)proc;
	proc = g_vk.get_instance_proc(instance, "vkGetPhysicalDeviceMemoryProperties");
	g_vk.get_physical_device_memory_properties = (VulkanGetPhysicalDeviceMemoryPropertiesFn)proc;
	proc = g_vk.get_instance_proc(instance, "vkCreateDevice");
	g_vk.create_device = (VulkanCreateDeviceFn)proc;
	proc = g_vk.get_instance_proc(instance, "vkGetDeviceProcAddr");
	g_vk.get_device_proc = (VulkanGetDeviceProcAddrFn)proc;
	if (g_vk.destroy_instance == null || g_vk.enumerate_physical_devices == null
		|| g_vk.get_physical_device_properties == null
		|| g_vk.get_physical_device_queue_family_properties == null
		|| g_vk.get_physical_device_memory_properties == null
		|| g_vk.create_device == null
		|| g_vk.get_device_proc == null)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan instance commands are missing");
		return false;
	}
	return true;
}

fn void* vulkan_device_proc(VulkanDevice device, ZString name)
{
	return g_vk.get_device_proc(device, name);
}

fn bool vulkan_api_resolve_device(VulkanDevice device, RenderError* error)
{
	void* proc;
	proc = vulkan_device_proc(device, "vkDestroyDevice");
	g_vk.destroy_device = (VulkanDestroyDeviceFn)proc;
	proc = vulkan_device_proc(device, "vkGetDeviceQueue");
	g_vk.get_device_queue = (VulkanGetDeviceQueueFn)proc;
	proc = vulkan_device_proc(device, "vkQueueSubmit");
	g_vk.queue_submit = (VulkanQueueSubmitFn)proc;
	proc = vulkan_device_proc(device, "vkQueueWaitIdle");
	g_vk.queue_wait_idle = (VulkanQueueWaitIdleFn)proc;
	proc = vulkan_device_proc(device, "vkDeviceWaitIdle");
	g_vk.device_wait_idle = (VulkanDeviceWaitIdleFn)proc;
	proc = vulkan_device_proc(device, "vkCreateImage");
	g_vk.create_image = (VulkanCreateImageFn)proc;
	proc = vulkan_device_proc(device, "vkDestroyImage");
	g_vk.destroy_image = (VulkanDestroyImageFn)proc;
	proc = vulkan_device_proc(device, "vkGetImageMemoryRequirements");
	g_vk.get_image_memory_requirements = (VulkanGetImageMemoryRequirementsFn)proc;
	proc = vulkan_device_proc(device, "vkCreateImageView");
	g_vk.create_image_view = (VulkanCreateImageViewFn)proc;
	proc = vulkan_device_proc(device, "vkDestroyImageView");
	g_vk.destroy_image_view = (VulkanDestroyImageViewFn)proc;
	proc = vulkan_device_proc(device, "vkCreateBuffer");
	g_vk.create_buffer = (VulkanCreateBufferFn)proc;
	proc = vulkan_device_proc(device, "vkDestroyBuffer");
	g_vk.destroy_buffer = (VulkanDestroyBufferFn)proc;
	proc = vulkan_device_proc(device, "vkGetBufferMemoryRequirements");
	g_vk.get_buffer_memory_requirements = (VulkanGetBufferMemoryRequirementsFn)proc;
	proc = vulkan_device_proc(device, "vkAllocateMemory");
	g_vk.allocate_memory = (VulkanAllocateMemoryFn)proc;
	proc = vulkan_device_proc(device, "vkFreeMemory");
	g_vk.free_memory = (VulkanFreeMemoryFn)proc;
	proc = vulkan_device_proc(device, "vkBindImageMemory");
	g_vk.bind_image_memory = (VulkanBindImageMemoryFn)proc;
	proc = vulkan_device_proc(device, "vkBindBufferMemory");
	g_vk.bind_buffer_memory = (VulkanBindBufferMemoryFn)proc;
	proc = vulkan_device_proc(device, "vkMapMemory");
	g_vk.map_memory = (VulkanMapMemoryFn)proc;
	proc = vulkan_device_proc(device, "vkUnmapMemory");
	g_vk.unmap_memory = (VulkanUnmapMemoryFn)proc;
	proc = vulkan_device_proc(device, "vkCreateRenderPass");
	g_vk.create_render_pass = (VulkanCreateRenderPassFn)proc;
	proc = vulkan_device_proc(device, "vkDestroyRenderPass");
	g_vk.destroy_render_pass = (VulkanDestroyRenderPassFn)proc;
	proc = vulkan_device_proc(device, "vkCreateFramebuffer");
	g_vk.create_framebuffer = (VulkanCreateFramebufferFn)proc;
	proc = vulkan_device_proc(device, "vkDestroyFramebuffer");
	g_vk.destroy_framebuffer = (VulkanDestroyFramebufferFn)proc;
	proc = vulkan_device_proc(device, "vkCreateShaderModule");
	g_vk.create_shader_module = (VulkanCreateShaderModuleFn)proc;
	proc = vulkan_device_proc(device, "vkDestroyShaderModule");
	g_vk.destroy_shader_module = (VulkanDestroyShaderModuleFn)proc;
	proc = vulkan_device_proc(device, "vkCreatePipelineLayout");
	g_vk.create_pipeline_layout = (VulkanCreatePipelineLayoutFn)proc;
	proc = vulkan_device_proc(device, "vkDestroyPipelineLayout");
	g_vk.destroy_pipeline_layout = (VulkanDestroyPipelineLayoutFn)proc;
	proc = vulkan_device_proc(device, "vkCreateGraphicsPipelines");
	g_vk.create_graphics_pipelines = (VulkanCreateGraphicsPipelinesFn)proc;
	proc = vulkan_device_proc(device, "vkDestroyPipeline");
	g_vk.destroy_pipeline = (VulkanDestroyPipelineFn)proc;
	proc = vulkan_device_proc(device, "vkCreateCommandPool");
	g_vk.create_command_pool = (VulkanCreateCommandPoolFn)proc;
	proc = vulkan_device_proc(device, "vkDestroyCommandPool");
	g_vk.destroy_command_pool = (VulkanDestroyCommandPoolFn)proc;
	proc = vulkan_device_proc(device, "vkAllocateCommandBuffers");
	g_vk.allocate_command_buffers = (VulkanAllocateCommandBuffersFn)proc;
	proc = vulkan_device_proc(device, "vkResetCommandBuffer");
	g_vk.reset_command_buffer = (VulkanResetCommandBufferFn)proc;
	proc = vulkan_device_proc(device, "vkBeginCommandBuffer");
	g_vk.begin_command_buffer = (VulkanBeginCommandBufferFn)proc;
	proc = vulkan_device_proc(device, "vkEndCommandBuffer");
	g_vk.end_command_buffer = (VulkanEndCommandBufferFn)proc;
	proc = vulkan_device_proc(device, "vkCmdBeginRenderPass");
	g_vk.cmd_begin_render_pass = (VulkanCmdBeginRenderPassFn)proc;
	proc = vulkan_device_proc(device, "vkCmdEndRenderPass");
	g_vk.cmd_end_render_pass = (VulkanCmdEndRenderPassFn)proc;
	proc = vulkan_device_proc(device, "vkCmdBindPipeline");
	g_vk.cmd_bind_pipeline = (VulkanCmdBindPipelineFn)proc;
	proc = vulkan_device_proc(device, "vkCmdSetViewport");
	g_vk.cmd_set_viewport = (VulkanCmdSetViewportFn)proc;
	proc = vulkan_device_proc(device, "vkCmdSetScissor");
	g_vk.cmd_set_scissor = (VulkanCmdSetScissorFn)proc;
	proc = vulkan_device_proc(device, "vkCmdBindVertexBuffers");
	g_vk.cmd_bind_vertex_buffers = (VulkanCmdBindVertexBuffersFn)proc;
	proc = vulkan_device_proc(device, "vkCmdDraw");
	g_vk.cmd_draw = (VulkanCmdDrawFn)proc;
	proc = vulkan_device_proc(device, "vkCmdCopyImageToBuffer");
	g_vk.cmd_copy_image_to_buffer = (VulkanCmdCopyImageToBufferFn)proc;
	if (g_vk.destroy_device == null || g_vk.get_device_queue == null || g_vk.queue_submit == null
		|| g_vk.queue_wait_idle == null
		|| g_vk.device_wait_idle == null
		|| g_vk.create_image == null
		|| g_vk.destroy_image == null
		|| g_vk.get_image_memory_requirements == null
		|| g_vk.create_image_view == null
		|| g_vk.destroy_image_view == null
		|| g_vk.create_buffer == null
		|| g_vk.destroy_buffer == null
		|| g_vk.get_buffer_memory_requirements == null
		|| g_vk.allocate_memory == null
		|| g_vk.free_memory == null
		|| g_vk.bind_image_memory == null
		|| g_vk.bind_buffer_memory == null
		|| g_vk.map_memory == null
		|| g_vk.unmap_memory == null
		|| g_vk.create_render_pass == null
		|| g_vk.destroy_render_pass == null
		|| g_vk.create_framebuffer == null
		|| g_vk.destroy_framebuffer == null
		|| g_vk.create_shader_module == null
		|| g_vk.destroy_shader_module == null
		|| g_vk.create_pipeline_layout == null
		|| g_vk.destroy_pipeline_layout == null
		|| g_vk.create_graphics_pipelines == null
		|| g_vk.destroy_pipeline == null
		|| g_vk.create_command_pool == null
		|| g_vk.destroy_command_pool == null
		|| g_vk.allocate_command_buffers == null
		|| g_vk.reset_command_buffer == null
		|| g_vk.begin_command_buffer == null
		|| g_vk.end_command_buffer == null
		|| g_vk.cmd_begin_render_pass == null
		|| g_vk.cmd_end_render_pass == null
		|| g_vk.cmd_bind_pipeline == null
		|| g_vk.cmd_set_viewport == null
		|| g_vk.cmd_set_scissor == null
		|| g_vk.cmd_bind_vertex_buffers == null
		|| g_vk.cmd_draw == null
		|| g_vk.cmd_copy_image_to_buffer == null)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan device commands are missing");
		return false;
	}
	return true;
}

fn void vulkan_api_end_load()
{
	g_vk.library.close();
	if (g_vk.gfx_loaded) std::gfx::unload_vulkan();
	g_vk = { };
}