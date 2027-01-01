module yun::render;

fn bool render_init_kind_windowed(RenderBackendKind kind, void* window, RenderError* error)
{
	render_error_clear(error);
	if (kind == RenderBackendKind.AUTO)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "windowed backend selection is not implemented yet");
		return false;
	}
	if (kind != RenderBackendKind.OPENGL && kind != RenderBackendKind.NULL_TEST && kind != RenderBackendKind.VULKAN)
	{
		render_error_set(error, RenderErrorKind.INVALID_BACKEND, "renderer backend is not available");
		return false;
	}
	if (window == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "window handle is required");
		return false;
	}
	if (g_render.initialized) render_shutdown();
	RenderBackendTable table;
	if (kind == RenderBackendKind.NULL_TEST)
	{
		table = render_null_backend_table();
	}
	else if (kind == RenderBackendKind.OPENGL)
	{
		table = render_rl_backend_table();
	}
	else
	{
		table = render_vulkan_backend_table();
	}
	g_render = { };
	g_render.requested = kind;
	g_render.kind = kind;
	g_render.backend = table;
	if (!g_render.backend.init_windowed(g_render.backend.ctx, window, error))
	{
		g_render = { };
		return false;
	}
	g_render.info = g_render.backend.device_info(g_render.backend.ctx);
	g_render.initialized = true;
	return true;
}

fn bool render_configure_surface(RenderSurfaceInfo info, RenderError* error)
{
	render_error_clear(error);
	if (!g_render.initialized)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "renderer is not initialized");
		return false;
	}
	if (info.width <= 0 || info.height <= 0)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "surface dimensions must be positive");
		return false;
	}
	if (info.logical_width <= 0 || info.logical_height <= 0)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "logical surface dimensions must be positive");
		return false;
	}
	if (info.scale <= 0.0f)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "surface scale must be positive");
		return false;
	}
	if (g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "cannot configure surface while a frame is active");
		return false;
	}
	return g_render.backend.configure_surface(g_render.backend.ctx, info, error);
}

fn RenderPresentationInfo render_presentation_info()
{
	if (!g_render.initialized) return { };
	return g_render.backend.presentation_info(g_render.backend.ctx);
}