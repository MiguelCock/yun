module yun::render;

import raylib6::rl;
import std::math;

struct RenderRlState
{
	RenderClipStack clip_stack;
	RenderTransformStack transform_stack;
	int target_width;
	int target_height;
	bool in_frame;
	bool in_texture_mode;
	ulong pending_material_draws;
	RenderTarget active_target;
	RenderRlResources resources;
	RenderRlMaterials materials;
}

RenderRlState g_rl;

fn bool render_rl_init(void* ctx, RenderError* error)
{
	RenderRlState* state = (RenderRlState*)ctx;
	render_error_clear(error);
	*state = { };
	return true;
}

fn bool render_rl_init_windowed(void* ctx, void* window, RenderError* error)
{
	(void)ctx;
	(void)window;
	render_error_set(
		error,
		RenderErrorKind.UNSUPPORTED,
		"compatibility adapter does not support windowed surfaces yet"
	);
	return false;
}

fn void render_rl_shutdown(void* ctx)
{
	RenderRlState* state = (RenderRlState*)ctx;
	render_rl_glass_reset();
	render_rl_materials_cleanup(state);
	render_rl_resources_cleanup(&state.resources);
	*state = { };
}

fn RenderDeviceInfo render_rl_device_info(void* ctx)
{
	RenderRlState* state = (RenderRlState*)ctx;
	bool ready           = rl::is_window_ready();
	uint mask            = ready
		? (RENDER_CAPABILITY_TEXTURES | RENDER_CAPABILITY_RENDER_TARGETS | RENDER_CAPABILITY_BUFFERS
			| RENDER_CAPABILITY_SAMPLERS
			| RENDER_CAPABILITY_INSTANCED_TEXT
			| RENDER_CAPABILITY_MATERIALS
			| RENDER_CAPABILITY_GLASS
			| RENDER_CAPABILITY_PRIMITIVES)
		: 0;
	return {
		.kind = RenderBackendKind.OPENGL,
		.name = state != null ? "raylib/OpenGL compatibility" : "raylib/OpenGL",
		.api_version = "raylib 6 / OpenGL",
		.capabilities = {
			.mask = mask,
			.max_texture_size = ready ? RENDER_RL_MAX_TEXTURE_SIZE : 0,
			.max_render_targets = ready ? RENDER_RL_MAX_TARGETS : 0,
			.max_buffer_size = ready ? RENDER_RL_MAX_BUFFER_SIZE : 0,
			.prefers_fallback = true,
		},
		.software = false,
	};
}

fn float render_rl_roundness(Rect rect, float radius)
{
	float max = math::min(rect.width, rect.height) * 0.5f;
	if (max <= 0.0f || radius <= 0.0f) return 0.0f;
	return math::clamp(radius / max, 0.0f, 1.0f);
}

fn bool render_rl_clip_scissor(RenderRlState* state, Rect clip, RenderClipScissor* out)
{
	int width  = state.target_width > 0 ? state.target_width : (1 << 20);
	int height = state.target_height > 0 ? state.target_height : (1 << 20);
	return render_clip_to_scissor(clip, width, height, out);
}

fn void render_rl_apply_clip(RenderRlState* state)
{
	if (render_clip_stack_depth(&state.clip_stack) <= 0)
	{
		rl::end_scissor_mode();
		return;
	}
	if (render_clip_stack_empty(&state.clip_stack))
	{
		rl::begin_scissor_mode(0, 0, 0, 0);
		return;
	}
	RenderClipScissor scissor;
	Rect clip = render_clip_stack_current(&state.clip_stack);
	if (!render_rl_clip_scissor(state, clip, &scissor))
	{
		rl::begin_scissor_mode(0, 0, 0, 0);
		return;
	}
	rl::begin_scissor_mode(scissor.x, scissor.y, scissor.width, scissor.height);
}

fn void render_rl_draw_rounded_rect(Rect rect, float radius, int segments, RenderColor color)
{
	if (rect.width <= 0.0f || rect.height <= 0.0f) return;
	float roundness = render_rl_roundness(rect, radius);
	if (roundness <= 0.0f)
	{
		rl::draw_rectangle_rec(rect, color);
		return;
	}
	rl::draw_rectangle_rounded(rect, roundness, segments, color);
}

fn void render_rl_draw_rect_lines(Rect rect, float radius, float thickness, int segments, RenderColor color)
{
	if (rect.width <= 0.0f || rect.height <= 0.0f || thickness <= 0.0f) return;
	float roundness = render_rl_roundness(rect, radius);
	if (roundness <= 0.0f)
	{
		rl::draw_rectangle_lines_ex(rect, thickness, color);
		return;
	}
	rl::draw_rectangle_rounded_lines_ex(rect, roundness, segments, thickness, color);
}

fn bool render_rl_begin_frame_impl(void* ctx, RenderColor clear, bool clear_target, RenderError* error)
{
	RenderRlState* state = (RenderRlState*)ctx;
	render_error_clear(error);
	render_clip_stack_reset(&state.clip_stack);
	render_transform_stack_reset(&state.transform_stack);
	if (rl::is_window_ready())
	{
		rl::end_scissor_mode();
		int render_w = rl::get_render_width();
		int render_h = rl::get_render_height();
		if (render_w > 0 && render_h > 0) rl::gl_viewport(0, 0, render_w, render_h);
		rl::gl_load_identity();
		rl::gl_disable_backface_culling();
	}
	state.target_width = rl::is_window_ready() ? rl::get_screen_width() : 0;
	state.target_height = rl::is_window_ready() ? rl::get_screen_height() : 0;
	state.in_frame = true;
	state.active_target = 0;
	state.in_texture_mode = false;
	state.pending_material_draws = 0;
	if (clear_target) rl::clear_background(clear);
	return true;
}

fn bool render_rl_begin_frame(void* ctx, RenderColor clear, RenderError* error)
{
	return render_rl_begin_frame_impl(ctx, clear, true, error);
}

fn bool render_rl_begin_frame_no_clear(void* ctx, RenderError* error)
{
	return render_rl_begin_frame_impl(ctx, { 0, 0, 0, 0 }, false, error);
}

fn bool render_rl_submit_fail(RenderRlState* state, ulong pending_before)
{
	render_rl_release_transforms(state);
	state.pending_material_draws = pending_before;
	return false;
}

fn bool render_rl_submit(void* ctx, RenderDrawList* list, RenderError* error)
{
	RenderRlState* state = (RenderRlState*)ctx;
	render_error_clear(error);
	ulong pending_before = state.pending_material_draws;
	if (!render_rl_validate_draw_textures(state, list, error)) return render_rl_submit_fail(state, pending_before);
	if (!render_rl_validate_text(state, list, error)) return render_rl_submit_fail(state, pending_before);
	if (!render_rl_validate_materials(state, list, error)) return render_rl_submit_fail(state, pending_before);
	if (!render_rl_validate_primitives(list, error)) return render_rl_submit_fail(state, pending_before);
	for (sz i = 0; i < list.commands.len(); i++)
	{
		RenderDrawCommand command = list.commands.get(i);
		if (command.kind == RenderDrawCommandKind.CLIP_PUSH)
		{
			(void)render_clip_stack_push(&state.clip_stack, command.rect);
			render_rl_apply_clip(state);
			continue;
		}
		if (command.kind == RenderDrawCommandKind.CLIP_POP)
		{
			(void)render_clip_stack_pop(&state.clip_stack);
			render_rl_apply_clip(state);
			continue;
		}
		if (command.kind == RenderDrawCommandKind.TRANSFORM_PUSH)
		{
			if (!render_rl_push_transform(state, command.transform))
			{
				render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "OpenGL draw-list transform is invalid");
				return render_rl_submit_fail(state, pending_before);
			}
			continue;
		}
		if (command.kind == RenderDrawCommandKind.TRANSFORM_POP)
		{
			if (!render_rl_pop_transform(state))
			{
				render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "OpenGL draw-list transform is unbalanced");
				return render_rl_submit_fail(state, pending_before);
			}
			continue;
		}
		if (render_clip_stack_empty(&state.clip_stack)) continue;
		RenderColor color = render_color_with_opacity(command.color, command.opacity);
		switch (command.kind)
		{
			case RenderDrawCommandKind.RECT:
				if (command.rect.width > 0.0f && command.rect.height > 0.0f)
				{
					rl::draw_rectangle_rec(command.rect, color);
				}
			case RenderDrawCommandKind.ROUNDED_RECT:
				render_rl_draw_rounded_rect(command.rect, command.radius, command.segments, color);
			case RenderDrawCommandKind.RECT_LINES:
				render_rl_draw_rect_lines(command.rect, command.radius, command.thickness, command.segments, color);
			case RenderDrawCommandKind.LINE:
				rl::draw_line_ex(command.a, command.b, command.thickness, color);
			case RenderDrawCommandKind.CLIP_PUSH:
			case RenderDrawCommandKind.CLIP_POP:
			case RenderDrawCommandKind.TRANSFORM_PUSH:
			case RenderDrawCommandKind.TRANSFORM_POP:
				break;
			case RenderDrawCommandKind.TEXTURE:
				if (!render_rl_draw_texture(state, command, error)) return render_rl_submit_fail(state, pending_before);
			case RenderDrawCommandKind.TEXT:
				if (!render_rl_draw_text(
					state,
					list,
					command,
					error
				)) return render_rl_submit_fail(state, pending_before);
			case RenderDrawCommandKind.MATERIAL:
				if (!render_rl_draw_material(
					state,
					command,
					error
				)) return render_rl_submit_fail(state, pending_before);
			case RenderDrawCommandKind.HAIRLINE:
			case RenderDrawCommandKind.CIRCLE:
			case RenderDrawCommandKind.CIRCLE_SECTOR:
			case RenderDrawCommandKind.CIRCLE_LINES:
			case RenderDrawCommandKind.RING:
			case RenderDrawCommandKind.RING_LINES:
			case RenderDrawCommandKind.TRIANGLE:
			case RenderDrawCommandKind.QUADS:
				if (!render_rl_draw_primitive(
					state,
					list,
					command,
					error
				)) return render_rl_submit_fail(state, pending_before);
		}
	}
	return true;
}

fn bool render_rl_end_frame(void* ctx, RenderError* error)
{
	RenderRlState* state = (RenderRlState*)ctx;
	render_error_clear(error);
	render_rl_release_transforms(state);
	if (render_clip_stack_depth(&state.clip_stack) > 0) rl::end_scissor_mode();
	render_clip_stack_reset(&state.clip_stack);
	render_rl_finish_target_frame(state);
	if (rl::is_window_ready())
	{
		rl::gl_draw_render_batch_active();
		rl::gl_enable_backface_culling();
	}
	state.resources.material_draws += state.pending_material_draws;
	state.pending_material_draws = 0;
	state.in_frame = false;
	return true;
}

fn bool render_rl_configure_target(void* ctx, int width, int height, RenderError* error)
{
	RenderRlState* state = (RenderRlState*)ctx;
	(void)state;
	(void)width;
	(void)height;
	render_error_set(
		error,
		RenderErrorKind.UNSUPPORTED,
		"compatibility adapter does not support default offscreen targets yet"
	);
	return false;
}

fn bool render_rl_configure_surface(void* ctx, RenderSurfaceInfo info, RenderError* error)
{
	(void)ctx;
	(void)info;
	render_error_set(
		error,
		RenderErrorKind.UNSUPPORTED,
		"compatibility adapter does not support windowed surfaces yet"
	);
	return false;
}

fn RenderPresentationInfo render_rl_presentation_info(void* ctx)
{
	(void)ctx;
	return { };
}

fn bool render_rl_readback(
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
	render_error_set(
		error,
		RenderErrorKind.UNSUPPORTED,
		"compatibility adapter does not support default frame readback"
	);
	return false;
}

fn RenderBackendTable render_rl_backend_table()
{
	return {
		.ctx = &g_rl,
		.init = &render_rl_init,
		.init_windowed = &render_rl_init_windowed,
		.shutdown = &render_rl_shutdown,
		.device_info = &render_rl_device_info,
		.begin_frame = &render_rl_begin_frame,
		.begin_frame_no_clear = &render_rl_begin_frame_no_clear,
		.begin_frame_target = &render_rl_begin_frame_target,
		.submit = &render_rl_submit,
		.end_frame = &render_rl_end_frame,
		.configure_target = &render_rl_configure_target,
		.configure_surface = &render_rl_configure_surface,
		.presentation_info = &render_rl_presentation_info,
		.readback = &render_rl_readback,
		.texture_create = &render_rl_texture_create,
		.texture_destroy = &render_rl_texture_destroy,
		.texture_upload = &render_rl_texture_upload,
		.texture_readback = &render_rl_texture_readback,
		.texture_live = &render_rl_texture_live,
		.buffer_create = &render_rl_buffer_create,
		.buffer_destroy = &render_rl_buffer_destroy,
		.buffer_write = &render_rl_buffer_write,
		.buffer_read = &render_rl_buffer_read,
		.sampler_create = &render_rl_sampler_create,
		.sampler_destroy = &render_rl_sampler_destroy,
		.target_create = &render_rl_target_create,
		.target_destroy = &render_rl_target_destroy,
		.target_reconfigure = &render_rl_target_reconfigure,
		.target_resize = &render_rl_target_resize,
		.target_readback = &render_rl_target_readback,
		.material_create = &render_rl_material_create,
		.material_destroy = &render_rl_material_destroy,
		.material_set_params = &render_rl_material_set_params,
		.material_get_params = &render_rl_material_get_params,
		.material_info = &render_rl_material_info,
		.material_diagnostics = &render_rl_material_diagnostics,
	};
}