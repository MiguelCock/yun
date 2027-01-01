module yun::render @test;

import std::core::mem;
import std::gfx;
import vulkan;
import yun::test_support;

fn void test_render_platform_surface_helpers_and_errors()
{
	RenderSurfaceInfo info = render_platform_surface_info_from_sizes(640, 480, 320, 240);
	assert(info.width == 640);
	assert(info.height == 480);
	assert(info.logical_width == 320);
	assert(info.logical_height == 240);
	assert(info.scale == 2.0f);

	info = render_platform_surface_info_from_sizes(-1, -1, 320, 240);
	assert(info.width == 320);
	assert(info.height == 240);
	assert(info.logical_width == 320);
	assert(info.logical_height == 240);
	assert(info.scale == 1.0f);

	info = render_platform_surface_info_from_sizes(800, 600, 0, 0);
	assert(info.width == 800);
	assert(info.height == 600);
	assert(info.logical_width == 800);
	assert(info.logical_height == 600);
	assert(info.scale == 1.0f);

	assert(render_platform_scale_for(640, 480, 320, 240) == 2.0f);
	assert(render_platform_scale_for(-1, -1, 320, 240) == 1.0f);

	assert(render_platform_fault_message(std::gfx::MISSING_VULKAN_LIB) == "Vulkan loader is not available");
	assert(render_platform_fault_message(
		std::gfx::X11_DISPLAY_NOT_LOADED
	) == "no display server is available for a std::gfx window");
	assert(render_platform_fault_message(std::gfx::SURFACE_CREATION_FAILED) == "Vulkan window surface creation failed");
	assert(render_platform_fault_message(std::gfx::GENERAL_ERROR).len > 0);

	RenderError error;
	RenderSurfaceInfo surface;
	assert(!render_platform_query_surface(null, &surface, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_platform_query_surface((void*)1, null, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);

	RenderPlatformEventState poll_state;
	assert(!render_platform_poll(null, &poll_state, null, null, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_platform_poll((GfxWindow*)1, null, null, null, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);

	uptr surface_handle = 1;
	assert(!render_platform_vulkan_surface(null, (vulkan::vk::VkInstance)0, &surface_handle, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(surface_handle == 0);
	assert(!render_platform_vulkan_surface((void*)1, (vulkan::vk::VkInstance)0, null, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);

	GfxWindow* window = null;
	assert(!render_platform_create_window(null, "Yun", 320, 240, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_platform_create_window(&window, "Yun", 0, 240, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(window == null);

	GfxEvent event;
	event.type = GfxEventType.WINDOW_CLOSE;
	assert(render_platform_event_is_close(&event));
	assert(!render_platform_event_is_surface_change(&event));
	event.type = GfxEventType.KEY_PRESSED;
	event.key.value = GfxKey.ESCAPE;
	assert(render_platform_event_is_close(&event));
	event.key.value = GfxKey.A;
	assert(!render_platform_event_is_close(&event));
	event.type = GfxEventType.KEY_RELEASED;
	event.key.value = GfxKey.ESCAPE;
	assert(!render_platform_event_is_close(&event));
	event.type = GfxEventType.WINDOW_RESIZED;
	assert(!render_platform_event_is_close(&event));
	assert(!render_platform_event_is_close(null));
	assert(render_platform_event_is_surface_change(&event));
	assert(!render_platform_event_is_scale_change(&event));
	event.type = GfxEventType.SCALE_UPDATED;
	assert(render_platform_event_is_surface_change(&event));
	assert(render_platform_event_is_scale_change(&event));
	assert(!render_platform_event_is_close(&event));
	event.type = GfxEventType.MOUSE_MOTION;
	assert(!render_platform_event_is_surface_change(&event));
	assert(!render_platform_event_is_scale_change(&event));
	assert(!render_platform_event_is_surface_change(null));
	assert(!render_platform_event_is_scale_change(null));
}

fn void test_render_vulkan_wsi_selection_helpers()
{
	VkSurfaceFormatKHR[3] formats = {
		{ .format = VkFormat.B8G8R8A8_SRGB, .colorSpace = VkColorSpaceKHR.SRGB_NONLINEAR },
		{ .format = VkFormat.B8G8R8A8_UNORM, .colorSpace = VkColorSpaceKHR.SRGB_NONLINEAR },
		{ .format = VkFormat.R8G8B8A8_UNORM, .colorSpace = VkColorSpaceKHR.SRGB_NONLINEAR },
	};
	uint index = 99;
	assert(render_vulkan_select_surface_format(formats[0:3], &index));
	assert(index == 2);
	assert(!render_vulkan_select_surface_format(formats[0:0], &index));
	assert(!render_vulkan_select_surface_format(formats[0:3], null));
	assert(render_vulkan_format_supports_window_readback(VkFormat.B8G8R8A8_UNORM));
	assert(render_vulkan_format_supports_window_readback(VkFormat.R8G8B8A8_SRGB));
	assert(!render_vulkan_format_supports_window_readback(VkFormat.R16G16B16A16_SFLOAT));
	assert(!render_vulkan_format_supports_window_readback(VkFormat.UNDEFINED));

	VkSurfaceFormatKHR[3] mixed_formats = {
		{ .format = VkFormat.UNDEFINED, .colorSpace = VkColorSpaceKHR.SRGB_NONLINEAR },
		{ .format = VkFormat.R16G16B16A16_SFLOAT, .colorSpace = VkColorSpaceKHR.SRGB_NONLINEAR },
		{ .format = VkFormat.B8G8R8A8_UNORM, .colorSpace = VkColorSpaceKHR.SRGB_NONLINEAR },
	};
	index = 99;
	assert(render_vulkan_select_surface_format(mixed_formats[0:3], &index));
	assert(index == 2);
	VkSurfaceFormatKHR[2] unsupported_formats = {
		{ .format = VkFormat.UNDEFINED, .colorSpace = VkColorSpaceKHR.SRGB_NONLINEAR },
		{ .format = VkFormat.R16G16B16A16_SFLOAT, .colorSpace = VkColorSpaceKHR.SRGB_NONLINEAR },
	};
	assert(!render_vulkan_select_surface_format(unsupported_formats[0:2], &index));

	String[3] platform_required = {
		"VK_KHR_surface",
		"VK_KHR_xlib_surface",
		"VK_KHR_wayland_surface",
	};
	String[2] required_names;
	uint required_count = render_vulkan_build_required_extensions(
		platform_required[0:3],
		"VK_KHR_wayland_surface",
		required_names[0:2]
	);
	assert(required_count == 2);
	assert(required_names[0].compare_to("VK_KHR_surface") == 0);
	assert(required_names[1].compare_to("VK_KHR_wayland_surface") == 0);
	required_count = render_vulkan_build_required_extensions(
		platform_required[0:3],
		"VK_KHR_xlib_surface",
		required_names[0:2]
	);
	assert(required_count == 2);
	assert(required_names[1].compare_to("VK_KHR_xlib_surface") == 0);
	assert(render_vulkan_build_required_extensions(
		platform_required[0:3],
		"VK_KHR_win32_surface",
		required_names[0:2]
	) == 0);
	String[2] xlib_only_required = { "VK_KHR_surface", "VK_KHR_xlib_surface" };
	assert(render_vulkan_build_required_extensions(
		xlib_only_required[0:2],
		"VK_KHR_wayland_surface",
		required_names[0:2]
	) == 0);
	String[1] surface_only = { "VK_KHR_surface" };
	String[1] surface_only_out;
	assert(render_vulkan_build_required_extensions(surface_only[0:1], "VK_KHR_surface", surface_only_out[0:1]) == 1);
	assert(surface_only_out[0].compare_to("VK_KHR_surface") == 0);
	assert(render_vulkan_build_required_extensions(platform_required[0:3], "", required_names[0:2]) == 0);
	assert(render_vulkan_build_required_extensions(
		platform_required[0:3],
		"VK_KHR_wayland_surface",
		required_names[0:0]
	) == 0);

	String[2] active_wayland = { "VK_KHR_surface", "VK_KHR_wayland_surface" };
	String[2] same_wayland   = { "VK_KHR_surface", "VK_KHR_wayland_surface" };
	String[2] wrong_xlib     = { "VK_KHR_surface", "VK_KHR_xlib_surface" };
	assert(render_vulkan_instance_extensions_valid(active_wayland[0:2], same_wayland[0:2]));
	assert(!render_vulkan_instance_extensions_valid(active_wayland[0:2], wrong_xlib[0:2]));
	assert(!render_vulkan_instance_extensions_valid(active_wayland[0:2], surface_only[0:1]));
	assert(render_vulkan_instance_extensions_valid(surface_only[0:1], surface_only[0:1]));
	assert(!render_vulkan_instance_extensions_valid(surface_only[0:0], surface_only[0:1]));
	assert(!render_vulkan_instance_extensions_valid(active_wayland[0:2], active_wayland[0:0]));

	VkExtensionProperties property = { };
	String property_name           = "VK_KHR_surface";
	for (usz i = 0; i < property_name.len; i++)
	{
		property.extensionName[i] = property_name[i];
	}
	property.extensionName[property_name.len] = 0;
	assert(render_vulkan_extension_property_name(&property).compare_to(property_name) == 0);
	assert(render_vulkan_extension_property_name(null).len == 0);

	VkPresentModeKHR[3] modes = {
		VkPresentModeKHR.IMMEDIATE,
		VkPresentModeKHR.MAILBOX,
		VkPresentModeKHR.FIFO,
	};
	VkPresentModeKHR mode = VkPresentModeKHR.IMMEDIATE;
	assert(render_vulkan_select_present_mode(modes[0:3], &mode));
	assert(mode == VkPresentModeKHR.FIFO);
	VkPresentModeKHR[1] mailbox_only = { VkPresentModeKHR.MAILBOX };
	assert(render_vulkan_select_present_mode(mailbox_only[0:1], &mode));
	assert(mode == VkPresentModeKHR.MAILBOX);
	assert(!render_vulkan_select_present_mode(modes[0:0], &mode));
	assert(!render_vulkan_select_present_mode(modes[0:3], null));

	VkCompositeAlphaFlagBitsKHR alpha;
	assert(!render_vulkan_select_composite_alpha(0, &alpha));
	assert(render_vulkan_select_composite_alpha(
		(VkCompositeAlphaFlagsKHR)(VkCompositeAlphaFlagBitsKHR.INHERIT_BIT
			| VkCompositeAlphaFlagBitsKHR.POST_MULTIPLIED_BIT),
		&alpha
	));
	assert(alpha == VkCompositeAlphaFlagBitsKHR.POST_MULTIPLIED_BIT);
	assert(render_vulkan_select_composite_alpha(
		(VkCompositeAlphaFlagsKHR)(VkCompositeAlphaFlagBitsKHR.OPAQUE_BIT
			| VkCompositeAlphaFlagBitsKHR.POST_MULTIPLIED_BIT),
		&alpha
	));
	assert(alpha == VkCompositeAlphaFlagBitsKHR.OPAQUE_BIT);
	assert(!render_vulkan_select_composite_alpha(0, null));

	VkSurfaceTransformFlagBitsKHR transform;
	assert(render_vulkan_select_surface_transform(
		(VkSurfaceTransformFlagsKHR)VkSurfaceTransformFlagBitsKHR.IDENTITY_BIT,
		VkSurfaceTransformFlagBitsKHR.ROTATE_90_BIT,
		&transform
	));
	assert(transform == VkSurfaceTransformFlagBitsKHR.IDENTITY_BIT);
	assert(render_vulkan_select_surface_transform(
		(VkSurfaceTransformFlagsKHR)VkSurfaceTransformFlagBitsKHR.ROTATE_180_BIT,
		VkSurfaceTransformFlagBitsKHR.ROTATE_180_BIT,
		&transform
	));
	assert(transform == VkSurfaceTransformFlagBitsKHR.ROTATE_180_BIT);
	assert(!render_vulkan_select_surface_transform(0, (VkSurfaceTransformFlagBitsKHR)0, &transform));

	uint[3] flags   = { 2, (uint)RENDER_VK_QUEUE_GRAPHICS, (uint)RENDER_VK_QUEUE_GRAPHICS };
	uint[3] counts  = { 1, 0, 1 };
	bool[3] present = { true, true, true };
	uint family     = 99;
	assert(render_vulkan_select_queue_family(flags[0:3], counts[0:3], present[0:3], &family));
	assert(family == 2);
	present[2] = false;
	assert(!render_vulkan_select_queue_family(flags[0:3], counts[0:3], present[0:3], &family));
	assert(!render_vulkan_select_queue_family(flags[0:3], counts[0:3], present[0:3], null));

	VkSurfaceCapabilitiesKHR caps = { };
	caps.currentExtent = { .width = 0xFFFFFFFF, .height = 0xFFFFFFFF };
	caps.minImageExtent = { .width = 64, .height = 32 };
	caps.maxImageExtent = { .width = 640, .height = 480 };
	uint width;
	uint height;
	assert(render_vulkan_choose_extent(&caps, 100, 50, &width, &height));
	assert(width == 100 && height == 50);
	assert(render_vulkan_choose_extent(&caps, 10, 10, &width, &height));
	assert(width == 64 && height == 32);
	assert(render_vulkan_choose_extent(&caps, 10000, 10000, &width, &height));
	assert(width == 640 && height == 480);
	assert(!render_vulkan_choose_extent(&caps, 0, 50, &width, &height));
	caps.currentExtent = { .width = 320, .height = 240 };
	assert(render_vulkan_choose_extent(&caps, 100, 50, &width, &height));
	assert(width == 320 && height == 240);
	caps.currentExtent = { .width = 0xFFFFFFFF, .height = 0xFFFFFFFF };
	caps.minImageExtent = { .width = 800, .height = 32 };
	assert(!render_vulkan_choose_extent(&caps, 100, 50, &width, &height));
	assert(!render_vulkan_choose_extent(null, 100, 50, &width, &height));

	VkSurfaceCapabilitiesKHR image_caps = { };
	image_caps.minImageCount = 2;
	uint count = 0;
	assert(render_vulkan_choose_image_count(&image_caps, 8, &count));
	assert(count == 3);
	image_caps.maxImageCount = 3;
	assert(render_vulkan_choose_image_count(&image_caps, 8, &count));
	assert(count == 3);
	image_caps.maxImageCount = 2;
	assert(render_vulkan_choose_image_count(&image_caps, 8, &count));
	assert(count == 2);
	assert(!render_vulkan_choose_image_count(&image_caps, 1, &count));
	image_caps.minImageCount = 0;
	assert(!render_vulkan_choose_image_count(&image_caps, 8, &count));
	assert(!render_vulkan_choose_image_count(null, 8, &count));

	assert(render_vulkan_classify_acquire_result(vulkan::vk::VkResult.SUCCESS) == VulkanSwapchainStatus.OK);
	assert(render_vulkan_classify_acquire_result(
		RENDER_VK_SUBOPTIMAL_KHR
	) == VulkanSwapchainStatus.RECREATE_AFTER_PRESENT);
	assert(render_vulkan_classify_acquire_result(
		RENDER_VK_ERROR_OUT_OF_DATE_KHR
	) == VulkanSwapchainStatus.RECREATE_NOW);
	assert(render_vulkan_classify_acquire_result(
		vulkan::vk::VkResult.ERROR_DEVICE_LOST
	) == VulkanSwapchainStatus.DEVICE_LOST);
	assert(render_vulkan_classify_acquire_result(
		RENDER_VK_ERROR_SURFACE_LOST_KHR
	) == VulkanSwapchainStatus.SURFACE_LOST);
	assert(render_vulkan_classify_acquire_result(
		vulkan::vk::VkResult.ERROR_OUT_OF_HOST_MEMORY
	) == VulkanSwapchainStatus.FAILED);
	assert(render_vulkan_classify_present_result(vulkan::vk::VkResult.SUCCESS) == VulkanSwapchainStatus.OK);
	assert(render_vulkan_classify_present_result(
		RENDER_VK_SUBOPTIMAL_KHR
	) == VulkanSwapchainStatus.RECREATE_AFTER_PRESENT);
	assert(render_vulkan_classify_present_result(
		RENDER_VK_ERROR_OUT_OF_DATE_KHR
	) == VulkanSwapchainStatus.RECREATE_NOW);
	assert(render_vulkan_classify_present_result(
		vulkan::vk::VkResult.ERROR_DEVICE_LOST
	) == VulkanSwapchainStatus.DEVICE_LOST);
	assert(render_vulkan_classify_present_result(
		RENDER_VK_ERROR_SURFACE_LOST_KHR
	) == VulkanSwapchainStatus.SURFACE_LOST);
	assert(render_vulkan_classify_present_result(vulkan::vk::VkResult.ERROR_UNKNOWN) == VulkanSwapchainStatus.FAILED);

	char[8] bgra = { 10, 20, 30, 255, 56, 79, 96, 128 };
	render_vulkan_convert_window_pixels(VkFormat.B8G8R8A8_UNORM, bgra[0:8]);
	assert(((int)bgra[0] & 0xFF) == 30);
	assert(((int)bgra[1] & 0xFF) == 20);
	assert(((int)bgra[2] & 0xFF) == 10);
	assert(((int)bgra[3] & 0xFF) == 255);
	assert(((int)bgra[4] & 0xFF) == 96);
	assert(((int)bgra[5] & 0xFF) == 79);
	assert(((int)bgra[6] & 0xFF) == 56);
	assert(((int)bgra[7] & 0xFF) == 128);

	char[4] srgb = { 56, 79, 96, 200 };
	render_vulkan_convert_window_pixels(VkFormat.R8G8B8A8_SRGB, srgb[0:4]);
	assert(((int)srgb[0] & 0xFF) == 10);
	assert(((int)srgb[1] & 0xFF) == 20);
	assert(((int)srgb[2] & 0xFF) == 30);
	assert(((int)srgb[3] & 0xFF) == 200);
}

fn void test_render_vulkan_window_sync_recovery_state()
{
	VulkanWindowState window = { };
	RenderSurfaceInfo info = {
		.width = 320,
		.height = 240,
		.logical_width = 320,
		.logical_height = 240,
		.scale = 1.0f,
	};
	assert(render_vulkan_window_needs_recreate(&window, &info));
	window.swapchain_ready = true;
	window.width = 320;
	window.height = 240;
	assert(!render_vulkan_window_needs_recreate(&window, &info));
	info.width = 640;
	info.height = 360;
	assert(render_vulkan_window_needs_recreate(&window, &info));
	info.width = 320;
	info.height = 240;
	window.recreate_pending = true;
	assert(render_vulkan_window_needs_recreate(&window, &info));
	window.recreate_pending = false;
	window.sync_lost = true;
	window.readback_frame_valid = true;
	assert(render_vulkan_window_needs_recreate(&window, &info));
	render_vulkan_window_mark_sync_lost(&window);
	assert(window.sync_lost);
	assert(window.recreate_pending);
	assert(!window.readback_frame_valid);
	assert(render_vulkan_window_needs_recreate(&window, &info));
	window.sync_lost = false;
	window.recreate_pending = false;
	window.swapchain_ready = false;
	assert(render_vulkan_window_needs_recreate(&window, &info));
	assert(render_vulkan_window_needs_recreate(null, &info));
	window.swapchain_ready = true;
	assert(!render_vulkan_window_needs_recreate(&window, null));
	render_vulkan_window_mark_sync_lost(null);
}

fn void test_render_null_windowed_surface_lifecycle()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	int dummy;
	void* window = (void*)&dummy;

	assert(!render_init_kind_windowed(RenderBackendKind.VULKAN, null, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_init_kind_windowed(RenderBackendKind.AUTO, window, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(!render_init_kind_windowed(RenderBackendKind.OPENGL, window, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(error.message.len > 0);
	assert(!render_initialized());

	assert(render_init_kind_windowed(RenderBackendKind.NULL_TEST, window, &error));
	assert(render_initialized());
	assert(render_backend_kind() == RenderBackendKind.NULL_TEST);
	RenderDeviceInfo device = render_device_info();
	assert((device.capabilities.mask & RENDER_CAPABILITY_PRESENTATION) != 0);
	RenderPresentationInfo initial = render_presentation_info();
	assert(initial.windowed);
	assert(initial.frames_presented == 0);
	assert(initial.width == 0 && initial.height == 0);

	RenderSurfaceInfo surface = {
		.width = 320,
		.height = 240,
		.logical_width = 160,
		.logical_height = 120,
		.scale = 2.0f,
	};
	assert(!render_configure_surface(
		{ .width = 0, .height = 240, .logical_width = 160, .logical_height = 120, .scale = 1.0f },
		&error
	));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_configure_surface(
		{ .width = 320, .height = 240, .logical_width = 0, .logical_height = 120, .scale = 1.0f },
		&error
	));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_configure_surface(
		{ .width = 320, .height = 240, .logical_width = 160, .logical_height = 120, .scale = 0.0f },
		&error
	));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_configure_target(16, 16, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);

	assert(render_configure_surface(surface, &error));
	RenderPresentationInfo configured = render_presentation_info();
	assert(configured.windowed);
	assert(configured.width == 320 && configured.height == 240);
	assert(configured.logical_width == 160 && configured.logical_height == 120);
	assert(configured.scale == 2.0f);

	assert(render_begin_frame({ 10, 20, 30, 255 }, &error));
	assert(!render_configure_surface(surface, &error));
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rect(&list, { .x = 0.0f, .y = 0.0f, .width = 16.0f, .height = 16.0f }, { 255, 0, 0, 255 });
	render_draw_list_end(&list);
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	assert(render_presentation_info().frames_presented == 1);

	char[] pixels;
	assert(!render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(pixels.len == 0);

	RenderSurfaceInfo resized = {
		.width = 640,
		.height = 360,
		.logical_width = 320,
		.logical_height = 180,
		.scale = 2.0f,
	};
	assert(render_configure_surface(resized, &error));
	RenderPresentationInfo after = render_presentation_info();
	assert(after.width == 640 && after.height == 360);
	assert(after.logical_width == 320 && after.logical_height == 180);

	render_shutdown();
	assert(!render_initialized());
	assert(!render_configure_surface(resized, &error));
	assert(error.kind == RenderErrorKind.NOT_INITIALIZED);
	assert(!render_presentation_info().windowed);
}

fn void test_render_vulkan_offscreen_rejects_window_surface_api()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!render_init_kind(RenderBackendKind.VULKAN, &error))
	{
		if (error.kind == RenderErrorKind.UNSUPPORTED)
		{
			test_support::skip(error.message);
			return;
		}
		assert(false);
	}
	RenderPresentationInfo info = render_presentation_info();
	assert(!info.windowed);
	assert(info.frames_presented == 0);
	assert(!render_configure_surface(
		{ .width = 320, .height = 240, .logical_width = 320, .logical_height = 240, .scale = 1.0f },
		&error
	));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(error.message.len > 0);
}