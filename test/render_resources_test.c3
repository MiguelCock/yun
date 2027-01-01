module yun::render @test;

import std::core::mem;
import std::core::mem::alloc;
import yun::test_support;


fn void test_render_null_resource_capabilities_and_device_info()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	RenderDeviceInfo info = render_device_info();
	assert(info.kind == RenderBackendKind.NULL_TEST);
	assert(info.software);
	assert(info.name.len > 0);
	assert(info.api_version.len > 0);
	assert((info.capabilities.mask & RENDER_CAPABILITY_TEXTURES) != 0);
	assert((info.capabilities.mask & RENDER_CAPABILITY_RENDER_TARGETS) != 0);
	assert((info.capabilities.mask & RENDER_CAPABILITY_BUFFERS) != 0);
	assert((info.capabilities.mask & RENDER_CAPABILITY_SAMPLERS) != 0);
	assert((info.capabilities.mask & RENDER_CAPABILITY_OFFSCREEN_CAPTURE) == 0);
	assert(info.capabilities.max_texture_size == RENDER_NULL_MAX_TEXTURE_SIZE);
	assert(info.capabilities.max_render_targets == RENDER_NULL_MAX_TARGETS);
	assert(info.capabilities.max_buffer_size == RENDER_NULL_MAX_BUFFER_SIZE);
}

fn void test_render_null_texture_create_upload_readback_and_limits()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	char[16] pixels = {
		(char)11,
		(char)12,
		(char)0,
		(char)255,
		(char)21,
		(char)22,
		(char)0,
		(char)255,
		(char)31,
		(char)32,
		(char)0,
		(char)255,
		(char)41,
		(char)42,
		(char)0,
		(char)255,
	};
	RenderTextureDesc desc = {
		.width = 4,
		.height = 4,
		.format = RenderPixelFormat.RGBA8,
		.filter_linear = true,
		.clamp_to_edge = true,
		.mip_levels = 1,
	};
	RenderTexture texture = render_texture_create(desc, &error);
	assert(texture != 0 && error.kind == RenderErrorKind.NONE);
	assert(g_null.resources.textures[0].mip_levels == 1);
	assert(g_null.resources.textures[0].usage == RENDER_TEXTURE_USAGE_DEFAULT);
	RenderTextureUpload upload = {
		.x = 1,
		.y = 1,
		.width = 2,
		.height = 2,
		.pixels = &pixels[0],
		.row_stride = 8,
	};
	assert(render_texture_upload(texture, upload, &error));
	char[] readback;
	assert(render_texture_readback(texture, RenderPixelFormat.RGBA8, mem, &readback, &error));
	defer alloc::free(mem, readback.ptr);
	assert(readback.len == 4 * 4 * 4);
	assert((int)readback[0] == 0);
	assert(((int)readback[((1 * 4 + 1) * 4)] & 0xFF) == 11);
	assert(((int)readback[((1 * 4 + 2) * 4)] & 0xFF) == 21);
	assert(((int)readback[((2 * 4 + 1) * 4) + 1] & 0xFF) == 32);
	assert(((int)readback[((2 * 4 + 2) * 4) + 1] & 0xFF) == 42);
	assert(((int)readback[((2 * 4 + 3) * 4) + 1] & 0xFF) == 0);
	assert(g_null.resources.uploads == 1 && g_null.resources.texture_readbacks == 1);

	RenderTextureUpload bad_stride = upload;
	bad_stride.row_stride = 4;
	assert(!render_texture_upload(texture, bad_stride, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	bad_stride = upload;
	bad_stride.pixels = null;
	assert(!render_texture_upload(texture, bad_stride, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	RenderTextureUpload out_of_bounds = upload;
	out_of_bounds.x = 3;
	assert(!render_texture_upload(texture, out_of_bounds, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	char[] wrong_format;
	assert(!render_texture_readback(texture, RenderPixelFormat.RGBA16F, mem, &wrong_format, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED && wrong_format.len == 0);

	RenderTexture bgra = render_texture_create({ .width = 1, .height = 1, .format = RenderPixelFormat.BGRA8 }, &error);
	assert(bgra != 0);
	char[4] bgra_pixels = { (char)10, (char)20, (char)30, (char)255 };
	RenderTextureUpload bgra_upload = {
		.width = 1,
		.height = 1,
		.pixels = &bgra_pixels[0],
		.row_stride = 4,
	};
	assert(render_texture_upload(bgra, bgra_upload, &error));
	char[] bgra_readback;
	assert(render_texture_readback(bgra, RenderPixelFormat.RGBA8, mem, &bgra_readback, &error));
	assert((int)bgra_readback[0] == 30 && (int)bgra_readback[1] == 20 && (int)bgra_readback[2] == 10);
	alloc::free(mem, bgra_readback.ptr);
	RenderTexture r8 = render_texture_create({ .width = 1, .height = 1, .format = RenderPixelFormat.R8 }, &error);
	assert(r8 != 0);
	char[1] gray = { (char)77 };
	assert(render_texture_upload(r8, { .width = 1, .height = 1, .pixels = &gray[0], .row_stride = 1 }, &error));
	char[] gray_readback;
	assert(render_texture_readback(r8, RenderPixelFormat.RGBA8, mem, &gray_readback, &error));
	assert((int)gray_readback[0] == 77 && (int)gray_readback[1] == 77 && (int)gray_readback[2] == 77
		&& (int)gray_readback[3] == 255);
	alloc::free(mem, gray_readback.ptr);
	render_texture_destroy(texture);
	render_texture_destroy(bgra);
	render_texture_destroy(r8);

	RenderTexture sampled_only = render_texture_create(
		{
			.width = 2,
			.height = 2,
			.format = RenderPixelFormat.RGBA8,
			.usage = RENDER_TEXTURE_USAGE_SAMPLED,
		},
		&error
	);
	assert(sampled_only != 0);
	char[16] patch;
	RenderTextureUpload sampled_upload = {
		.width = 2,
		.height = 2,
		.pixels = &patch[0],
		.row_stride = 8,
	};
	assert(!render_texture_upload(sampled_only, sampled_upload, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	render_texture_destroy(sampled_only);
	RenderTexture invalid = render_texture_create(
		{ .width = RENDER_NULL_MAX_TEXTURE_SIZE + 1, .height = 4, .format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(invalid == 0 && error.kind == RenderErrorKind.LIMIT);
	invalid = render_texture_create({ .width = 4, .height = 4, .format = RenderPixelFormat.DEPTH24_STENCIL8 }, &error);
	assert(invalid == 0 && error.kind == RenderErrorKind.INVALID_ARGUMENT);
	invalid = render_texture_create({ .width = 4, .height = 4, .format = RenderPixelFormat.RGBA16F }, &error);
	assert(invalid == 0 && error.kind == RenderErrorKind.UNSUPPORTED);
	invalid = render_texture_create(
		{ .width = 4, .height = 4, .format = RenderPixelFormat.RGBA8, .mip_levels = 4 },
		&error
	);
	assert(invalid == 0 && error.kind == RenderErrorKind.INVALID_ARGUMENT);
}

fn void test_render_null_sampler_and_buffer_lifecycle()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	RenderSampler sampler = render_sampler_create({ .filter_linear = true, .clamp_to_edge = false }, &error);
	assert(sampler != 0);
	render_sampler_destroy(sampler);
	render_sampler_destroy(sampler);
	render_sampler_destroy(999);

	char[24] data;
	for (int i = 0; i < 24; i++) data[i] = (char)(i + 3);
	RenderBuffer buffer = render_buffer_create(
		{ .size = 16, .kind = RenderBufferKind.VERTEX, .memory = RenderMemoryKind.HOST_VISIBLE },
		&error
	);
	assert(buffer != 0 && error.kind == RenderErrorKind.NONE);
	assert(render_buffer_write(buffer, 4, &data[0], 8, &error));
	assert(render_buffer_write(buffer, 16, &data[0], 0, &error));
	assert(!render_buffer_write(buffer, 12, &data[0], 8, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	char[] readback;
	assert(render_buffer_read(buffer, mem, &readback, &error));
	assert(readback.len == 16 && readback[0] == 0 && readback[4] == 3 && readback[11] == 10);
	alloc::free(mem, readback.ptr);
	RenderBuffer invalid = render_buffer_create(
		{ .size = 0, .kind = RenderBufferKind.VERTEX, .memory = RenderMemoryKind.DEVICE },
		&error
	);
	assert(invalid == 0 && error.kind == RenderErrorKind.INVALID_ARGUMENT);
	invalid = render_buffer_create(
		{
			.size = RENDER_NULL_MAX_BUFFER_SIZE + 1,
			.kind = RenderBufferKind.VERTEX,
			.memory = RenderMemoryKind.DEVICE
		},
		&error
	);
	assert(invalid == 0 && error.kind == RenderErrorKind.LIMIT);
	render_buffer_destroy(buffer);
	render_buffer_destroy(buffer);
	char[] stale;
	assert(!render_buffer_read(buffer, mem, &stale, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
}

fn void test_render_null_target_frame_readback_resize_and_reconfigure()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	RenderTargetDesc desc = {
		.width = 8,
		.height = 6,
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
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 11, 22, 33, 44 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &pixels, &error));
	assert(pixels.len == 8 * 6 * 4);
	assert(((int)pixels[0] & 0xFF) == 11 && ((int)pixels[1] & 0xFF) == 22 && ((int)pixels[2] & 0xFF) == 33
		&& ((int)pixels[3] & 0xFF) == 44);
	alloc::free(mem, pixels.ptr);
	assert(render_target_resize(target, 4, 3, &error));
	assert(render_begin_frame_target(target, { 1, 2, 3, 255 }, &error));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_end(&list);
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] resized;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &resized, &error));
	assert(resized.len == 4 * 3 * 4 && ((int)resized[0] & 0xFF) == 1 && ((int)resized[4] & 0xFF) == 1);
	alloc::free(mem, resized.ptr);
	RenderTargetDesc invalid_desc = desc;
	invalid_desc.color_format = RenderPixelFormat.DEPTH24_STENCIL8;
	assert(!render_target_reconfigure(target, invalid_desc, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	invalid_desc = desc;
	invalid_desc.samples = 4;
	assert(!render_target_reconfigure(target, invalid_desc, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	RenderTargetDesc depth_desc = desc;
	depth_desc.depth_format = RenderPixelFormat.DEPTH24_STENCIL8;
	assert(render_target_reconfigure(target, depth_desc, &error));
	assert(render_begin_frame_target(target, { 9, 8, 7, 255 }, &error));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_end(&list);
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] depth_pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &depth_pixels, &error));
	assert(((int)depth_pixels[0] & 0xFF) == 9 && ((int)depth_pixels[1] & 0xFF) == 8);
	alloc::free(mem, depth_pixels.ptr);
	assert(render_begin_frame_target(target, { 0, 0, 0, 255 }, &error));
	assert(!render_begin_frame_target(target, { 0, 0, 0, 255 }, &error));
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	assert(render_end_frame(&error));
	assert(!render_target_resize(target, 0, 4, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	render_target_destroy(target);
	render_target_destroy(target);
	char[] stale;
	assert(!render_target_readback(target, RenderPixelFormat.RGBA8, mem, &stale, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
}

fn void test_render_resource_handles_are_typed_stale_and_backend_bound()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	RenderTexture texture = render_texture_create(
		{ .width = 4, .height = 4, .format = RenderPixelFormat.RGBA8 },
		&error
	);
	RenderBuffer buffer = render_buffer_create(
		{ .size = 8, .kind = RenderBufferKind.UNIFORM, .memory = RenderMemoryKind.DEVICE },
		&error
	);
	RenderSampler sampler = render_sampler_create({ .filter_linear = false, .clamp_to_edge = false }, &error);
	RenderTarget target = render_target_create(
		{ .width = 4, .height = 4, .color_format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(texture != 0 && buffer != 0 && sampler != 0 && target != 0);
	char[64] pixels;
	RenderTextureUpload upload = { .width = 1, .height = 1, .pixels = &pixels[0], .row_stride = 4 };
	assert(!render_texture_upload(buffer, upload, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	char[] data;
	assert(!render_buffer_read(texture, mem, &data, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(!render_target_reconfigure(
		texture,
		{ .width = 4, .height = 4, .color_format = RenderPixelFormat.RGBA8 },
		&error
	));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	render_texture_destroy(buffer);
	render_buffer_destroy(texture);
	render_sampler_destroy(target);
	render_target_destroy(sampler);
	assert(render_texture_upload(texture, upload, &error));
	render_texture_destroy(texture);
	assert(!render_texture_upload(texture, upload, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	RenderTexture reused = render_texture_create(
		{ .width = 4, .height = 4, .format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(reused != 0 && reused != texture);
	render_shutdown();
	assert(render_init("null-test", true, "", false, &error));
	char[4] one;
	RenderTextureUpload reused_upload = { .width = 1, .height = 1, .pixels = &one[0], .row_stride = 4 };
	assert(!render_texture_upload(reused, reused_upload, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(render_init("opengl", true, "", false, &error));
	assert(!render_texture_upload(reused, reused_upload, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	RenderTexture foreign = render_texture_create(
		{ .width = 4, .height = 4, .format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(foreign == 0 && error.kind == RenderErrorKind.UNSUPPORTED);
	render_texture_destroy(reused);
	assert(!render_begin_frame_target(texture, { 0, 0, 0, 255 }, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
}

fn void test_render_opengl_resource_creation_requires_window_and_rejects_invalid()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(render_init("opengl", true, "", false, &error));
	RenderTexture texture = render_texture_create(
		{ .width = 4, .height = 4, .format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(texture == 0 && error.kind == RenderErrorKind.UNSUPPORTED);
	RenderTexture bad = render_texture_create({ .width = 0, .height = 4, .format = RenderPixelFormat.RGBA8 }, &error);
	assert(bad == 0 && error.kind == RenderErrorKind.INVALID_ARGUMENT);
	RenderSampler sampler = render_sampler_create({ .filter_linear = true, .clamp_to_edge = true }, &error);
	assert(sampler == 0 && error.kind == RenderErrorKind.UNSUPPORTED);
	RenderBuffer buffer = render_buffer_create(
		{ .size = 16, .kind = RenderBufferKind.VERTEX, .memory = RenderMemoryKind.DEVICE },
		&error
	);
	assert(buffer == 0 && error.kind == RenderErrorKind.UNSUPPORTED);
	RenderTarget target = render_target_create(
		{
			.width = 8,
			.height = 8,
			.color_format = RenderPixelFormat.RGBA8,
			.depth_format = RenderPixelFormat.NONE,
			.samples = 1,
		},
		&error
	);
	assert(target == 0 && error.kind == RenderErrorKind.UNSUPPORTED);
	char[] pixels;
	assert(!render_texture_readback(123, RenderPixelFormat.RGBA8, mem, &pixels, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(!render_buffer_read(123, mem, &pixels, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	render_texture_destroy(123);
	render_buffer_destroy(123);
	render_sampler_destroy(123);
	render_target_destroy(123);
	assert(!render_begin_frame_target(123, { 0, 0, 0, 255 }, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
}

fn void test_render_null_frame_active_guards_and_table_limits()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	RenderTexture texture = render_texture_create(
		{ .width = 4, .height = 4, .format = RenderPixelFormat.RGBA8 },
		&error
	);
	RenderTarget target = render_target_create(
		{ .width = 4, .height = 4, .color_format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(texture != 0 && target != 0);
	assert(render_begin_frame_target(target, { 0, 0, 0, 255 }, &error));
	char[16] pixels;
	assert(!render_texture_upload(texture, { .width = 1, .height = 1, .pixels = &pixels[0], .row_stride = 4 }, &error));
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	char[] readback;
	assert(!render_target_readback(target, RenderPixelFormat.RGBA8, mem, &readback, &error));
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	assert(!render_target_resize(target, 2, 2, &error));
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	assert(render_end_frame(&error));
	render_texture_destroy(texture);
	render_target_destroy(target);
	for (int i = 0; i < RENDER_NULL_MAX_SAMPLERS; i++)
	{
		assert(render_sampler_create({ .filter_linear = false, .clamp_to_edge = false }, &error) != 0);
	}
	RenderSampler overflow = render_sampler_create({ .filter_linear = false, .clamp_to_edge = false }, &error);
	assert(overflow == 0 && error.kind == RenderErrorKind.LIMIT);
}

fn void test_render_null_texture_draw_records_command()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	RenderTexture texture = render_texture_create(
		{ .width = 2, .height = 2, .format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(texture != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor tint = { 200, 150, 100, 255 };
	render_draw_list_begin(&list, 0, texture);
	render_draw_list_texture(&list, texture, { .x = 1.0f, .y = 2.0f, .width = 3.0f, .height = 4.0f }, tint);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	assert(g_null.commands.len() == 1);
	RenderDrawCommand command = g_null.commands[0];
	assert(command.kind == RenderDrawCommandKind.TEXTURE);
	assert(command.texture == texture);
	assert(command.rect.width == 3.0f && command.color[0] == (char)200);
	render_texture_destroy(texture);
}