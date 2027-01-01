module yun::render;

import std::core::mem;
import std::core::mem::alloc;

fn RenderBuffer render_null_buffer_create(void* ctx, RenderBufferDesc desc, RenderError* error)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	uint generation                = render_next_resource_generation();
	for (uint i = 0; i < (uint)RENDER_NULL_MAX_BUFFERS; i++)
	{
		if (resources.buffers[i].in_use) continue;
		char[] data = alloc::alloc_array(mem, char, (sz)desc.size);
		mem::set(data.ptr, 0, (sz)desc.size);
		resources.buffers[i] = {
			.generation = generation,
			.in_use = true,
			.size = desc.size,
			.kind = desc.kind,
			.memory = desc.memory,
			.data = data,
		};
		return render_handle_make(RENDER_HANDLE_KIND_BUFFER, RENDER_BACKEND_TAG_NULL, generation, i);
	}
	render_error_set(error, RenderErrorKind.LIMIT, "null-test buffer table is full");
	return 0;
}

fn bool render_null_buffer_destroy(void* ctx, RenderBuffer buffer)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	uint index;
	if (!render_null_lookup_buffer(resources, buffer, &index)) return false;
	RenderNullBufferSlot* slot = &resources.buffers[index];
	if (slot.data.ptr != null) alloc::free(mem, slot.data.ptr);
	*slot = { };
	return true;
}

fn bool render_null_buffer_write(void* ctx, RenderBuffer buffer, usz offset, void* data, usz size, RenderError* error)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	uint index;
	if (!render_null_lookup_buffer(resources, buffer, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid buffer handle");
		return false;
	}
	RenderNullBufferSlot* slot = &resources.buffers[index];
	if (offset > slot.size || size > slot.size - offset)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "buffer write is out of bounds");
		return false;
	}
	if (size > 0) mem::copy(slot.data.ptr + offset, data, (sz)size);
	slot.writes++;
	resources.buffer_writes++;
	return true;
}

fn bool render_null_buffer_read(
	void* ctx,
	RenderBuffer buffer,
	Allocator allocator,
	char[]* out_data,
	RenderError* error
)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	uint index;
	if (!render_null_lookup_buffer(resources, buffer, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid buffer handle");
		return false;
	}
	RenderNullBufferSlot* slot = &resources.buffers[index];
	char[] out                 = alloc::alloc_array(allocator, char, (sz)slot.size);
	if (slot.size > 0) mem::copy(out.ptr, slot.data.ptr, (sz)slot.size);
	*out_data = out;
	return true;
}

fn RenderSampler render_null_sampler_create(void* ctx, RenderSamplerDesc desc, RenderError* error)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	uint generation                = render_next_resource_generation();
	for (uint i = 0; i < (uint)RENDER_NULL_MAX_SAMPLERS; i++)
	{
		if (resources.samplers[i].in_use) continue;
		resources.samplers[i] = {
			.generation = generation,
			.in_use = true,
			.desc = desc,
		};
		return render_handle_make(RENDER_HANDLE_KIND_SAMPLER, RENDER_BACKEND_TAG_NULL, generation, i);
	}
	render_error_set(error, RenderErrorKind.LIMIT, "null-test sampler table is full");
	return 0;
}

fn bool render_null_sampler_destroy(void* ctx, RenderSampler sampler)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	uint index;
	if (!render_null_lookup_sampler(resources, sampler, &index)) return false;
	resources.samplers[index] = { };
	return true;
}

fn RenderTarget render_null_target_create(void* ctx, RenderTargetDesc desc, RenderError* error)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	if (desc.color_format != RenderPixelFormat.RGBA8 && desc.color_format != RenderPixelFormat.BGRA8)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "null-test render target color format is unsupported");
		return 0;
	}
	uint generation = render_next_resource_generation();
	for (uint i = 0; i < (uint)RENDER_NULL_MAX_TARGETS; i++)
	{
		if (resources.targets[i].in_use) continue;
		resources.targets[i] = {
			.generation = generation,
			.in_use = true,
			.desc = desc,
		};
		return render_handle_make(RENDER_HANDLE_KIND_TARGET, RENDER_BACKEND_TAG_NULL, generation, i);
	}
	render_error_set(error, RenderErrorKind.LIMIT, "null-test render target table is full");
	return 0;
}

fn bool render_null_target_destroy(void* ctx, RenderTarget target)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	uint index;
	if (!render_null_lookup_target(resources, target, &index)) return false;
	resources.targets[index] = { };
	return true;
}

fn bool render_null_target_reconfigure(void* ctx, RenderTarget target, RenderTargetDesc desc, RenderError* error)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	uint index;
	if (!render_null_lookup_target(resources, target, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid render target handle");
		return false;
	}
	resources.targets[index].desc = desc;
	resources.targets[index].has_clear = false;
	return true;
}

fn bool render_null_target_resize(void* ctx, RenderTarget target, int width, int height, RenderError* error)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	uint index;
	if (!render_null_lookup_target(resources, target, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid render target handle");
		return false;
	}
	resources.targets[index].desc.width = width;
	resources.targets[index].desc.height = height;
	resources.targets[index].has_clear = false;
	return true;
}

fn bool render_null_target_readback(
	void* ctx,
	RenderTarget target,
	RenderPixelFormat format,
	Allocator allocator,
	char[]* out_pixels,
	RenderError* error
)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	uint index;
	if (!render_null_lookup_target(resources, target, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid render target handle");
		return false;
	}
	if (format != RenderPixelFormat.RGBA8)
	{
		render_error_set(
			error,
			RenderErrorKind.UNSUPPORTED,
			"null-test render target readback only supports RGBA8 output"
		);
		return false;
	}
	RenderNullTargetSlot* slot = &resources.targets[index];
	usz count                  = (usz)slot.desc.width * (usz)slot.desc.height;
	char[] out                 = alloc::alloc_array(allocator, char, (sz)(count * 4));
	RenderColor color          = slot.has_clear ? slot.clear_color : { 0, 0, 0, 0 };
	for (usz i = 0; i < count * 4; i += 4)
	{
		out.ptr[i] = color[0];
		out.ptr[i + 1] = color[1];
		out.ptr[i + 2] = color[2];
		out.ptr[i + 3] = color[3];
	}
	resources.target_readbacks++;
	*out_pixels = out;
	return true;
}

fn bool render_null_begin_frame_target(void* ctx, RenderTarget target, RenderColor clear, RenderError* error)
{
	RenderNullState* state = (RenderNullState*)ctx;
	uint index;
	if (!render_null_lookup_target(&state.resources, target, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid render target handle");
		return false;
	}
	RenderNullTargetSlot* slot = &state.resources.targets[index];
	state.target_width = slot.desc.width;
	state.target_height = slot.desc.height;
	render_clip_stack_reset(&state.clip_stack);
	render_transform_stack_reset(&state.transform_stack);
	state.pending_material_draws = 0;
	state.commands.clear();
	state.text_glyphs.clear();
	state.quads.clear();
	state.clear_color = clear;
	state.in_frame = true;
	state.active_target = target;
	return true;
}

fn void render_null_finish_target_frame(RenderNullState* state)
{
	if (state.active_target == 0) return;
	uint index;
	if (render_null_lookup_target(&state.resources, state.active_target, &index))
	{
		RenderNullTargetSlot* slot = &state.resources.targets[index];
		slot.clear_color = state.clear_color;
		slot.has_clear = true;
		slot.frames++;
	}
	state.active_target = 0;
}