module yun::render;

import std::gfx;
import std::os;
import std::os::env;
import vulkan;

struct VulkanApi
{
	std::os::DylibHandle library;
	bool gfx_loaded;
	VkGetInstanceProcAddrFn get_instance_proc;
	VkGetDeviceProcAddrFn get_device_proc;
	VkCreateInstanceFn create_instance;
	VkDestroyInstanceFn destroy_instance;
	VkEnumeratePhysicalDevicesFn enumerate_physical_devices;
	VkGetPhysicalDevicePropertiesFn get_physical_device_properties;
	VkGetPhysicalDeviceQueueFamilyPropertiesFn get_physical_device_queue_family_properties;
	VkGetPhysicalDeviceMemoryPropertiesFn get_physical_device_memory_properties;
	VkCreateDeviceFn create_device;
	VkDestroyDeviceFn destroy_device;
	VkGetDeviceQueueFn get_device_queue;
	VkQueueSubmitFn queue_submit;
	VkQueueWaitIdleFn queue_wait_idle;
	VkDeviceWaitIdleFn device_wait_idle;
	VkCreateImageFn create_image;
	VkDestroyImageFn destroy_image;
	VkGetImageMemoryRequirementsFn get_image_memory_requirements;
	VkCreateImageViewFn create_image_view;
	VkDestroyImageViewFn destroy_image_view;
	VkCreateBufferFn create_buffer;
	VkDestroyBufferFn destroy_buffer;
	VkGetBufferMemoryRequirementsFn get_buffer_memory_requirements;
	VkAllocateMemoryFn allocate_memory;
	VkFreeMemoryFn free_memory;
	VkBindImageMemoryFn bind_image_memory;
	VkBindBufferMemoryFn bind_buffer_memory;
	VkMapMemoryFn map_memory;
	VkUnmapMemoryFn unmap_memory;
	VkCreateRenderPassFn create_render_pass;
	VkDestroyRenderPassFn destroy_render_pass;
	VkCreateFramebufferFn create_framebuffer;
	VkDestroyFramebufferFn destroy_framebuffer;
	VkCreateShaderModuleFn create_shader_module;
	VkDestroyShaderModuleFn destroy_shader_module;
	VkCreatePipelineLayoutFn create_pipeline_layout;
	VkDestroyPipelineLayoutFn destroy_pipeline_layout;
	VkCreateGraphicsPipelinesFn create_graphics_pipelines;
	VkDestroyPipelineFn destroy_pipeline;
	VkCreateCommandPoolFn create_command_pool;
	VkDestroyCommandPoolFn destroy_command_pool;
	VkAllocateCommandBuffersFn allocate_command_buffers;
	VkResetCommandBufferFn reset_command_buffer;
	VkBeginCommandBufferFn begin_command_buffer;
	VkEndCommandBufferFn end_command_buffer;
	VkCmdBeginRenderPassFn cmd_begin_render_pass;
	VkCmdEndRenderPassFn cmd_end_render_pass;
	VkCmdBindPipelineFn cmd_bind_pipeline;
	VkCmdSetViewportFn cmd_set_viewport;
	VkCmdSetScissorFn cmd_set_scissor;
	VkCmdBindVertexBuffersFn cmd_bind_vertex_buffers;
	VkCmdDrawFn cmd_draw;
	VkCmdPushConstantsFn cmd_push_constants;
	VkCmdCopyImageToBufferFn cmd_copy_image_to_buffer;
	VkCmdCopyBufferToImageFn cmd_copy_buffer_to_image;
	VkCmdCopyBufferFn cmd_copy_buffer;
	VkCmdPipelineBarrierFn cmd_pipeline_barrier;
	VkCmdBlitImageFn cmd_blit_image;
	VkCreateSamplerFn create_sampler;
	VkDestroySamplerFn destroy_sampler;
	VkCreateDescriptorSetLayoutFn create_descriptor_set_layout;
	VkDestroyDescriptorSetLayoutFn destroy_descriptor_set_layout;
	VkCreateDescriptorPoolFn create_descriptor_pool;
	VkDestroyDescriptorPoolFn destroy_descriptor_pool;
	VkAllocateDescriptorSetsFn allocate_descriptor_sets;
	VkUpdateDescriptorSetsFn update_descriptor_sets;
	VkCmdBindDescriptorSetsFn cmd_bind_descriptor_sets;
	VkResetDescriptorPoolFn reset_descriptor_pool;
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
	g_vk.get_instance_proc = (VkGetInstanceProcAddrFn)proc;
	void* create_instance = g_vk.get_instance_proc((vulkan::vk::VkInstance)0, "vkCreateInstance");
	if (create_instance == null)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "vkCreateInstance is missing");
		vulkan_api_end_load();
		return false;
	}
	g_vk.create_instance = (VkCreateInstanceFn)create_instance;
	return true;
}

fn bool vulkan_api_resolve_instance(vulkan::vk::VkInstance instance, RenderError* error)
{
	void* proc;
	proc = g_vk.get_instance_proc(instance, "vkDestroyInstance");
	g_vk.destroy_instance = (VkDestroyInstanceFn)proc;
	proc = g_vk.get_instance_proc(instance, "vkEnumeratePhysicalDevices");
	g_vk.enumerate_physical_devices = (VkEnumeratePhysicalDevicesFn)proc;
	proc = g_vk.get_instance_proc(instance, "vkGetPhysicalDeviceProperties");
	g_vk.get_physical_device_properties = (VkGetPhysicalDevicePropertiesFn)proc;
	proc = g_vk.get_instance_proc(instance, "vkGetPhysicalDeviceQueueFamilyProperties");
	g_vk.get_physical_device_queue_family_properties = (VkGetPhysicalDeviceQueueFamilyPropertiesFn)proc;
	proc = g_vk.get_instance_proc(instance, "vkGetPhysicalDeviceMemoryProperties");
	g_vk.get_physical_device_memory_properties = (VkGetPhysicalDeviceMemoryPropertiesFn)proc;
	proc = g_vk.get_instance_proc(instance, "vkCreateDevice");
	g_vk.create_device = (VkCreateDeviceFn)proc;
	proc = g_vk.get_instance_proc(instance, "vkGetDeviceProcAddr");
	g_vk.get_device_proc = (VkGetDeviceProcAddrFn)proc;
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

fn void* vulkan_device_proc(VkDevice device, ZString name)
{
	return g_vk.get_device_proc(device, name);
}

fn bool vulkan_api_resolve_device(VkDevice device, RenderError* error)
{
	void* proc;
	proc = vulkan_device_proc(device, "vkDestroyDevice");
	g_vk.destroy_device = (VkDestroyDeviceFn)proc;
	proc = vulkan_device_proc(device, "vkGetDeviceQueue");
	g_vk.get_device_queue = (VkGetDeviceQueueFn)proc;
	proc = vulkan_device_proc(device, "vkQueueSubmit");
	g_vk.queue_submit = (VkQueueSubmitFn)proc;
	proc = vulkan_device_proc(device, "vkQueueWaitIdle");
	g_vk.queue_wait_idle = (VkQueueWaitIdleFn)proc;
	proc = vulkan_device_proc(device, "vkDeviceWaitIdle");
	g_vk.device_wait_idle = (VkDeviceWaitIdleFn)proc;
	proc = vulkan_device_proc(device, "vkCreateImage");
	g_vk.create_image = (VkCreateImageFn)proc;
	proc = vulkan_device_proc(device, "vkDestroyImage");
	g_vk.destroy_image = (VkDestroyImageFn)proc;
	proc = vulkan_device_proc(device, "vkGetImageMemoryRequirements");
	g_vk.get_image_memory_requirements = (VkGetImageMemoryRequirementsFn)proc;
	proc = vulkan_device_proc(device, "vkCreateImageView");
	g_vk.create_image_view = (VkCreateImageViewFn)proc;
	proc = vulkan_device_proc(device, "vkDestroyImageView");
	g_vk.destroy_image_view = (VkDestroyImageViewFn)proc;
	proc = vulkan_device_proc(device, "vkCreateBuffer");
	g_vk.create_buffer = (VkCreateBufferFn)proc;
	proc = vulkan_device_proc(device, "vkDestroyBuffer");
	g_vk.destroy_buffer = (VkDestroyBufferFn)proc;
	proc = vulkan_device_proc(device, "vkGetBufferMemoryRequirements");
	g_vk.get_buffer_memory_requirements = (VkGetBufferMemoryRequirementsFn)proc;
	proc = vulkan_device_proc(device, "vkAllocateMemory");
	g_vk.allocate_memory = (VkAllocateMemoryFn)proc;
	proc = vulkan_device_proc(device, "vkFreeMemory");
	g_vk.free_memory = (VkFreeMemoryFn)proc;
	proc = vulkan_device_proc(device, "vkBindImageMemory");
	g_vk.bind_image_memory = (VkBindImageMemoryFn)proc;
	proc = vulkan_device_proc(device, "vkBindBufferMemory");
	g_vk.bind_buffer_memory = (VkBindBufferMemoryFn)proc;
	proc = vulkan_device_proc(device, "vkMapMemory");
	g_vk.map_memory = (VkMapMemoryFn)proc;
	proc = vulkan_device_proc(device, "vkUnmapMemory");
	g_vk.unmap_memory = (VkUnmapMemoryFn)proc;
	proc = vulkan_device_proc(device, "vkCreateRenderPass");
	g_vk.create_render_pass = (VkCreateRenderPassFn)proc;
	proc = vulkan_device_proc(device, "vkDestroyRenderPass");
	g_vk.destroy_render_pass = (VkDestroyRenderPassFn)proc;
	proc = vulkan_device_proc(device, "vkCreateFramebuffer");
	g_vk.create_framebuffer = (VkCreateFramebufferFn)proc;
	proc = vulkan_device_proc(device, "vkDestroyFramebuffer");
	g_vk.destroy_framebuffer = (VkDestroyFramebufferFn)proc;
	proc = vulkan_device_proc(device, "vkCreateShaderModule");
	g_vk.create_shader_module = (VkCreateShaderModuleFn)proc;
	proc = vulkan_device_proc(device, "vkDestroyShaderModule");
	g_vk.destroy_shader_module = (VkDestroyShaderModuleFn)proc;
	proc = vulkan_device_proc(device, "vkCreatePipelineLayout");
	g_vk.create_pipeline_layout = (VkCreatePipelineLayoutFn)proc;
	proc = vulkan_device_proc(device, "vkDestroyPipelineLayout");
	g_vk.destroy_pipeline_layout = (VkDestroyPipelineLayoutFn)proc;
	proc = vulkan_device_proc(device, "vkCreateGraphicsPipelines");
	g_vk.create_graphics_pipelines = (VkCreateGraphicsPipelinesFn)proc;
	proc = vulkan_device_proc(device, "vkDestroyPipeline");
	g_vk.destroy_pipeline = (VkDestroyPipelineFn)proc;
	proc = vulkan_device_proc(device, "vkCreateCommandPool");
	g_vk.create_command_pool = (VkCreateCommandPoolFn)proc;
	proc = vulkan_device_proc(device, "vkDestroyCommandPool");
	g_vk.destroy_command_pool = (VkDestroyCommandPoolFn)proc;
	proc = vulkan_device_proc(device, "vkAllocateCommandBuffers");
	g_vk.allocate_command_buffers = (VkAllocateCommandBuffersFn)proc;
	proc = vulkan_device_proc(device, "vkResetCommandBuffer");
	g_vk.reset_command_buffer = (VkResetCommandBufferFn)proc;
	proc = vulkan_device_proc(device, "vkBeginCommandBuffer");
	g_vk.begin_command_buffer = (VkBeginCommandBufferFn)proc;
	proc = vulkan_device_proc(device, "vkEndCommandBuffer");
	g_vk.end_command_buffer = (VkEndCommandBufferFn)proc;
	proc = vulkan_device_proc(device, "vkCmdBeginRenderPass");
	g_vk.cmd_begin_render_pass = (VkCmdBeginRenderPassFn)proc;
	proc = vulkan_device_proc(device, "vkCmdEndRenderPass");
	g_vk.cmd_end_render_pass = (VkCmdEndRenderPassFn)proc;
	proc = vulkan_device_proc(device, "vkCmdBindPipeline");
	g_vk.cmd_bind_pipeline = (VkCmdBindPipelineFn)proc;
	proc = vulkan_device_proc(device, "vkCmdSetViewport");
	g_vk.cmd_set_viewport = (VkCmdSetViewportFn)proc;
	proc = vulkan_device_proc(device, "vkCmdSetScissor");
	g_vk.cmd_set_scissor = (VkCmdSetScissorFn)proc;
	proc = vulkan_device_proc(device, "vkCmdBindVertexBuffers");
	g_vk.cmd_bind_vertex_buffers = (VkCmdBindVertexBuffersFn)proc;
	proc = vulkan_device_proc(device, "vkCmdDraw");
	g_vk.cmd_draw = (VkCmdDrawFn)proc;
	proc = vulkan_device_proc(device, "vkCmdPushConstants");
	g_vk.cmd_push_constants = (VkCmdPushConstantsFn)proc;
	proc = vulkan_device_proc(device, "vkCmdCopyImageToBuffer");
	g_vk.cmd_copy_image_to_buffer = (VkCmdCopyImageToBufferFn)proc;
	proc = vulkan_device_proc(device, "vkCmdCopyBufferToImage");
	g_vk.cmd_copy_buffer_to_image = (VkCmdCopyBufferToImageFn)proc;
	proc = vulkan_device_proc(device, "vkCmdCopyBuffer");
	g_vk.cmd_copy_buffer = (VkCmdCopyBufferFn)proc;
	proc = vulkan_device_proc(device, "vkCmdPipelineBarrier");
	g_vk.cmd_pipeline_barrier = (VkCmdPipelineBarrierFn)proc;
	proc = vulkan_device_proc(device, "vkCmdBlitImage");
	g_vk.cmd_blit_image = (VkCmdBlitImageFn)proc;
	proc = vulkan_device_proc(device, "vkCreateSampler");
	g_vk.create_sampler = (VkCreateSamplerFn)proc;
	proc = vulkan_device_proc(device, "vkDestroySampler");
	g_vk.destroy_sampler = (VkDestroySamplerFn)proc;
	proc = vulkan_device_proc(device, "vkCreateDescriptorSetLayout");
	g_vk.create_descriptor_set_layout = (VkCreateDescriptorSetLayoutFn)proc;
	proc = vulkan_device_proc(device, "vkDestroyDescriptorSetLayout");
	g_vk.destroy_descriptor_set_layout = (VkDestroyDescriptorSetLayoutFn)proc;
	proc = vulkan_device_proc(device, "vkCreateDescriptorPool");
	g_vk.create_descriptor_pool = (VkCreateDescriptorPoolFn)proc;
	proc = vulkan_device_proc(device, "vkDestroyDescriptorPool");
	g_vk.destroy_descriptor_pool = (VkDestroyDescriptorPoolFn)proc;
	proc = vulkan_device_proc(device, "vkAllocateDescriptorSets");
	g_vk.allocate_descriptor_sets = (VkAllocateDescriptorSetsFn)proc;
	proc = vulkan_device_proc(device, "vkUpdateDescriptorSets");
	g_vk.update_descriptor_sets = (VkUpdateDescriptorSetsFn)proc;
	proc = vulkan_device_proc(device, "vkCmdBindDescriptorSets");
	g_vk.cmd_bind_descriptor_sets = (VkCmdBindDescriptorSetsFn)proc;
	proc = vulkan_device_proc(device, "vkResetDescriptorPool");
	g_vk.reset_descriptor_pool = (VkResetDescriptorPoolFn)proc;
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
		|| g_vk.cmd_push_constants == null
		|| g_vk.cmd_copy_image_to_buffer == null
		|| g_vk.cmd_copy_buffer_to_image == null
		|| g_vk.cmd_copy_buffer == null
		|| g_vk.cmd_pipeline_barrier == null
		|| g_vk.cmd_blit_image == null
		|| g_vk.create_sampler == null
		|| g_vk.destroy_sampler == null
		|| g_vk.create_descriptor_set_layout == null
		|| g_vk.destroy_descriptor_set_layout == null
		|| g_vk.create_descriptor_pool == null
		|| g_vk.destroy_descriptor_pool == null
		|| g_vk.allocate_descriptor_sets == null
		|| g_vk.update_descriptor_sets == null
		|| g_vk.cmd_bind_descriptor_sets == null
		|| g_vk.reset_descriptor_pool == null)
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