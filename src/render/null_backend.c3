module yun::render;

import std::collections::list;

const int RENDER_NULL_MAX_TEXTURES = 64;

struct RenderNullTextureSlot
{
	uint generation;
	bool in_use;
	int width;
	int height;
	RenderPixelFormat format;
	ulong uploads;
}

struct RenderNullState
{
	List{RenderDrawCommand} commands;
	RenderNullTextureSlot[RENDER_NULL_MAX_TEXTURES] textures;
	RenderColor clear_color;
	RenderSurfaceInfo surface;
	ulong uploads;
	ulong frames_presented;
	bool in_frame;
	bool target_configured;
	bool windowed;
	int target_width;
	int target_height;
}

RenderNullState g_null;
uint g_null_texture_generation;

fn bool render_null_init(void* ctx, RenderError* error)
{
	RenderNullState* state = (RenderNullState*)ctx;
	render_error_clear(error);
	*state = { };
	state.commands.init(mem);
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
	state.commands.free();
	*state = { };
}

fn RenderDeviceInfo render_null_device_info(void* ctx)
{
	RenderNullState* state = (RenderNullState*)ctx;
	return {
		.kind = RenderBackendKind.NULL_TEST,
		.name = state != null ? "null-test recorder" : "null-test",
		.api_version = "null",
		.capabilities = {
			.mask = state != null && state.windowed ? RENDER_CAPABILITY_PRESENTATION : 0,
			.max_texture_size = 0,
			.max_render_targets = 0,
			.prefers_fallback = false,
		},
		.software = true,
	};
}

fn bool render_null_begin_frame(void* ctx, RenderColor clear, RenderError* error)
{
	RenderNullState* state = (RenderNullState*)ctx;
	render_error_clear(error);
	state.commands.clear();
	state.clear_color = clear;
	state.in_frame = true;
	return true;
}

fn bool render_null_submit(void* ctx, RenderDrawList* list, RenderError* error)
{
	RenderNullState* state = (RenderNullState*)ctx;
	render_error_clear(error);
	for (sz i = 0; i < list.commands.len(); i++)
	{
		state.commands.push(list.commands.get(i));
	}
	return true;
}

fn bool render_null_end_frame(void* ctx, RenderError* error)
{
	RenderNullState* state = (RenderNullState*)ctx;
	render_error_clear(error);
	state.in_frame = false;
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

fn RenderTexture render_null_texture_handle(uint index, uint generation)
{
	return ((RenderTexture)generation << 32) | (RenderTexture)(index + 1);
}

fn bool render_null_texture_lookup(RenderNullState* state, RenderTexture texture, uint* out_index)
{
	if (texture == 0) return false;
	uint low        = (uint)(texture & (RenderTexture)0xFFFFFFFF);
	uint generation = (uint)(texture >> 32);
	if (low == 0) return false;
	uint index = low - 1;
	if (index >= (uint)RENDER_NULL_MAX_TEXTURES) return false;
	if (!state.textures[index].in_use) return false;
	if (state.textures[index].generation != generation) return false;
	if (out_index != null) *out_index = index;
	return true;
}

fn RenderTexture render_null_texture_create(void* ctx, RenderTextureDesc desc, RenderError* error)
{
	RenderNullState* state = (RenderNullState*)ctx;
	for (uint i = 0; i < (uint)RENDER_NULL_MAX_TEXTURES; i++)
	{
		if (state.textures[i].in_use) continue;
		g_null_texture_generation++;
		if (g_null_texture_generation == 0) g_null_texture_generation = 1;
		state.textures[i] = {
			.generation = g_null_texture_generation,
			.in_use = true,
			.width = desc.width,
			.height = desc.height,
			.format = desc.format,
		};
		return render_null_texture_handle(i, g_null_texture_generation);
	}
	render_error_set(error, RenderErrorKind.LIMIT, "null-test texture handle table is full");
	return 0;
}

fn void render_null_texture_destroy(void* ctx, RenderTexture texture)
{
	RenderNullState* state = (RenderNullState*)ctx;
	uint index;
	if (!render_null_texture_lookup(state, texture, &index)) return;
	state.textures[index].in_use = false;
}

fn bool render_null_texture_upload(void* ctx, RenderTexture texture, RenderTextureUpload upload, RenderError* error)
{
	RenderNullState* state = (RenderNullState*)ctx;
	uint index;
	if (!render_null_texture_lookup(state, texture, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle");
		return false;
	}
	RenderNullTextureSlot* slot = &state.textures[index];
	if (upload.x < 0 || upload.y < 0 || upload.x + upload.width > slot.width || upload.y + upload.height > slot.height)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "texture upload is out of bounds");
		return false;
	}
	slot.uploads++;
	state.uploads++;
	return true;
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
		.submit = &render_null_submit,
		.end_frame = &render_null_end_frame,
		.configure_target = &render_null_configure_target,
		.configure_surface = &render_null_configure_surface,
		.presentation_info = &render_null_presentation_info,
		.readback = &render_null_readback,
		.texture_create = &render_null_texture_create,
		.texture_destroy = &render_null_texture_destroy,
		.texture_upload = &render_null_texture_upload,
	};
}