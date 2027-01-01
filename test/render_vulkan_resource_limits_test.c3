module yun::render @test;

import yun::test_support;

macro bool vulkan_limits_init(e)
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

fn void test_render_vulkan_resource_table_exhaustion()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!vulkan_limits_init(&error)) return;
	RenderTexture[VULKAN_MAX_TEXTURES] textures;
	for (int i = 0; i < VULKAN_MAX_TEXTURES; i++)
	{
		textures[i] = render_texture_create({ .width = 1, .height = 1, .format = RenderPixelFormat.RGBA8 }, &error);
		assert(textures[i] != 0);
	}
	RenderTexture overflow = render_texture_create(
		{ .width = 1, .height = 1, .format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(overflow == 0 && error.kind == RenderErrorKind.LIMIT);
	assert(render_texture_destroy(textures[0]));
	assert(!render_texture_destroy(textures[0]));
	RenderTexture reused = render_texture_create(
		{ .width = 1, .height = 1, .format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(reused != 0 && reused != textures[0]);
	for (int i = 1; i < VULKAN_MAX_TEXTURES; i++) assert(render_texture_destroy(textures[i]));
	assert(render_texture_destroy(reused));

	RenderBuffer[VULKAN_MAX_BUFFERS] buffers;
	for (int i = 0; i < VULKAN_MAX_BUFFERS; i++)
	{
		buffers[i] = render_buffer_create(
			{ .size = 8, .kind = RenderBufferKind.VERTEX, .memory = RenderMemoryKind.HOST_VISIBLE },
			&error
		);
		assert(buffers[i] != 0);
	}
	RenderBuffer buffer_overflow = render_buffer_create(
		{ .size = 8, .kind = RenderBufferKind.VERTEX, .memory = RenderMemoryKind.HOST_VISIBLE },
		&error
	);
	assert(buffer_overflow == 0 && error.kind == RenderErrorKind.LIMIT);
	for (int i = 0; i < VULKAN_MAX_BUFFERS; i++) assert(render_buffer_destroy(buffers[i]));

	RenderTarget[VULKAN_MAX_RENDER_TARGETS] targets;
	for (int i = 0; i < VULKAN_MAX_RENDER_TARGETS; i++)
	{
		targets[i] = render_target_create({ .width = 1, .height = 1, .color_format = RenderPixelFormat.RGBA8 }, &error);
		assert(targets[i] != 0);
	}
	RenderTarget target_overflow = render_target_create(
		{ .width = 1, .height = 1, .color_format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(target_overflow == 0 && error.kind == RenderErrorKind.LIMIT);
	assert(render_target_destroy(targets[0]));
	assert(!render_target_destroy(targets[0]));
	for (int i = 1; i < VULKAN_MAX_RENDER_TARGETS; i++) assert(render_target_destroy(targets[i]));
}