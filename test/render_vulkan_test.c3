module yun::render @test;

import std::core::mem;
import std::core::mem::alloc;
import yun::test_support;

fn void test_render_vulkan_offscreen_clear_rect_and_clip()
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
	assert(render_backend_kind() == RenderBackendKind.VULKAN);
	assert(render_requested_backend() == RenderBackendKind.VULKAN);
	assert(render_backend_name() == "vulkan");
	RenderDeviceInfo info = render_device_info();
	assert(info.kind == RenderBackendKind.VULKAN);
	assert((info.capabilities.mask & RENDER_CAPABILITY_OFFSCREEN_CAPTURE) != 0);

	assert(render_configure_target(64, 48, &error));
	assert(render_begin_frame({ 10, 20, 30, 255 }, &error));
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rect(&list, { .x = 0.0f, .y = 0.0f, .width = 8.0f, .height = 8.0f }, { 255, 0, 0, 255 });
	assert(render_draw_list_push_clip(&list, { .x = 16.0f, .y = 8.0f, .width = 16.0f, .height = 16.0f }));
	render_draw_list_rect(&list, { .x = 24.0f, .y = 8.0f, .width = 16.0f, .height = 16.0f }, { 0, 255, 0, 255 });
	assert(render_draw_list_pop_clip(&list));
	render_draw_list_line(&list, { 40.0f, 40.0f }, { 56.0f, 40.0f }, 4.0f, { 0, 0, 255, 255 });
	render_draw_list_rect_lines(
		&list,
		{ .x = 8.0f, .y = 32.0f, .width = 16.0f, .height = 8.0f },
		2.0f,
		{ 255, 255, 0, 255 }
	);
	render_draw_list_end(&list);
	assert(render_submit_draw_list(&list, &error));
	RenderDrawList second;
	render_draw_list_init(&second, mem);
	defer render_draw_list_destroy(&second);
	render_draw_list_begin(&second, 0, 0);
	render_draw_list_end(&second);
	assert(!render_submit_draw_list(&second, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, &error));
	defer alloc::free(mem, pixels.ptr);
	assert(pixels.len == 64 * 48 * 4);

	int clear_index = (44 * 64 + 60) * 4;
	assert(((int)pixels[clear_index] & 0xFF) == 10);
	assert(((int)pixels[clear_index + 1] & 0xFF) == 20);
	assert(((int)pixels[clear_index + 2] & 0xFF) == 30);
	assert(((int)pixels[clear_index + 3] & 0xFF) == 255);

	int red_index = (4 * 64 + 4) * 4;
	assert(((int)pixels[red_index] & 0xFF) == 255);
	assert(((int)pixels[red_index + 1] & 0xFF) == 0);
	assert(((int)pixels[red_index + 2] & 0xFF) == 0);
	assert(((int)pixels[red_index + 3] & 0xFF) == 255);

	int green_index = (12 * 64 + 28) * 4;
	assert(((int)pixels[green_index] & 0xFF) == 0);
	assert(((int)pixels[green_index + 1] & 0xFF) == 255);
	assert(((int)pixels[green_index + 2] & 0xFF) == 0);
	assert(((int)pixels[green_index + 3] & 0xFF) == 255);

	int clipped_index = (12 * 64 + 34) * 4;
	assert(((int)pixels[clipped_index] & 0xFF) == 10);
	assert(((int)pixels[clipped_index + 1] & 0xFF) == 20);
	assert(((int)pixels[clipped_index + 2] & 0xFF) == 30);

	int line_index = (40 * 64 + 48) * 4;
	assert(((int)pixels[line_index] & 0xFF) == 0);
	assert(((int)pixels[line_index + 1] & 0xFF) == 0);
	assert(((int)pixels[line_index + 2] & 0xFF) == 255);

	int edge_index = (33 * 64 + 12) * 4;
	assert(((int)pixels[edge_index] & 0xFF) == 255);
	assert(((int)pixels[edge_index + 1] & 0xFF) == 255);
	assert(((int)pixels[edge_index + 2] & 0xFF) == 0);
}

fn void test_render_vulkan_clear_only_reconfigure_and_limits()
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
	assert(!render_configure_target(0, 16, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_configure_target(9000, 16, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);

	assert(render_configure_target(16, 16, &error));
	char[] before_frame;
	assert(!render_read_pixels(RenderPixelFormat.RGBA8, mem, &before_frame, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(before_frame.len == 0);
	assert(render_begin_frame({ 1, 2, 3, 4 }, &error));
	assert(!render_configure_target(16, 16, &error));
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	char[] early;
	assert(!render_read_pixels(RenderPixelFormat.RGBA8, mem, &early, &error));
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	assert(early.len == 0);
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, &error));
	defer alloc::free(mem, pixels.ptr);
	assert(pixels.len == 16 * 16 * 4);
	assert(((int)pixels[0] & 0xFF) == 1);
	assert(((int)pixels[1] & 0xFF) == 2);
	assert(((int)pixels[2] & 0xFF) == 3);
	assert(((int)pixels[3] & 0xFF) == 4);

	char[] unsupported;
	assert(!render_read_pixels(RenderPixelFormat.RGBA16F, mem, &unsupported, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(unsupported.len == 0);
	RenderTexture texture = render_texture_create(
		{ .width = 8, .height = 8, .format = RenderPixelFormat.RGBA16F },
		&error
	);
	assert(texture == 0 && error.kind == RenderErrorKind.UNSUPPORTED);

	assert(render_configure_target(32, 24, &error));
	assert(render_begin_frame({ 9, 8, 7, 6 }, &error));
	assert(render_end_frame(&error));
	char[] resized;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &resized, &error));
	defer alloc::free(mem, resized.ptr);
	assert(resized.len == 32 * 24 * 4);
	int corner = (23 * 32 + 31) * 4;
	assert(((int)resized[corner] & 0xFF) == 9);
	assert(((int)resized[corner + 1] & 0xFF) == 8);
	assert(((int)resized[corner + 2] & 0xFF) == 7);
	assert(((int)resized[corner + 3] & 0xFF) == 6);
}