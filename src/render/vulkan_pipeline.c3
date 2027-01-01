module yun::render;

import vulkan;

fn bool render_vulkan_create_render_pass(VulkanOffscreenState* state, RenderError* error)
{
	vk::VkAttachmentDescription attachment = {
		.flags = 0,
		.format = vk::VkFormat.R8G8B8A8_UNORM,
		.samples = vk::VkSampleCountFlagBits.COUNT_1_BIT,
		.loadOp = vk::VkAttachmentLoadOp.CLEAR,
		.storeOp = vk::VkAttachmentStoreOp.STORE,
		.stencilLoadOp = vk::VkAttachmentLoadOp.DONT_CARE,
		.stencilStoreOp = vk::VkAttachmentStoreOp.DONT_CARE,
		.initialLayout = vk::VkImageLayout.UNDEFINED,
		.finalLayout = vk::VkImageLayout.TRANSFER_SRC_OPTIMAL,
	};
	vk::VkAttachmentReference color_reference = {
		.attachment = 0,
		.layout = vk::VkImageLayout.COLOR_ATTACHMENT_OPTIMAL,
	};
	vk::VkSubpassDescription subpass = {
		.flags = 0,
		.pipelineBindPoint = vk::VkPipelineBindPoint.GRAPHICS,
		.inputAttachmentCount = 0,
		.pInputAttachments = null,
		.colorAttachmentCount = 1,
		.pColorAttachments = &color_reference,
		.pResolveAttachments = null,
		.pDepthStencilAttachment = null,
		.preserveAttachmentCount = 0,
		.pPreserveAttachments = null,
	};
	vk::VkSubpassDependency[2] dependencies = {
		{
			.srcSubpass = vk::VK_SUBPASS_EXTERNAL,
			.dstSubpass = 0,
			.srcStageMask = RENDER_VK_STAGE_TOP,
			.dstStageMask = RENDER_VK_STAGE_COLOR_OUTPUT,
			.srcAccessMask = (vk::VkAccessFlags)0,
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
	vk::VkRenderPassCreateInfo info = {
		.sType = vk::VkStructureType.RENDER_PASS_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.attachmentCount = 1,
		.pAttachments = &attachment,
		.subpassCount = 1,
		.pSubpasses = &subpass,
		.dependencyCount = 2,
		.pDependencies = &dependencies[0],
	};
	vk::VkResult result = g_vk.create_render_pass(state.device, &info, null, &state.renderPass);
	if (result != vk::VkResult.SUCCESS)
	{
		state.renderPass = (vk::VkRenderPass)0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan render pass creation failed");
		return false;
	}
	return true;
}

fn bool render_vulkan_create_shader_module(
	VulkanOffscreenState* state,
	uint[] code,
	vk::VkShaderModule* out_module,
	RenderError* error
)
{
	vk::VkShaderModuleCreateInfo info = {
		.sType = vk::VkStructureType.SHADER_MODULE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.codeSize = (usz)code.len * 4,
		.pCode = code.ptr,
	};
	vk::VkResult result = g_vk.create_shader_module(state.device, &info, null, out_module);
	if (result != vk::VkResult.SUCCESS)
	{
		*out_module = (vk::VkShaderModule)0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan shader module creation failed");
		return false;
	}
	return true;
}

fn bool render_vulkan_create_pipeline(VulkanOffscreenState* state, RenderError* error)
{
	vk::VkPipelineLayoutCreateInfo layout_info = {
		.sType = vk::VkStructureType.PIPELINE_LAYOUT_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.setLayoutCount = 0,
		.pSetLayouts = null,
		.pushConstantRangeCount = 0,
		.pPushConstantRanges = null,
	};
	if (g_vk.create_pipeline_layout(state.device, &layout_info, null, &state.pipeline_layout) != vk::VkResult.SUCCESS)
	{
		state.pipeline_layout = (vk::VkPipelineLayout)0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan pipeline layout creation failed");
		return false;
	}
	uint[] vert_code = RENDER_SPV_RECT_VERT;
	uint[] frag_code = RENDER_SPV_RECT_FRAG;
	vk::VkShaderModule vert_module;
	vk::VkShaderModule frag_module;
	if (!render_vulkan_create_shader_module(state, vert_code, &vert_module, error)) return false;
	if (!render_vulkan_create_shader_module(state, frag_code, &frag_module, error))
	{
		g_vk.destroy_shader_module(state.device, vert_module, null);
		return false;
	}
	vk::VkPipelineShaderStageCreateInfo[2] stages = {
		{
			.sType = vk::VkStructureType.PIPELINE_SHADER_STAGE_CREATE_INFO,
			.pNext = null,
			.flags = 0,
			.stage = vk::VkShaderStageFlagBits.VERTEX_BIT,
			.vkmodule = vert_module,
			.pName = "main",
			.pSpecializationInfo = null,
		},
		{
			.sType = vk::VkStructureType.PIPELINE_SHADER_STAGE_CREATE_INFO,
			.pNext = null,
			.flags = 0,
			.stage = vk::VkShaderStageFlagBits.FRAGMENT_BIT,
			.vkmodule = frag_module,
			.pName = "main",
			.pSpecializationInfo = null,
		},
	};
	vk::VkVertexInputBindingDescription binding = {
		.binding = 0,
		.stride = 24,
		.inputRate = vk::VkVertexInputRate.VERTEX,
	};
	vk::VkVertexInputAttributeDescription[2] attributes = {
		{
			.location = 0,
			.binding = 0,
			.format = vk::VkFormat.R32G32_SFLOAT,
			.offset = 0,
		},
		{
			.location = 1,
			.binding = 0,
			.format = vk::VkFormat.R32G32B32A32_SFLOAT,
			.offset = 8,
		},
	};
	vk::VkPipelineVertexInputStateCreateInfo vertex_input = {
		.sType = vk::VkStructureType.PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.vertexBindingDescriptionCount = 1,
		.pVertexBindingDescriptions = &binding,
		.vertexAttributeDescriptionCount = 2,
		.pVertexAttributeDescriptions = &attributes[0],
	};
	vk::VkPipelineInputAssemblyStateCreateInfo input_assembly = {
		.sType = vk::VkStructureType.PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.topology = vk::VkPrimitiveTopology.TRIANGLE_LIST,
		.primitiveRestartEnable = 0,
	};
	vk::VkViewport dummy_viewport = {
		.x = 0.0f,
		.y = 0.0f,
		.width = 1.0f,
		.height = 1.0f,
		.minDepth = 0.0f,
		.maxDepth = 1.0f,
	};
	vk::VkRect2D dummy_scissor = {
		.offset = { 0, 0 },
		.extent = { 1, 1 },
	};
	vk::VkPipelineViewportStateCreateInfo viewport_state = {
		.sType = vk::VkStructureType.PIPELINE_VIEWPORT_STATE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.viewportCount = 1,
		.pViewports = &dummy_viewport,
		.scissorCount = 1,
		.pScissors = &dummy_scissor,
	};
	vk::VkPipelineRasterizationStateCreateInfo rasterization = {
		.sType = vk::VkStructureType.PIPELINE_RASTERIZATION_STATE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.depthClampEnable = 0,
		.rasterizerDiscardEnable = 0,
		.polygonMode = vk::VkPolygonMode.FILL,
		.cullMode = RENDER_VK_CULL_NONE,
		.frontFace = vk::VkFrontFace.COUNTER_CLOCKWISE,
		.depthBiasEnable = 0,
		.depthBiasConstantFactor = 0.0f,
		.depthBiasClamp = 0.0f,
		.depthBiasSlopeFactor = 0.0f,
		.lineWidth = 1.0f,
	};
	vk::VkPipelineMultisampleStateCreateInfo multisample = {
		.sType = vk::VkStructureType.PIPELINE_MULTISAMPLE_STATE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.rasterizationSamples = vk::VkSampleCountFlagBits.COUNT_1_BIT,
		.sampleShadingEnable = 0,
		.minSampleShading = 0.0f,
		.pSampleMask = null,
		.alphaToCoverageEnable = 0,
		.alphaToOneEnable = 0,
	};
	vk::VkPipelineColorBlendAttachmentState color_attachment = {
		.blendEnable = 0,
		.srcColorBlendFactor = vk::VkBlendFactor.ONE,
		.dstColorBlendFactor = vk::VkBlendFactor.ZERO,
		.colorBlendOp = vk::VkBlendOp.ADD,
		.srcAlphaBlendFactor = vk::VkBlendFactor.ONE,
		.dstAlphaBlendFactor = vk::VkBlendFactor.ZERO,
		.alphaBlendOp = vk::VkBlendOp.ADD,
		.colorWriteMask = RENDER_VK_COLOR_WRITE_ALL,
	};
	vk::VkPipelineColorBlendStateCreateInfo color_blend = {
		.sType = vk::VkStructureType.PIPELINE_COLOR_BLEND_STATE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.logicOpEnable = 0,
		.logicOp = vk::VkLogicOp.CLEAR,
		.attachmentCount = 1,
		.pAttachments = &color_attachment,
		.blendConstants = { 0.0f, 0.0f, 0.0f, 0.0f },
	};
	vk::VkDynamicState[2] dynamic_states = { vk::VkDynamicState.VIEWPORT, vk::VkDynamicState.SCISSOR };
	vk::VkPipelineDynamicStateCreateInfo dynamic = {
		.sType = vk::VkStructureType.PIPELINE_DYNAMIC_STATE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.dynamicStateCount = 2,
		.pDynamicStates = &dynamic_states[0],
	};
	vk::VkGraphicsPipelineCreateInfo pipeline_info = {
		.sType = vk::VkStructureType.GRAPHICS_PIPELINE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.stageCount = 2,
		.pStages = &stages[0],
		.pVertexInputState = &vertex_input,
		.pInputAssemblyState = &input_assembly,
		.pTessellationState = null,
		.pViewportState = &viewport_state,
		.pRasterizationState = &rasterization,
		.pMultisampleState = &multisample,
		.pDepthStencilState = null,
		.pColorBlendState = &color_blend,
		.pDynamicState = &dynamic,
		.layout = state.pipeline_layout,
		.renderPass = state.renderPass,
		.subpass = 0,
		.basePipelineHandle = (vk::VkPipeline)0,
		.basePipelineIndex = -1,
	};
	vk::VkResult result = g_vk.create_graphics_pipelines(
		state.device,
		(vk::VkPipelineCache)0,
		1,
		&pipeline_info,
		null,
		&state.pipeline
	);
	g_vk.destroy_shader_module(state.device, vert_module, null);
	g_vk.destroy_shader_module(state.device, frag_module, null);
	if (result != vk::VkResult.SUCCESS)
	{
		state.pipeline = (vk::VkPipeline)0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan graphics pipeline creation failed");
		return false;
	}
	return true;
}