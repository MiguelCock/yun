module yun::render;

import raylib6::rl;
import std::math::geometry;

struct RenderRlMaterials
{
	bool shaders_attempted;
	bool shaders_loaded;
	bool glass_loaded;
	RLShader rounded_shader;
	RLShader shadow_shader;
	RLShader glass_shader;
	int rounded_rect;
	int rounded_radius;
	int rounded_top_only;
	int rounded_color;
	int shadow_rect;
	int shadow_radius;
	int shadow_top_only;
	int shadow_color;
	int shadow_fade;
	int glass_rect;
	int glass_radius;
	int glass_top_only;
	int glass_color;
	int glass_blur;
	int glass_refraction;
	int glass_edge;
	int glass_edge_color;
	ulong shader_loads;
	ulong shader_failures;
}

fn bool render_rl_lookup_material(RenderRlResources* resources, RenderMaterial handle, uint* out_index)
{
	if (handle == 0 || render_handle_kind(handle) != RENDER_HANDLE_KIND_MATERIAL) return false;
	if (render_handle_backend(handle) != RENDER_BACKEND_TAG_OPENGL) return false;
	uint index = render_handle_index(handle);
	if (index >= (uint)RENDER_MAX_MATERIALS) return false;
	RenderRlMaterialSlot* slot = &resources.materials[index];
	if (!slot.in_use || slot.generation != render_handle_generation(handle)) return false;
	if (out_index != null) *out_index = index;
	return true;
}

fn bool render_rl_materials_ready(RenderRlState* state, RenderError* error)
{
	RenderRlMaterials* materials = &state.materials;
	if (materials.shaders_loaded) return true;
	if (!rl::is_window_ready())
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "OpenGL material shaders require a raylib window");
		return false;
	}
	if (materials.shaders_attempted)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "OpenGL material shaders failed to load");
		return false;
	}
	materials.shaders_attempted = true;
	@pool()
	{
		ZString vs    = RENDER_RL_MATERIAL_VERT.zstr_tcopy();
		ZString fs_rd = RENDER_RL_MATERIAL_ROUNDED_FRAG.zstr_tcopy();
		ZString fs_sh = RENDER_RL_MATERIAL_INNER_SHADOW_FRAG.zstr_tcopy();
		materials.rounded_shader = rl::load_shader_from_memory(vs, fs_rd);
		materials.shadow_shader = rl::load_shader_from_memory(vs, fs_sh);
	};
	if (!materials.rounded_shader.is_valid() || !materials.shadow_shader.is_valid())
	{
		if (materials.rounded_shader.is_valid()) rl::unload_shader(materials.rounded_shader);
		if (materials.shadow_shader.is_valid()) rl::unload_shader(materials.shadow_shader);
		materials.rounded_shader = { };
		materials.shadow_shader = { };
		materials.shader_failures++;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "OpenGL material shader compilation failed");
		return false;
	}
	materials.rounded_rect = materials.rounded_shader.get_location("u_rect");
	materials.rounded_radius = materials.rounded_shader.get_location("u_radius");
	materials.rounded_top_only = materials.rounded_shader.get_location("u_top_only");
	materials.rounded_color = materials.rounded_shader.get_location("u_color");
	materials.shadow_rect = materials.shadow_shader.get_location("u_rect");
	materials.shadow_radius = materials.shadow_shader.get_location("u_radius");
	materials.shadow_top_only = materials.shadow_shader.get_location("u_top_only");
	materials.shadow_color = materials.shadow_shader.get_location("u_color");
	materials.shadow_fade = materials.shadow_shader.get_location("u_fade");
	materials.glass_loaded = false;
	materials.glass_shader = { };
	if (!g_test_fail_glass_shader)
	{
		@pool()
		{
			ZString vs    = RENDER_RL_MATERIAL_VERT.zstr_tcopy();
			ZString fs_gl = RENDER_RL_MATERIAL_GLASS_FRAG.zstr_tcopy();
			materials.glass_shader = rl::load_shader_from_memory(vs, fs_gl);
		};
	}
	if (materials.glass_shader.is_valid())
	{
		materials.glass_rect = materials.glass_shader.get_location("u_rect");
		materials.glass_radius = materials.glass_shader.get_location("u_radius");
		materials.glass_top_only = materials.glass_shader.get_location("u_top_only");
		materials.glass_color = materials.glass_shader.get_location("u_color");
		materials.glass_blur = materials.glass_shader.get_location("u_blur");
		materials.glass_refraction = materials.glass_shader.get_location("u_refraction");
		materials.glass_edge = materials.glass_shader.get_location("u_edge");
		materials.glass_edge_color = materials.glass_shader.get_location("u_edge_color");
		materials.glass_loaded = true;
	}
	else
	{
		materials.glass_shader = { };
		materials.shader_failures++;
	}
	materials.shader_loads++;
	materials.shaders_loaded = true;
	return true;
}

fn void render_rl_materials_cleanup(RenderRlState* state)
{
	RenderRlMaterials* materials = &state.materials;
	if (rl::is_window_ready())
	{
		if (materials.rounded_shader.is_valid()) rl::unload_shader(materials.rounded_shader);
		if (materials.shadow_shader.is_valid()) rl::unload_shader(materials.shadow_shader);
		if (materials.glass_shader.is_valid()) rl::unload_shader(materials.glass_shader);
	}
	materials.rounded_shader = { };
	materials.shadow_shader = { };
	materials.glass_shader = { };
	materials.glass_loaded = false;
	materials.shaders_loaded = false;
	materials.shaders_attempted = false;
}

fn bool render_rl_validate_materials(RenderRlState* state, RenderDrawList* list, RenderError* error)
{
	for (sz i = 0; i < list.commands.len(); i++)
	{
		RenderDrawCommand command = list.commands.get(i);
		if (command.kind != RenderDrawCommandKind.MATERIAL) continue;
		uint material_index;
		if (!render_rl_lookup_material(&state.resources, command.material, &material_index))
		{
			render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid material handle in draw list");
			return false;
		}
		RenderRlMaterialSlot slot = state.resources.materials[material_index];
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
			if (!render_rl_lookup_texture(&state.resources, command.texture, &texture_index))
			{
				render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle in material draw");
				return false;
			}
			if ((state.resources.textures[texture_index].usage & RENDER_TEXTURE_USAGE_SAMPLED) == 0)
			{
				render_error_set(error, RenderErrorKind.UNSUPPORTED, "material texture was not created for sampling");
				return false;
			}
			if (state.resources.textures[texture_index].uploads == 0)
			{
				render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "material texture has no uploaded data");
				return false;
			}
		}
		else if (command.texture != 0)
		{
			render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "inner shadow material does not take a texture");
			return false;
		}
	}
	return true;
}

fn bool render_rl_draw_material(RenderRlState* state, RenderDrawCommand command, RenderError* error)
{
	uint material_index;
	if (!render_rl_lookup_material(&state.resources, command.material, &material_index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid material handle in draw list");
		return false;
	}
	RenderRlMaterialSlot slot   = state.resources.materials[material_index];
	RenderMaterialParams params = render_material_effective_params(slot.params);
	Rect clip                   = render_clip_stack_current(&state.clip_stack);
	bool has_target_bounds      = state.target_width > 0 && state.target_height > 0;
	if (!render_material_rect_visible(
		params,
		clip,
		state.target_width,
		state.target_height,
		has_target_bounds
	)) return true;
	if (!render_rl_materials_ready(state, error)) return false;
	float[4] rect = { params.rect.x, params.rect.y, params.rect.width, params.rect.height };
	float[4] color;
	render_material_color_floats(params, &color);
	RenderRlMaterials* materials = &state.materials;
	if (slot.kind == RenderMaterialKind.ROUNDED_SURFACE_CLIP)
	{
		uint texture_index;
		if (!render_rl_lookup_texture(&state.resources, command.texture, &texture_index))
		{
			render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle in material draw");
			return false;
		}
		RLTexture2D texture = state.resources.textures[texture_index].texture;
		if (!texture.is_valid())
		{
			render_error_set(error, RenderErrorKind.INVALID_HANDLE, "material texture handle is not valid");
			return false;
		}
		rl::begin_shader_mode(materials.rounded_shader);
		float radius = params.radius;
		float mode   = (float)(int)params.clip_mode;
		materials.rounded_shader.set_value(materials.rounded_rect, &rect, rl::RLShaderUniformDataType.VEC4);
		materials.rounded_shader.set_value(materials.rounded_radius, &radius, rl::RLShaderUniformDataType.FLOAT);
		materials.rounded_shader.set_value(materials.rounded_top_only, &mode, rl::RLShaderUniformDataType.FLOAT);
		materials.rounded_shader.set_value(materials.rounded_color, &color, rl::RLShaderUniformDataType.VEC4);
		Rect source      = { 0.0f, 0.0f, (float)texture.width, (float)texture.height };
		RenderColor tint = render_color_with_opacity(command.color, command.opacity);
		rl::draw_texture_pro(texture, source, params.rect, { 0.0f, 0.0f }, 0.0f, tint);
		rl::end_shader_mode();
	}
	else if (slot.kind == RenderMaterialKind.INNER_SHADOW)
	{
		rl::begin_shader_mode(materials.shadow_shader);
		float radius = params.radius;
		float mode   = (float)(int)params.clip_mode;
		float fade   = params.fade;
		materials.shadow_shader.set_value(materials.shadow_rect, &rect, rl::RLShaderUniformDataType.VEC4);
		materials.shadow_shader.set_value(materials.shadow_radius, &radius, rl::RLShaderUniformDataType.FLOAT);
		materials.shadow_shader.set_value(materials.shadow_top_only, &mode, rl::RLShaderUniformDataType.FLOAT);
		materials.shadow_shader.set_value(materials.shadow_color, &color, rl::RLShaderUniformDataType.VEC4);
		materials.shadow_shader.set_value(materials.shadow_fade, &fade, rl::RLShaderUniformDataType.FLOAT);
		rl::draw_rectangle_rec(params.rect, { (char)255, (char)255, (char)255, (char)255 });
		rl::end_shader_mode();
	}
	else if (slot.kind == RenderMaterialKind.GLASS_BACKDROP)
	{
		if (!materials.glass_loaded || !materials.glass_shader.is_valid())
		{
			render_error_set(error, RenderErrorKind.UNSUPPORTED, "OpenGL glass material shader is unavailable");
			return false;
		}
		uint texture_index;
		if (!render_rl_lookup_texture(&state.resources, command.texture, &texture_index))
		{
			render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle in material draw");
			return false;
		}
		RLTexture2D texture = state.resources.textures[texture_index].texture;
		if (!texture.is_valid())
		{
			render_error_set(error, RenderErrorKind.INVALID_HANDLE, "material texture handle is not valid");
			return false;
		}
		rl::begin_shader_mode(materials.glass_shader);
		float radius     = params.radius;
		float mode       = (float)(int)params.clip_mode;
		float blur       = params.blur_radius;
		float refraction = params.refraction;
		float edge       = params.edge_highlight;
		float[3] edge_color = {
			(float)((int)params.edge_color[0] & 0xFF) / 255.0f,
			(float)((int)params.edge_color[1] & 0xFF) / 255.0f,
			(float)((int)params.edge_color[2] & 0xFF) / 255.0f,
		};
		materials.glass_shader.set_value(materials.glass_rect, &rect, rl::RLShaderUniformDataType.VEC4);
		materials.glass_shader.set_value(materials.glass_radius, &radius, rl::RLShaderUniformDataType.FLOAT);
		materials.glass_shader.set_value(materials.glass_top_only, &mode, rl::RLShaderUniformDataType.FLOAT);
		materials.glass_shader.set_value(materials.glass_color, &color, rl::RLShaderUniformDataType.VEC4);
		materials.glass_shader.set_value(materials.glass_blur, &blur, rl::RLShaderUniformDataType.FLOAT);
		materials.glass_shader.set_value(materials.glass_refraction, &refraction, rl::RLShaderUniformDataType.FLOAT);
		materials.glass_shader.set_value(materials.glass_edge, &edge, rl::RLShaderUniformDataType.FLOAT);
		materials.glass_shader.set_value(materials.glass_edge_color, &edge_color, rl::RLShaderUniformDataType.VEC3);
		Rect source      = { 0.0f, 0.0f, (float)texture.width, (float)texture.height };
		RenderColor tint = render_color_with_opacity(command.color, command.opacity);
		rl::draw_texture_pro(texture, source, params.rect, { 0.0f, 0.0f }, 0.0f, tint);
		rl::end_shader_mode();
	}
	else
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "OpenGL material kind is unsupported");
		return false;
	}
	state.pending_material_draws++;
	return true;
}

fn RenderMaterial render_rl_material_create(void* ctx, RenderMaterialDesc desc, RenderError* error)
{
	RenderRlState* state = (RenderRlState*)ctx;
	if (!render_rl_window_ready(error)) return 0;
	RenderRlResources* resources = &state.resources;
	uint generation              = render_next_resource_generation();
	for (uint i = 0; i < (uint)RENDER_MAX_MATERIALS; i++)
	{
		if (resources.materials[i].in_use) continue;
		resources.materials[i] = {
			.generation = generation,
			.in_use = true,
			.kind = desc.kind,
			.params = desc.params,
		};
		resources.material_created++;
		return render_handle_make(RENDER_HANDLE_KIND_MATERIAL, RENDER_BACKEND_TAG_OPENGL, generation, i);
	}
	render_error_set(error, RenderErrorKind.LIMIT, "OpenGL compatibility material table is full");
	return 0;
}

fn bool render_rl_material_destroy(void* ctx, RenderMaterial material)
{
	RenderRlResources* resources = &((RenderRlState*)ctx).resources;
	uint index;
	if (!render_rl_lookup_material(resources, material, &index)) return false;
	resources.materials[index] = { };
	resources.material_destroyed++;
	return true;
}

fn bool render_rl_material_set_params(
	void* ctx,
	RenderMaterial material,
	RenderMaterialParams params,
	RenderError* error
)
{
	RenderRlResources* resources = &((RenderRlState*)ctx).resources;
	uint index;
	if (!render_rl_lookup_material(resources, material, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid material handle");
		return false;
	}
	resources.materials[index].params = params;
	resources.material_updates++;
	return true;
}

fn bool render_rl_material_get_params(void* ctx, RenderMaterial material, RenderMaterialParams* out, RenderError* error)
{
	RenderRlResources* resources = &((RenderRlState*)ctx).resources;
	uint index;
	if (!render_rl_lookup_material(resources, material, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid material handle");
		return false;
	}
	*out = resources.materials[index].params;
	return true;
}

fn bool render_rl_material_info(void* ctx, RenderMaterial material, RenderMaterialInfo* out, RenderError* error)
{
	RenderRlResources* resources = &((RenderRlState*)ctx).resources;
	uint index;
	if (!render_rl_lookup_material(resources, material, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid material handle");
		return false;
	}
	*out = {
		.kind = resources.materials[index].kind,
		.params = resources.materials[index].params,
		.backend = RenderBackendKind.OPENGL,
	};
	return true;
}

fn RenderMaterialDiagnostics render_rl_material_diagnostics(void* ctx)
{
	RenderRlState* state = (RenderRlState*)ctx;
	int active           = 0;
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
		.shader_loads = state.materials.shader_loads,
		.shader_failures = state.materials.shader_failures,
	};
}