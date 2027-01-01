module yun::render;

import raylib6::rl;
import std::math;

const int RENDER_COMPAT_ROUNDED_SEGMENTS = 4;

struct RenderRlState
{
	Rect[RENDER_MAX_CLIPS] clips;
	int clip_count;
	bool in_frame;
	bool in_texture_mode;
	RenderTarget active_target;
	RenderRlResources resources;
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
			| RENDER_CAPABILITY_INSTANCED_TEXT)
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

fn void render_rl_push_clip(RenderRlState* state, Rect clip)
{
	if (state.clip_count >= RENDER_MAX_CLIPS) return;
	state.clips[state.clip_count] = clip;
	state.clip_count++;
	float width  = math::max(clip.width, 0.0f);
	float height = math::max(clip.height, 0.0f);
	rl::begin_scissor_mode((int)clip.x, (int)clip.y, (int)width, (int)height);
}

fn void render_rl_pop_clip(RenderRlState* state)
{
	if (state.clip_count <= 0) return;
	state.clip_count--;
	if (state.clip_count > 0)
	{
		Rect clip    = state.clips[state.clip_count - 1];
		float width  = math::max(clip.width, 0.0f);
		float height = math::max(clip.height, 0.0f);
		rl::begin_scissor_mode((int)clip.x, (int)clip.y, (int)width, (int)height);
	}
	else
	{
		rl::end_scissor_mode();
	}
}

fn void render_rl_draw_rounded_rect(Rect rect, float radius, RenderColor color)
{
	float roundness = render_rl_roundness(rect, radius);
	if (roundness <= 0.0f)
	{
		rl::draw_rectangle_rec(rect, color);
		return;
	}
	rl::draw_rectangle_rounded(rect, roundness, RENDER_COMPAT_ROUNDED_SEGMENTS, color);
}

fn void render_rl_draw_rect_lines(Rect rect, float radius, float thickness, RenderColor color)
{
	if (thickness <= 0.0f) return;
	float roundness = render_rl_roundness(rect, radius);
	if (roundness <= 0.0f)
	{
		rl::draw_rectangle_lines_ex(rect, thickness, color);
		return;
	}
	rl::draw_rectangle_rounded_lines_ex(rect, roundness, RENDER_COMPAT_ROUNDED_SEGMENTS, thickness, color);
}

fn bool render_rl_begin_frame(void* ctx, RenderColor clear, RenderError* error)
{
	RenderRlState* state = (RenderRlState*)ctx;
	render_error_clear(error);
	state.clip_count = 0;
	state.in_frame = true;
	state.active_target = 0;
	state.in_texture_mode = false;
	rl::clear_background(clear);
	return true;
}

fn bool render_rl_submit(void* ctx, RenderDrawList* list, RenderError* error)
{
	RenderRlState* state = (RenderRlState*)ctx;
	render_error_clear(error);
	if (!render_rl_validate_draw_textures(state, list, error)) return false;
	if (!render_rl_validate_text(state, list, error)) return false;
	for (sz i = 0; i < list.commands.len(); i++)
	{
		RenderDrawCommand command = list.commands.get(i);
		switch (command.kind)
		{
			case RenderDrawCommandKind.RECT:
				rl::draw_rectangle_rec(command.rect, command.color);
			case RenderDrawCommandKind.ROUNDED_RECT:
				render_rl_draw_rounded_rect(command.rect, command.radius, command.color);
			case RenderDrawCommandKind.RECT_LINES:
				render_rl_draw_rect_lines(command.rect, command.radius, command.thickness, command.color);
			case RenderDrawCommandKind.LINE:
				rl::draw_line_ex(command.a, command.b, command.thickness, command.color);
			case RenderDrawCommandKind.CLIP_PUSH:
				render_rl_push_clip(state, command.rect);
			case RenderDrawCommandKind.CLIP_POP:
				render_rl_pop_clip(state);
			case RenderDrawCommandKind.TEXTURE:
				if (!render_rl_draw_texture(state, command, error)) return false;
			case RenderDrawCommandKind.TEXT:
				if (!render_rl_draw_text(state, list, command, error)) return false;
		}
	}
	return true;
}

fn bool render_rl_end_frame(void* ctx, RenderError* error)
{
	RenderRlState* state = (RenderRlState*)ctx;
	render_error_clear(error);
	if (state.clip_count > 0) rl::end_scissor_mode();
	state.clip_count = 0;
	render_rl_finish_target_frame(state);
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
	};
}