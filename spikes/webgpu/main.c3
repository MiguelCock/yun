module webgpu_spike;

import std::core::mem::alloc;
import std::io;
import std::math::geometry;
import std::math::vector;
import yun::render;

struct Stats
{
	int passed;
	int failed;
}

fn void check(Stats* stats, bool condition, String label)
{
	if (condition)
	{
		stats.passed++;
		return;
	}
	stats.failed++;
	io::printfn("webgpu-spike: FAIL %s", label);
}

fn bool pixel_matches(char[] pixels, int width, int height, int x, int y, RenderColor expected, int tolerance)
{
	if (pixels.len < (usz)width * (usz)height * 4) return false;
	if (x < 0 || y < 0 || x >= width || y >= height) return false;
	sz index = ((sz)y * (sz)width + (sz)x) * 4;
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

fn void check_pixel(
	Stats* stats,
	char[] pixels,
	int width,
	int height,
	int x,
	int y,
	RenderColor expected,
	int tolerance,
	String label
)
{
	if (pixel_matches(pixels, width, height, x, y, expected, tolerance))
	{
		stats.passed++;
		return;
	}
	stats.failed++;
	sz index = ((sz)y * (sz)width + (sz)x) * 4;
	if (index + 3 >= pixels.len)
	{
		io::printfn("webgpu-spike: FAIL %s pixel(%d,%d) out of range", label, x, y);
		return;
	}
	io::printfn(
		"webgpu-spike: FAIL %s pixel(%d,%d)=%d,%d,%d,%d expected=%d,%d,%d,%d",
		label,
		x,
		y,
		(int)pixels[index] & 0xFF,
		(int)pixels[index + 1] & 0xFF,
		(int)pixels[index + 2] & 0xFF,
		(int)pixels[index + 3] & 0xFF,
		(int)expected[0] & 0xFF,
		(int)expected[1] & 0xFF,
		(int)expected[2] & 0xFF,
		(int)expected[3] & 0xFF
	);
}

fn void put_pixel(char[] pixels, int width, int x, int y, RenderColor color)
{
	sz index = ((sz)y * (sz)width + (sz)x) * 4;
	for (int channel = 0; channel < 4; channel++)
	{
		pixels[index + (sz)channel] = color[channel];
	}
}

fn void test_offscreen_scene(Stats* stats)
{
	RenderError error;
	check(stats, render::render_configure_target(320, 240, &error), "configure default target");
	RenderDrawList list;
	render::render_draw_list_init(&list, mem);
	defer render::render_draw_list_destroy(&list);
	render::render_draw_list_begin(&list, 0, 0);
	render::render_draw_list_rect(&list, { .x = 0, .y = 0, .width = 40, .height = 40 }, { 255, 0, 0, 255 });
	render::render_draw_list_rect_lines(
		&list,
		{ .x = 200, .y = 20, .width = 60, .height = 40 },
		2.0f,
		{ 0, 255, 255, 255 }
	);
	render::render_draw_list_line(&list, { 0, 100 }, { 60, 100 }, 2.0f, { 255, 255, 0, 255 });
	render::render_draw_list_push_clip(&list, { .x = 80, .y = 40, .width = 80, .height = 40 });
	render::render_draw_list_rect(&list, { .x = 60, .y = 20, .width = 160, .height = 100 }, { 0, 255, 0, 255 });
	render::render_draw_list_pop_clip(&list);
	render::render_draw_list_rect(&list, { .x = 200, .y = 100, .width = 32, .height = 32 }, { 0, 0, 255, 255 });
	render::render_draw_list_end(&list);
	check(stats, render::render_begin_frame({ 10, 20, 30, 255 }, &error), "begin default frame");
	check(stats, render::render_submit_draw_list(&list, &error), "submit draw list");
	check(
		stats,
		render::render_spike_wgpu_add_triangle({ 250, 20 }, { 300, 20 }, { 275, 60 }, { 255, 0, 255, 255 }, &error),
		"add triangle"
	);
	check(stats, render::render_end_frame(&error), "end default frame");
	char[] pixels;
	if (!render::render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, &error))
	{
		check(stats, false, "read default pixels");
		return;
	}
	defer alloc::free(mem, pixels.ptr);
	check(stats, pixels.len == 320 * 240 * 4, "readback length 320x240");
	if (pixels.len != 320 * 240 * 4) return;
	check_pixel(stats, pixels, 320, 240, 310, 220, { 10, 20, 30, 255 }, 1, "clear");
	check_pixel(stats, pixels, 320, 240, 20, 20, { 255, 0, 0, 255 }, 1, "red rect");
	check_pixel(stats, pixels, 320, 240, 100, 60, { 0, 255, 0, 255 }, 1, "clipped green inside");
	check_pixel(stats, pixels, 320, 240, 70, 60, { 10, 20, 30, 255 }, 1, "clipped green outside");
	check_pixel(stats, pixels, 320, 240, 210, 110, { 0, 0, 255, 255 }, 1, "blue rect");
	check_pixel(stats, pixels, 320, 240, 230, 20, { 0, 255, 255, 255 }, 1, "rect_lines top");
	check_pixel(stats, pixels, 320, 240, 230, 40, { 10, 20, 30, 255 }, 1, "rect_lines interior");
	check_pixel(stats, pixels, 320, 240, 30, 100, { 255, 255, 0, 255 }, 1, "line grid");
	check_pixel(stats, pixels, 320, 240, 275, 35, { 255, 0, 255, 255 }, 1, "triangle center");
	check_pixel(stats, pixels, 320, 240, 260, 55, { 10, 20, 30, 255 }, 1, "triangle outside");
}

fn void test_textured_quad(Stats* stats)
{
	RenderError error;
	char[] image = alloc::alloc_array(mem, char, 4 * 4 * 4);
	defer alloc::free(mem, image.ptr);
	for (int i = 0; i < 64; i++) image[i] = 0;
	put_pixel(image, 4, 0, 0, { 255, 0, 0, 255 });
	put_pixel(image, 4, 1, 0, { 255, 0, 0, 255 });
	put_pixel(image, 4, 2, 0, { 0, 255, 0, 255 });
	put_pixel(image, 4, 3, 0, { 0, 255, 0, 255 });
	put_pixel(image, 4, 0, 1, { 255, 0, 0, 255 });
	put_pixel(image, 4, 1, 1, { 255, 0, 0, 255 });
	put_pixel(image, 4, 2, 1, { 0, 255, 0, 255 });
	put_pixel(image, 4, 3, 1, { 0, 255, 0, 255 });
	put_pixel(image, 4, 0, 2, { 0, 0, 255, 255 });
	put_pixel(image, 4, 1, 2, { 0, 0, 255, 255 });
	put_pixel(image, 4, 2, 2, { 255, 255, 255, 255 });
	put_pixel(image, 4, 3, 2, { 255, 255, 255, 255 });
	put_pixel(image, 4, 0, 3, { 0, 0, 255, 255 });
	put_pixel(image, 4, 1, 3, { 0, 0, 255, 255 });
	put_pixel(image, 4, 2, 3, { 255, 255, 255, 255 });
	put_pixel(image, 4, 3, 3, { 255, 255, 255, 255 });
	RenderTexture texture = render::render_texture_create(
		{
			.width = 4,
			.height = 4,
			.format = RenderPixelFormat.RGBA8,
			.filter_linear = false,
			.clamp_to_edge = true,
			.mip_levels = 1,
			.usage = 0,
		},
		&error
	);
	check(stats, texture != 0, "create RGBA8 texture");
	if (texture == 0) return;
	defer render::render_texture_destroy(texture);
	check(
		stats,
		render::render_texture_upload(
			texture,
			{ .x = 0, .y = 0, .width = 4, .height = 4, .pixels = image.ptr, .row_stride = 0 },
			&error
		),
		"upload RGBA8 texture"
	);
	char[] readback;
	if (render::render_texture_readback(texture, RenderPixelFormat.RGBA8, mem, &readback, &error))
	{
		defer alloc::free(mem, readback.ptr);
		check(stats, readback.len == 64, "texture readback length");
		bool same = readback.len == 64;
		if (same)
		{
			for (int i = 0; i < 64; i++)
			{
				if ((int)readback[i] & 0xFF != ((int)image[i] & 0xFF))
				{
					same = false;
					break;
				}
			}
		}
		check(stats, same, "texture upload/readback roundtrip");
	}
	else
	{
		check(stats, false, "texture readback");
	}
	check(stats, render::render_configure_target(160, 120, &error), "configure textured target");
	RenderDrawList list;
	render::render_draw_list_init(&list, mem);
	defer render::render_draw_list_destroy(&list);
	render::render_draw_list_begin(&list, 0, 0);
	render::render_draw_list_texture(
		&list,
		texture,
		{ .x = 20, .y = 20, .width = 80, .height = 80 },
		{ 255, 255, 255, 255 }
	);
	render::render_draw_list_push_clip(&list, { .x = 100, .y = 20, .width = 20, .height = 20 });
	render::render_draw_list_texture(
		&list,
		texture,
		{ .x = 100, .y = 20, .width = 40, .height = 40 },
		{ 255, 255, 255, 255 }
	);
	render::render_draw_list_pop_clip(&list);
	render::render_draw_list_end(&list);
	check(stats, render::render_begin_frame({ 0, 0, 0, 255 }, &error), "begin textured frame");
	check(stats, render::render_submit_draw_list(&list, &error), "submit textured list");
	check(stats, render::render_end_frame(&error), "end textured frame");
	char[] pixels;
	if (!render::render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, &error))
	{
		check(stats, false, "read textured pixels");
		return;
	}
	defer alloc::free(mem, pixels.ptr);
	check(stats, pixels.len == 160 * 120 * 4, "textured readback length");
	if (pixels.len != 160 * 120 * 4) return;
	check_pixel(stats, pixels, 160, 120, 30, 30, { 255, 0, 0, 255 }, 2, "texture tl");
	check_pixel(stats, pixels, 160, 120, 70, 30, { 0, 255, 0, 255 }, 2, "texture tr");
	check_pixel(stats, pixels, 160, 120, 30, 70, { 0, 0, 255, 255 }, 2, "texture bl");
	check_pixel(stats, pixels, 160, 120, 70, 70, { 255, 255, 255, 255 }, 2, "texture br");
	check_pixel(stats, pixels, 160, 120, 110, 30, { 255, 0, 0, 255 }, 2, "texture clipped inside");
	check_pixel(stats, pixels, 160, 120, 130, 30, { 0, 0, 0, 255 }, 1, "texture clipped outside");
}

fn void test_text_atlas(Stats* stats)
{
	RenderError error;
	char[] atlas_pixels = alloc::alloc_array(mem, char, 8 * 8);
	defer alloc::free(mem, atlas_pixels.ptr);
	for (int y = 0; y < 8; y++)
	{
		for (int x = 0; x < 8; x++)
		{
			atlas_pixels[y * 8 + x] = x < 4 ? (char)255 : (char)0;
		}
	}
	RenderTextureDesc atlas_desc = {
		.width = 8,
		.height = 8,
		.format = RenderPixelFormat.R8,
		.filter_linear = false,
		.clamp_to_edge = true,
		.mip_levels = 1,
		.usage = 0,
	};
	RenderTexture atlas = render::render_texture_create(atlas_desc, &error);
	check(stats, atlas != 0, "create R8 atlas texture");
	if (atlas == 0) return;
	defer render::render_texture_destroy(atlas);
	check(
		stats,
		render::render_texture_upload(
			atlas,
			{ .x = 0, .y = 0, .width = 8, .height = 8, .pixels = atlas_pixels.ptr, .row_stride = 0 },
			&error
		),
		"upload R8 atlas"
	);
	check(stats, render::render_configure_target(120, 80, &error), "configure atlas target");
	check(stats, render::render_begin_frame({ 0, 0, 0, 255 }, &error), "begin atlas frame");
	check(
		stats,
		render::render_spike_wgpu_add_atlas_glyph(
			atlas,
			{ .x = 10, .y = 10, .width = 32, .height = 32 },
			0.0f,
			0.0f,
			0.5f,
			1.0f,
			{ 255, 128, 0, 255 },
			&error
		),
		"draw atlas glyph A"
	);
	check(
		stats,
		render::render_spike_wgpu_add_atlas_glyph(
			atlas,
			{ .x = 60, .y = 10, .width = 32, .height = 32 },
			0.5f,
			0.0f,
			1.0f,
			1.0f,
			{ 255, 128, 0, 255 },
			&error
		),
		"draw atlas glyph B"
	);
	check(stats, render::render_end_frame(&error), "end atlas frame");
	char[] pixels;
	if (!render::render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, &error))
	{
		check(stats, false, "read atlas pixels");
		return;
	}
	defer alloc::free(mem, pixels.ptr);
	check(stats, pixels.len == 120 * 80 * 4, "atlas readback length");
	if (pixels.len != 120 * 80 * 4) return;
	check_pixel(stats, pixels, 120, 80, 20, 20, { 255, 128, 0, 255 }, 3, "atlas glyph A coverage");
	check_pixel(stats, pixels, 120, 80, 70, 20, { 0, 0, 0, 255 }, 1, "atlas glyph B empty cell");
}

fn void test_render_target(Stats* stats)
{
	RenderError error;
	RenderTargetDesc target_desc = {
		.width = 320,
		.height = 240,
		.color_format = RenderPixelFormat.RGBA8,
		.depth_format = RenderPixelFormat.NONE,
		.samples = 1,
	};
	RenderTarget target = render::render_target_create(target_desc, &error);
	check(stats, target != 0, "create render target");
	if (target == 0) return;
	defer render::render_target_destroy(target);
	RenderDrawList list;
	render::render_draw_list_init(&list, mem);
	defer render::render_draw_list_destroy(&list);
	render::render_draw_list_begin(&list, 0, 0);
	render::render_draw_list_rect(&list, { .x = 0, .y = 0, .width = 16, .height = 16 }, { 255, 0, 0, 255 });
	render::render_draw_list_end(&list);
	check(stats, render::render_begin_frame_target(target, { 5, 6, 7, 255 }, &error), "begin target frame");
	check(stats, render::render_submit_draw_list(&list, &error), "submit target list");
	check(stats, render::render_end_frame(&error), "end target frame");
	char[] pixels;
	if (!render::render_target_readback(target, RenderPixelFormat.RGBA8, mem, &pixels, &error))
	{
		check(stats, false, "target readback");
		return;
	}
	defer alloc::free(mem, pixels.ptr);
	check(stats, pixels.len == 320 * 240 * 4, "target readback length");
	if (pixels.len == 320 * 240 * 4)
	{
		check_pixel(stats, pixels, 320, 240, 300, 200, { 5, 6, 7, 255 }, 1, "target clear");
		check_pixel(stats, pixels, 320, 240, 8, 8, { 255, 0, 0, 255 }, 1, "target rect");
	}
	check(stats, render::render_target_resize(target, 160, 120, &error), "resize target");
	check(stats, render::render_begin_frame_target(target, { 1, 2, 3, 255 }, &error), "begin resized target");
	check(stats, render::render_submit_draw_list(&list, &error), "submit resized target list");
	check(stats, render::render_end_frame(&error), "end resized target");
	char[] resized;
	if (!render::render_target_readback(target, RenderPixelFormat.RGBA8, mem, &resized, &error))
	{
		check(stats, false, "resized target readback");
		return;
	}
	defer alloc::free(mem, resized.ptr);
	check(stats, resized.len == 160 * 120 * 4, "resized target length");
	if (resized.len == 160 * 120 * 4)
	{
		check_pixel(stats, resized, 160, 120, 150, 100, { 1, 2, 3, 255 }, 1, "resized clear");
		check_pixel(stats, resized, 160, 120, 4, 4, { 255, 0, 0, 255 }, 1, "resized rect");
	}
	check(stats, render::render_configure_target(200, 150, &error), "resize default target");
	check(stats, render::render_begin_frame({ 9, 8, 7, 255 }, &error), "begin resized default frame");
	check(stats, render::render_submit_draw_list(&list, &error), "submit resized default list");
	check(stats, render::render_end_frame(&error), "end resized default frame");
	char[] defaults;
	if (!render::render_read_pixels(RenderPixelFormat.RGBA8, mem, &defaults, &error))
	{
		check(stats, false, "resized default readback");
		return;
	}
	defer alloc::free(mem, defaults.ptr);
	check(stats, defaults.len == 200 * 150 * 4, "resized default length");
	if (defaults.len == 200 * 150 * 4)
	{
		check_pixel(stats, defaults, 200, 150, 190, 140, { 9, 8, 7, 255 }, 1, "resized default clear");
		check_pixel(stats, defaults, 200, 150, 4, 4, { 255, 0, 0, 255 }, 1, "resized default rect");
	}
}

fn void test_policy_and_gaps(Stats* stats)
{
	RenderError error;
	check(stats, !render::render_texture_destroy(0), "reject zero texture handle");
	RenderTexture mip_texture = render::render_texture_create(
		{
			.width = 4,
			.height = 4,
			.format = RenderPixelFormat.RGBA8,
			.filter_linear = false,
			.clamp_to_edge = true,
			.mip_levels = 2,
			.usage = 0,
		},
		&error
	);
	check(stats, mip_texture == 0 && error.kind == RenderErrorKind.UNSUPPORTED, "reject mipmapped texture");
	RenderTarget depth_target = render::render_target_create(
		{
			.width = 32,
			.height = 32,
			.color_format = RenderPixelFormat.RGBA8,
			.depth_format = RenderPixelFormat.DEPTH24_STENCIL8,
			.samples = 1,
		},
		&error
	);
	check(stats, depth_target == 0 && error.kind == RenderErrorKind.UNSUPPORTED, "reject depth target");
	RenderBuffer buffer = render::render_buffer_create(
		{ .size = 64, .kind = RenderBufferKind.VERTEX, .memory = RenderMemoryKind.DEVICE },
		&error
	);
	check(stats, buffer == 0 && error.kind == RenderErrorKind.UNSUPPORTED, "decline public buffer resource");
}

fn int main()
{
	RenderError error;
	if (!render::render_init_kind(RenderBackendKind.NULL_TEST, &error))
	{
		if (error.kind == RenderErrorKind.UNSUPPORTED)
		{
			io::printfn("webgpu-spike: unavailable: %s", error.message);
			return 77;
		}
		io::printfn("webgpu-spike: error: %s", error.message);
		return 1;
	}
	defer render::render_shutdown();
	RenderDeviceInfo info = render::render_device_info();
	io::printfn(
		"webgpu-spike: backend=%s adapter=%s software=%s max_texture=%d api=%s kind=%s",
		render::render_spike_wgpu_backend_name(),
		render::render_spike_wgpu_adapter_name(),
		render::render_spike_wgpu_software() ? "yes" : "no",
		info.capabilities.max_texture_size,
		info.api_version,
		render::render_backend_name()
	);
	Stats stats;
	check(&stats, info.capabilities.max_texture_size >= 2048, "device max texture size");
	check(
		&stats,
		(info.capabilities.mask
			& (render::RENDER_CAPABILITY_TEXTURES | render::RENDER_CAPABILITY_RENDER_TARGETS
				| render::RENDER_CAPABILITY_OFFSCREEN_CAPTURE))
			== (render::RENDER_CAPABILITY_TEXTURES | render::RENDER_CAPABILITY_RENDER_TARGETS
				| render::RENDER_CAPABILITY_OFFSCREEN_CAPTURE),
		"capability mask"
	);
	test_offscreen_scene(&stats);
	test_textured_quad(&stats);
	test_text_atlas(&stats);
	test_render_target(&stats);
	test_clip_and_line_fidelity(&stats);
	test_policy_and_gaps(&stats);
	if (stats.failed != 0)
	{
		io::printfn("webgpu-spike: FAILED passed=%d failed=%d", stats.passed, stats.failed);
		return 1;
	}
	io::printfn("webgpu-spike: PASS checks=%d", stats.passed);
	return 0;
}