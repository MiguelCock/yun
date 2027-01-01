module yun::render_glass_helpers;

import raylib6::rl;
import std::core::mem;
import std::core::mem::alloc;
import std::math::geometry;
import yun::render;
import yun::render_text_helpers;
import yun::test_support;

fn RenderTexture create_split_texture(int width, int height, RenderError* error)
{
	RenderTexture texture = render::render_texture_create(
		{
			.width = width,
			.height = height,
			.format = render::RenderPixelFormat.RGBA8,
			.filter_linear = false,
			.clamp_to_edge = true,
			.mip_levels = 1,
		},
		error
	);
	if (texture == 0) return 0;
	usz bytes     = (usz)width * (usz)height * 4;
	char[] pixels = alloc::alloc_array(mem, char, (sz)bytes);
	defer alloc::free(mem, pixels.ptr);
	for (int y = 0; y < height; y++)
	{
		for (int x = 0; x < width; x++)
		{
			usz offset = ((usz)y * (usz)width + (usz)x) * 4;
			bool left  = x < width / 2;
			pixels[offset] = (char)(left ? 255 : 0);
			pixels[offset + 1] = 0;
			pixels[offset + 2] = (char)(left ? 0 : 255);
			pixels[offset + 3] = (char)255;
		}
	}
	RenderTextureUpload upload = {
		.x = 0,
		.y = 0,
		.width = width,
		.height = height,
		.pixels = pixels.ptr,
		.row_stride = (usz)width * 4,
	};
	if (!render::render_texture_upload(texture, upload, error))
	{
		(void)render::render_texture_destroy(texture);
		return 0;
	}
	return texture;
}

fn RenderTexture create_quadrant_texture(int width, int height, RenderError* error)
{
	RenderTexture texture = render::render_texture_create(
		{
			.width = width,
			.height = height,
			.format = render::RenderPixelFormat.RGBA8,
			.filter_linear = false,
			.clamp_to_edge = true,
			.mip_levels = 1,
		},
		error
	);
	if (texture == 0) return 0;
	usz bytes     = (usz)width * (usz)height * 4;
	char[] pixels = alloc::alloc_array(mem, char, (sz)bytes);
	defer alloc::free(mem, pixels.ptr);
	for (int y = 0; y < height; y++)
	{
		for (int x = 0; x < width; x++)
		{
			usz offset = ((usz)y * (usz)width + (usz)x) * 4;
			bool left  = x < width / 2;
			bool top   = y < height / 2;
			if (left && top)
			{
				pixels[offset] = (char)255;
				pixels[offset + 1] = 0;
				pixels[offset + 2] = 0;
			}
			else if (!left && top)
			{
				pixels[offset] = 0;
				pixels[offset + 1] = (char)255;
				pixels[offset + 2] = 0;
			}
			else if (left && !top)
			{
				pixels[offset] = 0;
				pixels[offset + 1] = 0;
				pixels[offset + 2] = (char)255;
			}
			else
			{
				pixels[offset] = (char)255;
				pixels[offset + 1] = (char)255;
				pixels[offset + 2] = (char)255;
			}
			pixels[offset + 3] = (char)255;
		}
	}
	RenderTextureUpload upload = {
		.x = 0,
		.y = 0,
		.width = width,
		.height = height,
		.pixels = pixels.ptr,
		.row_stride = (usz)width * 4,
	};
	if (!render::render_texture_upload(texture, upload, error))
	{
		(void)render::render_texture_destroy(texture);
		return 0;
	}
	return texture;
}

fn RenderTexture create_checker_texture(int width, int height, RenderError* error)
{
	RenderTexture texture = render::render_texture_create(
		{
			.width = width,
			.height = height,
			.format = render::RenderPixelFormat.RGBA8,
			.filter_linear = false,
			.clamp_to_edge = true,
			.mip_levels = 1,
		},
		error
	);
	if (texture == 0) return 0;
	usz bytes     = (usz)width * (usz)height * 4;
	char[] pixels = alloc::alloc_array(mem, char, (sz)bytes);
	defer alloc::free(mem, pixels.ptr);
	for (int y = 0; y < height; y++)
	{
		for (int x = 0; x < width; x++)
		{
			usz offset = ((usz)y * (usz)width + (usz)x) * 4;
			char v     = (char)(((x + y) & 1) == 0 ? 255 : 0);
			pixels[offset] = v;
			pixels[offset + 1] = v;
			pixels[offset + 2] = v;
			pixels[offset + 3] = (char)255;
		}
	}
	RenderTextureUpload upload = {
		.x = 0,
		.y = 0,
		.width = width,
		.height = height,
		.pixels = pixels.ptr,
		.row_stride = (usz)width * 4,
	};
	if (!render::render_texture_upload(texture, upload, error))
	{
		(void)render::render_texture_destroy(texture);
		return 0;
	}
	return texture;
}

fn int channel(char[] pixels, int width, int x, int y, int channel_index)
{
	if (width <= 0 || x < 0 || y < 0) return -1;
	usz index = ((usz)y * (usz)width + (usz)x) * 4 + (usz)channel_index;
	if (index >= pixels.len) return -1;
	return (int)pixels[index] & 0xFF;
}

fn bool pixel_matches(char[] pixels, int width, int height, int x, int y, RenderColor expected, int tolerance)
{
	if (width <= 0 || height <= 0 || x < 0 || y < 0 || x >= width || y >= height) return false;
	usz index = ((usz)y * (usz)width + (usz)x) * 4;
	if (index + 3 >= pixels.len) return false;
	for (int c = 0; c < 4; c++)
	{
		int actual = (int)pixels[index + (usz)c] & 0xFF;
		int wanted = (int)expected[c] & 0xFF;
		int diff   = actual - wanted;
		if (diff < 0) diff = -diff;
		if (diff > tolerance) return false;
	}
	return true;
}

fn int pixel_difference(char[] pixels, int width, int x0, int y0, int x1, int y1)
{
	int total = 0;
	for (int c = 0; c < 3; c++)
	{
		int a = channel(pixels, width, x0, y0, c);
		int b = channel(pixels, width, x1, y1, c);
		int d = a - b;
		if (d < 0) d = -d;
		total += d;
	}
	return total;
}

fn RenderMaterial create_glass_material(
	render::RenderMaterialKind kind,
	render::RenderMaterialParams params,
	RenderError* error
)
{
	return render::render_material_create({ .kind = kind, .params = params }, error);
}

fn bool glass_opengl_begin(RenderError* error, bool hidden)
{
	render::render_shutdown();
	if (!render_text_helpers::display_available())
	{
		test_support::skip("OpenGL compatibility glass test requires a display");
		return false;
	}
	rl::set_trace_log_level(rl::RLTraceLogLevel.ERROR);
	if (hidden) rl::set_config_flags(rl::RLConfigFlag.WINDOW_HIDDEN);
	rl::init_window(640, 480, "Yun Glass OpenGL Test");
	if (!rl::is_window_ready())
	{
		rl::set_trace_log_level(rl::RLTraceLogLevel.INFO);
		test_support::skip("OpenGL window/context is unavailable");
		return false;
	}
	assert(render::render_init("opengl", true, "", false, error));
	RenderDeviceInfo info = render::render_device_info();
	assert((info.capabilities.mask & render::RENDER_CAPABILITY_GLASS) != 0);
	return true;
}

fn void glass_opengl_end()
{
	render::render_shutdown();
	rl::set_trace_log_level(rl::RLTraceLogLevel.INFO);
	rl::close_window();
}

fn bool glass_opengl_render_material(
	RenderTarget target,
	RenderMaterial material,
	RenderTexture texture,
	RenderColor clear,
	Allocator allocator,
	char[]* out_pixels,
	RenderError* error
)
{
	RenderDrawList list;
	render::render_draw_list_init(&list, mem);
	defer render::render_draw_list_destroy(&list);
	RenderColor white = { (char)255, (char)255, (char)255, (char)255 };
	render::render_draw_list_begin(&list, 0, 0);
	if (texture != 0)
	{
		render::render_draw_list_material_texture(&list, material, texture, white);
	}
	else
	{
		render::render_draw_list_material_rect(&list, material, white);
	}
	render::render_draw_list_end(&list);
	if (!render::render_begin_frame_target(target, clear, error)) return false;
	if (!render::render_submit_draw_list(&list, error))
	{
		RenderError saved = error != null ? *error : (RenderError) { };
		(void)render::render_end_frame(null);
		if (error != null) *error = saved;
		return false;
	}
	if (!render::render_end_frame(error)) return false;
	return render::render_target_readback(target, render::RenderPixelFormat.RGBA8, allocator, out_pixels, error);
}

fn bool glass_render_material_offscreen(
	RenderMaterial material,
	RenderTexture texture,
	RenderColor clear,
	Allocator allocator,
	char[]* out_pixels,
	RenderError* error
)
{
	RenderDrawList list;
	render::render_draw_list_init(&list, mem);
	defer render::render_draw_list_destroy(&list);
	RenderColor white = { (char)255, (char)255, (char)255, (char)255 };
	render::render_draw_list_begin(&list, 0, 0);
	if (texture != 0)
	{
		render::render_draw_list_material_texture(&list, material, texture, white);
	}
	else
	{
		render::render_draw_list_material_rect(&list, material, white);
	}
	render::render_draw_list_end(&list);
	if (!render::render_begin_frame(clear, error)) return false;
	if (!render::render_submit_draw_list(&list, error))
	{
		RenderError saved = error != null ? *error : (RenderError) { };
		(void)render::render_end_frame(null);
		if (error != null) *error = saved;
		return false;
	}
	if (!render::render_end_frame(error)) return false;
	return render::render_read_pixels(render::RenderPixelFormat.RGBA8, allocator, out_pixels, error);
}

fn bool glass_vulkan_begin(RenderError* error)
{
	render::render_shutdown();
	if (!render::render_init_kind(render::RenderBackendKind.VULKAN, error))
	{
		if (error.kind == render::RenderErrorKind.UNSUPPORTED)
		{
			test_support::skip(error.message);
			return false;
		}
		test_support::fail("unexpected Vulkan initialization failure");
		return false;
	}
	assert((render::render_device_info().capabilities.mask & render::RENDER_CAPABILITY_GLASS) != 0);
	return true;
}

fn RLColor image_pixel(RLImage image, int x, int y)
{
	RLColor color = { 0, 0, 0, 0 };
	if (image.data == null || image.width <= 0 || image.height <= 0 || x < 0 || y < 0 || x >= image.width
		|| y >= image.height) return color;
	usz index  = ((usz)y * (usz)image.width + (usz)x) * 4;
	char* data = (char*)image.data;
	for (int i = 0; i < 4; i++) color[i] = data[index + (usz)i];
	return color;
}

fn bool color_near(RLColor actual, RLColor expected, int tolerance)
{
	for (int i = 0; i < 3; i++)
	{
		int difference = ((int)actual[i] & 0xFF) - ((int)expected[i] & 0xFF);
		if (difference < 0) difference = -difference;
		if (difference > tolerance) return false;
	}
	return true;
}

fn RLImage capture_screen()
{
	rl::gl_draw_render_batch_active();
	return rl::load_image_from_screen();
}
const RLColor GLASS_PIXEL_RED     = { (char)220, (char)20, (char)20, (char)255 };
const RLColor GLASS_PIXEL_GREEN   = { (char)20, (char)220, (char)20, (char)255 };
const RLColor GLASS_PIXEL_BLUE    = { (char)20, (char)20, (char)220, (char)255 };
const RLColor GLASS_PIXEL_YELLOW  = { (char)220, (char)220, (char)20, (char)255 };
const RLColor GLASS_PIXEL_CYAN    = { (char)20, (char)220, (char)220, (char)255 };
const RLColor GLASS_PIXEL_MAGENTA = { (char)220, (char)20, (char)220, (char)255 };

fn RenderGlassParams glass_pixel_params(Rect rect, float blur, float refraction, float edge)
{
	return {
		.rect = rect,
		.radius = 0.0f,
		.blur_radius = blur,
		.refraction = refraction,
		.edge_highlight = edge,
		.tint = { 0, 0, 0, 0 },
		.edge_color = { 0, 0, 0, 0 },
	};
}

fn void draw_quadrant_backdrop()
{
	rl::draw_rectangle_rec({ .x = 0.0f, .y = 0.0f, .width = 320.0f, .height = 240.0f }, GLASS_PIXEL_RED);
	rl::draw_rectangle_rec({ .x = 320.0f, .y = 0.0f, .width = 320.0f, .height = 240.0f }, GLASS_PIXEL_GREEN);
	rl::draw_rectangle_rec({ .x = 0.0f, .y = 240.0f, .width = 320.0f, .height = 240.0f }, GLASS_PIXEL_BLUE);
	rl::draw_rectangle_rec({ .x = 320.0f, .y = 240.0f, .width = 320.0f, .height = 240.0f }, GLASS_PIXEL_YELLOW);
}