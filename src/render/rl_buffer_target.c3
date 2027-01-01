module yun::render;

import raylib6::rl;
import std::core::mem;
import std::core::mem::alloc;
import std::math;
import std::math::geometry;

fn RenderBuffer render_rl_buffer_create(void* ctx, RenderBufferDesc desc, RenderError* error)
{
	RenderRlResources* resources = &((RenderRlState*)ctx).resources;
	if (!render_rl_window_ready(error)) return 0;
	uint generation = render_next_resource_generation();
	for (uint i = 0; i < (uint)RENDER_RL_MAX_BUFFERS; i++)
	{
		if (resources.buffers[i].in_use) continue;
		char[] data = alloc::alloc_array(mem, char, (sz)desc.size);
		mem::set(data.ptr, 0, (sz)desc.size);
		uint vbo_id = 0;
		if (desc.kind == RenderBufferKind.VERTEX || desc.kind == RenderBufferKind.INSTANCE)
		{
			vbo_id = rl::gl_load_vertex_buffer(data.ptr, (int)desc.size, true);
			if (vbo_id == 0)
			{
				alloc::free(mem, data.ptr);
				render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "OpenGL vertex buffer creation failed");
				return 0;
			}
		}
		resources.buffers[i] = {
			.generation = generation,
			.in_use = true,
			.size = desc.size,
			.kind = desc.kind,
			.memory = desc.memory,
			.vbo_id = vbo_id,
			.data = data,
		};
		return render_handle_make(RENDER_HANDLE_KIND_BUFFER, RENDER_BACKEND_TAG_OPENGL, generation, i);
	}
	render_error_set(error, RenderErrorKind.LIMIT, "OpenGL compatibility buffer table is full");
	return 0;
}

fn bool render_rl_buffer_destroy(void* ctx, RenderBuffer buffer)
{
	RenderRlResources* resources = &((RenderRlState*)ctx).resources;
	uint index;
	if (!render_rl_lookup_buffer(resources, buffer, &index)) return false;
	RenderRlBufferSlot* slot = &resources.buffers[index];
	if (slot.vbo_id != 0 && rl::is_window_ready()) rl::gl_unload_vertex_buffer(slot.vbo_id);
	if (slot.data.ptr != null) alloc::free(mem, slot.data.ptr);
	*slot = { };
	return true;
}

fn bool render_rl_buffer_write(void* ctx, RenderBuffer buffer, usz offset, void* data, usz size, RenderError* error)
{
	RenderRlResources* resources = &((RenderRlState*)ctx).resources;
	if (!render_rl_window_ready(error)) return false;
	uint index;
	if (!render_rl_lookup_buffer(resources, buffer, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid buffer handle");
		return false;
	}
	RenderRlBufferSlot* slot = &resources.buffers[index];
	if (offset > slot.size || size > slot.size - offset)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "buffer write is out of bounds");
		return false;
	}
	if (size > 0)
	{
		mem::copy(slot.data.ptr + offset, data, (sz)size);
		if (slot.vbo_id != 0)
		{
			rl::gl_update_vertex_buffer(slot.vbo_id, data, (int)size, (int)offset);
		}
	}
	slot.writes++;
	return true;
}

fn bool render_rl_buffer_read(void* ctx, RenderBuffer buffer, Allocator allocator, char[]* out_data, RenderError* error)
{
	RenderRlResources* resources = &((RenderRlState*)ctx).resources;
	if (!render_rl_window_ready(error)) return false;
	uint index;
	if (!render_rl_lookup_buffer(resources, buffer, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid buffer handle");
		return false;
	}
	RenderRlBufferSlot* slot = &resources.buffers[index];
	char[] out               = alloc::alloc_array(allocator, char, (sz)slot.size);
	mem::copy(out.ptr, slot.data.ptr, (sz)slot.size);
	*out_data = out;
	return true;
}

fn RLRenderTexture2D render_rl_create_target_texture(RenderTargetDesc desc, RenderError* error)
{
	RLRenderTexture2D target = rl::load_render_texture(desc.width, desc.height);
	if (!target.is_valid())
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "OpenGL render target creation failed");
		return { };
	}
	return target;
}

fn bool render_rl_validate_target_desc(RenderTargetDesc desc, RenderError* error)
{
	if (desc.color_format != RenderPixelFormat.RGBA8)
	{
		render_error_set(
			error,
			RenderErrorKind.UNSUPPORTED,
			"OpenGL compatibility render targets only support RGBA8 color"
		);
		return false;
	}
	return true;
}

fn RenderTarget render_rl_target_create(void* ctx, RenderTargetDesc desc, RenderError* error)
{
	RenderRlResources* resources = &((RenderRlState*)ctx).resources;
	if (!render_rl_window_ready(error)) return 0;
	if (!render_rl_validate_target_desc(desc, error)) return 0;
	uint generation = render_next_resource_generation();
	for (uint i = 0; i < (uint)RENDER_RL_MAX_TARGETS; i++)
	{
		if (resources.targets[i].in_use) continue;
		RLRenderTexture2D target = render_rl_create_target_texture(desc, error);
		if (!target.is_valid()) return 0;
		resources.targets[i] = {
			.generation = generation,
			.in_use = true,
			.desc = desc,
			.target = target,
		};
		return render_handle_make(RENDER_HANDLE_KIND_TARGET, RENDER_BACKEND_TAG_OPENGL, generation, i);
	}
	render_error_set(error, RenderErrorKind.LIMIT, "OpenGL compatibility render target table is full");
	return 0;
}

fn bool render_rl_target_destroy(void* ctx, RenderTarget target)
{
	RenderRlResources* resources = &((RenderRlState*)ctx).resources;
	uint index;
	if (!render_rl_lookup_target(resources, target, &index)) return false;
	RenderRlTargetSlot* slot = &resources.targets[index];
	if (rl::is_window_ready() && slot.target.is_valid()) rl::unload_render_texture(slot.target);
	*slot = { };
	return true;
}

fn bool render_rl_target_reconfigure(void* ctx, RenderTarget target, RenderTargetDesc desc, RenderError* error)
{
	RenderRlResources* resources = &((RenderRlState*)ctx).resources;
	if (!render_rl_window_ready(error)) return false;
	uint index;
	if (!render_rl_lookup_target(resources, target, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid render target handle");
		return false;
	}
	if (!render_rl_validate_target_desc(desc, error)) return false;
	RLRenderTexture2D replacement = render_rl_create_target_texture(desc, error);
	if (!replacement.is_valid()) return false;
	rl::unload_render_texture(resources.targets[index].target);
	resources.targets[index].target = replacement;
	resources.targets[index].desc = desc;
	resources.targets[index].frames = 0;
	return true;
}

fn bool render_rl_target_resize(void* ctx, RenderTarget target, int width, int height, RenderError* error)
{
	RenderRlResources* resources = &((RenderRlState*)ctx).resources;
	uint index;
	if (!render_rl_lookup_target(resources, target, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid render target handle");
		return false;
	}
	RenderTargetDesc desc = resources.targets[index].desc;
	desc.width = width;
	desc.height = height;
	return render_rl_target_reconfigure(ctx, target, desc, error);
}

fn bool render_rl_target_readback(
	void* ctx,
	RenderTarget target,
	RenderPixelFormat format,
	Allocator allocator,
	char[]* out_pixels,
	RenderError* error
)
{
	RenderRlResources* resources = &((RenderRlState*)ctx).resources;
	if (!render_rl_window_ready(error)) return false;
	uint index;
	if (!render_rl_lookup_target(resources, target, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid render target handle");
		return false;
	}
	if (format != RenderPixelFormat.RGBA8)
	{
		render_error_set(
			error,
			RenderErrorKind.UNSUPPORTED,
			"OpenGL render target readback only supports RGBA8 output"
		);
		return false;
	}
	RenderRlTargetSlot* slot = &resources.targets[index];
	if (slot.frames == 0)
	{
		usz count  = (usz)slot.desc.width * (usz)slot.desc.height * 4;
		char[] out = alloc::alloc_array(allocator, char, (sz)count);
		mem::set(out.ptr, 0, (sz)count);
		*out_pixels = out;
		return true;
	}
	RLImage image = rl::load_image_from_texture(slot.target.texture);
	if (!image.is_valid())
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "OpenGL render target readback failed");
		return false;
	}
	if (image.format != rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8)
	{
		rl::image_format(&image, rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8);
	}
	usz stride = (usz)image.width * 4;
	usz count  = stride * (usz)image.height;
	char[] out = alloc::alloc_array(allocator, char, (sz)count);
	for (int row = 0; row < image.height; row++)
	{
		mem::copy(out.ptr + (usz)row * stride, (char*)image.data + (usz)(image.height - 1 - row) * stride, (sz)stride);
	}
	rl::unload_image(image);
	*out_pixels = out;
	return true;
}

fn bool render_rl_begin_frame_target(void* ctx, RenderTarget target, RenderColor clear, RenderError* error)
{
	RenderRlState* state = (RenderRlState*)ctx;
	if (!render_rl_window_ready(error)) return false;
	uint index;
	if (!render_rl_lookup_target(&state.resources, target, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid render target handle");
		return false;
	}
	render_clip_stack_reset(&state.clip_stack);
	state.target_width = state.resources.targets[index].desc.width;
	state.target_height = state.resources.targets[index].desc.height;
	state.in_frame = true;
	state.active_target = target;
	state.in_texture_mode = true;
	state.pending_material_draws = 0;
	rl::begin_texture_mode(state.resources.targets[index].target);
	if (rl::is_window_ready())
	{
		rl::gl_load_identity();
		rl::gl_disable_backface_culling();
	}
	rl::clear_background(clear);
	state.resources.targets[index].frames++;
	return true;
}

fn void render_rl_finish_target_frame(RenderRlState* state)
{
	if (state.in_texture_mode)
	{
		rl::end_texture_mode();
		state.in_texture_mode = false;
	}
	state.active_target = 0;
}

fn bool render_rl_draw_texture(RenderRlState* state, RenderDrawCommand command, RenderError* error)
{
	uint index;
	if (!render_rl_lookup_texture(&state.resources, command.texture, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle in draw list");
		return false;
	}
	if ((state.resources.textures[index].usage & RENDER_TEXTURE_USAGE_SAMPLED) == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "texture was not created for sampling");
		return false;
	}
	RLTexture2D texture = state.resources.textures[index].texture;
	if (!texture.is_valid())
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "texture handle in draw list is not valid");
		return false;
	}
	Rect source = command.source;
	if (source.x == 0.0f && source.y == 0.0f && source.width == 0.0f && source.height == 0.0f)
	{
		source = { 0.0f, 0.0f, (float)texture.width, (float)texture.height };
	}
	RenderColor tint = render_color_with_opacity(command.color, command.opacity);
	rl::draw_texture_pro(texture, source, command.rect, command.origin, math::rad_to_deg(command.rotation), tint);
	return true;
}
fn bool render_rl_validate_draw_textures(RenderRlState* state, RenderDrawList* list, RenderError* error)
{
	for (sz i = 0; i < list.commands.len(); i++)
	{
		RenderDrawCommand command = list.commands.get(i);
		if (command.kind != RenderDrawCommandKind.TEXTURE) continue;
		uint index;
		if (!render_rl_lookup_texture(&state.resources, command.texture, &index))
		{
			render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle in draw list");
			return false;
		}
		if ((state.resources.textures[index].usage & RENDER_TEXTURE_USAGE_SAMPLED) == 0)
		{
			render_error_set(error, RenderErrorKind.UNSUPPORTED, "texture was not created for sampling");
			return false;
		}
	}
	return true;
}