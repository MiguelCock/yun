module yun::render;

import std::core::mem::alloc;
import std::gfx;
import std::io;
import std::math;
import std::thread;
import std::time;
import std::time::clock;

const long RENDER_SMOKE_WINDOW_TIME_MS      = 1500;
const int RENDER_SMOKE_WINDOW_MAX_FRAMES    = 2000;
const int RENDER_SMOKE_WINDOW_MIN_DIMENSION = 16;

fn int render_smoke_offscreen_main()
{
	RenderError error;
	if (!render_init_kind(RenderBackendKind.VULKAN, &error))
	{
		io::printfn("render smoke: unavailable: %s", error.message);
		return 1;
	}
	defer render_shutdown();
	if (!render_configure_target(64, 48, &error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	if (!render_begin_frame({ 10, 20, 30, 255 }, &error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rect(&list, { .x = 0.0f, .y = 0.0f, .width = 16.0f, .height = 16.0f }, { 255, 0, 0, 255 });
	render_draw_list_push_clip(&list, { .x = 16.0f, .y = 8.0f, .width = 16.0f, .height = 16.0f });
	render_draw_list_rect(&list, { .x = 24.0f, .y = 8.0f, .width = 16.0f, .height = 16.0f }, { 0, 255, 0, 255 });
	render_draw_list_pop_clip(&list);
	render_draw_list_end(&list);
	if (!render_submit_draw_list(&list, &error) || !render_end_frame(&error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	char[] pixels;
	if (!render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, &error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	defer alloc::free(mem, pixels.ptr);
	bool ok = pixels.len == 64 * 48 * 4;
	if (ok)
	{
		int clear_index   = (44 * 64 + 60) * 4;
		int red_index     = (4 * 64 + 4) * 4;
		int green_index   = (12 * 64 + 28) * 4;
		int clipped_index = (12 * 64 + 34) * 4;
		ok = ((int)pixels[clear_index] & 0xFF) == 10 && ((int)pixels[clear_index + 1] & 0xFF) == 20
			&& ((int)pixels[clear_index + 2] & 0xFF) == 30
			&& ((int)pixels[red_index] & 0xFF) == 255
			&& ((int)pixels[red_index + 1] & 0xFF) == 0
			&& ((int)pixels[green_index] & 0xFF) == 0
			&& ((int)pixels[green_index + 1] & 0xFF) == 255
			&& ((int)pixels[clipped_index] & 0xFF) == 10
			&& ((int)pixels[clipped_index + 1] & 0xFF) == 20
			&& ((int)pixels[clipped_index + 2] & 0xFF) == 30;
	}
	if (!ok)
	{
		io::printn("render smoke: error: readback pixel check failed");
		return 1;
	}
	if (!render_smoke_vulkan_material_checks(&error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	if (!render_smoke_vulkan_primitive_checks(&error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	RenderDeviceInfo info = render_device_info();
	io::printfn(
		"render smoke: backend=%s offscreen=%dx%d software=%s pixels=ok",
		render_backend_name(),
		64,
		48,
		info.software ? "yes" : "no"
	);
	return 0;
}

fn void render_smoke_window_scene(
	RenderDrawList* list,
	RenderFont font,
	RenderMaterial shadow_material,
	int width,
	int height
)
{
	float w              = (float)width;
	float h              = (float)height;
	float line_thickness = math::max(1.0f, h * 0.03f);
	float shadow_x       = w * 0.62f;
	float shadow_y       = h * 0.04f;
	float shadow_w       = w * 0.25f;
	float shadow_h       = h * 0.18f;
	RenderError material_error;
	(void)render_material_set_params(
		shadow_material,
		{
			.rect = { .x = shadow_x, .y = shadow_y, .width = shadow_w, .height = shadow_h },
			.radius = math::max(1.0f, math::min(shadow_w, shadow_h) * 0.2f),
			.color = { 0, 0, 0, (char)200 },
			.fade = math::max(4.0f, shadow_h * 0.4f),
		},
		&material_error
	);
	render_draw_list_begin(list, 0, 0);
	render_draw_list_rect(list, { .x = 0.0f, .y = 0.0f, .width = w * 0.25f, .height = h * 0.25f }, { 255, 0, 0, 255 });
	render_draw_list_push_clip(list, { .x = w * 0.25f, .y = h * 0.125f, .width = w * 0.25f, .height = h * 0.25f });
	render_draw_list_rect(
		list,
		{ .x = w * 0.375f, .y = h * 0.125f, .width = w * 0.25f, .height = h * 0.25f },
		{ 0, 255, 0, 255 }
	);
	render_draw_list_pop_clip(list);
	render_draw_list_line(list, { w * 0.5f, h * 0.75f }, { w * 0.75f, h * 0.75f }, line_thickness, { 0, 0, 255, 255 });
	render_draw_list_rect_lines(
		list,
		{ .x = w * 0.125f, .y = h * 0.625f, .width = w * 0.25f, .height = h * 0.25f },
		3.0f,
		{ 255, 255, 0, 255 }
	);
	render_draw_text(list, font, 16, "yun", w * 0.5f, h * 0.4f, { 255, 255, 255, 255 });
	render_draw_list_material_rect(list, shadow_material, { 255, 255, 255, 255 });
	render_smoke_window_primitives(list, width, height);
	render_draw_list_end(list);
}

fn bool render_smoke_window_pixel_matches(char[] pixels, int width, int x, int y, RenderColor expected, int tolerance)
{
	if (width <= 0 || x < 0 || y < 0) return false;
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

fn bool render_smoke_window_check_pixels(char[] pixels, int width, int height)
{
	if (width < 16 || height < 16) return false;
	const int TOLERANCE = 2;
	if (!render_smoke_window_pixel_matches(
		pixels,
		width,
		width - 2,
		height - 2,
		{ 10, 20, 30, 255 },
		TOLERANCE
	)) return false;
	if (!render_smoke_window_pixel_matches(
		pixels,
		width,
		width / 8,
		height / 8,
		{ 255, 0, 0, 255 },
		TOLERANCE
	)) return false;
	if (!render_smoke_window_pixel_matches(
		pixels,
		width,
		(width * 7) / 16,
		height / 4,
		{ 0, 255, 0, 255 },
		TOLERANCE
	)) return false;
	if (!render_smoke_window_pixel_matches(
		pixels,
		width,
		(width * 9) / 16,
		height / 4,
		{ 10, 20, 30, 255 },
		TOLERANCE
	)) return false;
	if (!render_smoke_window_pixel_matches(
		pixels,
		width,
		(width * 5) / 8,
		(int)((float)height * 0.75f),
		{ 0, 0, 255, 255 },
		TOLERANCE
	)) return false;
	if (!render_smoke_window_pixel_matches(
		pixels,
		width,
		width / 4,
		(int)((float)height * 0.625f) + 1,
		{ 255, 255, 0, 255 },
		TOLERANCE
	)) return false;
	bool text_ink = false;
	int text_x    = width / 2;
	int text_y    = (int)((float)height * 0.4f);
	for (int y = text_y; y < text_y + 20 && y < height && !text_ink; y++)
	{
		for (int x = text_x; x < text_x + 48 && x < width; x++)
		{
			sz index = ((sz)y * (sz)width + (sz)x) * 4;
			int r    = (int)pixels[index] & 0xFF;
			int g    = (int)pixels[index + 1] & 0xFF;
			int b    = (int)pixels[index + 2] & 0xFF;
			if (r > 120 && g > 120 && b > 120)
			{
				text_ink = true;
				break;
			}
		}
	}
	if (!text_ink) return false;
	if (width >= 96 && height >= 64)
	{
		float shadow_x = (float)width * 0.62f;
		float shadow_y = (float)height * 0.04f;
		float shadow_w = (float)width * 0.25f;
		float shadow_h = (float)height * 0.18f;
		int sx         = (int)(shadow_x + shadow_w * 0.5f);
		int top_y      = (int)(shadow_y + math::max(1.0f, shadow_h * 0.08f));
		int bottom_y   = (int)(shadow_y + shadow_h) - 2;
		if (sx < 0 || sx >= width || top_y < 0 || top_y >= height || bottom_y < 0 || bottom_y >= height)
		{
			return false;
		}
		if (!render_smoke_window_pixel_matches(pixels, width, sx, top_y, { 10, 20, 30, 255 }, TOLERANCE))
		{
			return false;
		}
		sz bottom_index = ((sz)bottom_y * (sz)width + (sz)sx) * 4;
		if (bottom_index + 3 >= pixels.len) return false;
		int bottom_r = (int)pixels[bottom_index] & 0xFF;
		int bottom_g = (int)pixels[bottom_index + 1] & 0xFF;
		int bottom_b = (int)pixels[bottom_index + 2] & 0xFF;
		int bottom_a = (int)pixels[bottom_index + 3] & 0xFF;
		if (!(bottom_r <= 7 && bottom_g <= 14 && bottom_b <= 22 && bottom_a >= 180)) return false;
	}
	return render_smoke_window_line_primitives_check(pixels, width, height);
}

fn void render_smoke_surface_changed(void* userdata, RenderSurfaceInfo info)
{
	if (userdata == null) return;
	*((RenderSurfaceInfo*)userdata) = info;
}

fn bool render_smoke_verify_offscreen_scene(RenderError* error)
{
	if (!render_init_kind(RenderBackendKind.VULKAN, error)) return false;
	defer render_shutdown();
	if (!render_configure_target(320, 240, error)) return false;
	RenderFont font = render_font_load({ .atlas_page_size = 128, .max_pages = 1, .max_glyphs = 32 }, error);
	if (font == 0) return false;
	defer render_font_destroy(font);
	RenderGlyph glyph;
	if (!render_font_glyph_ex(font, 16, 'y', &glyph, error)) return false;
	RenderMaterial shadow_material = render_material_create(
		{
			.kind = RenderMaterialKind.INNER_SHADOW,
			.params = {
				.rect = { .x = 200.0f, .y = 10.0f, .width = 80.0f, .height = 40.0f },
				.radius = 8.0f,
				.color = { 0, 0, 0, (char)180 },
				.fade = 16.0f,
			},
		},
		error
	);
	if (shadow_material == 0) return false;
	defer render_material_destroy(shadow_material);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_smoke_window_scene(&list, font, shadow_material, 320, 240);
	if (!render_begin_frame(
		{ 10, 20, 30, 255 },
		error
	) || !render_submit_draw_list(&list, error) || !render_end_frame(error)) return false;
	char[] pixels;
	if (!render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, error)) return false;
	defer alloc::free(mem, pixels.ptr);
	if (!render_smoke_window_check_pixels(pixels, 320, 240))
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "windowed smoke offscreen scene pixel check failed");
		return false;
	}
	return true;
}

fn int render_smoke_windowed_main()
{
	RenderError error;
	if (!render_platform_init(&error))
	{
		io::printfn("render smoke: unavailable: %s", error.message);
		return 1;
	}
	defer render_platform_shutdown();
	GfxWindow* window;
	if (!render_platform_create_window(&window, "Yun Vulkan Smoke", 320, 240, &error))
	{
		io::printfn("render smoke: unavailable: %s", error.message);
		return 1;
	}
	defer render_platform_destroy_window(window);
	if (!render_init_kind_windowed(RenderBackendKind.VULKAN, (void*)window, &error))
	{
		if (error.kind == RenderErrorKind.UNSUPPORTED)
		{
			io::printfn("render smoke: unavailable: %s", error.message);
		}
		else
		{
			io::printfn("render smoke: error: %s", error.message);
		}
		return 1;
	}
	defer render_shutdown();
	RenderFont font = render_font_load({ .atlas_page_size = 128, .max_pages = 1, .max_glyphs = 32 }, &error);
	if (font == 0)
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	defer render_font_destroy(font);
	RenderGlyph glyph;
	if (!render_font_glyph_ex(font, 16, 'y', &glyph, &error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	RenderMaterial shadow_material = render_material_create(
		{
			.kind = RenderMaterialKind.INNER_SHADOW,
			.params = {
				.rect = { .x = 200.0f, .y = 10.0f, .width = 80.0f, .height = 40.0f },
				.radius = 8.0f,
				.color = { 0, 0, 0, (char)180 },
				.fade = 16.0f,
			},
		},
		&error
	);
	if (shadow_material == 0)
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	defer render_material_destroy(shadow_material);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderSurfaceInfo surface;
	if (!render_platform_query_surface((void*)window, &surface, &error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	Clock start = clock::now();
	int frames  = 0;
	while (frames < RENDER_SMOKE_WINDOW_MAX_FRAMES && (clock::now() - start).to_ms() < RENDER_SMOKE_WINDOW_TIME_MS)
	{
		RenderPlatformEventState events;
		RenderSurfaceInfo observed_surface = surface;
		if (!render_platform_poll(window, &events, &render_smoke_surface_changed, &observed_surface, &error))
		{
			io::printfn("render smoke: error: %s", error.message);
			return 1;
		}
		if (events.should_close) break;
		surface = events.surface_changed ? observed_surface : events.surface;
		if (surface.width < RENDER_SMOKE_WINDOW_MIN_DIMENSION || surface.height < RENDER_SMOKE_WINDOW_MIN_DIMENSION)
		{
			thread::sleep_ms(5);
			continue;
		}
		if (!render_configure_surface(surface, &error))
		{
			io::printfn("render smoke: error: %s", error.message);
			return 1;
		}
		RenderPresentationInfo current = render_presentation_info();
		render_smoke_window_scene(&list, font, shadow_material, current.width, current.height);
		if (!render_begin_frame({ 10, 20, 30, 255 }, &error) || !render_submit_draw_list(&list, &error))
		{
			io::printfn("render smoke: error: %s", error.message);
			return 1;
		}
		if (!render_end_frame(&error))
		{
			if (error.kind == RenderErrorKind.DEFERRED) continue;
			io::printfn("render smoke: error: %s", error.message);
			return 1;
		}
		frames++;
	}
	RenderPresentationInfo info = render_presentation_info();
	RenderDeviceInfo device     = render_device_info();
	String backend_name         = render_backend_name();
	if (!info.windowed || info.frames_presented == 0 || info.width <= 0 || info.height <= 0
		|| info.swapchain_images == 0)
	{
		io::printfn(
			"render smoke: error: no frame was presented (presented=%d images=%d rendered=%d)",
			info.frames_presented,
			info.swapchain_images,
			frames
		);
		return 1;
	}
	bool window_pixels_checked = false;
	if (info.readback_available)
	{
		char[] pixels;
		if (!render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, &error))
		{
			if (error.kind != RenderErrorKind.INVALID_ARGUMENT)
			{
				io::printfn("render smoke: error: %s", error.message);
				return 1;
			}
		}
		else
		{
			bool matches = render_smoke_window_check_pixels(pixels, info.width, info.height);
			alloc::free(mem, pixels.ptr);
			if (!matches)
			{
				io::printfn(
					"render smoke: error: windowed readback pixel check failed (%dx%d)",
					info.width,
					info.height
				);
				return 1;
			}
			window_pixels_checked = true;
		}
	}
	bool offscreen_pixels_checked = false;
	if (!window_pixels_checked)
	{
		render_shutdown();
		if (!render_smoke_verify_offscreen_scene(&error))
		{
			io::printfn("render smoke: error: %s", error.message);
			return 1;
		}
		offscreen_pixels_checked = true;
	}
	String readback_mode = window_pixels_checked ? "ok" : (offscreen_pixels_checked ? "offscreen-only" : "unavailable");
	io::printfn(
		"render smoke: backend=%s window=%dx%d logical=%dx%d scale=%.2f frames=%d presented=%d images=%d recreations=%d out_of_date=%d suboptimal=%d readback=%s software=%s",
		backend_name,
		info.width,
		info.height,
		info.logical_width,
		info.logical_height,
		info.scale,
		frames,
		info.frames_presented,
		info.swapchain_images,
		info.swapchain_recreations,
		info.out_of_date_count,
		info.suboptimal_count,
		readback_mode,
		device.software ? "yes" : "no"
	);
	return 0;
}