module yun::render;

fn bool render_vulkan_create_render_pass(VulkanOffscreenState* state, RenderError* error)
{
	VulkanAttachmentDescription attachment = {
		.flags = 0,
		.format = VK_FORMAT_R8G8B8A8_UNORM,
		.samples = VK_SAMPLE_COUNT_1_BIT,
		.load_op = VK_ATTACHMENT_LOAD_OP_CLEAR,
		.store_op = VK_ATTACHMENT_STORE_OP_STORE,
		.stencil_load_op = VK_ATTACHMENT_LOAD_OP_DONT_CARE,
		.stencil_store_op = VK_ATTACHMENT_STORE_OP_DONT_CARE,
		.initial_layout = VK_IMAGE_LAYOUT_UNDEFINED,
		.final_layout = VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
	};
	VulkanAttachmentReference color_reference = {
		.attachment = 0,
		.layout = VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
	};
	VulkanSubpassDescription subpass = {
		.flags = 0,
		.pipeline_bind_point = VK_PIPELINE_BIND_POINT_GRAPHICS,
		.input_attachment_count = 0,
		.input_attachments = null,
		.color_attachment_count = 1,
		.color_attachments = &color_reference,
		.resolve_attachments = null,
		.depth_stencil_attachment = null,
		.preserve_attachment_count = 0,
		.preserve_attachments = null,
	};
	VulkanSubpassDependency[2] dependencies = {
		{
			.src_subpass = VK_SUBPASS_EXTERNAL,
			.dst_subpass = 0,
			.src_stage_mask = VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT,
			.dst_stage_mask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT,
			.src_access_mask = 0,
			.dst_access_mask = VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT,
			.dependency_flags = 0,
		},
		{
			.src_subpass = 0,
			.dst_subpass = VK_SUBPASS_EXTERNAL,
			.src_stage_mask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT,
			.dst_stage_mask = VK_PIPELINE_STAGE_TRANSFER_BIT,
			.src_access_mask = VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT,
			.dst_access_mask = VK_ACCESS_TRANSFER_READ_BIT,
			.dependency_flags = 0,
		},
	};
	VulkanRenderPassCreateInfo info = {
		.s_type = VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO,
		.p_next = null,
		.flags = 0,
		.attachment_count = 1,
		.attachments = &attachment,
		.subpass_count = 1,
		.subpasses = &subpass,
		.dependency_count = 2,
		.dependencies = &dependencies[0],
	};
	VulkanResult result = g_vk.create_render_pass(state.device, &info, null, &state.render_pass);
	if (result != VK_SUCCESS)
	{
		state.render_pass = 0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan render pass creation failed");
		return false;
	}
	return true;
}

fn bool render_vulkan_create_shader_module(
	VulkanOffscreenState* state,
	uint[] code,
	VulkanShaderModule* out_module,
	RenderError* error
)
{
	VulkanShaderModuleCreateInfo info = {
		.s_type = VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO,
		.p_next = null,
		.flags = 0,
		.code_size = (usz)code.len * 4,
		.code = code.ptr,
	};
	VulkanResult result = g_vk.create_shader_module(state.device, &info, null, out_module);
	if (result != VK_SUCCESS)
	{
		*out_module = 0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan shader module creation failed");
		return false;
	}
	return true;
}

fn bool render_vulkan_create_pipeline(VulkanOffscreenState* state, RenderError* error)
{
	VulkanPipelineLayoutCreateInfo layout_info = {
		.s_type = VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO,
		.p_next = null,
		.flags = 0,
		.set_layout_count = 0,
		.set_layouts = null,
		.push_constant_range_count = 0,
		.push_constant_ranges = null,
	};
	if (g_vk.create_pipeline_layout(state.device, &layout_info, null, &state.pipeline_layout) != VK_SUCCESS)
	{
		state.pipeline_layout = 0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan pipeline layout creation failed");
		return false;
	}
	uint[] vert_code = RENDER_SPV_RECT_VERT;
	uint[] frag_code = RENDER_SPV_RECT_FRAG;
	VulkanShaderModule vert_module;
	VulkanShaderModule frag_module;
	if (!render_vulkan_create_shader_module(state, vert_code, &vert_module, error)) return false;
	if (!render_vulkan_create_shader_module(state, frag_code, &frag_module, error))
	{
		g_vk.destroy_shader_module(state.device, vert_module, null);
		return false;
	}
	VulkanPipelineShaderStageCreateInfo[2] stages = {
		{
			.s_type = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO,
			.p_next = null,
			.flags = 0,
			.stage = VK_SHADER_STAGE_VERTEX_BIT,
			.shader_module = vert_module,
			.name = "main",
			.specialization_info = null,
		},
		{
			.s_type = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO,
			.p_next = null,
			.flags = 0,
			.stage = VK_SHADER_STAGE_FRAGMENT_BIT,
			.shader_module = frag_module,
			.name = "main",
			.specialization_info = null,
		},
	};
	VulkanVertexInputBindingDescription binding = {
		.binding = 0,
		.stride = 24,
		.input_rate = VK_VERTEX_INPUT_RATE_VERTEX,
	};
	VulkanVertexInputAttributeDescription[2] attributes = {
		{
			.location = 0,
			.binding = 0,
			.format = VK_FORMAT_R32G32_SFLOAT,
			.offset = 0,
		},
		{
			.location = 1,
			.binding = 0,
			.format = VK_FORMAT_R32G32B32A32_SFLOAT,
			.offset = 8,
		},
	};
	VulkanPipelineVertexInputStateCreateInfo vertex_input = {
		.s_type = VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO,
		.p_next = null,
		.flags = 0,
		.vertex_binding_description_count = 1,
		.vertex_binding_descriptions = &binding,
		.vertex_attribute_description_count = 2,
		.vertex_attribute_descriptions = &attributes[0],
	};
	VulkanPipelineInputAssemblyStateCreateInfo input_assembly = {
		.s_type = VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO,
		.p_next = null,
		.flags = 0,
		.topology = VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST,
		.primitive_restart_enable = 0,
	};
	VulkanViewport dummy_viewport = {
		.x = 0.0f,
		.y = 0.0f,
		.width = 1.0f,
		.height = 1.0f,
		.min_depth = 0.0f,
		.max_depth = 1.0f,
	};
	VulkanRect2D dummy_scissor = {
		.offset = { 0, 0 },
		.extent = { 1, 1 },
	};
	VulkanPipelineViewportStateCreateInfo viewport_state = {
		.s_type = VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO,
		.p_next = null,
		.flags = 0,
		.viewport_count = 1,
		.viewports = &dummy_viewport,
		.scissor_count = 1,
		.scissors = &dummy_scissor,
	};
	VulkanPipelineRasterizationStateCreateInfo rasterization = {
		.s_type = VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO,
		.p_next = null,
		.flags = 0,
		.depth_clamp_enable = 0,
		.rasterizer_discard_enable = 0,
		.polygon_mode = VK_POLYGON_MODE_FILL,
		.cull_mode = VK_CULL_MODE_NONE,
		.front_face = VK_FRONT_FACE_COUNTER_CLOCKWISE,
		.depth_bias_enable = 0,
		.depth_bias_constant_factor = 0.0f,
		.depth_bias_clamp = 0.0f,
		.depth_bias_slope_factor = 0.0f,
		.line_width = 1.0f,
	};
	VulkanPipelineMultisampleStateCreateInfo multisample = {
		.s_type = VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO,
		.p_next = null,
		.flags = 0,
		.rasterization_samples = VK_SAMPLE_COUNT_1_BIT,
		.sample_shading_enable = 0,
		.min_sample_shading = 0.0f,
		.sample_mask = null,
		.alpha_to_coverage_enable = 0,
		.alpha_to_one_enable = 0,
	};
	VulkanPipelineColorBlendAttachmentState color_attachment = {
		.blend_enable = 0,
		.src_color_blend_factor = 0,
		.dst_color_blend_factor = 0,
		.color_blend_op = 0,
		.src_alpha_blend_factor = 0,
		.dst_alpha_blend_factor = 0,
		.alpha_blend_op = 0,
		.color_write_mask = 0xF,
	};
	VulkanPipelineColorBlendStateCreateInfo color_blend = {
		.s_type = VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO,
		.p_next = null,
		.flags = 0,
		.logic_op_enable = 0,
		.logic_op = 0,
		.attachment_count = 1,
		.attachments = &color_attachment,
		.blend_constants = { 0.0f, 0.0f, 0.0f, 0.0f },
	};
	int[2] dynamic_states = { VK_DYNAMIC_STATE_VIEWPORT, VK_DYNAMIC_STATE_SCISSOR };
	VulkanPipelineDynamicStateCreateInfo dynamic = {
		.s_type = VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO,
		.p_next = null,
		.flags = 0,
		.dynamic_state_count = 2,
		.dynamic_states = &dynamic_states[0],
	};
	VulkanGraphicsPipelineCreateInfo pipeline_info = {
		.s_type = VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO,
		.p_next = null,
		.flags = 0,
		.stage_count = 2,
		.stages = &stages[0],
		.vertex_input_state = &vertex_input,
		.input_assembly_state = &input_assembly,
		.tessellation_state = null,
		.viewport_state = &viewport_state,
		.rasterization_state = &rasterization,
		.multisample_state = &multisample,
		.depth_stencil_state = null,
		.color_blend_state = &color_blend,
		.dynamic_state = &dynamic,
		.layout = state.pipeline_layout,
		.render_pass = state.render_pass,
		.subpass = 0,
		.base_pipeline_handle = 0,
		.base_pipeline_index = -1,
	};
	VulkanResult result = g_vk.create_graphics_pipelines(state.device, 0, 1, &pipeline_info, null, &state.pipeline);
	g_vk.destroy_shader_module(state.device, vert_module, null);
	g_vk.destroy_shader_module(state.device, frag_module, null);
	if (result != VK_SUCCESS)
	{
		state.pipeline = 0;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan graphics pipeline creation failed");
		return false;
	}
	return true;
}