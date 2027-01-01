module yun::render;

import raylib6::rl;
import std::core::mem;
import std::core::mem::alloc;
import std::io;

fn bool render_smoke_opengl_pixel_matches(
	char[] pixels,
	int width,
	int height,
	int x,
	int y,
	RenderColor expected,
	int tolerance
)
{
	if (width <= 0 || height <= 0 || x < 0 || y < 0 || x >= width || y >= height) return false;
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

fn int render_smoke_opengl_main()
{
	RenderError error;
	rl::set_config_flags(rl::RLConfigFlag.WINDOW_HIDDEN);
	rl::init_window(64, 48, "Yun OpenGL Smoke");
	if (!rl::is_window_ready())
	{
		io::printn("render smoke: unavailable: OpenGL window or GL context is unavailable");
		return 1;
	}
	defer rl::close_window();
	if (!render_init_kind(RenderBackendKind.OPENGL, &error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	defer render_shutdown();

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
	if (texture == 0)
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	RenderTextureUpload upload = {
		.x = 0,
		.y = 0,
		.width = 2,
		.height = 2,
		.pixels = &texture_pixels[0],
		.row_stride = 8,
	};
	if (!render_texture_upload(texture, upload, &error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	char[] readback_pixels;
	if (!render_texture_readback(texture, RenderPixelFormat.RGBA8, mem, &readback_pixels, &error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	bool ok = readback_pixels.len == 16 && render_smoke_opengl_pixel_matches(
		readback_pixels,
		2,
		2,
		0,
		0,
		{ 255, 0, 0, 255 },
		2
	) && render_smoke_opengl_pixel_matches(
		readback_pixels,
		2,
		2,
		1,
		0,
		{ 0, 255, 0, 255 },
		2
	) && render_smoke_opengl_pixel_matches(readback_pixels, 2, 2, 0, 1, { 0, 0, 255, 255 }, 2);
	alloc::free(mem, readback_pixels.ptr);
	if (!ok)
	{
		io::printn("render smoke: error: OpenGL texture readback pixel check failed");
		return 1;
	}
	RenderSampler sampler = render_sampler_create({ .filter_linear = true, .clamp_to_edge = false }, &error);
	if (sampler == 0)
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	RenderBuffer buffer = render_buffer_create(
		{ .size = 16, .kind = RenderBufferKind.VERTEX, .memory = RenderMemoryKind.HOST_VISIBLE },
		&error
	);
	if (buffer == 0)
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	char[16] buffer_input;
	for (int i = 0; i < 16; i++) buffer_input[i] = (char)(i * 7);
	if (!render_buffer_write(buffer, 0, &buffer_input[0], 16, &error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	char[] buffer_readback;
	if (!render_buffer_read(buffer, mem, &buffer_readback, &error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	ok = buffer_readback.len == 16;
	for (int i = 0; ok && i < 16; i++) ok = buffer_readback[i] == buffer_input[i];
	alloc::free(mem, buffer_readback.ptr);
	if (!ok)
	{
		io::printn("render smoke: error: OpenGL buffer readback check failed");
		return 1;
	}
	RenderTarget target = render_target_create(
		{
			.width = 32,
			.height = 24,
			.color_format = RenderPixelFormat.RGBA8,
			.depth_format = RenderPixelFormat.NONE,
			.samples = 1,
		},
		&error
	);
	if (target == 0)
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rect(&list, { .x = 0.0f, .y = 0.0f, .width = 16.0f, .height = 16.0f }, { 255, 255, 0, 255 });
	render_draw_list_texture(
		&list,
		texture,
		{ .x = 16.0f, .y = 0.0f, .width = 16.0f, .height = 16.0f },
		{ 255, 255, 255, 255 }
	);
	render_draw_list_end(&list);
	if (!render_begin_frame_target(
		target,
		{ 10, 20, 30, 255 },
		&error
	) || !render_submit_draw_list(&list, &error) || !render_end_frame(&error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	char[] target_pixels;
	if (!render_target_readback(target, RenderPixelFormat.RGBA8, mem, &target_pixels, &error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	ok = target_pixels.len == 32 * 24 * 4 && render_smoke_opengl_pixel_matches(
		target_pixels,
		32,
		24,
		4,
		4,
		{ 255, 255, 0, 255 },
		2
	) && render_smoke_opengl_pixel_matches(
		target_pixels,
		32,
		24,
		20,
		4,
		{ 255, 0, 0, 255 },
		2
	) && render_smoke_opengl_pixel_matches(
		target_pixels,
		32,
		24,
		28,
		4,
		{ 0, 255, 0, 255 },
		2
	) && render_smoke_opengl_pixel_matches(
		target_pixels,
		32,
		24,
		20,
		12,
		{ 0, 0, 255, 255 },
		2
	) && render_smoke_opengl_pixel_matches(
		target_pixels,
		32,
		24,
		28,
		12,
		{ 255, 255, 255, 255 },
		2
	) && render_smoke_opengl_pixel_matches(target_pixels, 32, 24, 30, 20, { 10, 20, 30, 255 }, 2);
	alloc::free(mem, target_pixels.ptr);
	if (!ok)
	{
		io::printn("render smoke: error: OpenGL render target readback pixel check failed");
		return 1;
	}
	if (!render_target_resize(target, 16, 12, &error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_end(&list);
	if (!render_begin_frame_target(
		target,
		{ 1, 2, 3, 4 },
		&error
	) || !render_submit_draw_list(&list, &error) || !render_end_frame(&error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	char[] resized_pixels;
	if (!render_target_readback(target, RenderPixelFormat.RGBA8, mem, &resized_pixels, &error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	ok = resized_pixels.len == 16 * 12 * 4 && render_smoke_opengl_pixel_matches(
		resized_pixels,
		16,
		12,
		8,
		8,
		{ 1, 2, 3, 4 },
		2
	);
	alloc::free(mem, resized_pixels.ptr);
	if (!ok)
	{
		io::printn("render smoke: error: OpenGL resized render target readback check failed");
		return 1;
	}
	render_target_destroy(target);
	render_buffer_destroy(buffer);
	render_sampler_destroy(sampler);
	render_texture_destroy(texture);
	if (render_texture_upload(texture, upload, &error) || error.kind != RenderErrorKind.INVALID_HANDLE)
	{
		io::printn("render smoke: error: OpenGL stale texture handle was accepted");
		return 1;
	}
	if (render_texture_readback(
		123,
		RenderPixelFormat.RGBA8,
		mem,
		&readback_pixels,
		&error
	) || error.kind != RenderErrorKind.INVALID_HANDLE)
	{
		io::printn("render smoke: error: OpenGL invalid texture handle was accepted");
		return 1;
	}
	RenderDeviceInfo info = render_device_info();
	io::printfn(
		"render smoke: backend=%s name=\"%s\" texture=ok buffer=ok target=ok software=%s",
		render_backend_name(),
		info.name,
		info.software ? "yes" : "no"
	);
	return 0;
}