module yun::render;

import vulkan;

alias VkGetInstanceProcAddrFn = fn void*(vk::VkInstance instance, ZString name);
alias VkGetDeviceProcAddrFn = fn void*(vk::VkDevice device, ZString name);
alias VkCreateInstanceFn = fn vk::VkResult(
	vk::VkInstanceCreateInfo* info,
	vk::VkAllocationCallbacks* allocator,
	vk::VkInstance* instance
);
alias VkDestroyInstanceFn = fn void(vk::VkInstance instance, vk::VkAllocationCallbacks* allocator);
alias VkEnumeratePhysicalDevicesFn = fn vk::VkResult(
	vk::VkInstance instance,
	uint* count,
	vk::VkPhysicalDevice* devices
);
alias VkGetPhysicalDevicePropertiesFn = fn void(
	vk::VkPhysicalDevice physical_device,
	vk::VkPhysicalDeviceProperties* props
);
alias VkGetPhysicalDeviceQueueFamilyPropertiesFn = fn void(
	vk::VkPhysicalDevice physical_device,
	uint* count,
	vk::VkQueueFamilyProperties* properties
);
alias VkGetPhysicalDeviceMemoryPropertiesFn = fn void(
	vk::VkPhysicalDevice physical_device,
	vk::VkPhysicalDeviceMemoryProperties* properties
);
alias VkCreateDeviceFn = fn vk::VkResult(
	vk::VkPhysicalDevice physical_device,
	vk::VkDeviceCreateInfo* info,
	vk::VkAllocationCallbacks* allocator,
	vk::VkDevice* device
);
alias VkDestroyDeviceFn = fn void(vk::VkDevice device, vk::VkAllocationCallbacks* allocator);
alias VkGetDeviceQueueFn = fn void(vk::VkDevice device, uint queue_family_index, uint queue_index, vk::VkQueue* queue);
alias VkQueueSubmitFn = fn vk::VkResult(
	vk::VkQueue queue,
	uint submit_count,
	vk::VkSubmitInfo* submits,
	vk::VkFence fence
);
alias VkQueueWaitIdleFn = fn vk::VkResult(vk::VkQueue queue);
alias VkDeviceWaitIdleFn = fn vk::VkResult(vk::VkDevice device);
alias VkCreateImageFn = fn vk::VkResult(
	vk::VkDevice device,
	vk::VkImageCreateInfo* info,
	vk::VkAllocationCallbacks* allocator,
	vk::VkImage* image
);
alias VkDestroyImageFn = fn void(vk::VkDevice device, vk::VkImage image, vk::VkAllocationCallbacks* allocator);
alias VkGetImageMemoryRequirementsFn = fn void(
	vk::VkDevice device,
	vk::VkImage image,
	vk::VkMemoryRequirements* requirements
);
alias VkCreateImageViewFn = fn vk::VkResult(
	vk::VkDevice device,
	vk::VkImageViewCreateInfo* info,
	vk::VkAllocationCallbacks* allocator,
	vk::VkImageView* view
);
alias VkDestroyImageViewFn = fn void(vk::VkDevice device, vk::VkImageView view, vk::VkAllocationCallbacks* allocator);
alias VkCreateBufferFn = fn vk::VkResult(
	vk::VkDevice device,
	vk::VkBufferCreateInfo* info,
	vk::VkAllocationCallbacks* allocator,
	vk::VkBuffer* buffer
);
alias VkDestroyBufferFn = fn void(vk::VkDevice device, vk::VkBuffer buffer, vk::VkAllocationCallbacks* allocator);
alias VkGetBufferMemoryRequirementsFn = fn void(
	vk::VkDevice device,
	vk::VkBuffer buffer,
	vk::VkMemoryRequirements* requirements
);
alias VkAllocateMemoryFn = fn vk::VkResult(
	vk::VkDevice device,
	vk::VkMemoryAllocateInfo* info,
	vk::VkAllocationCallbacks* allocator,
	vk::VkDeviceMemory* memory
);
alias VkFreeMemoryFn = fn void(vk::VkDevice device, vk::VkDeviceMemory memory, vk::VkAllocationCallbacks* allocator);
alias VkBindImageMemoryFn = fn vk::VkResult(
	vk::VkDevice device,
	vk::VkImage image,
	vk::VkDeviceMemory memory,
	vk::VkDeviceSize offset
);
alias VkBindBufferMemoryFn = fn vk::VkResult(
	vk::VkDevice device,
	vk::VkBuffer buffer,
	vk::VkDeviceMemory memory,
	vk::VkDeviceSize offset
);
alias VkMapMemoryFn = fn vk::VkResult(
	vk::VkDevice device,
	vk::VkDeviceMemory memory,
	vk::VkDeviceSize offset,
	vk::VkDeviceSize size,
	vk::VkMemoryMapFlags flags,
	void** data
);
alias VkUnmapMemoryFn = fn void(vk::VkDevice device, vk::VkDeviceMemory memory);
alias VkCreateRenderPassFn = fn vk::VkResult(
	vk::VkDevice device,
	vk::VkRenderPassCreateInfo* info,
	vk::VkAllocationCallbacks* allocator,
	vk::VkRenderPass* pass
);
alias VkDestroyRenderPassFn = fn void(vk::VkDevice device, vk::VkRenderPass pass, vk::VkAllocationCallbacks* allocator);
alias VkCreateFramebufferFn = fn vk::VkResult(
	vk::VkDevice device,
	vk::VkFramebufferCreateInfo* info,
	vk::VkAllocationCallbacks* allocator,
	vk::VkFramebuffer* fb
);
alias VkDestroyFramebufferFn = fn void(vk::VkDevice device, vk::VkFramebuffer fb, vk::VkAllocationCallbacks* allocator);
alias VkCreateShaderModuleFn = fn vk::VkResult(
	vk::VkDevice device,
	vk::VkShaderModuleCreateInfo* info,
	vk::VkAllocationCallbacks* allocator,
	vk::VkShaderModule* out_module
);
alias VkDestroyShaderModuleFn = fn void(
	vk::VkDevice device,
	vk::VkShaderModule shader_module,
	vk::VkAllocationCallbacks* allocator
);
alias VkCreatePipelineLayoutFn = fn vk::VkResult(
	vk::VkDevice device,
	vk::VkPipelineLayoutCreateInfo* info,
	vk::VkAllocationCallbacks* allocator,
	vk::VkPipelineLayout* layout
);
alias VkDestroyPipelineLayoutFn = fn void(
	vk::VkDevice device,
	vk::VkPipelineLayout layout,
	vk::VkAllocationCallbacks* allocator
);
alias VkCreateGraphicsPipelinesFn = fn vk::VkResult(
	vk::VkDevice device,
	vk::VkPipelineCache cache,
	uint count,
	vk::VkGraphicsPipelineCreateInfo* infos,
	vk::VkAllocationCallbacks* allocator,
	vk::VkPipeline* pipelines
);
alias VkDestroyPipelineFn = fn void(vk::VkDevice device, vk::VkPipeline pipeline, vk::VkAllocationCallbacks* allocator);
alias VkCreateCommandPoolFn = fn vk::VkResult(
	vk::VkDevice device,
	vk::VkCommandPoolCreateInfo* info,
	vk::VkAllocationCallbacks* allocator,
	vk::VkCommandPool* pool
);
alias VkDestroyCommandPoolFn = fn void(
	vk::VkDevice device,
	vk::VkCommandPool pool,
	vk::VkAllocationCallbacks* allocator
);
alias VkAllocateCommandBuffersFn = fn vk::VkResult(
	vk::VkDevice device,
	vk::VkCommandBufferAllocateInfo* info,
	vk::VkCommandBuffer* buffers
);
alias VkResetCommandBufferFn = fn vk::VkResult(vk::VkCommandBuffer buffer, vk::VkCommandBufferResetFlags flags);
alias VkBeginCommandBufferFn = fn vk::VkResult(vk::VkCommandBuffer buffer, vk::VkCommandBufferBeginInfo* info);
alias VkEndCommandBufferFn = fn vk::VkResult(vk::VkCommandBuffer buffer);
alias VkCmdBeginRenderPassFn = fn void(
	vk::VkCommandBuffer buffer,
	vk::VkRenderPassBeginInfo* info,
	vk::VkSubpassContents contents
);
alias VkCmdEndRenderPassFn = fn void(vk::VkCommandBuffer buffer);
alias VkCmdBindPipelineFn = fn void(
	vk::VkCommandBuffer buffer,
	vk::VkPipelineBindPoint bind_point,
	vk::VkPipeline pipeline
);
alias VkCmdSetViewportFn = fn void(vk::VkCommandBuffer buffer, uint first, uint count, vk::VkViewport* viewports);
alias VkCmdSetScissorFn = fn void(vk::VkCommandBuffer buffer, uint first, uint count, vk::VkRect2D* scissors);
alias VkCmdBindVertexBuffersFn = fn void(
	vk::VkCommandBuffer buffer,
	uint first_binding,
	uint binding_count,
	vk::VkBuffer* buffers,
	vk::VkDeviceSize* offsets
);
alias VkCmdDrawFn = fn void(
	vk::VkCommandBuffer buffer,
	uint vertex_count,
	uint instance_count,
	uint first_vertex,
	uint first_instance
);
alias VkCmdCopyImageToBufferFn = fn void(
	vk::VkCommandBuffer buffer,
	vk::VkImage image,
	vk::VkImageLayout layout,
	vk::VkBuffer dst_buffer,
	uint region_count,
	vk::VkBufferImageCopy* regions
);