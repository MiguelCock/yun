module yun::render @test;

import std::core::mem;
import std::core::mem::alloc;

fn void test_render_resource_usage_policy_and_unrendered_target_zeros()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	char[16] pixels = {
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
	RenderTextureUpload upload = {
		.width = 2,
		.height = 2,
		.pixels = &pixels[0],
		.row_stride = 8,
	};
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);

	RenderTexture sampled = render_texture_create(
		{ .width = 2, .height = 2, .format = RenderPixelFormat.RGBA8, .usage = RENDER_TEXTURE_USAGE_SAMPLED },
		&error
	);
	assert(sampled != 0);
	assert(!render_texture_upload(sampled, upload, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	char[] readback;
	assert(!render_texture_readback(sampled, RenderPixelFormat.RGBA8, mem, &readback, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED && readback.len == 0);
	render_draw_list_begin(&list, 0, sampled);
	render_draw_list_texture(&list, sampled, { .width = 2.0f, .height = 2.0f }, { 255, 255, 255, 255 });
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	assert(render_texture_destroy(sampled));

	RenderTexture dst_only = render_texture_create(
		{ .width = 2, .height = 2, .format = RenderPixelFormat.RGBA8, .usage = RENDER_TEXTURE_USAGE_TRANSFER_DST },
		&error
	);
	assert(dst_only != 0);
	assert(render_texture_upload(dst_only, upload, &error));
	assert(!render_texture_readback(dst_only, RenderPixelFormat.RGBA8, mem, &readback, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	render_draw_list_begin(&list, 0, dst_only);
	render_draw_list_texture(&list, dst_only, { .width = 2.0f, .height = 2.0f }, { 255, 255, 255, 255 });
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(render_end_frame(&error));
	assert(render_texture_destroy(dst_only));

	RenderTexture src_only = render_texture_create(
		{ .width = 2, .height = 2, .format = RenderPixelFormat.RGBA8, .usage = RENDER_TEXTURE_USAGE_TRANSFER_SRC },
		&error
	);
	assert(src_only != 0);
	assert(!render_texture_upload(src_only, upload, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(render_texture_readback(src_only, RenderPixelFormat.RGBA8, mem, &readback, &error));
	assert(readback.len == 16);
	alloc::free(mem, readback.ptr);
	assert(render_texture_destroy(src_only));

	RenderTexture mip_dst = render_texture_create(
		{
			.width = 2,
			.height = 2,
			.format = RenderPixelFormat.RGBA8,
			.mip_levels = 2,
			.usage = RENDER_TEXTURE_USAGE_TRANSFER_DST,
		},
		&error
	);
	assert(mip_dst != 0);
	assert(!render_texture_upload(mip_dst, upload, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(render_texture_destroy(mip_dst));
	RenderTexture mip_ok = render_texture_create(
		{
			.width = 2,
			.height = 2,
			.format = RenderPixelFormat.RGBA8,
			.mip_levels = 2,
			.usage = RENDER_TEXTURE_USAGE_TRANSFER_DST | RENDER_TEXTURE_USAGE_TRANSFER_SRC,
		},
		&error
	);
	assert(mip_ok != 0);
	assert(render_texture_upload(mip_ok, upload, &error));
	assert(render_texture_readback(mip_ok, RenderPixelFormat.RGBA8, mem, &readback, &error));
	alloc::free(mem, readback.ptr);
	assert(render_texture_destroy(mip_ok));

	RenderTexture invalid_usage = render_texture_create(
		{ .width = 2, .height = 2, .format = RenderPixelFormat.RGBA8, .usage = 1 << 30 },
		&error
	);
	assert(invalid_usage == 0 && error.kind == RenderErrorKind.INVALID_ARGUMENT);

	RenderTarget target = render_target_create(
		{ .width = 2, .height = 3, .color_format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(target != 0);
	char[] target_pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &target_pixels, &error));
	assert(target_pixels.len == 2 * 3 * 4);
	for (int i = 0; i < (int)target_pixels.len; i++) assert(target_pixels[i] == 0);
	alloc::free(mem, target_pixels.ptr);
	assert(render_target_destroy(target));
}

fn void test_render_resource_destroy_rejected_during_frame()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	RenderTexture texture = render_texture_create(
		{ .width = 2, .height = 2, .format = RenderPixelFormat.RGBA8 },
		&error
	);
	RenderBuffer buffer = render_buffer_create(
		{ .size = 8, .kind = RenderBufferKind.VERTEX, .memory = RenderMemoryKind.DEVICE },
		&error
	);
	RenderSampler sampler = render_sampler_create({ .filter_linear = true, .clamp_to_edge = true }, &error);
	RenderTarget target = render_target_create(
		{ .width = 2, .height = 2, .color_format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(texture != 0 && buffer != 0 && sampler != 0 && target != 0);
	assert(render_begin_frame_target(target, { 9, 8, 7, 255 }, &error));
	assert(render_texture_create({ .width = 1, .height = 1, .format = RenderPixelFormat.RGBA8 }, &error) == 0);
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	assert(render_buffer_create(
		{ .size = 4, .kind = RenderBufferKind.VERTEX, .memory = RenderMemoryKind.DEVICE },
		&error
	) == 0);
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	assert(render_sampler_create({ .filter_linear = false, .clamp_to_edge = false }, &error) == 0);
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	assert(render_target_create({ .width = 1, .height = 1, .color_format = RenderPixelFormat.RGBA8 }, &error) == 0);
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	assert(!render_texture_destroy(texture));
	assert(!render_buffer_destroy(buffer));
	assert(!render_sampler_destroy(sampler));
	assert(!render_target_destroy(target));
	assert(render_end_frame(&error));
	char[4] pixel = { (char)1, (char)2, (char)3, (char)255 };
	assert(render_texture_upload(texture, { .width = 1, .height = 1, .pixels = &pixel[0], .row_stride = 4 }, &error));
	char[4] buffer_data = { (char)1, (char)2, (char)3, (char)4 };
	assert(render_buffer_write(buffer, 0, &buffer_data[0], 4, &error));
	char[] target_pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &target_pixels, &error));
	assert((int)target_pixels[0] == 9);
	alloc::free(mem, target_pixels.ptr);
	assert(render_texture_destroy(texture));
	assert(!render_texture_destroy(texture));
	assert(render_buffer_destroy(buffer));
	assert(!render_buffer_destroy(buffer));
	assert(render_sampler_destroy(sampler));
	assert(!render_sampler_destroy(sampler));
	assert(render_target_destroy(target));
	assert(!render_target_destroy(target));
	render_shutdown();
	assert(!render_texture_destroy(texture));
}

fn void test_render_resource_draw_texture_validation_and_buffer_zero_size()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	RenderTexture valid = render_texture_create({ .width = 2, .height = 2, .format = RenderPixelFormat.RGBA8 }, &error);
	RenderTexture dst_only = render_texture_create(
		{ .width = 2, .height = 2, .format = RenderPixelFormat.RGBA8, .usage = RENDER_TEXTURE_USAGE_TRANSFER_DST },
		&error
	);
	RenderBuffer buffer = render_buffer_create(
		{ .size = 8, .kind = RenderBufferKind.VERTEX, .memory = RenderMemoryKind.HOST_VISIBLE },
		&error
	);
	assert(valid != 0 && dst_only != 0 && buffer != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor white = { 255, 255, 255, 255 };

	render_draw_list_begin(&list, 0, 0);
	render_draw_list_texture(&list, 0, { .width = 1.0f, .height = 1.0f }, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(render_end_frame(&error));

	render_draw_list_begin(&list, 0, 0);
	render_draw_list_texture(&list, (RenderTexture)buffer, { .width = 1.0f, .height = 1.0f }, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(render_end_frame(&error));

	render_draw_list_begin(&list, 0, 0);
	render_draw_list_texture(&list, dst_only, { .width = 1.0f, .height = 1.0f }, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(render_end_frame(&error));

	RenderTexture stale = render_texture_create({ .width = 2, .height = 2, .format = RenderPixelFormat.RGBA8 }, &error);
	assert(render_texture_destroy(stale));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_texture(&list, stale, { .width = 1.0f, .height = 1.0f }, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(render_end_frame(&error));

	assert(render_texture_destroy(dst_only));
	assert(render_buffer_destroy(buffer));
	render_shutdown();
	assert(render_init("null-test", true, "", false, &error));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_texture(&list, valid, { .width = 1.0f, .height = 1.0f }, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(render_end_frame(&error));

	valid = render_texture_create({ .width = 2, .height = 2, .format = RenderPixelFormat.RGBA8 }, &error);
	assert(valid != 0);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_texture(&list, valid, { .width = 1.0f, .height = 1.0f }, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));

	RenderBuffer sized = render_buffer_create(
		{ .size = 8, .kind = RenderBufferKind.UNIFORM, .memory = RenderMemoryKind.HOST_VISIBLE },
		&error
	);
	assert(sized != 0);
	assert(render_buffer_write(sized, 8, null, 0, &error));
	assert(render_buffer_write(sized, 7, null, 0, &error));
	assert(!render_buffer_write(sized, 9, null, 0, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	char[1] one = { (char)7 };
	assert(!render_buffer_write(sized, 0, null, 1, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_buffer_write(sized, 7, &one[0], 2, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(render_buffer_destroy(sized));
	assert(render_texture_destroy(valid));
}

fn void test_render_resource_table_exhaustion_null()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	RenderTexture[RENDER_NULL_MAX_TEXTURES] textures;
	for (int i = 0; i < RENDER_NULL_MAX_TEXTURES; i++)
	{
		textures[i] = render_texture_create({ .width = 1, .height = 1, .format = RenderPixelFormat.RGBA8 }, &error);
		assert(textures[i] != 0);
	}
	assert(render_texture_create({ .width = 1, .height = 1, .format = RenderPixelFormat.RGBA8 }, &error) == 0);
	assert(error.kind == RenderErrorKind.LIMIT);
	assert(render_texture_destroy(textures[0]));
	RenderTexture replacement = render_texture_create(
		{ .width = 1, .height = 1, .format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(replacement != 0);
	for (int i = 1; i < RENDER_NULL_MAX_TEXTURES; i++) assert(render_texture_destroy(textures[i]));
	assert(render_texture_destroy(replacement));

	RenderBuffer[RENDER_NULL_MAX_BUFFERS] buffers;
	for (int i = 0; i < RENDER_NULL_MAX_BUFFERS; i++)
	{
		buffers[i] = render_buffer_create(
			{ .size = 8, .kind = RenderBufferKind.STORAGE, .memory = RenderMemoryKind.DEVICE },
			&error
		);
		assert(buffers[i] != 0);
	}
	assert(render_buffer_create(
		{ .size = 8, .kind = RenderBufferKind.STORAGE, .memory = RenderMemoryKind.DEVICE },
		&error
	) == 0);
	assert(error.kind == RenderErrorKind.LIMIT);
	for (int i = 0; i < RENDER_NULL_MAX_BUFFERS; i++) assert(render_buffer_destroy(buffers[i]));

	RenderTarget[RENDER_NULL_MAX_TARGETS] targets;
	for (int i = 0; i < RENDER_NULL_MAX_TARGETS; i++)
	{
		targets[i] = render_target_create({ .width = 1, .height = 1, .color_format = RenderPixelFormat.RGBA8 }, &error);
		assert(targets[i] != 0);
	}
	RenderTarget overflow = render_target_create(
		{ .width = 1, .height = 1, .color_format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(overflow == 0 && error.kind == RenderErrorKind.LIMIT);
	for (int i = 0; i < RENDER_NULL_MAX_TARGETS; i++) assert(render_target_destroy(targets[i]));
}