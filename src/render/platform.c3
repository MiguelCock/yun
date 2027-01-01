module yun::render;

import std::gfx;
import vulkan;

fn String render_platform_fault_message(fault err)
{
	if (err == std::gfx::MISSING_VULKAN_LIB || err == std::gfx::VULKAN_NOT_LOADED)
	{
		return "Vulkan loader is not available";
	}
	if (err == std::gfx::X11_DISPLAY_NOT_LOADED || err == std::gfx::WAYLAND_DISPLAY_NOT_LOADED
		|| err == std::gfx::WAYLAND_COMPOSITOR_NOT_FOUND)
	{
		return "no display server is available for a std::gfx window";
	}
	if (err == std::gfx::SURFACE_CREATION_FAILED) return "Vulkan window surface creation failed";
	if (err == std::gfx::OPERATION_NOT_SUPPORTED) return "the platform does not support this window operation";
	return err.short_name();
}

fn bool render_platform_init(RenderError* error)
{
	render_error_clear(error);
	if (catch err = std::gfx::init("Yun", { .init_vulkan = true }))
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, render_platform_fault_message(err));
		return false;
	}
	return true;
}

fn void render_platform_shutdown()
{
	std::gfx::finalize();
}

fn bool render_platform_create_window(GfxWindow** out_window, String title, int width, int height, RenderError* error)
{
	render_error_clear(error);
	if (out_window == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "window output is required");
		return false;
	}
	*out_window = null;
	if (width <= 0 || height <= 0)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "window dimensions must be positive");
		return false;
	}
	GfxWindow*? created = std::gfx::create_window(title, 0, 0, width, height);
	if (catch err = created)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, render_platform_fault_message(err));
		return false;
	}
	GfxWindow* window = created;
	window.set_exit_key(GfxKey.ESCAPE);
	*out_window = window;
	return true;
}

fn void render_platform_destroy_window(GfxWindow* window)
{
	if (window == null) return;
	window.destroy();
}

fn float render_platform_scale_for(int pixel_w, int pixel_h, int logical_w, int logical_h)
{
	if (pixel_w > 0 && logical_w > 0) return (float)pixel_w / (float)logical_w;
	if (pixel_h > 0 && logical_h > 0) return (float)pixel_h / (float)logical_h;
	return 1.0f;
}

fn RenderSurfaceInfo render_platform_surface_info_from_sizes(int pixel_w, int pixel_h, int logical_w, int logical_h)
{
	int width   = pixel_w > 0 ? pixel_w : (logical_w > 0 ? logical_w : 0);
	int height  = pixel_h > 0 ? pixel_h : (logical_h > 0 ? logical_h : 0);
	int lwidth  = logical_w > 0 ? logical_w : width;
	int lheight = logical_h > 0 ? logical_h : height;
	float scale = render_platform_scale_for(width, height, lwidth, lheight);
	if (scale <= 0.0f) scale = 1.0f;
	return {
		.width = width,
		.height = height,
		.logical_width = lwidth,
		.logical_height = lheight,
		.scale = scale,
	};
}

fn bool render_platform_query_surface(void* window, RenderSurfaceInfo* out, RenderError* error)
{
	render_error_clear(error);
	if (window == null || out == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "window and surface output are required");
		return false;
	}
	GfxWindow* gfx_window = (GfxWindow*)window;
	GfxPoint pixels       = gfx_window.get_size_in_pixels();
	GfxPoint logical      = gfx_window.get_size();
	*out = render_platform_surface_info_from_sizes(pixels.x, pixels.y, logical.x, logical.y);
	return true;
}

fn bool render_platform_event_is_close(GfxEvent* event)
{
	if (event == null) return false;
	if (event.type == GfxEventType.WINDOW_CLOSE) return true;
	if (event.type == GfxEventType.KEY_PRESSED && event.key.value == GfxKey.ESCAPE) return true;
	return false;
}

fn bool render_platform_poll(GfxWindow* window, bool* out_should_close, RenderError* error)
{
	render_error_clear(error);
	if (window == null || out_should_close == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "window and close flag are required");
		return false;
	}
	*out_should_close = false;
	while (try event = std::gfx::poll(window))
	{
		if (render_platform_event_is_close(&event)) *out_should_close = true;
	}
	if (window.should_close()) *out_should_close = true;
	return true;
}

fn bool render_platform_vulkan_surface(
	void* window,
	vulkan::vk::VkInstance instance,
	uptr* out_surface,
	RenderError* error
)
{
	render_error_clear(error);
	if (out_surface != null) *out_surface = 0;
	if (window == null || out_surface == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "window and surface output are required");
		return false;
	}
	GfxWindow* gfx_window             = (GfxWindow*)window;
	std::gfx::VkInstance gfx_instance = (std::gfx::VkInstance)instance;
	std::gfx::VkSurfaceKHR? created   = gfx_window.create_vulkan_surface(gfx_instance);
	if (catch err = created)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, render_platform_fault_message(err));
		return false;
	}
	*out_surface = (uptr)created;
	return true;
}

fn String[] render_platform_vulkan_extensions()
{
	return std::gfx::get_required_vulkan_extensions();
}