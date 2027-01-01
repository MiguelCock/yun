module yun::render @test;

import raylib6::rl;
import std::core::mem;
import std::core::mem::alloc;
import yun::render_material_helpers;
import yun::render_primitives_helpers;
import yun::render_text_helpers;
import yun::test_support;

macro bool parity_vk_init(e)
{
	render_shutdown();
	if (!render_init_kind(RenderBackendKind.VULKAN, e))
	{
		if (e.kind == RenderErrorKind.UNSUPPORTED)
		{
			test_support::skip(e.message);
			return false;
		}
		assert(false);
	}
	assert((render_device_info().capabilities.mask & RENDER_CAPABILITY_PRIMITIVES) != 0);
	return true;
}

macro void parity_extra_scene(list, texture)
{
	render_draw_list_begin(list, 0, 0);
	assert(render_draw_list_push_transform(
		list,
		{
			.translation = { 120.0f, 20.0f },
			.scale = { -1.0f, 1.0f },
			.rotation_radians = 0.0f,
		}
	));
	render_draw_list_triangle(
		list,
		{ 0.0f, 0.0f },
		{ 0.0f, 6.0f },
		{ 6.0f, 0.0f },
		{ (char)255, (char)0, (char)0, (char)255 }
	);
	assert(render_draw_list_pop_transform(list));
	assert(render_draw_list_push_transform(
		list,
		{
			.translation = { 120.0f, 40.0f },
			.scale = { -1.0f, 1.0f },
			.rotation_radians = 0.0f,
		}
	));
	render_draw_list_triangle(
		list,
		{ 0.0f, 0.0f },
		{ 6.0f, 0.0f },
		{ 0.0f, 6.0f },
		{ (char)255, (char)0, (char)255, (char)255 }
	);
	assert(render_draw_list_pop_transform(list));
	render_draw_list_texture_pro(
		list,
		texture,
		{ .x = 0.0f, .y = 0.0f, .width = 4.0f, .height = -4.0f },
		{ .x = 8.0f, .y = 8.0f, .width = 16.0f, .height = 16.0f },
		{ 0.0f, 0.0f },
		0.0f,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	RenderColor white = { (char)255, (char)255, (char)255, (char)255 };
	render_draw_list_rect(list, { .x = 24.0f, .y = 64.0f, .width = -12.0f, .height = 8.0f }, white);
	render_draw_list_rect(list, { .x = 40.0f, .y = 64.0f, .width = 12.0f, .height = -8.0f }, white);
	render_draw_list_rounded_rect_ex(list, { .x = 60.0f, .y = 64.0f, .width = -12.0f, .height = 8.0f }, 3.0f, 4, white);
	render_draw_list_rect_lines(list, { .x = 78.0f, .y = 64.0f, .width = -12.0f, .height = 8.0f }, 2.0f, white);
	render_draw_list_rounded_rect_lines(
		list,
		{ .x = 96.0f, .y = 64.0f, .width = -12.0f, .height = 8.0f },
		3.0f,
		2.0f,
		white
	);
	render_draw_list_end(list);
}

macro void parity_extra_check(pixels)
{
	assert(pixels.len == 128 * 96 * 4);
	RenderColor clear   = { (char)0, (char)0, (char)0, (char)255 };
	RenderColor red     = { (char)255, (char)0, (char)0, (char)255 };
	RenderColor magenta = { (char)255, (char)0, (char)255, (char)255 };
	RenderColor blue    = { (char)0, (char)0, (char)255, (char)255 };
	assert(render_material_helpers::pixel_matches(pixels, 128, 96, 118, 22, clear, 0));
	assert(render_material_helpers::pixel_matches(pixels, 128, 96, 118, 42, magenta, 2));
	assert(render_material_helpers::pixel_matches(pixels, 128, 96, 16, 11, blue, 2));
	assert(render_material_helpers::pixel_matches(pixels, 128, 96, 16, 21, red, 2));
	assert(render_primitives_helpers::count_pixels_matching(pixels, 128, 96, 0, 50, 128, 96, clear, 0) == 128 * 46);
}

fn void test_render_primitives_opengl_mirrored_triangle_negative_height_and_dims()
{
	render_shutdown();
	defer render_shutdown();
	if (!render_text_helpers::display_available())
	{
		test_support::skip("OpenGL compatibility primitive parity extra test requires a display");
		return;
	}
	rl::set_trace_log_level(rl::RLTraceLogLevel.ERROR);
	defer rl::set_trace_log_level(rl::RLTraceLogLevel.INFO);
	rl::set_config_flags(rl::RLConfigFlag.WINDOW_HIDDEN);
	rl::init_window(240, 180, "Yun Primitives Parity Extra OpenGL Test");
	if (!rl::is_window_ready())
	{
		test_support::skip("OpenGL window/context is unavailable");
		return;
	}
	defer rl::close_window();
	RenderError error;
	assert(render_init("opengl", true, "", false, &error));
	RenderTarget target = render_target_create(
		{
			.width = 128,
			.height = 96,
			.color_format = RenderPixelFormat.RGBA8,
			.depth_format = RenderPixelFormat.NONE,
			.samples = 1,
		},
		&error
	);
	assert(target != 0);
	RenderTexture texture = render_primitives_helpers::create_vertical_two_tone_texture(
		4,
		4,
		{ (char)255, (char)0, (char)0, (char)255 },
		{ (char)0, (char)0, (char)255, (char)255 },
		&error
	);
	assert(texture != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	parity_extra_scene(&list, texture);
	assert(render_begin_frame_target(target, { 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &pixels, &error));
	defer alloc::free(mem, pixels.ptr);
	parity_extra_check(pixels);
	assert(render_texture_destroy(texture));
	assert(render_target_destroy(target));
}

fn void test_render_primitives_vulkan_mirrored_triangle_negative_height_and_dims()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!parity_vk_init(&error)) return;
	assert(render_configure_target(128, 96, &error));
	RenderTexture texture = render_primitives_helpers::create_vertical_two_tone_texture(
		4,
		4,
		{ (char)255, (char)0, (char)0, (char)255 },
		{ (char)0, (char)0, (char)255, (char)255 },
		&error
	);
	assert(texture != 0);
	defer (void)render_texture_destroy(texture);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	parity_extra_scene(&list, texture);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, &error));
	defer alloc::free(mem, pixels.ptr);
	parity_extra_check(pixels);
}