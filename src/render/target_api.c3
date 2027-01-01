module yun::render;

fn bool render_pixel_format_is_target_color(RenderPixelFormat format)
{
	return format == RenderPixelFormat.RGBA8 || format == RenderPixelFormat.BGRA8 || format == RenderPixelFormat.R8
		|| format == RenderPixelFormat.RGBA16F;
}

fn bool render_normalize_target_desc(RenderTargetDesc* desc, RenderError* error)
{
	if (desc.width <= 0 || desc.height <= 0)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "render target dimensions must be positive");
		return false;
	}
	if (!render_pixel_format_is_target_color(desc.color_format))
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "render target color format is invalid");
		return false;
	}
	if (desc.color_format == RenderPixelFormat.R8 || desc.color_format == RenderPixelFormat.RGBA16F)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "render target color format is unsupported");
		return false;
	}
	if (desc.depth_format != RenderPixelFormat.NONE && desc.depth_format != RenderPixelFormat.DEPTH24_STENCIL8)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "render target depth format is invalid");
		return false;
	}
	if (desc.samples <= 0) desc.samples = 1;
	if (desc.samples != 1)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "multisampled render targets are not supported yet");
		return false;
	}
	return true;
}

fn bool render_check_target_desc(RenderTargetDesc desc, RenderError* error)
{
	RenderCapabilities caps = render_device_info().capabilities;
	if ((caps.mask & RENDER_CAPABILITY_RENDER_TARGETS) == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "render targets are not supported by this backend");
		return false;
	}
	if (caps.max_texture_size > 0 && (desc.width > caps.max_texture_size || desc.height > caps.max_texture_size))
	{
		render_error_set(error, RenderErrorKind.LIMIT, "render target dimensions exceed the device limit");
		return false;
	}
	return true;
}

fn bool render_target_handle_ready(RenderTarget target, RenderError* error)
{
	if (!render_resource_ready(error)) return false;
	if (!render_resource_handle_valid(target, RENDER_HANDLE_KIND_TARGET))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid, stale, or foreign render target handle");
		return false;
	}
	return true;
}

fn RenderTarget render_target_create(RenderTargetDesc desc, RenderError* error)
{
	render_error_clear(error);
	if (!render_resource_ready(error)) return 0;
	if (g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "cannot create a render target while a frame is active");
		return 0;
	}
	if (!render_normalize_target_desc(&desc, error)) return 0;
	if (!render_check_target_desc(desc, error)) return 0;
	return g_render.backend.target_create(g_render.backend.ctx, desc, error);
}

fn bool render_target_destroy(RenderTarget target)
{
	if (!g_render.initialized || target == 0) return false;
	if (g_render.in_frame) return false;
	if (!render_resource_handle_valid(target, RENDER_HANDLE_KIND_TARGET)) return false;
	return g_render.backend.target_destroy(g_render.backend.ctx, target);
}

fn bool render_target_reconfigure(RenderTarget target, RenderTargetDesc desc, RenderError* error)
{
	render_error_clear(error);
	if (!render_target_handle_ready(target, error)) return false;
	if (g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "cannot reconfigure a target while a frame is active");
		return false;
	}
	if (!render_normalize_target_desc(&desc, error)) return false;
	if (!render_check_target_desc(desc, error)) return false;
	return g_render.backend.target_reconfigure(g_render.backend.ctx, target, desc, error);
}

fn bool render_target_resize(RenderTarget target, int width, int height, RenderError* error)
{
	render_error_clear(error);
	if (!render_target_handle_ready(target, error)) return false;
	if (g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "cannot resize a target while a frame is active");
		return false;
	}
	if (width <= 0 || height <= 0)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "render target dimensions must be positive");
		return false;
	}
	int limit = render_device_info().capabilities.max_texture_size;
	if (limit > 0 && (width > limit || height > limit))
	{
		render_error_set(error, RenderErrorKind.LIMIT, "render target dimensions exceed the device limit");
		return false;
	}
	return g_render.backend.target_resize(g_render.backend.ctx, target, width, height, error);
}

fn bool render_target_readback(
	RenderTarget target,
	RenderPixelFormat format,
	Allocator allocator,
	char[]* out_pixels,
	RenderError* error
)
{
	render_error_clear(error);
	if (out_pixels == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "output pixel slice is required");
		return false;
	}
	*out_pixels = { };
	if (!render_target_handle_ready(target, error)) return false;
	if (g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "cannot read pixels while a frame is active");
		return false;
	}
	return g_render.backend.target_readback(g_render.backend.ctx, target, format, allocator, out_pixels, error);
}

fn bool render_begin_frame_target(RenderTarget target, RenderColor clear, RenderError* error)
{
	render_error_clear(error);
	if (!render_resource_ready(error)) return false;
	if (g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "a render frame is already active");
		return false;
	}
	if (target == 0) return render_begin_frame(clear, error);
	if (!render_resource_handle_valid(target, RENDER_HANDLE_KIND_TARGET))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid, stale, or foreign render target handle");
		return false;
	}
	if (!g_render.backend.begin_frame_target(g_render.backend.ctx, target, clear, error)) return false;
	g_render.in_frame = true;
	return true;
}