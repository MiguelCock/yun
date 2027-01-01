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
	std::gfx::unload_vulkan();
	std::gfx::finalize();
}

struct RenderPlatformEventState
{
	bool should_close;
	bool surface_changed;
	bool scale_changed;
	RenderSurfaceInfo surface;
}

alias RenderPlatformSurfaceChangedFn = fn void(void* userdata, RenderSurfaceInfo info);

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
	if (gfx_window.is_minimized())
	{
		*out = render_platform_surface_info_from_sizes(0, 0, 0, 0);
		return true;
	}
	GfxPoint pixels  = gfx_window.get_size_in_pixels();
	GfxPoint logical = gfx_window.get_size();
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

fn bool render_platform_event_is_surface_change(GfxEvent* event)
{
	if (event == null) return false;
	return event.type == GfxEventType.WINDOW_RESIZED || event.type == GfxEventType.SCALE_UPDATED;
}

fn bool render_platform_event_is_scale_change(GfxEvent* event)
{
	if (event == null) return false;
	return event.type == GfxEventType.SCALE_UPDATED;
}

fn bool render_platform_poll(
	GfxWindow* window,
	RenderPlatformEventState* out_state,
	RenderPlatformSurfaceChangedFn on_surface_changed,
	void* userdata,
	RenderError* error
)
{
	render_error_clear(error);
	if (window == null || out_state == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "window and event state are required");
		return false;
	}
	*out_state = { };
	if (!render_platform_query_surface((void*)window, &out_state.surface, error)) return false;
	while (try event = std::gfx::poll(window))
	{
		if (render_platform_event_is_close(&event)) out_state.should_close = true;
		if (render_platform_event_is_surface_change(&event)) out_state.surface_changed = true;
		if (render_platform_event_is_scale_change(&event)) out_state.scale_changed = true;
	}
	if (window.should_close()) out_state.should_close = true;
	if (out_state.surface_changed)
	{
		if (!render_platform_query_surface((void*)window, &out_state.surface, error)) return false;
		if (on_surface_changed != null) on_surface_changed(userdata, out_state.surface);
	}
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

fn String render_platform_active_vulkan_extension(void* window)
{
	$if env::WIN32:
		(void)window;
		return "VK_KHR_win32_surface";
	$else
		$if env::DARWIN:
			(void)window;
			return "VK_EXT_metal_surface";
		$else
			$if env::LINUX || env::BSD_FAMILY:
				$if $feat(WAYLAND) && !$feat(NO_X11):
					if (window != null)
					{
						GfxWindowSrc* src = ((GfxWindow*)window).get_src();
						if (src.surface != null) return "VK_KHR_wayland_surface";
						if (src.window != 0) return "VK_KHR_xlib_surface";
					}
					return "";
				$else
					$if $feat(WAYLAND):
						(void)window;
						return "VK_KHR_wayland_surface";
					$else
						$if !$feat(NO_X11):
							(void)window;
							return "VK_KHR_xlib_surface";
						$else
							(void)window;
							return "VK_KHR_surface";
						$endif
					$endif
				$endif
			$else
				(void)window;
				return "VK_KHR_surface";
			$endif
		$endif
	$endif
}