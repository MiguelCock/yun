module yun::render;

import vulkan;

fn bool render_vulkan_create_text_pipeline(
	VulkanOffscreenState* state,
	VkRenderPass render_pass,
	bool has_depth,
	VkPipeline* out_pipeline,
	RenderError* error
)
{
	if (!render_vulkan_create_texture_layouts(state, error)) return false;
	uint[] vert_code = RENDER_SPV_TEXTURE_VERT;
	uint[] frag_code = RENDER_SPV_TEXT_FRAG;
	return render_vulkan_create_graphics_pipeline_with_shaders(
		state,
		render_pass,
		vert_code,
		frag_code,
		state.texture_pipeline_layout,
		has_depth,
		true,
		out_pipeline,
		error
	);
}

fn void render_vulkan_destroy_pipeline_handle(VulkanOffscreenState* state, VkPipeline* pipeline)
{
	if (*pipeline != (VkPipeline)0 && g_vk.destroy_pipeline != null)
	{
		g_vk.destroy_pipeline(state.device, *pipeline, null);
	}
	*pipeline = (VkPipeline)0;
}