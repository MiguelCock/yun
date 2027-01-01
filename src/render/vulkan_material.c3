module yun::render;

import vulkan;
import std::core::mem;
import std::core::mem::alloc;

struct VulkanMaterialPushConstants
{
	float[4] rect;
	float[4] color;
	float[4] params;
	float[4] extra;
}

const uint VULKAN_MATERIAL_PUSH_CONSTANT_SIZE = 64;

bool g_test_fail_vulkan_glass_pipeline;

fn void render_vulkan_material_fill_constants(
	RenderMaterialKind kind,
	RenderMaterialParams params,
	VulkanMaterialPushConstants* out
)
{
	RenderMaterialParams effective = render_material_effective_params(params);
	out.rect[0] = effective.rect.x;
	out.rect[1] = effective.rect.y;
	out.rect[2] = effective.rect.width;
	out.rect[3] = effective.rect.height;
	float[4] color;
	render_material_color_floats(effective, &color);
	for (int i = 0; i < 4; i++) out.color[i] = color[i];
	out.params[0] = effective.radius;
	out.params[1] = (float)(int)effective.clip_mode;
	if (kind == RenderMaterialKind.GLASS_BACKDROP)
	{
		out.params[2] = effective.blur_radius;
		out.params[3] = effective.refraction;
		out.extra[0] = effective.edge_highlight;
		out.extra[1] = (float)((int)effective.edge_color[0] & 0xFF) / 255.0f;
		out.extra[2] = (float)((int)effective.edge_color[1] & 0xFF) / 255.0f;
		out.extra[3] = (float)((int)effective.edge_color[2] & 0xFF) / 255.0f;
	}
	else
	{
		out.params[2] = effective.fade;
		out.params[3] = 0.0f;
		out.extra[0] = 0.0f;
		out.extra[1] = 0.0f;
		out.extra[2] = 0.0f;
		out.extra[3] = 0.0f;
	}
}

fn bool render_vulkan_lookup_material(VulkanResources* resources, RenderMaterial handle, uint* out_index)
{
	if (handle == 0 || render_handle_kind(handle) != RENDER_HANDLE_KIND_MATERIAL) return false;
	if (render_handle_backend(handle) != RENDER_BACKEND_TAG_VULKAN) return false;
	uint index = render_handle_index(handle);
	if (index >= (uint)RENDER_MAX_MATERIALS) return false;
	VulkanMaterialSlot* slot = &resources.materials[index];
	if (!slot.in_use || slot.generation != render_handle_generation(handle)) return false;
	if (out_index != null) *out_index = index;
	return true;
}

fn bool render_vulkan_create_material_pipelines(
	VulkanOffscreenState* state,
	VkRenderPass render_pass,
	bool has_depth,
	VkPipeline* out_rounded,
	VkPipeline* out_inner_shadow,
	VkPipeline* out_glass,
	RenderError* error
)
{
	*out_rounded = (VkPipeline)0;
	*out_inner_shadow = (VkPipeline)0;
	*out_glass = (VkPipeline)0;
	if (!render_vulkan_create_texture_layouts(state, error)) return false;
	uint[] rounded_frag = alloc::alloc_array(mem, uint, (sz)RENDER_SPV_MATERIAL_ROUNDED_FRAG_WORDS);
	defer alloc::free(mem, rounded_frag.ptr);
	render_spv_material_rounded_frag_fill(rounded_frag.ptr);
	if (!render_vulkan_create_graphics_pipeline_with_shaders(
		state,
		render_pass,
		RENDER_SPV_TEXTURE_VERT,
		rounded_frag,
		state.texture_pipeline_layout,
		has_depth,
		true,
		out_rounded,
		error
	)) return false;
	uint[] shadow_frag = alloc::alloc_array(mem, uint, (sz)RENDER_SPV_MATERIAL_INNER_SHADOW_FRAG_WORDS);
	defer alloc::free(mem, shadow_frag.ptr);
	render_spv_material_inner_shadow_frag_fill(shadow_frag.ptr);
	if (!render_vulkan_create_graphics_pipeline_with_shaders(
		state,
		render_pass,
		RENDER_SPV_RECT_VERT,
		shadow_frag,
		state.pipeline_layout,
		has_depth,
		true,
		out_inner_shadow,
		error
	))
	{
		render_vulkan_destroy_pipeline_handle(state, out_rounded);
		return false;
	}
	bool glass_ok = false;
	if (!g_test_fail_vulkan_glass_pipeline)
	{
		uint[] glass_frag = alloc::alloc_array(mem, uint, (sz)RENDER_SPV_MATERIAL_GLASS_FRAG_WORDS);
		defer alloc::free(mem, glass_frag.ptr);
		render_spv_material_glass_frag_fill(glass_frag.ptr);
		glass_ok = render_vulkan_create_graphics_pipeline_with_shaders(
			state,
			render_pass,
			RENDER_SPV_TEXTURE_VERT,
			glass_frag,
			state.texture_pipeline_layout,
			has_depth,
			true,
			out_glass,
			error
		);
	}
	if (!glass_ok)
	{
		*out_glass = (VkPipeline)0;
		state.resources.material_glass_failures++;
		render_error_clear(error);
	}
	return true;
}

fn void render_vulkan_destroy_material_pipelines(
	VulkanOffscreenState* state,
	VkPipeline* rounded,
	VkPipeline* inner_shadow,
	VkPipeline* glass
)
{
	render_vulkan_destroy_pipeline_handle(state, rounded);
	render_vulkan_destroy_pipeline_handle(state, inner_shadow);
	render_vulkan_destroy_pipeline_handle(state, glass);
}

fn bool render_vulkan_validate_material_draw(VulkanOffscreenState* state, RenderDrawCommand command, RenderError* error)
{
	uint index;
	if (!render_vulkan_lookup_material(&state.resources, command.material, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid material handle in draw list");
		return false;
	}
	VulkanMaterialSlot slot = state.resources.materials[index];
	if (slot.kind == RenderMaterialKind.ROUNDED_SURFACE_CLIP || slot.kind == RenderMaterialKind.GLASS_BACKDROP)
	{
		if (command.texture == 0)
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
		uint texture_index;
		if (!render_vulkan_lookup_texture(&state.resources, command.texture, &texture_index))
		{
			render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle in material draw");
			return false;
		}
		if ((state.resources.textures[texture_index].usage & RENDER_TEXTURE_USAGE_SAMPLED) == 0)
		{
			render_error_set(error, RenderErrorKind.UNSUPPORTED, "material texture was not created for sampling");
			return false;
		}
		if (!state.resources.textures[texture_index].has_upload)
		{
			render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "material texture has no uploaded data");
			return false;
		}
	}
	else if (slot.kind == RenderMaterialKind.INNER_SHADOW)
	{
		if (command.texture != 0)
		{
			render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "inner shadow material does not take a texture");
			return false;
		}
	}
	else
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan material kind is unsupported");
		return false;
	}
	return true;
}

fn RenderMaterial render_vulkan_material_create(void* ctx, RenderMaterialDesc desc, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	if (state.device == (VkDevice)0)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "Vulkan backend is not initialized");
		return 0;
	}
	uint generation = render_next_resource_generation();
	for (uint i = 0; i < (uint)RENDER_MAX_MATERIALS; i++)
	{
		if (state.resources.materials[i].in_use) continue;
		state.resources.materials[i] = {
			.generation = generation,
			.in_use = true,
			.kind = desc.kind,
			.params = desc.params,
		};
		state.resources.material_created++;
		return render_handle_make(RENDER_HANDLE_KIND_MATERIAL, RENDER_BACKEND_TAG_VULKAN, generation, i);
	}
	render_error_set(error, RenderErrorKind.LIMIT, "Vulkan material table is full");
	return 0;
}

fn bool render_vulkan_material_destroy(void* ctx, RenderMaterial material)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	uint index;
	if (!render_vulkan_lookup_material(&state.resources, material, &index)) return false;
	state.resources.materials[index] = { };
	state.resources.material_destroyed++;
	return true;
}

fn bool render_vulkan_material_set_params(
	void* ctx,
	RenderMaterial material,
	RenderMaterialParams params,
	RenderError* error
)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	uint index;
	if (!render_vulkan_lookup_material(&state.resources, material, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid material handle");
		return false;
	}
	state.resources.materials[index].params = params;
	state.resources.material_updates++;
	return true;
}

fn bool render_vulkan_material_get_params(
	void* ctx,
	RenderMaterial material,
	RenderMaterialParams* out,
	RenderError* error
)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	uint index;
	if (!render_vulkan_lookup_material(&state.resources, material, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid material handle");
		return false;
	}
	*out = state.resources.materials[index].params;
	return true;
}

fn bool render_vulkan_material_info(void* ctx, RenderMaterial material, RenderMaterialInfo* out, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	uint index;
	if (!render_vulkan_lookup_material(&state.resources, material, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid material handle");
		return false;
	}
	*out = {
		.kind = state.resources.materials[index].kind,
		.params = state.resources.materials[index].params,
		.backend = RenderBackendKind.VULKAN,
	};
	return true;
}

fn RenderMaterialDiagnostics render_vulkan_material_diagnostics(void* ctx)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	int active                  = 0;
	for (int i = 0; i < RENDER_MAX_MATERIALS; i++)
	{
		if (state.resources.materials[i].in_use) active++;
	}
	return {
		.active = active,
		.capacity = RENDER_MAX_MATERIALS,
		.created = state.resources.material_created,
		.destroyed = state.resources.material_destroyed,
		.updates = state.resources.material_updates,
		.draws = state.resources.material_draws,
		.shader_failures = state.resources.material_glass_failures,
	};
}