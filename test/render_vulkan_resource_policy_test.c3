module yun::render @test;

import std::core::mem;
import std::core::mem::alloc;
import std::math::geometry;
import yun::test_support;

macro bool vulkan_policy_init(e)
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

macro void fill_policy_pixels(pixels, width, height, seed)
{
	for (int y = 0; y < height; y++)
	{
		for (int x = 0; x < width; x++)
		{
			usz i = ((usz)y * (usz)width + (usz)x) * 4;
			pixels[i] = (char)(seed + x * 11);
			pixels[i + 1] = (char)(seed + y * 17);
			pixels[i + 2] = (char)(x + y);
			pixels[i + 3] = (char)255;
		}
	}
}

fn void test_render_vulkan_usage_mip_partial_and_buffer_zero_size()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!vulkan_policy_init(&error)) return;
	RenderTexture invalid = render_texture_create(
		{ .width = 0, .height = 2, .format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(invalid == 0 && error.kind == RenderErrorKind.INVALID_ARGUMENT);
	RenderTexture mip = render_texture_create(
		{
			.width = 4,
			.height = 4,
			.format = RenderPixelFormat.RGBA8,
			.filter_linear = false,
			.clamp_to_edge = true,
			.mip_levels = 2,
		},
		&error
	);
	assert(mip != 0 && error.kind == RenderErrorKind.NONE);
	char[64] pixels;
	fill_policy_pixels(pixels[0:64], 4, 4, 3);
	assert(render_texture_upload(mip, { .width = 4, .height = 4, .pixels = &pixels[0], .row_stride = 16 }, &error));
	char[] readback;
	assert(render_texture_readback(mip, RenderPixelFormat.RGBA8, mem, &readback, &error));
	assert(readback.len == 64);
	assert((int)readback[0] == 3 && (int)readback[1] == 3);
	assert((int)readback[(1 * 4 + 2) * 4] == 25 && (int)readback[(1 * 4 + 2) * 4 + 1] == 20);
	alloc::free(mem, readback.ptr);

	char[4] patch = { (char)91, (char)92, (char)93, (char)255 };
	assert(render_texture_upload(
		mip,
		{ .x = 1, .y = 1, .width = 1, .height = 1, .pixels = &patch[0], .row_stride = 4 },
		&error
	));
	assert(render_texture_readback(mip, RenderPixelFormat.RGBA8, mem, &readback, &error));
	assert((int)readback[(1 * 4 + 1) * 4] == 91 && (int)readback[(1 * 4 + 1) * 4 + 1] == 92);
	assert((int)readback[0] == 3);
	alloc::free(mem, readback.ptr);
	assert(render_texture_upload(mip, { .width = 4, .height = 4, .pixels = &pixels[0], .row_stride = 16 }, &error));
	assert(render_texture_readback(mip, RenderPixelFormat.RGBA8, mem, &readback, &error));
	assert((int)readback[(1 * 4 + 1) * 4] == 14);
	alloc::free(mem, readback.ptr);
	assert(render_texture_destroy(mip));

	RenderTexture mip_dst_only = render_texture_create(
		{
			.width = 2,
			.height = 2,
			.format = RenderPixelFormat.RGBA8,
			.mip_levels = 2,
			.usage = RENDER_TEXTURE_USAGE_TRANSFER_DST,
		},
		&error
	);
	assert(mip_dst_only != 0);
	char[16] small;
	fill_policy_pixels(small[0:16], 2, 2, 5);
	assert(!render_texture_upload(
		mip_dst_only,
		{ .width = 2, .height = 2, .pixels = &small[0], .row_stride = 8 },
		&error
	));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(render_texture_destroy(mip_dst_only));

	RenderTexture sampled_only = render_texture_create(
		{ .width = 2, .height = 2, .format = RenderPixelFormat.RGBA8, .usage = RENDER_TEXTURE_USAGE_SAMPLED },
		&error
	);
	assert(sampled_only != 0);
	assert(!render_texture_upload(
		sampled_only,
		{ .width = 2, .height = 2, .pixels = &small[0], .row_stride = 8 },
		&error
	));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(!render_texture_readback(sampled_only, RenderPixelFormat.RGBA8, mem, &readback, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(render_texture_destroy(sampled_only));

	RenderTexture transfer_src_only = render_texture_create(
		{ .width = 2, .height = 2, .format = RenderPixelFormat.RGBA8, .usage = RENDER_TEXTURE_USAGE_TRANSFER_SRC },
		&error
	);
	assert(transfer_src_only != 0);
	assert(!render_texture_upload(
		transfer_src_only,
		{ .width = 2, .height = 2, .pixels = &small[0], .row_stride = 8 },
		&error
	));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(render_texture_readback(transfer_src_only, RenderPixelFormat.RGBA8, mem, &readback, &error));
	assert(readback.len == 16);
	for (int i = 0; i < 16; i++) assert(readback[i] == 0);
	alloc::free(mem, readback.ptr);
	assert(render_texture_destroy(transfer_src_only));

	RenderTarget bad_target = render_target_create(
		{ .width = 2, .height = 2, .color_format = RenderPixelFormat.RGBA16F },
		&error
	);
	assert(bad_target == 0 && error.kind == RenderErrorKind.UNSUPPORTED);

	RenderBuffer buffer = render_buffer_create(
		{ .size = 8, .kind = RenderBufferKind.UNIFORM, .memory = RenderMemoryKind.HOST_VISIBLE },
		&error
	);
	assert(buffer != 0);
	assert(render_buffer_write(buffer, 8, null, 0, &error));
	assert(render_buffer_write(buffer, 7, null, 0, &error));
	assert(!render_buffer_write(buffer, 9, null, 0, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	char[1] one = { (char)4 };
	assert(!render_buffer_write(buffer, 0, null, 1, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_buffer_write(buffer, 6, &one[0], 3, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(render_buffer_destroy(buffer));
}

fn void test_render_vulkan_draw_validation_and_destroy_guard()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!vulkan_policy_init(&error)) return;
	assert(render_configure_target(8, 8, &error));
	char[16] tex_pixels;
	fill_policy_pixels(tex_pixels[0:16], 2, 2, 20);
	RenderTexture texture = render_texture_create(
		{ .width = 2, .height = 2, .format = RenderPixelFormat.RGBA8, .mip_levels = 1 },
		&error
	);
	assert(texture != 0);
	assert(render_texture_upload(
		texture,
		{ .width = 2, .height = 2, .pixels = &tex_pixels[0], .row_stride = 8 },
		&error
	));
	RenderBuffer buffer = render_buffer_create(
		{ .size = 8, .kind = RenderBufferKind.VERTEX, .memory = RenderMemoryKind.HOST_VISIBLE },
		&error
	);
	RenderSampler sampler = render_sampler_create({ .filter_linear = false, .clamp_to_edge = true }, &error);
	RenderTarget target = render_target_create(
		{
			.width = 16,
			.height = 16,
			.color_format = RenderPixelFormat.RGBA8,
			.depth_format = RenderPixelFormat.DEPTH24_STENCIL8,
			.samples = 1,
		},
		&error
	);
	assert(buffer != 0 && sampler != 0 && target != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor white = { 255, 255, 255, 255 };
	Rect rect         = { .x = 0.0f, .y = 0.0f, .width = 8.0f, .height = 8.0f };

	assert(render_begin_frame_target(target, { 5, 6, 7, 255 }, &error));
	assert(!render_target_destroy(target));
	assert(!render_texture_destroy(texture));
	assert(!render_buffer_destroy(buffer));
	assert(!render_sampler_destroy(sampler));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] target_pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &target_pixels, &error));
	assert(target_pixels.len == 16 * 16 * 4);
	assert((int)target_pixels[0] == 5 && (int)target_pixels[1] == 6 && (int)target_pixels[2] == 7);
	alloc::free(mem, target_pixels.ptr);

	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rect(&list, rect, { 200, 100, 50, 255 });
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 5, 6, 7, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &target_pixels, &error));
	assert((int)target_pixels[0] == 200 && (int)target_pixels[1] == 100 && (int)target_pixels[2] == 50);
	alloc::free(mem, target_pixels.ptr);

	render_draw_list_begin(&list, 0, 0);
	render_draw_list_texture(&list, 0, rect, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(render_end_frame(&error));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_texture(&list, (RenderTexture)buffer, rect, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(render_end_frame(&error));
	RenderTexture dst_only = render_texture_create(
		{ .width = 2, .height = 2, .format = RenderPixelFormat.RGBA8, .usage = RENDER_TEXTURE_USAGE_TRANSFER_DST },
		&error
	);
	assert(dst_only != 0);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_texture(&list, dst_only, rect, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(render_end_frame(&error));
	assert(render_texture_destroy(dst_only));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_texture(&list, texture, rect, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	assert(render_texture_destroy(texture));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_texture(&list, texture, rect, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(render_end_frame(&error));
	assert(render_buffer_destroy(buffer));
	assert(render_sampler_destroy(sampler));
	assert(render_target_destroy(target));
	assert(!render_target_destroy(target));
}

fn void test_render_vulkan_unrendered_target_readback_zeros()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!vulkan_policy_init(&error)) return;
	RenderTarget target = render_target_create(
		{ .width = 3, .height = 2, .color_format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(target != 0);
	char[] pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &pixels, &error));
	assert(pixels.len == 3 * 2 * 4);
	for (int i = 0; i < (int)pixels.len; i++) assert(pixels[i] == 0);
	alloc::free(mem, pixels.ptr);
	assert(render_target_destroy(target));
}