module yun::render;

import vulkan;

fn bool render_vulkan_swapchain_create_targets(
	VulkanOffscreenState* state,
	uint extent_width,
	uint extent_height,
	bool readback,
	RenderError* error
)
{
	VulkanWindowState* window = &state.window;
	VkAttachmentDescription attachment = {
		.flags = 0,
		.format = window.format,
		.samples = VkSampleCountFlagBits.COUNT_1_BIT,
		.loadOp = VkAttachmentLoadOp.CLEAR,
		.storeOp = VkAttachmentStoreOp.STORE,
		.stencilLoadOp = VkAttachmentLoadOp.DONT_CARE,
		.stencilStoreOp = VkAttachmentStoreOp.DONT_CARE,
		.initialLayout = VkImageLayout.UNDEFINED,
		.finalLayout = readback ? VkImageLayout.TRANSFER_SRC_OPTIMAL : RENDER_VK_IMAGE_LAYOUT_PRESENT_SRC,
	};
	VkAttachmentReference color_reference = {
		.attachment = 0,
		.layout = VkImageLayout.COLOR_ATTACHMENT_OPTIMAL,
	};
	VkSubpassDescription subpass = {
		.flags = 0,
		.pipelineBindPoint = VkPipelineBindPoint.GRAPHICS,
		.inputAttachmentCount = 0,
		.pInputAttachments = null,
		.colorAttachmentCount = 1,
		.pColorAttachments = &color_reference,
		.pResolveAttachments = null,
		.pDepthStencilAttachment = null,
		.preserveAttachmentCount = 0,
		.pPreserveAttachments = null,
	};
	VkSubpassDependency[2] dependencies = {
		{
			.srcSubpass = vk::VK_SUBPASS_EXTERNAL,
			.dstSubpass = 0,
			.srcStageMask = RENDER_VK_STAGE_TOP,
			.dstStageMask = RENDER_VK_STAGE_COLOR_OUTPUT,
			.srcAccessMask = (VkAccessFlags)0,
			.dstAccessMask = RENDER_VK_ACCESS_COLOR_WRITE,
			.dependencyFlags = 0,
		},
		{
			.srcSubpass = 0,
			.dstSubpass = vk::VK_SUBPASS_EXTERNAL,
			.srcStageMask = RENDER_VK_STAGE_COLOR_OUTPUT,
			.dstStageMask = RENDER_VK_STAGE_TRANSFER,
			.srcAccessMask = RENDER_VK_ACCESS_COLOR_WRITE,
			.dstAccessMask = RENDER_VK_ACCESS_TRANSFER_READ,
			.dependencyFlags = 0,
		},
	};
	VkRenderPassCreateInfo pass_info = {
		.sType = VkStructureType.RENDER_PASS_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.attachmentCount = 1,
		.pAttachments = &attachment,
		.subpassCount = 1,
		.pSubpasses = &subpass,
		.dependencyCount = readback ? 2 : 1,
		.pDependencies = &dependencies[0],
	};
	VkResult result = g_vk.create_render_pass(state.device, &pass_info, null, &window.render_pass);
	if (result != VkResult.SUCCESS)
	{
		window.render_pass = (VkRenderPass)0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan swapchain render pass creation failed");
		return false;
	}
	if (!render_vulkan_create_graphics_pipeline(state, window.render_pass, false, &window.pipeline, error))
	{
		return false;
	}
	if (!render_vulkan_create_line_pipeline(state, window.render_pass, false, &window.line_pipeline, error))
	{
		return false;
	}
	if (!render_vulkan_create_textured_pipeline(state, window.render_pass, false, &window.textured_pipeline, error))
	{
		return false;
	}
	if (!render_vulkan_create_text_pipeline(state, window.render_pass, false, &window.text_pipeline, error))
	{
		return false;
	}
	if (!render_vulkan_create_material_pipelines(
		state,
		window.render_pass,
		false,
		&window.material_rounded_pipeline,
		&window.material_inner_shadow_pipeline,
		&window.material_glass_pipeline,
		error
	)) return false;
	for (uint i = 0; i < window.image_count; i++)
	{
		VkFramebufferCreateInfo framebuffer_info = {
			.sType = VkStructureType.FRAMEBUFFER_CREATE_INFO,
			.pNext = null,
			.flags = 0,
			.renderPass = window.render_pass,
			.attachmentCount = 1,
			.pAttachments = &window.image_views[i],
			.width = extent_width,
			.height = extent_height,
			.layers = 1,
		};
		if (g_vk.create_framebuffer(state.device, &framebuffer_info, null, &window.framebuffers[i]) != VkResult.SUCCESS)
		{
			window.framebuffers[i] = (VkFramebuffer)0;
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan swapchain framebuffer creation failed");
			return false;
		}
	}
	VkSemaphoreCreateInfo semaphore_info = {
		.sType = VkStructureType.SEMAPHORE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
	};
	if (g_vk_wsi.create_semaphore(state.device, &semaphore_info, null, &window.image_available) != VkResult.SUCCESS)
	{
		window.image_available = (VkSemaphore)0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan presentation semaphore creation failed");
		return false;
	}
	if (g_vk_wsi.create_semaphore(state.device, &semaphore_info, null, &window.render_finished) != VkResult.SUCCESS)
	{
		window.render_finished = (VkSemaphore)0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan presentation semaphore creation failed");
		return false;
	}
	ulong readback_size = (ulong)extent_width * (ulong)extent_height * 4;
	if (readback && !render_vulkan_create_buffer(
		state,
		readback_size,
		RENDER_VK_BUFFER_USAGE_TRANSFER_DST,
		RENDER_VK_MEMORY_HOST_VISIBLE,
		&window.readback_buffer,
		&window.readback_memory,
		error
	))
	{
		return false;
	}
	return true;
}