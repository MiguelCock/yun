module yun::render;

import std::collections::list;
import std::math::geometry;

struct RenderNullState
{
	List{RenderDrawCommand} commands;
	List{RenderTextGlyph} text_glyphs;
	List{RenderQuad} quads;
	RenderNullResources resources;
	RenderColor clear_color;
	bool frame_cleared;
	RenderSurfaceInfo surface;
	RenderTarget active_target;
	ulong frames_presented;
	bool in_frame;
	bool target_configured;
	bool windowed;
	int target_width;
	int target_height;
	ulong text_commands;
	ulong text_glyphs_submitted;
	RenderClipDiagnostics clip_diagnostics;
	RenderClipStack clip_stack;
	RenderTransformDiagnostics transform_diagnostics;
	RenderTransformStack transform_stack;
	ulong pending_material_draws;
	ulong quad_batches;
	ulong quads_submitted;
	ulong transform_commands;
}

RenderNullState g_null;

fn bool render_null_init(void* ctx, RenderError* error)
{
	RenderNullState* state = (RenderNullState*)ctx;
	render_error_clear(error);
	*state = { };
	state.commands.init(mem);
	state.text_glyphs.init(mem);
	state.quads.init(mem);
	return true;
}

fn bool render_null_init_windowed(void* ctx, void* window, RenderError* error)
{
	(void)window;
	if (!render_null_init(ctx, error)) return false;
	RenderNullState* state = (RenderNullState*)ctx;
	state.windowed = true;
	return true;
}

fn void render_null_shutdown(void* ctx)
{
	RenderNullState* state = (RenderNullState*)ctx;
	render_null_reset_resources(&state.resources);
	state.commands.free();
	state.text_glyphs.free();
	state.quads.free();
	*state = { };
}

fn RenderDeviceInfo render_null_device_info(void* ctx)
{
	RenderNullState* state = (RenderNullState*)ctx;
	uint mask              = RENDER_CAPABILITY_TEXTURES | RENDER_CAPABILITY_RENDER_TARGETS | RENDER_CAPABILITY_BUFFERS
		| RENDER_CAPABILITY_SAMPLERS
		| RENDER_CAPABILITY_INSTANCED_TEXT
		| RENDER_CAPABILITY_MATERIALS
		| RENDER_CAPABILITY_GLASS
		| RENDER_CAPABILITY_PRIMITIVES;
	if (state != null && state.windowed) mask |= RENDER_CAPABILITY_PRESENTATION;
	return {
		.kind = RenderBackendKind.NULL_TEST,
		.name = state != null ? "null-test recorder" : "null-test",
		.api_version = "null",
		.capabilities = {
			.mask = mask,
			.max_texture_size = RENDER_NULL_MAX_TEXTURE_SIZE,
			.max_render_targets = RENDER_NULL_MAX_TARGETS,
			.max_buffer_size = RENDER_NULL_MAX_BUFFER_SIZE,
			.prefers_fallback = false,
		},
		.software = true,
	};
}

fn bool render_null_begin_frame_impl(RenderNullState* state, RenderColor clear, bool clear_target)
{
	state.commands.clear();
	state.text_glyphs.clear();
	state.quads.clear();
	render_transform_stack_reset(&state.transform_stack);
	state.clear_color = clear;
	state.frame_cleared = clear_target;
	state.in_frame = true;
	state.active_target = 0;
	state.pending_material_draws = 0;
	return true;
}

fn bool render_null_begin_frame(void* ctx, RenderColor clear, RenderError* error)
{
	RenderNullState* state = (RenderNullState*)ctx;
	render_error_clear(error);
	return render_null_begin_frame_impl(state, clear, true);
}

fn bool render_null_begin_frame_no_clear(void* ctx, RenderError* error)
{
	RenderNullState* state = (RenderNullState*)ctx;
	render_error_clear(error);
	return render_null_begin_frame_impl(state, { 0, 0, 0, 0 }, false);
}

fn bool render_null_submit(void* ctx, RenderDrawList* list, RenderError* error)
{
	RenderNullState* state = (RenderNullState*)ctx;
	render_error_clear(error);
	if (!render_validate_transform_commands(&list.commands, error)) return false;
	for (sz i = 0; i < list.commands.len(); i++)
	{
		RenderDrawCommand command = list.commands.get(i);
		if (command.kind == RenderDrawCommandKind.QUADS)
		{
			if (command.quad_start < 0 || command.quad_count < 0 || command.quad_start > (int)list.quads.len()
				|| command.quad_count > (int)list.quads.len() - command.quad_start)
			{
				render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "quad range in draw list is invalid");
				return false;
			}
		}
		else if (command.kind == RenderDrawCommandKind.TEXTURE)
		{
			uint index;
			if (!render_null_lookup_texture(&state.resources, command.texture, &index))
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
		else if (command.kind == RenderDrawCommandKind.MATERIAL)
		{
			uint material_index;
			if (!render_null_lookup_material(&state.resources, command.material, &material_index))
			{
				render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid material handle in draw list");
				return false;
			}
			RenderNullMaterialSlot slot = state.resources.materials[material_index];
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
				if (!render_null_lookup_texture(&state.resources, command.texture, &texture_index))
				{
					render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle in material draw");
					return false;
				}
				if ((state.resources.textures[texture_index].usage & RENDER_TEXTURE_USAGE_SAMPLED) == 0)
				{
					render_error_set(
						error,
						RenderErrorKind.UNSUPPORTED,
						"material texture was not created for sampling"
					);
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
				render_error_set(
					error,
					RenderErrorKind.INVALID_ARGUMENT,
					"inner shadow material does not take a texture"
				);
				return false;
			}
		}
	}
	if (!render_null_validate_text(state, list, error)) return false;
	int glyph_base = (int)state.text_glyphs.len();
	for (sz i = 0; i < list.text_glyphs.len(); i++)
	{
		state.text_glyphs.push(list.text_glyphs.get(i));
	}
	int quad_base = (int)state.quads.len();
	for (sz i = 0; i < list.quads.len(); i++)
	{
		state.quads.push(list.quads.get(i));
	}
	render_clip_diagnostics_fill(&list.clip_stack, &list.clip_diagnostics, &state.clip_diagnostics);
	render_transform_diagnostics_fill(&list.transform_stack, &list.transform_diagnostics, &state.transform_diagnostics);
	render_clip_stack_reset(&state.clip_stack);
	render_transform_stack_reset(&state.transform_stack);
	bool has_target_bounds = state.target_width > 0 && state.target_height > 0;
	for (sz i = 0; i < list.commands.len(); i++)
	{
		RenderDrawCommand command = list.commands.get(i);
		if (command.kind == RenderDrawCommandKind.CLIP_PUSH)
		{
			(void)render_clip_stack_push(&state.clip_stack, command.rect);
		}
		else if (command.kind == RenderDrawCommandKind.CLIP_POP)
		{
			(void)render_clip_stack_pop(&state.clip_stack);
		}
		else if (command.kind == RenderDrawCommandKind.QUADS)
		{
			command.quad_start += quad_base;
			state.quad_batches++;
			state.quads_submitted += (ulong)command.quad_count;
		}
		else if (command.kind == RenderDrawCommandKind.TRANSFORM_PUSH)
		{
			if (!render_transform_stack_push(&state.transform_stack, command.transform))
			{
				render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "null-test draw-list transform is invalid");
				return false;
			}
			state.transform_commands++;
		}
		else if (command.kind == RenderDrawCommandKind.TRANSFORM_POP)
		{
			if (!render_transform_stack_pop(&state.transform_stack))
			{
				render_error_set(
					error,
					RenderErrorKind.INVALID_ARGUMENT,
					"null-test draw-list transforms are unbalanced"
				);
				return false;
			}
			state.transform_commands++;
		}
		else if (command.kind == RenderDrawCommandKind.TEXT)
		{
			command.text_start += glyph_base;
			state.text_commands++;
			state.text_glyphs_submitted += (ulong)command.text_count;
		}
		else if (command.kind == RenderDrawCommandKind.MATERIAL)
		{
			uint material_index;
			if (render_null_lookup_material(&state.resources, command.material, &material_index))
			{
				RenderMaterialParams params = render_material_effective_params(
					state.resources.materials[material_index].params
				);
				Rect clip = render_clip_stack_current(&state.clip_stack);
				if (render_material_rect_visible(
					params,
					clip,
					state.target_width,
					state.target_height,
					has_target_bounds
				))
				{
					state.pending_material_draws++;
				}
			}
		}
		state.commands.push(command);
	}
	return true;
}

fn bool render_null_end_frame(void* ctx, RenderError* error)
{
	RenderNullState* state = (RenderNullState*)ctx;
	render_error_clear(error);
	render_null_finish_target_frame(state);
	state.resources.material_draws += state.pending_material_draws;
	state.pending_material_draws = 0;
	state.in_frame = false;
	state.active_target = 0;
	if (state.windowed) state.frames_presented++;
	return true;
}

fn bool render_null_configure_target(void* ctx, int width, int height, RenderError* error)
{
	RenderNullState* state = (RenderNullState*)ctx;
	render_error_clear(error);
	if (state.windowed)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "null-test backend was initialized for a window");
		return false;
	}
	state.target_width = width;
	state.target_height = height;
	state.target_configured = true;
	return true;
}

fn bool render_null_configure_surface(void* ctx, RenderSurfaceInfo info, RenderError* error)
{
	RenderNullState* state = (RenderNullState*)ctx;
	render_error_clear(error);
	if (!state.windowed)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "null-test backend was not initialized for a window");
		return false;
	}
	state.surface = info;
	state.target_width = info.width;
	state.target_height = info.height;
	state.target_configured = true;
	return true;
}

fn RenderPresentationInfo render_null_presentation_info(void* ctx)
{
	RenderNullState* state = (RenderNullState*)ctx;
	return {
		.windowed = state.windowed,
		.width = state.surface.width,
		.height = state.surface.height,
		.logical_width = state.surface.logical_width,
		.logical_height = state.surface.logical_height,
		.scale = state.surface.scale,
		.swapchain_images = 0,
		.frames_presented = state.frames_presented,
	};
}

fn bool render_null_readback(
	void* ctx,
	RenderPixelFormat format,
	Allocator allocator,
	char[]* out_pixels,
	RenderError* error
)
{
	(void)ctx;
	(void)format;
	(void)allocator;
	(void)out_pixels;
	render_error_set(error, RenderErrorKind.UNSUPPORTED, "null-test backend does not capture pixels");
	return false;
}

fn RenderBackendTable render_null_backend_table()
{
	return {
		.ctx = &g_null,
		.init = &render_null_init,
		.init_windowed = &render_null_init_windowed,
		.shutdown = &render_null_shutdown,
		.device_info = &render_null_device_info,
		.begin_frame = &render_null_begin_frame,
		.begin_frame_no_clear = &render_null_begin_frame_no_clear,
		.begin_frame_target = &render_null_begin_frame_target,
		.submit = &render_null_submit,
		.end_frame = &render_null_end_frame,
		.configure_target = &render_null_configure_target,
		.configure_surface = &render_null_configure_surface,
		.presentation_info = &render_null_presentation_info,
		.readback = &render_null_readback,
		.texture_create = &render_null_texture_create,
		.texture_destroy = &render_null_texture_destroy,
		.texture_upload = &render_null_texture_upload,
		.texture_readback = &render_null_texture_readback,
		.texture_live = &render_null_texture_live,
		.buffer_create = &render_null_buffer_create,
		.buffer_destroy = &render_null_buffer_destroy,
		.buffer_write = &render_null_buffer_write,
		.buffer_read = &render_null_buffer_read,
		.sampler_create = &render_null_sampler_create,
		.sampler_destroy = &render_null_sampler_destroy,
		.target_create = &render_null_target_create,
		.target_destroy = &render_null_target_destroy,
		.target_reconfigure = &render_null_target_reconfigure,
		.target_resize = &render_null_target_resize,
		.target_readback = &render_null_target_readback,
		.material_create = &render_null_material_create,
		.material_destroy = &render_null_material_destroy,
		.material_set_params = &render_null_material_set_params,
		.material_get_params = &render_null_material_get_params,
		.material_info = &render_null_material_info,
		.material_diagnostics = &render_null_material_diagnostics,
	};
}