module yun::render;

import std::core::mem;
import std::core::mem::alloc;
import std::math;
import std::math::geometry;

fn bool render_smoke_primitive_pixel_matches(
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
	usz index = ((usz)y * (usz)width + (usz)x) * 4;
	if (index + 3 >= pixels.len) return false;
	for (int channel = 0; channel < 4; channel++)
	{
		int actual = (int)pixels[index + (usz)channel] & 0xFF;
		int wanted = (int)expected[channel] & 0xFF;
		int diff   = actual - wanted;
		if (diff < 0) diff = -diff;
		if (diff > tolerance) return false;
	}
	return true;
}

fn int render_smoke_primitive_count_color(
	char[] pixels,
	int width,
	int height,
	int x0,
	int y0,
	int x1,
	int y1,
	RenderColor expected,
	int tolerance
)
{
	int count = 0;
	for (int y = y0; y < y1; y++)
	{
		for (int x = x0; x < x1; x++)
		{
			if (render_smoke_primitive_pixel_matches(pixels, width, height, x, y, expected, tolerance)) count++;
		}
	}
	return count;
}

fn bool render_smoke_vulkan_primitive_checks(RenderError* error)
{
	if (!render_configure_target(96, 64, error)) return false;
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rect(
		&list,
		{ .x = 4.0f, .y = 4.0f, .width = 16.0f, .height = 12.0f },
		{ (char)255, (char)0, (char)0, (char)255 }
	);
	render_draw_list_rounded_rect_ex(
		&list,
		{ .x = 24.0f, .y = 4.0f, .width = 24.0f, .height = 16.0f },
		6.0f,
		4,
		{ (char)0, (char)255, (char)0, (char)255 }
	);
	render_draw_list_circle(&list, { 44.0f, 44.0f }, 8.0f, { (char)255, (char)255, (char)0, (char)255 });
	render_draw_list_triangle(
		&list,
		{ 64.0f, 32.0f },
		{ 76.0f, 48.0f },
		{ 88.0f, 32.0f },
		{ (char)0, (char)0, (char)255, (char)255 }
	);
	render_draw_list_hairline(&list, { 64.0f, 56.0f }, { 88.0f, 56.0f }, { (char)255, (char)0, (char)255, (char)255 });
	render_draw_list_circle_lines(&list, { 16.0f, 48.0f }, 8.0f, { (char)0, (char)255, (char)255, (char)255 });
	render_draw_list_ring_lines(
		&list,
		{ 76.0f, 20.0f },
		4.0f,
		7.0f,
		0.0f,
		math::PI * 2.0f,
		16,
		{ (char)255, (char)128, (char)0, (char)255 }
	);
	render_draw_list_end(&list);
	if (!render_begin_frame(
		{ 0, 0, 0, 255 },
		error
	) || !render_submit_draw_list(&list, error) || !render_end_frame(error)) return false;
	char[] pixels;
	if (!render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, error)) return false;
	defer alloc::free(mem, pixels.ptr);
	bool ok = pixels.len == 96 * 64 * 4;
	if (ok) ok = render_smoke_primitive_pixel_matches(
		pixels,
		96,
		64,
		8,
		8,
		{ (char)255, (char)0, (char)0, (char)255 },
		2
	);
	if (ok) ok = render_smoke_primitive_pixel_matches(
		pixels,
		96,
		64,
		36,
		12,
		{ (char)0, (char)255, (char)0, (char)255 },
		2
	);
	if (ok) ok = render_smoke_primitive_pixel_matches(
		pixels,
		96,
		64,
		44,
		44,
		{ (char)255, (char)255, (char)0, (char)255 },
		2
	);
	if (ok) ok = render_smoke_primitive_pixel_matches(
		pixels,
		96,
		64,
		76,
		40,
		{ (char)0, (char)0, (char)255, (char)255 },
		2
	);
	if (ok) ok = render_smoke_primitive_count_color(
		pixels,
		96,
		64,
		64,
		54,
		88,
		59,
		{ (char)255, (char)0, (char)255, (char)255 },
		40
	) > 5;
	if (ok) ok = render_smoke_primitive_count_color(
		pixels,
		96,
		64,
		6,
		38,
		26,
		58,
		{ (char)0, (char)255, (char)255, (char)255 },
		40
	) > 10;
	if (ok) ok = render_smoke_primitive_count_color(
		pixels,
		96,
		64,
		66,
		10,
		86,
		30,
		{ (char)255, (char)128, (char)0, (char)255 },
		50
	) > 10;
	if (!ok) render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "offscreen primitive pixel check failed");
	if (!render_configure_target(64, 48, error)) return false;
	return ok;
}

fn bool render_smoke_opengl_primitive_checks(RenderError* error)
{
	RenderTarget target = render_target_create(
		{
			.width = 64,
			.height = 48,
			.color_format = RenderPixelFormat.RGBA8,
			.depth_format = RenderPixelFormat.NONE,
			.samples = 1,
		},
		error
	);
	if (target == 0) return false;
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rect(
		&list,
		{ .x = 2.0f, .y = 2.0f, .width = 10.0f, .height = 8.0f },
		{ (char)255, (char)0, (char)0, (char)255 }
	);
	render_draw_list_rounded_rect_ex(
		&list,
		{ .x = 16.0f, .y = 2.0f, .width = 16.0f, .height = 12.0f },
		4.0f,
		4,
		{ (char)0, (char)255, (char)0, (char)255 }
	);
	render_draw_list_circle(&list, { 12.0f, 32.0f }, 7.0f, { (char)255, (char)255, (char)0, (char)255 });
	render_draw_list_triangle(
		&list,
		{ 34.0f, 24.0f },
		{ 46.0f, 40.0f },
		{ 58.0f, 24.0f },
		{ (char)0, (char)0, (char)255, (char)255 }
	);
	render_draw_list_circle_lines(&list, { 12.0f, 32.0f }, 6.0f, { (char)0, (char)255, (char)255, (char)255 });
	render_draw_list_end(&list);
	if (!render_begin_frame_target(
		target,
		{ 0, 0, 0, 255 },
		error
	) || !render_submit_draw_list(&list, error) || !render_end_frame(error)) return false;
	char[] pixels;
	if (!render_target_readback(target, RenderPixelFormat.RGBA8, mem, &pixels, error))
	{
		(void)render_target_destroy(target);
		return false;
	}
	bool ok = pixels.len == 64 * 48 * 4;
	if (ok) ok = render_smoke_primitive_pixel_matches(
		pixels,
		64,
		48,
		4,
		4,
		{ (char)255, (char)0, (char)0, (char)255 },
		2
	);
	if (ok) ok = render_smoke_primitive_pixel_matches(
		pixels,
		64,
		48,
		24,
		8,
		{ (char)0, (char)255, (char)0, (char)255 },
		2
	);
	if (ok) ok = render_smoke_primitive_pixel_matches(
		pixels,
		64,
		48,
		12,
		32,
		{ (char)255, (char)255, (char)0, (char)255 },
		2
	);
	if (ok) ok = render_smoke_primitive_pixel_matches(
		pixels,
		64,
		48,
		46,
		32,
		{ (char)0, (char)0, (char)255, (char)255 },
		2
	);
	if (ok) ok = render_smoke_primitive_count_color(
		pixels,
		64,
		48,
		4,
		24,
		22,
		42,
		{ (char)0, (char)255, (char)255, (char)255 },
		60
	) > 5;
	alloc::free(mem, pixels.ptr);
	if (!ok) render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "OpenGL primitive pixel check failed");
	if (!render_target_destroy(target)) return false;
	return ok;
}

fn void render_smoke_window_primitives(RenderDrawList* list, int width, int height)
{
	if (width < 64 || height < 48) return;
	float cx = (float)width * 0.86f;
	float cy = (float)height * 0.45f;
	float r  = math::max(2.0f, (float)math::min(width, height) * 0.04f);
	render_draw_list_circle(list, { cx, cy }, r, { (char)255, (char)255, (char)0, (char)255 });
	render_draw_list_triangle(
		list,
		{ (float)width * 0.78f, (float)height * 0.72f },
		{ (float)width * 0.90f, (float)height * 0.72f },
		{ (float)width * 0.84f, (float)height * 0.60f },
		{ (char)160, (char)80, (char)255, (char)255 }
	);
	render_draw_list_hairline(
		list,
		{ (float)width * 0.76f, (float)height * 0.54f },
		{ (float)width * 0.94f, (float)height * 0.54f },
		{ (char)255, (char)0, (char)255, (char)255 }
	);
	render_draw_list_circle_lines(
		list,
		{ (float)width * 0.14f, (float)height * 0.5f },
		r,
		{ (char)0, (char)255, (char)255, (char)255 }
	);
}

fn bool render_smoke_window_line_primitives_check(char[] pixels, int width, int height)
{
	if (width < 64 || height < 48) return true;
	float r    = math::max(2.0f, (float)math::min(width, height) * 0.04f);
	int hair_y = (int)((float)height * 0.54f);
	int x0     = (int)((float)width * 0.75f);
	int x1     = (int)((float)width * 0.95f);
	int magenta = render_smoke_primitive_count_color(
		pixels,
		width,
		height,
		x0,
		hair_y - 2,
		x1,
		hair_y + 3,
		{ (char)255, (char)0, (char)255, (char)255 },
		60
	);
	if (magenta < 2) return false;
	int cx     = (int)((float)width * 0.14f);
	int cy     = (int)((float)height * 0.5f);
	int radius = (int)r + 3;
	int cyan = render_smoke_primitive_count_color(
		pixels,
		width,
		height,
		cx - radius,
		cy - radius,
		cx + radius + 1,
		cy + radius + 1,
		{ (char)0, (char)255, (char)255, (char)255 },
		60
	);
	return cyan >= 2;
}