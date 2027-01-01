module yun::render;

import vulkan;
import std::collections::list;
import std::math::geometry;
import std::math::vector;

struct VulkanRecordedCommand
{
	RenderTexture texture;
	RenderMaterial material;
	bool lines;
	bool is_material;
}

fn void render_vulkan_append_geometry_vertices(
	List{VulkanVertex}* vertices,
	RenderPrimitiveGeometry* geometry,
	int width,
	int height
)
{
	for (sz i = 0; i < geometry.vertices.len(); i++)
	{
		RenderPrimitiveVertex vertex = geometry.vertices.get(i);
		VulkanVertex out = render_vulkan_textured_vertex(
			vertex.position[0],
			vertex.position[1],
			vertex.uv[0],
			vertex.uv[1],
			width,
			height,
			vertex.color
		);
		vertices.push(out);
	}
}

fn bool render_vulkan_emit_material(
	VulkanOffscreenState* state,
	List{VulkanVertex}* vertices,
	RenderDrawCommand command,
	Rect current_clip,
	VulkanFrameTarget target,
	RenderTransformStack* transforms,
	VulkanRecordedCommand* recorded,
	RenderError* error
)
{
	if (render_transform_stack_depth(transforms) > 0)
	{
		render_error_set(
			error,
			RenderErrorKind.UNSUPPORTED,
			"Vulkan material draws do not support draw-list transforms"
		);
		return false;
	}
	uint material_index;
	if (!render_vulkan_lookup_material(&state.resources, command.material, &material_index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid material handle in draw list");
		return false;
	}
	VulkanMaterialSlot slot     = state.resources.materials[material_index];
	RenderMaterialParams params = render_material_effective_params(slot.params);
	if (!render_material_rect_visible(params, current_clip, target.width, target.height, true)) return true;
	recorded.material = command.material;
	recorded.is_material = true;
	if (slot.kind == RenderMaterialKind.ROUNDED_SURFACE_CLIP || slot.kind == RenderMaterialKind.GLASS_BACKDROP)
	{
		recorded.texture = command.texture;
		RenderColor tint = render_color_with_opacity(command.color, command.opacity);
		render_vulkan_add_textured_quad(vertices, params.rect, target.width, target.height, tint);
	}
	else if (slot.kind == RenderMaterialKind.INNER_SHADOW)
	{
		render_vulkan_add_rect(
			vertices,
			params.rect,
			target.width,
			target.height,
			{ (char)255, (char)255, (char)255, (char)255 }
		);
	}
	else
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan material kind is unsupported");
		return false;
	}
	return true;
}

fn bool render_vulkan_record_draw_command(
	VulkanOffscreenState* state,
	List{VulkanVertex}* vertices,
	RenderPrimitiveGeometry* geometry,
	List{RenderQuad}* quads,
	RenderTransformStack* transforms,
	VulkanFrameTarget target,
	RenderDrawCommand command,
	Rect current_clip,
	VulkanRecordedCommand* recorded,
	RenderError* error
)
{
	*recorded = { };
	if (command.kind == RenderDrawCommandKind.MATERIAL)
	{
		return render_vulkan_emit_material(state, vertices, command, current_clip, target, transforms, recorded, error);
	}
	int texture_width  = 0;
	int texture_height = 0;
	if (command.kind == RenderDrawCommandKind.TEXTURE)
	{
		if (command.texture == 0)
		{
			render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle in draw list");
			return false;
		}
		uint index;
		if (!render_vulkan_lookup_texture(&state.resources, command.texture, &index))
		{
			render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle in draw list");
			return false;
		}
		if ((state.resources.textures[index].usage & RENDER_TEXTURE_USAGE_SAMPLED) == 0)
		{
			render_error_set(error, RenderErrorKind.UNSUPPORTED, "texture was not created for sampling");
			return false;
		}
		texture_width = state.resources.textures[index].width;
		texture_height = state.resources.textures[index].height;
		recorded.texture = command.texture;
	}
	RenderPrimitiveTopology topology = render_primitive_tessellate(
		geometry,
		quads,
		command,
		transforms,
		texture_width,
		texture_height
	);
	if (topology == RenderPrimitiveTopology.NONE)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan draw-list primitive is unsupported");
		return false;
	}
	render_vulkan_append_geometry_vertices(vertices, geometry, target.width, target.height);
	recorded.lines = topology == RenderPrimitiveTopology.LINES;
	return true;
}