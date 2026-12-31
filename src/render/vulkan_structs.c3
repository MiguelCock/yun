module yun::render;

struct VulkanPipelineLayoutCreateInfo
{
	int s_type;
	void* p_next;
	uint flags;
	uint set_layout_count;
	void* set_layouts;
	uint push_constant_range_count;
	void* push_constant_ranges;
}

struct VulkanPipelineShaderStageCreateInfo
{
	int s_type;
	void* p_next;
	uint flags;
	uint stage;
	VulkanShaderModule shader_module;
	ZString name;
	void* specialization_info;
}

struct VulkanVertexInputBindingDescription
{
	uint binding;
	uint stride;
	int input_rate;
}

struct VulkanVertexInputAttributeDescription
{
	uint location;
	uint binding;
	int format;
	uint offset;
}

struct VulkanPipelineVertexInputStateCreateInfo
{
	int s_type;
	void* p_next;
	uint flags;
	uint vertex_binding_description_count;
	VulkanVertexInputBindingDescription* vertex_binding_descriptions;
	uint vertex_attribute_description_count;
	VulkanVertexInputAttributeDescription* vertex_attribute_descriptions;
}

struct VulkanPipelineInputAssemblyStateCreateInfo
{
	int s_type;
	void* p_next;
	uint flags;
	int topology;
	uint primitive_restart_enable;
}

struct VulkanViewport
{
	float x;
	float y;
	float width;
	float height;
	float min_depth;
	float max_depth;
}

struct VulkanPipelineViewportStateCreateInfo
{
	int s_type;
	void* p_next;
	uint flags;
	uint viewport_count;
	VulkanViewport* viewports;
	uint scissor_count;
	VulkanRect2D* scissors;
}

struct VulkanPipelineRasterizationStateCreateInfo
{
	int s_type;
	void* p_next;
	uint flags;
	uint depth_clamp_enable;
	uint rasterizer_discard_enable;
	int polygon_mode;
	uint cull_mode;
	int front_face;
	uint depth_bias_enable;
	float depth_bias_constant_factor;
	float depth_bias_clamp;
	float depth_bias_slope_factor;
	float line_width;
}

struct VulkanPipelineMultisampleStateCreateInfo
{
	int s_type;
	void* p_next;
	uint flags;
	int rasterization_samples;
	uint sample_shading_enable;
	float min_sample_shading;
	void* sample_mask;
	uint alpha_to_coverage_enable;
	uint alpha_to_one_enable;
}

struct VulkanPipelineColorBlendAttachmentState
{
	uint blend_enable;
	int src_color_blend_factor;
	int dst_color_blend_factor;
	int color_blend_op;
	int src_alpha_blend_factor;
	int dst_alpha_blend_factor;
	int alpha_blend_op;
	uint color_write_mask;
}

struct VulkanPipelineColorBlendStateCreateInfo
{
	int s_type;
	void* p_next;
	uint flags;
	uint logic_op_enable;
	int logic_op;
	uint attachment_count;
	VulkanPipelineColorBlendAttachmentState* attachments;
	float[4] blend_constants;
}

struct VulkanPipelineDynamicStateCreateInfo
{
	int s_type;
	void* p_next;
	uint flags;
	uint dynamic_state_count;
	int* dynamic_states;
}

struct VulkanGraphicsPipelineCreateInfo
{
	int s_type;
	void* p_next;
	uint flags;
	uint stage_count;
	VulkanPipelineShaderStageCreateInfo* stages;
	VulkanPipelineVertexInputStateCreateInfo* vertex_input_state;
	VulkanPipelineInputAssemblyStateCreateInfo* input_assembly_state;
	void* tessellation_state;
	VulkanPipelineViewportStateCreateInfo* viewport_state;
	VulkanPipelineRasterizationStateCreateInfo* rasterization_state;
	VulkanPipelineMultisampleStateCreateInfo* multisample_state;
	void* depth_stencil_state;
	VulkanPipelineColorBlendStateCreateInfo* color_blend_state;
	VulkanPipelineDynamicStateCreateInfo* dynamic_state;
	VulkanPipelineLayout layout;
	VulkanRenderPass render_pass;
	uint subpass;
	VulkanPipeline base_pipeline_handle;
	int base_pipeline_index;
}

struct VulkanAttachmentDescription
{
	uint flags;
	int format;
	int samples;
	int load_op;
	int store_op;
	int stencil_load_op;
	int stencil_store_op;
	int initial_layout;
	int final_layout;
}

struct VulkanAttachmentReference
{
	uint attachment;
	int layout;
}

struct VulkanFramebufferCreateInfo
{
	int s_type;
	void* p_next;
	uint flags;
	VulkanRenderPass render_pass;
	uint attachment_count;
	VulkanImageView* attachments;
	uint width;
	uint height;
	uint layers;
}

struct VulkanSubpassDependency
{
	uint src_subpass;
	uint dst_subpass;
	uint src_stage_mask;
	uint dst_stage_mask;
	uint src_access_mask;
	uint dst_access_mask;
	uint dependency_flags;
}

struct VulkanSubpassDescription
{
	uint flags;
	int pipeline_bind_point;
	uint input_attachment_count;
	void* input_attachments;
	uint color_attachment_count;
	VulkanAttachmentReference* color_attachments;
	void* resolve_attachments;
	void* depth_stencil_attachment;
	uint preserve_attachment_count;
	void* preserve_attachments;
}

struct VulkanRenderPassCreateInfo
{
	int s_type;
	void* p_next;
	uint flags;
	uint attachment_count;
	VulkanAttachmentDescription* attachments;
	uint subpass_count;
	VulkanSubpassDescription* subpasses;
	uint dependency_count;
	VulkanSubpassDependency* dependencies;
}

struct VulkanClearValue
{
	float[4] color;
}

struct VulkanRenderPassBeginInfo
{
	int s_type;
	void* p_next;
	VulkanRenderPass render_pass;
	VulkanFramebuffer framebuffer;
	VulkanRect2D render_area;
	uint clear_value_count;
	VulkanClearValue* clear_values;
}

struct VulkanCommandPoolCreateInfo
{
	int s_type;
	void* p_next;
	uint flags;
	uint queue_family_index;
}

struct VulkanCommandBufferAllocateInfo
{
	int s_type;
	void* p_next;
	VulkanCommandPool command_pool;
	int level;
	uint command_buffer_count;
}

struct VulkanCommandBufferBeginInfo
{
	int s_type;
	void* p_next;
	uint flags;
	void* inheritance_info;
}

struct VulkanSubmitInfo
{
	int s_type;
	void* p_next;
	uint wait_semaphore_count;
	void* wait_semaphores;
	void* wait_dst_stage_mask;
	uint command_buffer_count;
	VulkanCommandBuffer* command_buffers;
	uint signal_semaphore_count;
	void* signal_semaphores;
}