module yun::render @test;

import std::gfx;
import vulkan;

fn void test_render_window_extension_properties_over_64()
{
	VkExtensionProperties[70] properties = { };
	String surface_name                  = "VK_KHR_surface";
	for (usz i = 0; i < surface_name.len; i++)
	{
		properties[0].extensionName[i] = surface_name[i];
	}
	properties[0].extensionName[surface_name.len] = 0;
	String target = "VK_KHR_wayland_surface";
	for (usz i = 0; i < target.len; i++)
	{
		properties[69].extensionName[i] = target[i];
	}
	properties[69].extensionName[target.len] = 0;

	String[2] required = { "VK_KHR_surface", "VK_KHR_wayland_surface" };
	String[2] filtered;
	uint found = render_vulkan_filter_extensions_from_properties(required[0:2], properties[0:70], filtered[0:2]);
	assert(found == 2);
	assert(filtered[0].compare_to(surface_name) == 0);
	assert(filtered[1].compare_to(target) == 0);
	assert(render_vulkan_instance_extensions_valid(required[0:2], filtered[0:2]));

	String[2] missing = { "VK_KHR_surface", "VK_KHR_xlib_surface" };
	String[2] missing_filtered;
	found = render_vulkan_filter_extensions_from_properties(missing[0:2], properties[0:70], missing_filtered[0:2]);
	assert(found == 1);
	assert(missing_filtered[0].compare_to(surface_name) == 0);
	assert(!render_vulkan_instance_extensions_valid(missing[0:2], missing_filtered[0:found]));
	assert(render_vulkan_filter_extensions_from_properties(required[0:2], properties[0:0], filtered[0:2]) == 0);
}

fn void test_render_window_active_backend_extension_selection()
{
	String[3] platform_required = {
		"VK_KHR_surface",
		"VK_KHR_xlib_surface",
		"VK_KHR_wayland_surface",
	};
	String[2] wayland_required;
	uint count = render_vulkan_build_required_extensions(
		platform_required[0:3],
		"VK_KHR_wayland_surface",
		wayland_required[0:2]
	);
	assert(count == 2);
	assert(wayland_required[0].compare_to("VK_KHR_surface") == 0);
	assert(wayland_required[1].compare_to("VK_KHR_wayland_surface") == 0);

	VkExtensionProperties[2] properties = { };
	String surface_name                 = "VK_KHR_surface";
	String xlib_name                    = "VK_KHR_xlib_surface";
	for (usz i = 0; i < surface_name.len; i++)
	{
		properties[0].extensionName[i] = surface_name[i];
	}
	properties[0].extensionName[surface_name.len] = 0;
	for (usz i = 0; i < xlib_name.len; i++)
	{
		properties[1].extensionName[i] = xlib_name[i];
	}
	properties[1].extensionName[xlib_name.len] = 0;

	String[2] filtered;
	uint found = render_vulkan_filter_extensions_from_properties(wayland_required[0:2], properties[0:2], filtered[0:2]);
	assert(found == 1);
	assert(filtered[0].compare_to("VK_KHR_surface") == 0);
	assert(!render_vulkan_instance_extensions_valid(wayland_required[0:2], filtered[0:found]));

	String[2] xlib_required;
	count = render_vulkan_build_required_extensions(platform_required[0:3], "VK_KHR_xlib_surface", xlib_required[0:2]);
	assert(count == 2);
	found = render_vulkan_filter_extensions_from_properties(xlib_required[0:2], properties[0:2], filtered[0:2]);
	assert(found == 2);
	assert(render_vulkan_instance_extensions_valid(xlib_required[0:2], filtered[0:found]));

	String[2] xlib_only_required = { "VK_KHR_surface", "VK_KHR_xlib_surface" };
	assert(render_vulkan_build_required_extensions(
		xlib_only_required[0:2],
		"VK_KHR_wayland_surface",
		xlib_required[0:2]
	) == 0);

	$if env::WIN32:
		assert(render_platform_active_vulkan_extension(null).compare_to("VK_KHR_win32_surface") == 0);
	$else
		$if env::DARWIN:
			assert(render_platform_active_vulkan_extension(null).compare_to("VK_EXT_metal_surface") == 0);
		$else
			$if (env::LINUX || env::BSD_FAMILY) && !$feat(WAYLAND) && !$feat(NO_X11):
				assert(render_platform_active_vulkan_extension(null).compare_to("VK_KHR_xlib_surface") == 0);
			$endif
			$if (env::LINUX || env::BSD_FAMILY) && $feat(WAYLAND) && $feat(NO_X11):
				assert(render_platform_active_vulkan_extension(null).compare_to("VK_KHR_wayland_surface") == 0);
			$endif
		$endif
	$endif
}

fn void test_render_window_recreate_failure_and_deferred_state()
{
	VulkanWindowState window = { };
	RenderSurfaceInfo info = {
		.width = 320,
		.height = 240,
		.logical_width = 320,
		.logical_height = 240,
		.scale = 1.0f,
	};
	window.windowed = true;
	window.recreate_pending = true;
	window.swapchain_ready = false;
	window.readback_frame_valid = true;
	render_vulkan_window_mark_recreate_needed(&window);
	assert(window.recreate_pending);
	assert(!window.swapchain_ready);
	assert(!window.readback_frame_valid);
	assert(render_vulkan_window_needs_recreate(&window, &info));
	assert(render_vulkan_window_ready_for_frame(&window));

	window.recreate_pending = false;
	assert(!render_vulkan_window_ready_for_frame(&window));
	window.sync_lost = true;
	assert(render_vulkan_window_ready_for_frame(&window));

	window.sync_lost = false;
	window.swapchain_ready = true;
	window.recreate_pending = false;
	window.readback_frame_valid = true;
	render_vulkan_window_defer_frame(&window);
	assert(window.recreate_pending);
	assert(window.readback_frame_valid);

	RenderError error;
	assert(!render_vulkan_window_frame_deferred(&error));
	assert(error.kind == RenderErrorKind.DEFERRED);
	assert(error.message.len > 0);
	assert(!render_vulkan_window_ready_for_frame(null));
	render_vulkan_window_mark_recreate_needed(null);
	render_vulkan_window_defer_frame(null);
}