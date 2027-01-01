module yun::render;

import vulkan;

alias VkGetInstanceProcAddrFn = fn void*(VkInstance instance, ZString name);
alias VkGetDeviceProcAddrFn = fn void*(VkDevice device, ZString name);
alias VkCreateInstanceFn = fn VkResult(
	VkInstanceCreateInfo* info,
	VkAllocationCallbacks* allocator,
	VkInstance* instance
);
alias VkDestroyInstanceFn = fn void(VkInstance instance, VkAllocationCallbacks* allocator);
alias VkEnumeratePhysicalDevicesFn = fn VkResult(VkInstance instance, uint* count, VkPhysicalDevice* devices);
alias VkGetPhysicalDevicePropertiesFn = fn void(VkPhysicalDevice physical_device, VkPhysicalDeviceProperties* props);
alias VkGetPhysicalDeviceQueueFamilyPropertiesFn = fn void(
	VkPhysicalDevice physical_device,
	uint* count,
	VkQueueFamilyProperties* properties
);
alias VkGetPhysicalDeviceMemoryPropertiesFn = fn void(
	VkPhysicalDevice physical_device,
	VkPhysicalDeviceMemoryProperties* properties
);
alias VkCreateDeviceFn = fn VkResult(
	VkPhysicalDevice physical_device,
	VkDeviceCreateInfo* info,
	VkAllocationCallbacks* allocator,
	VkDevice* device
);
alias VkDestroyDeviceFn = fn void(VkDevice device, VkAllocationCallbacks* allocator);
alias VkGetDeviceQueueFn = fn void(VkDevice device, uint queue_family_index, uint queue_index, VkQueue* queue);
alias VkQueueSubmitFn = fn VkResult(VkQueue queue, uint submit_count, VkSubmitInfo* submits, VkFence fence);
alias VkQueueWaitIdleFn = fn VkResult(VkQueue queue);
alias VkDeviceWaitIdleFn = fn VkResult(VkDevice device);
alias VkCreateImageFn = fn VkResult(
	VkDevice device,
	VkImageCreateInfo* info,
	VkAllocationCallbacks* allocator,
	VkImage* image
);
alias VkDestroyImageFn = fn void(VkDevice device, VkImage image, VkAllocationCallbacks* allocator);
alias VkGetImageMemoryRequirementsFn = fn void(VkDevice device, VkImage image, VkMemoryRequirements* requirements);
alias VkCreateImageViewFn = fn VkResult(
	VkDevice device,
	VkImageViewCreateInfo* info,
	VkAllocationCallbacks* allocator,
	VkImageView* view
);
alias VkDestroyImageViewFn = fn void(VkDevice device, VkImageView view, VkAllocationCallbacks* allocator);
alias VkCreateBufferFn = fn VkResult(
	VkDevice device,
	VkBufferCreateInfo* info,
	VkAllocationCallbacks* allocator,
	VkBuffer* buffer
);
alias VkDestroyBufferFn = fn void(VkDevice device, VkBuffer buffer, VkAllocationCallbacks* allocator);
alias VkGetBufferMemoryRequirementsFn = fn void(VkDevice device, VkBuffer buffer, VkMemoryRequirements* requirements);
alias VkAllocateMemoryFn = fn VkResult(
	VkDevice device,
	VkMemoryAllocateInfo* info,
	VkAllocationCallbacks* allocator,
	VkDeviceMemory* memory
);
alias VkFreeMemoryFn = fn void(VkDevice device, VkDeviceMemory memory, VkAllocationCallbacks* allocator);
alias VkBindImageMemoryFn = fn VkResult(VkDevice device, VkImage image, VkDeviceMemory memory, VkDeviceSize offset);
alias VkBindBufferMemoryFn = fn VkResult(VkDevice device, VkBuffer buffer, VkDeviceMemory memory, VkDeviceSize offset);
alias VkMapMemoryFn = fn VkResult(
	VkDevice device,
	VkDeviceMemory memory,
	VkDeviceSize offset,
	VkDeviceSize size,
	VkMemoryMapFlags flags,
	void** data
);
alias VkUnmapMemoryFn = fn void(VkDevice device, VkDeviceMemory memory);
alias VkCreateRenderPassFn = fn VkResult(
	VkDevice device,
	VkRenderPassCreateInfo* info,
	VkAllocationCallbacks* allocator,
	VkRenderPass* pass
);
alias VkDestroyRenderPassFn = fn void(VkDevice device, VkRenderPass pass, VkAllocationCallbacks* allocator);
alias VkCreateFramebufferFn = fn VkResult(
	VkDevice device,
	VkFramebufferCreateInfo* info,
	VkAllocationCallbacks* allocator,
	VkFramebuffer* fb
);
alias VkDestroyFramebufferFn = fn void(VkDevice device, VkFramebuffer fb, VkAllocationCallbacks* allocator);
alias VkCreateShaderModuleFn = fn VkResult(
	VkDevice device,
	VkShaderModuleCreateInfo* info,
	VkAllocationCallbacks* allocator,
	VkShaderModule* out_module
);
alias VkDestroyShaderModuleFn = fn void(
	VkDevice device,
	VkShaderModule shader_module,
	VkAllocationCallbacks* allocator
);
alias VkCreatePipelineLayoutFn = fn VkResult(
	VkDevice device,
	VkPipelineLayoutCreateInfo* info,
	VkAllocationCallbacks* allocator,
	VkPipelineLayout* layout
);
alias VkDestroyPipelineLayoutFn = fn void(VkDevice device, VkPipelineLayout layout, VkAllocationCallbacks* allocator);
alias VkCreateGraphicsPipelinesFn = fn VkResult(
	VkDevice device,
	VkPipelineCache cache,
	uint count,
	VkGraphicsPipelineCreateInfo* infos,
	VkAllocationCallbacks* allocator,
	VkPipeline* pipelines
);
alias VkDestroyPipelineFn = fn void(VkDevice device, VkPipeline pipeline, VkAllocationCallbacks* allocator);
alias VkCreateCommandPoolFn = fn VkResult(
	VkDevice device,
	VkCommandPoolCreateInfo* info,
	VkAllocationCallbacks* allocator,
	VkCommandPool* pool
);
alias VkDestroyCommandPoolFn = fn void(VkDevice device, VkCommandPool pool, VkAllocationCallbacks* allocator);
alias VkAllocateCommandBuffersFn = fn VkResult(
	VkDevice device,
	VkCommandBufferAllocateInfo* info,
	VkCommandBuffer* buffers
);
alias VkResetCommandBufferFn = fn VkResult(VkCommandBuffer buffer, VkCommandBufferResetFlags flags);
alias VkBeginCommandBufferFn = fn VkResult(VkCommandBuffer buffer, VkCommandBufferBeginInfo* info);
alias VkEndCommandBufferFn = fn VkResult(VkCommandBuffer buffer);
alias VkCmdBeginRenderPassFn = fn void(VkCommandBuffer buffer, VkRenderPassBeginInfo* info, VkSubpassContents contents);
alias VkCmdEndRenderPassFn = fn void(VkCommandBuffer buffer);
alias VkCmdBindPipelineFn = fn void(VkCommandBuffer buffer, VkPipelineBindPoint bind_point, VkPipeline pipeline);
alias VkCmdSetViewportFn = fn void(VkCommandBuffer buffer, uint first, uint count, VkViewport* viewports);
alias VkCmdSetScissorFn = fn void(VkCommandBuffer buffer, uint first, uint count, VkRect2D* scissors);
alias VkCmdBindVertexBuffersFn = fn void(
	VkCommandBuffer buffer,
	uint first_binding,
	uint binding_count,
	VkBuffer* buffers,
	VkDeviceSize* offsets
);
alias VkCmdDrawFn = fn void(
	VkCommandBuffer buffer,
	uint vertex_count,
	uint instance_count,
	uint first_vertex,
	uint first_instance
);
alias VkCmdPushConstantsFn = fn void(
	VkCommandBuffer buffer,
	VkPipelineLayout layout,
	VkShaderStageFlags stage_flags,
	uint offset,
	uint size,
	void* values
);
alias VkCmdCopyImageToBufferFn = fn void(
	VkCommandBuffer buffer,
	VkImage image,
	VkImageLayout layout,
	VkBuffer dst_buffer,
	uint region_count,
	VkBufferImageCopy* regions
);
alias VkCmdCopyBufferToImageFn = fn void(
	VkCommandBuffer buffer,
	VkBuffer src_buffer,
	VkImage dst_image,
	VkImageLayout dst_image_layout,
	uint region_count,
	VkBufferImageCopy* regions
);
alias VkCmdCopyBufferFn = fn void(
	VkCommandBuffer buffer,
	VkBuffer src_buffer,
	VkBuffer dst_buffer,
	uint region_count,
	VkBufferCopy* regions
);
alias VkCmdBlitImageFn = fn void(
	VkCommandBuffer buffer,
	VkImage src_image,
	VkImageLayout src_image_layout,
	VkImage dst_image,
	VkImageLayout dst_image_layout,
	uint region_count,
	VkImageBlit* regions,
	VkFilter filter
);
alias VkCreateSamplerFn = fn VkResult(
	VkDevice device,
	VkSamplerCreateInfo* info,
	VkAllocationCallbacks* allocator,
	VkSampler* sampler
);
alias VkDestroySamplerFn = fn void(VkDevice device, VkSampler sampler, VkAllocationCallbacks* allocator);
alias VkCreateDescriptorSetLayoutFn = fn VkResult(
	VkDevice device,
	VkDescriptorSetLayoutCreateInfo* info,
	VkAllocationCallbacks* allocator,
	VkDescriptorSetLayout* layout
);
alias VkDestroyDescriptorSetLayoutFn = fn void(
	VkDevice device,
	VkDescriptorSetLayout layout,
	VkAllocationCallbacks* allocator
);
alias VkCreateDescriptorPoolFn = fn VkResult(
	VkDevice device,
	VkDescriptorPoolCreateInfo* info,
	VkAllocationCallbacks* allocator,
	VkDescriptorPool* pool
);
alias VkDestroyDescriptorPoolFn = fn void(VkDevice device, VkDescriptorPool pool, VkAllocationCallbacks* allocator);
alias VkAllocateDescriptorSetsFn = fn VkResult(
	VkDevice device,
	VkDescriptorSetAllocateInfo* info,
	VkDescriptorSet* sets
);
alias VkUpdateDescriptorSetsFn = fn void(
	VkDevice device,
	uint write_count,
	VkWriteDescriptorSet* writes,
	uint copy_count,
	VkCopyDescriptorSet* copies
);
alias VkCmdBindDescriptorSetsFn = fn void(
	VkCommandBuffer buffer,
	VkPipelineBindPoint bind_point,
	VkPipelineLayout layout,
	uint first_set,
	uint set_count,
	VkDescriptorSet* sets,
	uint dynamic_offset_count,
	uint* dynamic_offsets
);
alias VkResetDescriptorPoolFn = fn VkResult(VkDevice device, VkDescriptorPool pool, VkDescriptorPoolResetFlags flags);