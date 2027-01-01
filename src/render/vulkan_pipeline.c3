module yun::render;

import vulkan;

const uint RENDER_VULKAN_DESCRIPTOR_MAX_SETS = 64;

fn bool render_vulkan_create_render_pass(VulkanOffscreenState* state, RenderError* error)
{
	VkAttachmentDescription attachment = {
		.flags = 0,
		.format = VkFormat.R8G8B8A8_UNORM,
		.samples = VkSampleCountFlagBits.COUNT_1_BIT,
		.loadOp = VkAttachmentLoadOp.CLEAR,
		.storeOp = VkAttachmentStoreOp.STORE,
		.stencilLoadOp = VkAttachmentLoadOp.DONT_CARE,
		.stencilStoreOp = VkAttachmentStoreOp.DONT_CARE,
		.initialLayout = VkImageLayout.UNDEFINED,
		.finalLayout = VkImageLayout.TRANSFER_SRC_OPTIMAL,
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
	VkRenderPassCreateInfo info = {
		.sType = VkStructureType.RENDER_PASS_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.attachmentCount = 1,
		.pAttachments = &attachment,
		.subpassCount = 1,
		.pSubpasses = &subpass,
		.dependencyCount = 2,
		.pDependencies = &dependencies[0],
	};
	VkResult result = g_vk.create_render_pass(state.device, &info, null, &state.renderPass);
	if (result != VkResult.SUCCESS)
	{
		state.renderPass = (VkRenderPass)0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan render pass creation failed");
		return false;
	}
	return true;
}

fn bool render_vulkan_create_shader_module(
	VulkanOffscreenState* state,
	uint[] code,
	VkShaderModule* out_module,
	RenderError* error
)
{
	VkShaderModuleCreateInfo info = {
		.sType = VkStructureType.SHADER_MODULE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.codeSize = (usz)code.len * 4,
		.pCode = code.ptr,
	};
	VkResult result = g_vk.create_shader_module(state.device, &info, null, out_module);
	if (result != VkResult.SUCCESS)
	{
		*out_module = (VkShaderModule)0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan shader module creation failed");
		return false;
	}
	return true;
}

fn bool render_vulkan_create_pipeline_layout(VulkanOffscreenState* state, RenderError* error)
{
	VkPushConstantRange push_range = {
		.stageFlags = (VkShaderStageFlags)VkShaderStageFlagBits.FRAGMENT_BIT,
		.offset = 0,
		.size = VULKAN_MATERIAL_PUSH_CONSTANT_SIZE,
	};
	VkPipelineLayoutCreateInfo layout_info = {
		.sType = VkStructureType.PIPELINE_LAYOUT_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.setLayoutCount = 0,
		.pSetLayouts = null,
		.pushConstantRangeCount = 1,
		.pPushConstantRanges = &push_range,
	};
	if (g_vk.create_pipeline_layout(state.device, &layout_info, null, &state.pipeline_layout) != VkResult.SUCCESS)
	{
		state.pipeline_layout = (VkPipelineLayout)0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan pipeline layout creation failed");
		return false;
	}
	return true;
}

fn bool render_vulkan_create_texture_layouts(VulkanOffscreenState* state, RenderError* error)
{
	if (state.texture_pipeline_layout != (VkPipelineLayout)0) return true;
	VkDescriptorSetLayoutBinding binding = {
		.binding = 0,
		.descriptorType = VkDescriptorType.COMBINED_IMAGE_SAMPLER,
		.descriptorCount = 1,
		.stageFlags = RENDER_VK_STAGE_FRAGMENT,
		.pImmutableSamplers = null,
	};
	VkDescriptorSetLayoutCreateInfo set_info = {
		.sType = VkStructureType.DESCRIPTOR_SET_LAYOUT_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.bindingCount = 1,
		.pBindings = &binding,
	};
	if (g_vk.create_descriptor_set_layout(state.device, &set_info, null, &state.texture_set_layout) != VkResult.SUCCESS)
	{
		state.texture_set_layout = (VkDescriptorSetLayout)0;
		render_error_set(
			error,
			RenderErrorKind.BACKEND_FAILURE,
			"Vulkan texture descriptor set layout creation failed"
		);
		return false;
	}
	VkDescriptorPoolSize pool_size = {
		.type = VkDescriptorType.COMBINED_IMAGE_SAMPLER,
		.descriptorCount = RENDER_VULKAN_DESCRIPTOR_MAX_SETS,
	};
	VkDescriptorPoolCreateInfo pool_info = {
		.sType = VkStructureType.DESCRIPTOR_POOL_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.maxSets = RENDER_VULKAN_DESCRIPTOR_MAX_SETS,
		.poolSizeCount = 1,
		.pPoolSizes = &pool_size,
	};
	if (g_vk.create_descriptor_pool(state.device, &pool_info, null, &state.descriptor_pool) != VkResult.SUCCESS)
	{
		state.descriptor_pool = (VkDescriptorPool)0;
		g_vk.destroy_descriptor_set_layout(state.device, state.texture_set_layout, null);
		state.texture_set_layout = (VkDescriptorSetLayout)0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan texture descriptor pool creation failed");
		return false;
	}
	VkPushConstantRange push_range = {
		.stageFlags = (VkShaderStageFlags)VkShaderStageFlagBits.FRAGMENT_BIT,
		.offset = 0,
		.size = VULKAN_MATERIAL_PUSH_CONSTANT_SIZE,
	};
	VkPipelineLayoutCreateInfo layout_info = {
		.sType = VkStructureType.PIPELINE_LAYOUT_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.setLayoutCount = 1,
		.pSetLayouts = &state.texture_set_layout,
		.pushConstantRangeCount = 1,
		.pPushConstantRanges = &push_range,
	};
	if (g_vk.create_pipeline_layout(
		state.device,
		&layout_info,
		null,
		&state.texture_pipeline_layout
	) != VkResult.SUCCESS)
	{
		state.texture_pipeline_layout = (VkPipelineLayout)0;
		g_vk.destroy_descriptor_pool(state.device, state.descriptor_pool, null);
		state.descriptor_pool = (VkDescriptorPool)0;
		g_vk.destroy_descriptor_set_layout(state.device, state.texture_set_layout, null);
		state.texture_set_layout = (VkDescriptorSetLayout)0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan texture pipeline layout creation failed");
		return false;
	}
	return true;
}

fn bool render_vulkan_create_graphics_pipeline_with_shaders(
	VulkanOffscreenState* state,
	VkRenderPass render_pass,
	uint[] vert_code,
	uint[] frag_code,
	VkPipelineLayout layout,
	bool has_depth,
	bool alpha_blend,
	VkPipeline* out_pipeline,
	RenderError* error
)
{
	*out_pipeline = (VkPipeline)0;
	VkShaderModule vert_module;
	VkShaderModule frag_module;
	if (!render_vulkan_create_shader_module(state, vert_code, &vert_module, error)) return false;
	if (!render_vulkan_create_shader_module(state, frag_code, &frag_module, error))
	{
		g_vk.destroy_shader_module(state.device, vert_module, null);
		return false;
	}
	VkPipelineShaderStageCreateInfo[2] stages = {
		{
			.sType = VkStructureType.PIPELINE_SHADER_STAGE_CREATE_INFO,
			.pNext = null,
			.flags = 0,
			.stage = VkShaderStageFlagBits.VERTEX_BIT,
			.vkmodule = vert_module,
			.pName = "main",
			.pSpecializationInfo = null,
		},
		{
			.sType = VkStructureType.PIPELINE_SHADER_STAGE_CREATE_INFO,
			.pNext = null,
			.flags = 0,
			.stage = VkShaderStageFlagBits.FRAGMENT_BIT,
			.vkmodule = frag_module,
			.pName = "main",
			.pSpecializationInfo = null,
		},
	};
	VkVertexInputBindingDescription binding = {
		.binding = 0,
		.stride = 32,
		.inputRate = VkVertexInputRate.VERTEX,
	};
	VkVertexInputAttributeDescription[3] attributes = {
		{
			.location = 0,
			.binding = 0,
			.format = VkFormat.R32G32_SFLOAT,
			.offset = 0,
		},
		{
			.location = 1,
			.binding = 0,
			.format = VkFormat.R32G32_SFLOAT,
			.offset = 8,
		},
		{
			.location = 2,
			.binding = 0,
			.format = VkFormat.R32G32B32A32_SFLOAT,
			.offset = 16,
		},
	};
	VkPipelineVertexInputStateCreateInfo vertex_input = {
		.sType = VkStructureType.PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.vertexBindingDescriptionCount = 1,
		.pVertexBindingDescriptions = &binding,
		.vertexAttributeDescriptionCount = 3,
		.pVertexAttributeDescriptions = &attributes[0],
	};
	VkPipelineInputAssemblyStateCreateInfo input_assembly = {
		.sType = VkStructureType.PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.topology = VkPrimitiveTopology.TRIANGLE_LIST,
		.primitiveRestartEnable = 0,
	};
	VkViewport dummy_viewport = {
		.x = 0.0f,
		.y = 0.0f,
		.width = 1.0f,
		.height = 1.0f,
		.minDepth = 0.0f,
		.maxDepth = 1.0f,
	};
	VkRect2D dummy_scissor = {
		.offset = { 0, 0 },
		.extent = { 1, 1 },
	};
	VkPipelineViewportStateCreateInfo viewport_state = {
		.sType = VkStructureType.PIPELINE_VIEWPORT_STATE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.viewportCount = 1,
		.pViewports = &dummy_viewport,
		.scissorCount = 1,
		.pScissors = &dummy_scissor,
	};
	VkPipelineRasterizationStateCreateInfo rasterization = {
		.sType = VkStructureType.PIPELINE_RASTERIZATION_STATE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.depthClampEnable = 0,
		.rasterizerDiscardEnable = 0,
		.polygonMode = VkPolygonMode.FILL,
		.cullMode = RENDER_VK_CULL_NONE,
		.frontFace = VkFrontFace.COUNTER_CLOCKWISE,
		.depthBiasEnable = 0,
		.depthBiasConstantFactor = 0.0f,
		.depthBiasClamp = 0.0f,
		.depthBiasSlopeFactor = 0.0f,
		.lineWidth = 1.0f,
	};
	VkPipelineMultisampleStateCreateInfo multisample = {
		.sType = VkStructureType.PIPELINE_MULTISAMPLE_STATE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.rasterizationSamples = VkSampleCountFlagBits.COUNT_1_BIT,
		.sampleShadingEnable = 0,
		.minSampleShading = 0.0f,
		.pSampleMask = null,
		.alphaToCoverageEnable = 0,
		.alphaToOneEnable = 0,
	};
	VkPipelineColorBlendAttachmentState color_attachment = {
		.blendEnable = alpha_blend ? 1 : 0,
		.srcColorBlendFactor = alpha_blend ? VkBlendFactor.SRC_ALPHA : VkBlendFactor.ONE,
		.dstColorBlendFactor = alpha_blend ? VkBlendFactor.ONE_MINUS_SRC_ALPHA : VkBlendFactor.ZERO,
		.colorBlendOp = VkBlendOp.ADD,
		.srcAlphaBlendFactor = VkBlendFactor.ONE,
		.dstAlphaBlendFactor = alpha_blend ? VkBlendFactor.ONE_MINUS_SRC_ALPHA : VkBlendFactor.ZERO,
		.alphaBlendOp = VkBlendOp.ADD,
		.colorWriteMask = RENDER_VK_COLOR_WRITE_ALL,
	};
	VkPipelineColorBlendStateCreateInfo color_blend = {
		.sType = VkStructureType.PIPELINE_COLOR_BLEND_STATE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.logicOpEnable = 0,
		.logicOp = VkLogicOp.CLEAR,
		.attachmentCount = 1,
		.pAttachments = &color_attachment,
		.blendConstants = { 0.0f, 0.0f, 0.0f, 0.0f },
	};
	VkDynamicState[2] dynamic_states = { VkDynamicState.VIEWPORT, VkDynamicState.SCISSOR };
	VkPipelineDynamicStateCreateInfo dynamic = {
		.sType = VkStructureType.PIPELINE_DYNAMIC_STATE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.dynamicStateCount = 2,
		.pDynamicStates = &dynamic_states[0],
	};
	VkStencilOpState stencil_default = {
		.failOp = VkStencilOp.KEEP,
		.passOp = VkStencilOp.KEEP,
		.depthFailOp = VkStencilOp.KEEP,
		.compareOp = VkCompareOp.ALWAYS,
		.compareMask = 0xFF,
		.writeMask = 0xFF,
		.reference = 0,
	};
	VkPipelineDepthStencilStateCreateInfo depth_state = {
		.sType = VkStructureType.PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO,
		.pNext = null,
		.flags = 0,
		.depthTestEnable = 1,
		.depthWriteEnable = 1,
		.depthCompareOp = VkCompareOp.LESS_OR_EQUAL,
		.depthBoundsTestEnable = 0,
		.stencilTestEnable = 0,
		.front = stencil_default,
		.back = stencil_default,
		.minDepthBounds = 0.0f,
		.maxDepthBounds = 1.0f,
	};
	VkGraphicsPipelineCreateInfo pipeline_info = {
		.sType = VkStructureType.GRAPHICS_PIPELINE_CREATE_INFO,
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
		.pDepthStencilState = has_depth ? &depth_state : null,
		.pColorBlendState = &color_blend,
		.pDynamicState = &dynamic,
		.layout = layout,
		.renderPass = render_pass,
		.subpass = 0,
		.basePipelineHandle = (VkPipeline)0,
		.basePipelineIndex = -1,
	};
	VkPipeline pipeline;
	VkResult result = g_vk.create_graphics_pipelines(
		state.device,
		(VkPipelineCache)0,
		1,
		&pipeline_info,
		null,
		&pipeline
	);
	g_vk.destroy_shader_module(state.device, vert_module, null);
	g_vk.destroy_shader_module(state.device, frag_module, null);
	if (result != VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan graphics pipeline creation failed");
		return false;
	}
	*out_pipeline = pipeline;
	return true;
}

fn bool render_vulkan_create_graphics_pipeline(
	VulkanOffscreenState* state,
	VkRenderPass render_pass,
	bool has_depth,
	VkPipeline* out_pipeline,
	RenderError* error
)
{
	uint[] vert_code = RENDER_SPV_RECT_VERT;
	uint[] frag_code = RENDER_SPV_RECT_FRAG;
	return render_vulkan_create_graphics_pipeline_with_shaders(
		state,
		render_pass,
		vert_code,
		frag_code,
		state.pipeline_layout,
		has_depth,
		false,
		out_pipeline,
		error
	);
}

fn bool render_vulkan_create_textured_pipeline(
	VulkanOffscreenState* state,
	VkRenderPass render_pass,
	bool has_depth,
	VkPipeline* out_pipeline,
	RenderError* error
)
{
	if (!render_vulkan_create_texture_layouts(state, error)) return false;
	uint[] vert_code = RENDER_SPV_TEXTURE_VERT;
	uint[] frag_code = RENDER_SPV_TEXTURE_FRAG;
	return render_vulkan_create_graphics_pipeline_with_shaders(
		state,
		render_pass,
		vert_code,
		frag_code,
		state.texture_pipeline_layout,
		has_depth,
		false,
		out_pipeline,
		error
	);
}

fn bool render_vulkan_create_pipeline(VulkanOffscreenState* state, RenderError* error)
{
	if (!render_vulkan_create_pipeline_layout(state, error)) return false;
	if (!render_vulkan_create_graphics_pipeline(state, state.renderPass, false, &state.pipeline, error)) return false;
	if (!render_vulkan_create_textured_pipeline(
		state,
		state.renderPass,
		false,
		&state.textured_pipeline,
		error
	)) return false;
	if (!render_vulkan_create_text_pipeline(state, state.renderPass, false, &state.text_pipeline, error))
	{
		return false;
	}
	return render_vulkan_create_material_pipelines(
		state,
		state.renderPass,
		false,
		&state.material_rounded_pipeline,
		&state.material_inner_shadow_pipeline,
		error
	);
}