module yun::render;

fn bool render_null_lookup_material(RenderNullResources* resources, RenderMaterial handle, uint* out_index)
{
	if (handle == 0 || render_handle_kind(handle) != RENDER_HANDLE_KIND_MATERIAL) return false;
	if (render_handle_backend(handle) != RENDER_BACKEND_TAG_NULL) return false;
	uint index = render_handle_index(handle);
	if (index >= (uint)RENDER_MAX_MATERIALS) return false;
	RenderNullMaterialSlot* slot = &resources.materials[index];
	if (!slot.in_use || slot.generation != render_handle_generation(handle)) return false;
	if (out_index != null) *out_index = index;
	return true;
}

fn RenderMaterial render_null_material_create(void* ctx, RenderMaterialDesc desc, RenderError* error)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	uint generation                = render_next_resource_generation();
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
		return render_handle_make(RENDER_HANDLE_KIND_MATERIAL, RENDER_BACKEND_TAG_NULL, generation, i);
	}
	render_error_set(error, RenderErrorKind.LIMIT, "null-test material table is full");
	return 0;
}

fn bool render_null_material_destroy(void* ctx, RenderMaterial material)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	uint index;
	if (!render_null_lookup_material(resources, material, &index)) return false;
	resources.materials[index] = { };
	resources.material_destroyed++;
	return true;
}

fn bool render_null_material_set_params(
	void* ctx,
	RenderMaterial material,
	RenderMaterialParams params,
	RenderError* error
)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	uint index;
	if (!render_null_lookup_material(resources, material, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid material handle");
		return false;
	}
	resources.materials[index].params = params;
	resources.material_updates++;
	return true;
}

fn bool render_null_material_get_params(
	void* ctx,
	RenderMaterial material,
	RenderMaterialParams* out,
	RenderError* error
)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	uint index;
	if (!render_null_lookup_material(resources, material, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid material handle");
		return false;
	}
	*out = resources.materials[index].params;
	return true;
}

fn bool render_null_material_info(void* ctx, RenderMaterial material, RenderMaterialInfo* out, RenderError* error)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	uint index;
	if (!render_null_lookup_material(resources, material, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid material handle");
		return false;
	}
	*out = {
		.kind = resources.materials[index].kind,
		.params = resources.materials[index].params,
		.backend = RenderBackendKind.NULL_TEST,
	};
	return true;
}

fn RenderMaterialDiagnostics render_null_material_diagnostics(void* ctx)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	int active                     = 0;
	for (int i = 0; i < RENDER_MAX_MATERIALS; i++)
	{
		if (resources.materials[i].in_use) active++;
	}
	return {
		.active = active,
		.capacity = RENDER_MAX_MATERIALS,
		.created = resources.material_created,
		.destroyed = resources.material_destroyed,
		.updates = resources.material_updates,
		.draws = resources.material_draws,
	};
}