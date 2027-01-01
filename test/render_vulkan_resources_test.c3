module yun::render @test;

import std::core::mem;
import std::core::mem::alloc;
import yun::test_support;

macro bool vulkan_resources_init(e)
{
	if (!render_init_kind(RenderBackendKind.VULKAN, e))
	{
		if (e.kind == RenderErrorKind.UNSUPPORTED)
		{
			test_support::skip(e.message);
			return false;
		}
		assert(false);
	}
	return true;
}

macro bool pixel_matches(char[] pixels, int width, int x, int y, RenderColor expected, int tolerance)
{
	sz index = ((sz)y * (sz)width + (sz)x) * 4;
	if (index + 3 >= pixels.len) return false;
	for (int channel = 0; channel < 4; channel++)
	{
		int actual = (int)pixels[index + (sz)channel] & 0xFF;
		int wanted = (int)expected[channel] & 0xFF;
		int diff   = actual - wanted;
		if (diff < 0) diff = -diff;
		if (diff > tolerance) return false;
	}
	return true;
}

macro void assert_pixel(char[] pixels, int width, int x, int y, RenderColor expected, int tolerance)
{
	if (!pixel_matches(pixels, width, x, y, expected, tolerance))
	{
		sz index = ((sz)y * (sz)width + (sz)x) * 4;
		unreachable(
			"pixel (%d,%d) mismatch: got %d,%d,%d,%d",
			x,
			y,
			(int)pixels[index] & 0xFF,
			(int)pixels[index + 1] & 0xFF,
			(int)pixels[index + 2] & 0xFF,
			(int)pixels[index + 3] & 0xFF
		);
	}
}

fn void test_render_vulkan_resource_lifecycle_and_handles()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!vulkan_resources_init(&error)) return;
	RenderDeviceInfo info = render_device_info();
	assert((info.capabilities.mask & RENDER_CAPABILITY_TEXTURES) != 0);
	assert((info.capabilities.mask & RENDER_CAPABILITY_RENDER_TARGETS) != 0);
	assert((info.capabilities.mask & RENDER_CAPABILITY_BUFFERS) != 0);
	assert((info.capabilities.mask & RENDER_CAPABILITY_SAMPLERS) != 0);
	assert(info.capabilities.max_texture_size > 0);
	assert(info.capabilities.max_render_targets > 0);
	assert(info.capabilities.max_buffer_size > 0);
	assert(info.name.len > 0);

	char[16] tex_pixels = {
		(char)1,
		(char)2,
		(char)3,
		(char)255,
		(char)4,
		(char)5,
		(char)6,
		(char)255,
		(char)7,
		(char)8,
		(char)9,
		(char)255,
		(char)10,
		(char)11,
		(char)12,
		(char)255,
	};
	RenderTexture texture = render_texture_create(
		{
			.width = 2,
			.height = 2,
			.format = RenderPixelFormat.RGBA8,
			.filter_linear = false,
			.clamp_to_edge = true,
			.mip_levels = 1,
		},
		&error
	);
	assert(texture != 0 && error.kind == RenderErrorKind.NONE);
	RenderTextureUpload upload = {
		.width = 2,
		.height = 2,
		.pixels = &tex_pixels[0],
		.row_stride = 8,
	};
	assert(render_texture_upload(texture, upload, &error));
	char[] readback;
	assert(render_texture_readback(texture, RenderPixelFormat.RGBA8, mem, &readback, &error));
	defer alloc::free(mem, readback.ptr);
	assert(readback.len == 16);
	assert((int)readback[0] == 1 && (int)readback[1] == 2 && (int)readback[2] == 3 && (int)readback[3] == 255);
	assert((int)readback[12] == 10 && (int)readback[13] == 11 && (int)readback[14] == 12);

	char[4] bgra_pixels = { (char)30, (char)20, (char)10, (char)255 };
	RenderTexture bgra  = render_texture_create({ .width = 1, .height = 1, .format = RenderPixelFormat.BGRA8 }, &error);
	assert(bgra != 0);
	assert(render_texture_upload(
		bgra,
		{ .width = 1, .height = 1, .pixels = &bgra_pixels[0], .row_stride = 4 },
		&error
	));
	char[] bgra_readback;
	assert(render_texture_readback(bgra, RenderPixelFormat.RGBA8, mem, &bgra_readback, &error));
	assert((int)bgra_readback[0] == 10 && (int)bgra_readback[1] == 20 && (int)bgra_readback[2] == 30);
	alloc::free(mem, bgra_readback.ptr);
	char[1] r8_pixel = { (char)77 };
	RenderTexture r8 = render_texture_create({ .width = 1, .height = 1, .format = RenderPixelFormat.R8 }, &error);
	assert(r8 != 0);
	assert(render_texture_upload(r8, { .width = 1, .height = 1, .pixels = &r8_pixel[0], .row_stride = 1 }, &error));
	char[] r8_readback;
	assert(render_texture_readback(r8, RenderPixelFormat.RGBA8, mem, &r8_readback, &error));
	assert((int)r8_readback[0] == 77 && (int)r8_readback[3] == 255);
	alloc::free(mem, r8_readback.ptr);
	RenderTexture unsupported = render_texture_create(
		{ .width = 2, .height = 2, .format = RenderPixelFormat.RGBA16F },
		&error
	);
	assert(unsupported == 0 && error.kind == RenderErrorKind.UNSUPPORTED);
	unsupported = render_texture_create(
		{ .width = info.capabilities.max_texture_size + 1, .height = 2, .format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(unsupported == 0 && error.kind == RenderErrorKind.LIMIT);

	RenderSampler sampler = render_sampler_create({ .filter_linear = true, .clamp_to_edge = true }, &error);
	assert(sampler != 0);

	char[16] buffer_input;
	for (int i = 0; i < 16; i++) buffer_input[i] = (char)(i + 5);
	RenderBuffer hosted = render_buffer_create(
		{ .size = 16, .kind = RenderBufferKind.VERTEX, .memory = RenderMemoryKind.HOST_VISIBLE },
		&error
	);
	assert(hosted != 0);
	assert(render_buffer_write(hosted, 4, &buffer_input[0], 8, &error));
	char[] buffer_readback;
	assert(render_buffer_read(hosted, mem, &buffer_readback, &error));
	assert(buffer_readback.len == 16 && (int)buffer_readback[4] == 5 && (int)buffer_readback[11] == 12);
	alloc::free(mem, buffer_readback.ptr);
	RenderBuffer device = render_buffer_create(
		{ .size = 16, .kind = RenderBufferKind.UNIFORM, .memory = RenderMemoryKind.DEVICE },
		&error
	);
	assert(device != 0);
	assert(render_buffer_write(device, 2, &buffer_input[0], 6, &error));
	char[] device_readback;
	assert(render_buffer_read(device, mem, &device_readback, &error));
	assert(device_readback.len == 16 && (int)device_readback[2] == 5 && (int)device_readback[7] == 10);
	alloc::free(mem, device_readback.ptr);
	RenderBuffer too_big = render_buffer_create(
		{
			.size = info.capabilities.max_buffer_size + 1,
			.kind = RenderBufferKind.STORAGE,
			.memory = RenderMemoryKind.DEVICE
		},
		&error
	);
	assert(too_big == 0 && error.kind == RenderErrorKind.LIMIT);

	assert(!render_texture_upload(hosted, upload, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	char[] stale_data;
	assert(!render_buffer_read(texture, mem, &stale_data, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	render_texture_destroy(hosted);
	render_buffer_destroy(texture);
	render_texture_destroy(texture);
	assert(!render_texture_upload(texture, upload, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	render_buffer_destroy(hosted);
	render_buffer_destroy(device);
	render_sampler_destroy(sampler);
	render_texture_destroy(bgra);
	render_texture_destroy(r8);
}

fn void test_render_vulkan_target_textured_colored_quad_and_resize()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!vulkan_resources_init(&error)) return;

	char[16] texture_pixels = {
		(char)255,
		(char)0,
		(char)0,
		(char)255,
		(char)0,
		(char)255,
		(char)0,
		(char)255,
		(char)0,
		(char)0,
		(char)255,
		(char)255,
		(char)255,
		(char)255,
		(char)255,
		(char)255,
	};
	RenderTexture texture = render_texture_create(
		{
			.width = 2,
			.height = 2,
			.format = RenderPixelFormat.RGBA8,
			.filter_linear = false,
			.clamp_to_edge = true,
			.mip_levels = 1,
		},
		&error
	);
	assert(texture != 0);
	assert(render_texture_upload(
		texture,
		{ .width = 2, .height = 2, .pixels = &texture_pixels[0], .row_stride = 8 },
		&error
	));
	RenderTargetDesc desc = {
		.width = 64,
		.height = 24,
		.color_format = RenderPixelFormat.RGBA8,
		.depth_format = RenderPixelFormat.NONE,
		.samples = 1,
	};
	RenderTarget target = render_target_create(desc, &error);
	assert(target != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rect(&list, { .x = 0.0f, .y = 0.0f, .width = 16.0f, .height = 16.0f }, { 255, 128, 0, 255 });
	render_draw_list_texture(
		&list,
		texture,
		{ .x = 16.0f, .y = 0.0f, .width = 32.0f, .height = 16.0f },
		{ 255, 255, 255, 255 }
	);
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 10, 20, 30, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &pixels, &error));
	defer alloc::free(mem, pixels.ptr);
	assert(pixels.len == 64 * 24 * 4);
	assert_pixel(pixels, 64, 8, 8, { 255, 128, 0, 255 }, 2);
	assert_pixel(pixels, 64, 20, 4, { 255, 0, 0, 255 }, 2);
	assert_pixel(pixels, 64, 44, 4, { 0, 255, 0, 255 }, 2);
	assert_pixel(pixels, 64, 20, 12, { 0, 0, 255, 255 }, 2);
	assert_pixel(pixels, 64, 44, 12, { 255, 255, 255, 255 }, 2);
	assert_pixel(pixels, 64, 60, 20, { 10, 20, 30, 255 }, 2);

	assert(render_target_resize(target, 16, 12, &error));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_texture(
		&list,
		texture,
		{ .x = 0.0f, .y = 0.0f, .width = 16.0f, .height = 12.0f },
		{ 255, 255, 255, 255 }
	);
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 1, 2, 3, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] resized;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &resized, &error));
	defer alloc::free(mem, resized.ptr);
	assert(resized.len == 16 * 12 * 4);
	assert_pixel(resized, 16, 4, 3, { 255, 0, 0, 255 }, 2);
	assert_pixel(resized, 16, 12, 9, { 255, 255, 255, 255 }, 2);

	RenderTargetDesc invalid = desc;
	invalid.color_format = RenderPixelFormat.RGBA16F;
	assert(!render_target_reconfigure(target, invalid, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	invalid = desc;
	invalid.samples = 4;
	assert(!render_target_reconfigure(target, invalid, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	RenderTargetDesc depth_desc = desc;
	depth_desc.width = 8;
	depth_desc.height = 8;
	depth_desc.depth_format = RenderPixelFormat.DEPTH24_STENCIL8;
	assert(render_target_reconfigure(target, depth_desc, &error));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 5, 6, 7, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] depth_pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &depth_pixels, &error));
	assert(depth_pixels.len == 8 * 8 * 4);
	assert_pixel(depth_pixels, 8, 2, 2, { 5, 6, 7, 255 }, 2);
	alloc::free(mem, depth_pixels.ptr);

	char[16] one_pixel;
	assert(render_begin_frame_target(target, { 0, 0, 0, 255 }, &error));
	assert(!render_texture_upload(
		texture,
		{ .width = 1, .height = 1, .pixels = &one_pixel[0], .row_stride = 4 },
		&error
	));
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	char[] active_readback;
	assert(!render_target_readback(target, RenderPixelFormat.RGBA8, mem, &active_readback, &error));
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	assert(!render_target_resize(target, 4, 4, &error));
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	assert(render_end_frame(&error));

	RenderTarget bgra_target = render_target_create(
		{
			.width = 4,
			.height = 4,
			.color_format = RenderPixelFormat.BGRA8,
			.depth_format = RenderPixelFormat.NONE,
			.samples = 1,
		},
		&error
	);
	assert(bgra_target != 0);
	RenderDrawList empty;
	render_draw_list_init(&empty, mem);
	defer render_draw_list_destroy(&empty);
	assert(render_begin_frame_target(bgra_target, { 10, 20, 30, 255 }, &error));
	assert(render_submit_draw_list(&empty, &error));
	assert(render_end_frame(&error));
	char[] bgra_pixels;
	assert(render_target_readback(bgra_target, RenderPixelFormat.RGBA8, mem, &bgra_pixels, &error));
	assert_pixel(bgra_pixels, 4, 2, 2, { 10, 20, 30, 255 }, 2);
	alloc::free(mem, bgra_pixels.ptr);
	render_target_destroy(bgra_target);
	render_target_destroy(target);
	render_texture_destroy(texture);
}