module yun::render;

import vulkan;
import std::collections::list;

fn bool render_vulkan_prepare_ranges(
	VulkanOffscreenState* state,
	VulkanFrameTarget target,
	List{VulkanDrawRange}* ranges,
	RenderError* error
)
{
	for (sz i = 0; i < ranges.len(); i++)
	{
		VulkanDrawRange range = ranges.get(i);
		if (range.lines)
		{
			if (range.material != 0 || range.texture != 0 || range.text)
			{
				render_error_set(
					error,
					RenderErrorKind.UNSUPPORTED,
					"Vulkan line range cannot use texture or material"
				);
				return false;
			}
			if (target.line_pipeline == (VkPipeline)0)
			{
				render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan line pipeline is unavailable");
				return false;
			}
			continue;
		}
		bool needs_descriptor = false;
		if (range.material != 0)
		{
			uint material_index;
			if (!render_vulkan_lookup_material(&state.resources, range.material, &material_index))
			{
				render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid material handle in draw list");
				return false;
			}
			VulkanMaterialSlot slot = state.resources.materials[material_index];
			if (slot.kind == RenderMaterialKind.ROUNDED_SURFACE_CLIP || slot.kind == RenderMaterialKind.GLASS_BACKDROP)
			{
				if (range.texture == 0)
				{
					render_error_set(
						error,
						RenderErrorKind.INVALID_ARGUMENT,
						slot.kind == RenderMaterialKind.GLASS_BACKDROP
							? "glass backdrop material requires a texture"
							: "rounded surface clip material requires a texture"
					);
					return false;
				}
				if (slot.kind == RenderMaterialKind.GLASS_BACKDROP)
				{
					if (target.material_glass_pipeline == (VkPipeline)0)
					{
						render_error_set(
							error,
							RenderErrorKind.UNSUPPORTED,
							"Vulkan glass material pipeline is unavailable"
						);
						return false;
					}
				}
				else if (target.material_rounded_pipeline == (VkPipeline)0)
				{
					render_error_set(
						error,
						RenderErrorKind.UNSUPPORTED,
						"Vulkan rounded material pipeline is unavailable"
					);
					return false;
				}
				needs_descriptor = true;
			}
			else if (slot.kind == RenderMaterialKind.INNER_SHADOW)
			{
				if (range.texture != 0)
				{
					render_error_set(
						error,
						RenderErrorKind.INVALID_ARGUMENT,
						"inner shadow material does not take a texture"
					);
					return false;
				}
				if (target.material_inner_shadow_pipeline == (VkPipeline)0)
				{
					render_error_set(
						error,
						RenderErrorKind.UNSUPPORTED,
						"Vulkan inner shadow material pipeline is unavailable"
					);
					return false;
				}
			}
			else
			{
				render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan material kind is unsupported");
				return false;
			}
		}
		else if (range.texture != 0)
		{
			VkPipeline wanted = range.text ? target.text_pipeline : target.textured_pipeline;
			if (wanted == (VkPipeline)0)
			{
				render_error_set(
					error,
					RenderErrorKind.UNSUPPORTED,
					range.text ? "Vulkan text pipeline is unavailable" : "Vulkan textured pipeline is unavailable"
				);
				return false;
			}
			needs_descriptor = true;
		}
		if (!needs_descriptor) continue;
		VkDescriptorSet set;
		if (!render_vulkan_allocate_texture_descriptor(state, range.texture, &set, error)) return false;
		range.descriptor_set = set;
		ranges.set(i, range);
	}
	return true;
}

fn bool render_vulkan_submit_ranges(
	VulkanOffscreenState* state,
	VulkanFrameTarget target,
	List{VulkanDrawRange}* ranges,
	VkBuffer vertex_buffer,
	RenderError* error
)
{
	if (ranges.len() == 0) return true;
	VkViewport viewport = {
		.x = 0.0f,
		.y = 0.0f,
		.width = (float)target.width,
		.height = (float)target.height,
		.minDepth = 0.0f,
		.maxDepth = 1.0f,
	};
	g_vk.cmd_set_viewport(state.command_buffer, 0, 1, &viewport);
	VkBuffer[1] buffers     = { vertex_buffer };
	VkDeviceSize[1] offsets = { 0 };
	g_vk.cmd_bind_vertex_buffers(state.command_buffer, 0, 1, &buffers[0], &offsets[0]);
	VkPipeline bound_pipeline = (VkPipeline)0;
	for (sz i = 0; i < ranges.len(); i++)
	{
		VulkanDrawRange range            = ranges.get(i);
		VkPipeline wanted                = (VkPipeline)0;
		VkPipelineLayout layout          = state.pipeline_layout;
		bool bind_descriptor             = false;
		bool push_material               = false;
		VulkanMaterialSlot material_slot = { };
		if (range.material != 0)
		{
			uint material_index;
			if (!render_vulkan_lookup_material(&state.resources, range.material, &material_index))
			{
				render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid material handle in draw list");
				return false;
			}
			material_slot = state.resources.materials[material_index];
			if (material_slot.kind == RenderMaterialKind.ROUNDED_SURFACE_CLIP
				|| material_slot.kind == RenderMaterialKind.GLASS_BACKDROP)
			{
				wanted = material_slot.kind == RenderMaterialKind.GLASS_BACKDROP
					? target.material_glass_pipeline
					: target.material_rounded_pipeline;
				layout = state.texture_pipeline_layout;
				bind_descriptor = true;
				push_material = true;
			}
			else if (material_slot.kind == RenderMaterialKind.INNER_SHADOW)
			{
				wanted = target.material_inner_shadow_pipeline;
				layout = state.pipeline_layout;
				bind_descriptor = false;
				push_material = true;
			}
			else
			{
				render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan material kind is unsupported");
				return false;
			}
		}
		else if (range.texture != 0)
		{
			wanted = range.text ? target.text_pipeline : target.textured_pipeline;
			layout = state.texture_pipeline_layout;
			bind_descriptor = true;
		}
		else if (range.lines)
		{
			wanted = target.line_pipeline;
			layout = state.pipeline_layout;
		}
		else
		{
			wanted = target.pipeline;
		}
		if (wanted == (VkPipeline)0)
		{
			render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan draw pipeline is unavailable");
			return false;
		}
		if (bound_pipeline != wanted)
		{
			g_vk.cmd_bind_pipeline(state.command_buffer, VkPipelineBindPoint.GRAPHICS, wanted);
			bound_pipeline = wanted;
		}
		if (bind_descriptor)
		{
			VkDescriptorSet set = range.descriptor_set;
			g_vk.cmd_bind_descriptor_sets(
				state.command_buffer,
				VkPipelineBindPoint.GRAPHICS,
				layout,
				0,
				1,
				&set,
				0,
				null
			);
		}
		if (push_material)
		{
			VulkanMaterialPushConstants constants;
			render_vulkan_material_fill_constants(material_slot.kind, material_slot.params, &constants);
			g_vk.cmd_push_constants(
				state.command_buffer,
				layout,
				(VkShaderStageFlags)VkShaderStageFlagBits.FRAGMENT_BIT,
				0,
				VULKAN_MATERIAL_PUSH_CONSTANT_SIZE,
				&constants
			);
		}
		g_vk.cmd_set_scissor(state.command_buffer, 0, 1, &range.scissor);
		g_vk.cmd_draw(state.command_buffer, range.vertex_count, 1, range.first_vertex, 0);
	}
	return true;
}