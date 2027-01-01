module yun::render;

import std::math;

alias RenderBackendMaterialCreateFn = fn RenderMaterial(void* ctx, RenderMaterialDesc desc, RenderError* error);
alias RenderBackendMaterialDestroyFn = fn bool(void* ctx, RenderMaterial material);
alias RenderBackendMaterialSetParamsFn = fn bool(
	void* ctx,
	RenderMaterial material,
	RenderMaterialParams params,
	RenderError* error
);
alias RenderBackendMaterialGetParamsFn = fn bool(
	void* ctx,
	RenderMaterial material,
	RenderMaterialParams* out,
	RenderError* error
);
alias RenderBackendMaterialInfoFn = fn bool(
	void* ctx,
	RenderMaterial material,
	RenderMaterialInfo* out,
	RenderError* error
);
alias RenderBackendMaterialDiagnosticsFn = fn RenderMaterialDiagnostics(void* ctx);

fn bool render_material_color_is_zero(RenderColor color)
{
	return (((int)color[0]) & 0xFF) == 0 && (((int)color[1]) & 0xFF) == 0 && (((int)color[2]) & 0xFF) == 0
		&& (((int)color[3]) & 0xFF) == 0;
}

fn bool render_material_kind_valid(RenderMaterialKind kind)
{
	return kind == RenderMaterialKind.ROUNDED_SURFACE_CLIP || kind == RenderMaterialKind.INNER_SHADOW
		|| kind == RenderMaterialKind.GLASS_BACKDROP;
}

fn bool render_material_params_normalize(RenderMaterialKind kind, RenderMaterialParams* params, RenderError* error)
{
	if (params == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "material parameters are required");
		return false;
	}
	if (kind == RenderMaterialKind.NONE)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "material kind must be a built-in material");
		return false;
	}
	if (!render_material_kind_valid(kind))
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "material kind is not supported by this backend");
		return false;
	}
	RenderMaterialParams p = *params;
	if (!math::is_finite(
		p.rect.x
	) || !math::is_finite(
		p.rect.y
	) || !math::is_finite(
		p.rect.width
	) || !math::is_finite(p.rect.height) || p.rect.width < 0.0f || p.rect.height < 0.0f)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "material rect is invalid");
		return false;
	}
	if (!math::is_finite(p.radius) || p.radius < 0.0f)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "material radius is invalid");
		return false;
	}
	if (!math::is_finite(p.fade) || p.fade < 0.0f)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "material fade is invalid");
		return false;
	}
	if (!math::is_finite(p.blur_radius) || p.blur_radius < 0.0f)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "material blur radius is invalid");
		return false;
	}
	if (!math::is_finite(p.refraction) || p.refraction < 0.0f)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "material refraction is invalid");
		return false;
	}
	if (!math::is_finite(p.edge_highlight) || p.edge_highlight < 0.0f)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "material edge highlight is invalid");
		return false;
	}
	if (kind == RenderMaterialKind.GLASS_BACKDROP)
	{
		if (p.blur_radius > RENDER_GLASS_MAX_BLUR_RADIUS)
		{
			render_error_set(error, RenderErrorKind.LIMIT, "material glass blur radius exceeds the limit");
			return false;
		}
		if (p.refraction > RENDER_GLASS_MAX_REFRACTION)
		{
			render_error_set(error, RenderErrorKind.LIMIT, "material glass refraction exceeds the limit");
			return false;
		}
		if (p.edge_highlight > 1.0f)
		{
			render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "material edge highlight must be in 0..1");
			return false;
		}
	}
	if ((int)p.clip_mode < (int)RenderMaterialClipMode.FULL
		|| (int)p.clip_mode > (int)RenderMaterialClipMode.BOTTOM_ONLY)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "material clip mode is invalid");
		return false;
	}
	if (!math::is_finite(
		p.transform.translation[0]
	) || !math::is_finite(
		p.transform.translation[1]
	) || !math::is_finite(
		p.transform.scale[0]
	) || !math::is_finite(p.transform.scale[1]) || !math::is_finite(p.transform.rotation_radians))
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "material transform is invalid");
		return false;
	}
	if (p.transform.rotation_radians != 0.0f)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "material rotation transforms are not supported");
		return false;
	}
	*params = p;
	return true;
}

fn RenderMaterialParams render_material_effective_params(RenderMaterialParams params)
{
	RenderMaterialParams effective = params;
	Vec2 scale                     = render_transform_scale(params.transform);
	float min_scale                = math::min(math::abs(scale[0]), math::abs(scale[1]));
	effective.rect = render_transform_rect(params.rect, params.transform);
	effective.radius = params.radius * min_scale;
	effective.fade = params.fade * min_scale;
	effective.blur_radius = params.blur_radius * min_scale;
	effective.refraction = params.refraction * min_scale;
	effective.edge_highlight = params.edge_highlight;
	effective.transform = render_transform_identity();
	return effective;
}

fn bool render_material_rect_visible(
	RenderMaterialParams params,
	Rect clip,
	int target_width,
	int target_height,
	bool has_target_bounds
)
{
	if (params.rect.width <= 0.0f || params.rect.height <= 0.0f) return false;
	Rect visible = render_clip_intersection(params.rect, clip);
	if (render_clip_rect_is_empty(visible)) return false;
	if (has_target_bounds)
	{
		Rect target = { .x = 0.0f, .y = 0.0f, .width = (float)target_width, .height = (float)target_height };
		visible = render_clip_intersection(visible, target);
		if (render_clip_rect_is_empty(visible)) return false;
	}
	return true;
}

fn void render_material_color_floats(RenderMaterialParams params, float[4]* out)
{
	if (out == null) return;
	(*out)[0] = (float)(((int)params.color[0]) & 0xFF) / 255.0f;
	(*out)[1] = (float)(((int)params.color[1]) & 0xFF) / 255.0f;
	(*out)[2] = (float)(((int)params.color[2]) & 0xFF) / 255.0f;
	(*out)[3] = (float)(((int)params.color[3]) & 0xFF) / 255.0f;
}

fn bool render_material_handle_ready(RenderMaterial material, RenderError* error)
{
	if (!g_render.initialized)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "renderer is not initialized");
		return false;
	}
	if (!render_resource_handle_valid(material, RENDER_HANDLE_KIND_MATERIAL))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid, stale, or foreign material handle");
		return false;
	}
	return true;
}

fn RenderMaterial render_material_create(RenderMaterialDesc desc, RenderError* error)
{
	render_error_clear(error);
	if (!render_resource_ready(error)) return 0;
	if (g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "cannot create a material while a frame is active");
		return 0;
	}
	RenderDeviceInfo info = render_device_info();
	if ((info.capabilities.mask & RENDER_CAPABILITY_MATERIALS) == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "materials are not supported by this backend");
		return 0;
	}
	if (desc.kind == RenderMaterialKind.ROUNDED_SURFACE_CLIP && render_material_color_is_zero(desc.params.color))
	{
		desc.params.color = { (char)255, (char)255, (char)255, (char)255 };
	}
	if (!render_material_params_normalize(desc.kind, &desc.params, error)) return 0;
	return g_render.backend.material_create(g_render.backend.ctx, desc, error);
}

fn bool render_material_destroy(RenderMaterial material)
{
	if (!g_render.initialized || material == 0) return false;
	if (g_render.in_frame) return false;
	if (!render_resource_handle_valid(material, RENDER_HANDLE_KIND_MATERIAL)) return false;
	return g_render.backend.material_destroy(g_render.backend.ctx, material);
}

fn bool render_material_set_params(RenderMaterial material, RenderMaterialParams params, RenderError* error)
{
	render_error_clear(error);
	if (!render_material_handle_ready(material, error)) return false;
	if (g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "cannot update a material while a frame is active");
		return false;
	}
	RenderMaterialInfo info;
	if (!g_render.backend.material_info(g_render.backend.ctx, material, &info, error)) return false;
	if (!render_material_params_normalize(info.kind, &params, error)) return false;
	return g_render.backend.material_set_params(g_render.backend.ctx, material, params, error);
}

fn bool render_material_get_params(RenderMaterial material, RenderMaterialParams* out, RenderError* error)
{
	render_error_clear(error);
	if (out == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "material parameter output is required");
		return false;
	}
	if (!render_material_handle_ready(material, error)) return false;
	return g_render.backend.material_get_params(g_render.backend.ctx, material, out, error);
}

fn bool render_material_get_info(RenderMaterial material, RenderMaterialInfo* out, RenderError* error)
{
	render_error_clear(error);
	if (out == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "material info output is required");
		return false;
	}
	if (!render_material_handle_ready(material, error)) return false;
	return g_render.backend.material_info(g_render.backend.ctx, material, out, error);
}

fn bool render_material_effective(RenderMaterial material, RenderMaterialParams* out, RenderError* error)
{
	RenderMaterialParams raw;
	if (!render_material_get_params(material, &raw, error)) return false;
	if (out != null) *out = render_material_effective_params(raw);
	return true;
}

fn RenderMaterialDiagnostics render_material_diagnostics()
{
	if (!g_render.initialized) return { .capacity = RENDER_MAX_MATERIALS };
	RenderMaterialDiagnostics diagnostics = g_render.backend.material_diagnostics(g_render.backend.ctx);
	diagnostics.capacity = RENDER_MAX_MATERIALS;
	return diagnostics;
}

fn bool render_material_params_valid(RenderMaterialKind kind, RenderMaterialParams params)
{
	return render_material_params_normalize(kind, &params, null);
}

fn char render_material_color_byte(float value)
{
	return (char)(int)math::round(value * 255.0f);
}

fn bool render_material_set_vec4(RenderMaterial material, String name, Vec4 value, RenderError* error = null)
{
	render_error_clear(error);
	if (!render_material_handle_ready(material, error)) return false;
	if (g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "cannot update a material while a frame is active");
		return false;
	}
	RenderMaterialInfo info;
	if (!g_render.backend.material_info(g_render.backend.ctx, material, &info, error)) return false;
	RenderMaterialParams params = info.params;
	if (name.compare_to("rect") == 0)
	{
		params.rect = { .x = value[0], .y = value[1], .width = value[2], .height = value[3] };
	}
	else if (name.compare_to("color") == 0)
	{
		for (int i = 0; i < 4; i++)
		{
			if (!math::is_finite(value[i]) || value[i] < 0.0f || value[i] > 1.0f)
			{
				render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "material color components must be in 0..1");
				return false;
			}
		}
		params.color = {
			render_material_color_byte(value[0]),
			render_material_color_byte(value[1]),
			render_material_color_byte(value[2]),
			render_material_color_byte(value[3]),
		};
	}
	else if (name.compare_to("edge_color") == 0)
	{
		for (int i = 0; i < 4; i++)
		{
			if (!math::is_finite(value[i]) || value[i] < 0.0f || value[i] > 1.0f)
			{
				render_error_set(
					error,
					RenderErrorKind.INVALID_ARGUMENT,
					"material edge color components must be in 0..1"
				);
				return false;
			}
		}
		params.edge_color = {
			render_material_color_byte(value[0]),
			render_material_color_byte(value[1]),
			render_material_color_byte(value[2]),
			render_material_color_byte(value[3]),
		};
	}
	else
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "unknown material vec4 parameter name");
		return false;
	}
	if (!render_material_params_normalize(info.kind, &params, error)) return false;
	return g_render.backend.material_set_params(g_render.backend.ctx, material, params, error);
}

fn bool render_material_set_float(RenderMaterial material, String name, float value, RenderError* error = null)
{
	render_error_clear(error);
	if (!render_material_handle_ready(material, error)) return false;
	if (g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "cannot update a material while a frame is active");
		return false;
	}
	if (!math::is_finite(value))
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "material float parameters must be finite");
		return false;
	}
	RenderMaterialInfo info;
	if (!g_render.backend.material_info(g_render.backend.ctx, material, &info, error)) return false;
	RenderMaterialParams params = info.params;
	if (name.compare_to("radius") == 0)
	{
		params.radius = value;
	}
	else if (name.compare_to("fade") == 0)
	{
		params.fade = value;
	}
	else if (name.compare_to("blur_radius") == 0)
	{
		params.blur_radius = value;
	}
	else if (name.compare_to("refraction") == 0)
	{
		params.refraction = value;
	}
	else if (name.compare_to("edge_highlight") == 0)
	{
		params.edge_highlight = value;
	}
	else if (name.compare_to("tint_strength") == 0)
	{
		if (value < 0.0f || value > 1.0f)
		{
			render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "material tint strength must be in 0..1");
			return false;
		}
		params.color[3] = render_material_color_byte(value);
	}
	else if (name.compare_to("clip_mode") == 0 || name.compare_to("top_only") == 0)
	{
		int mode = (int)value;
		if ((float)mode != value || mode < 0 || mode > 2)
		{
			render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "material clip mode must be 0, 1, or 2");
			return false;
		}
		params.clip_mode = (RenderMaterialClipMode)mode;
	}
	else if (name.compare_to("translation_x") == 0)
	{
		params.transform.translation[0] = value;
	}
	else if (name.compare_to("translation_y") == 0)
	{
		params.transform.translation[1] = value;
	}
	else if (name.compare_to("scale_x") == 0)
	{
		params.transform.scale[0] = value;
	}
	else if (name.compare_to("scale_y") == 0)
	{
		params.transform.scale[1] = value;
	}
	else if (name.compare_to("rotation_radians") == 0)
	{
		params.transform.rotation_radians = value;
	}
	else
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "unknown material float parameter name");
		return false;
	}
	if (!render_material_params_normalize(info.kind, &params, error)) return false;
	return g_render.backend.material_set_params(g_render.backend.ctx, material, params, error);
}