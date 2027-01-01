module yun::render @test;

import raylib6::rl;
import std::core::mem;
import std::core::mem::alloc;
import std::math;
import std::math::geometry;
import yun::render_material_helpers;
import yun::render_primitives_helpers;
import yun::render_text_helpers;
import yun::test_support;

fn void test_render_primitives_opengl_transforms_rotation_nonuniform_nested_and_mirror()
{
	render_shutdown();
	defer render_shutdown();
	if (!render_text_helpers::display_available())
	{
		test_support::skip("OpenGL compatibility primitive transform test requires a display");
		return;
	}
	rl::set_trace_log_level(rl::RLTraceLogLevel.ERROR);
	defer rl::set_trace_log_level(rl::RLTraceLogLevel.INFO);
	rl::set_config_flags(rl::RLConfigFlag.WINDOW_HIDDEN);
	rl::init_window(240, 180, "Yun Primitives OpenGL Extra Test");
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
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_list_push_transform(
		&list,
		{
			.translation = { 40.0f, 30.0f },
			.scale = { 2.0f, 1.0f },
			.rotation_radians = math::PI * 0.5f,
		}
	));
	render_draw_list_rect(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 10.0f, .height = 6.0f },
		{ (char)255, (char)0, (char)0, (char)255 }
	);
	assert(render_draw_list_pop_transform(&list));
	assert(render_draw_list_push_transform(
		&list,
		{ .translation = { 80.0f, 10.0f }, .scale = { 2.0f, 2.0f }, .rotation_radians = 0.0f }
	));
	assert(render_draw_list_push_transform(
		&list,
		{
			.translation = { 2.0f, 3.0f },
			.scale = { 1.0f, 1.0f },
			.rotation_radians = math::PI * 0.5f,
		}
	));
	render_draw_list_rect(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 4.0f, .height = 2.0f },
		{ (char)0, (char)0, (char)255, (char)255 }
	);
	assert(render_draw_list_pop_transform(&list));
	assert(render_draw_list_pop_transform(&list));
	assert(render_draw_list_push_transform(
		&list,
		{ .translation = { 20.0f, 80.0f }, .scale = { -2.0f, 1.0f }, .rotation_radians = 0.0f }
	));
	render_draw_list_rect(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 8.0f, .height = 6.0f },
		{ (char)0, (char)255, (char)0, (char)255 }
	);
	assert(render_draw_list_pop_transform(&list));
	assert(render_draw_list_push_transform(
		&list,
		{ .translation = { 50.0f, 70.0f }, .scale = { -1.0f, 1.0f }, .rotation_radians = 0.0f }
	));
	render_draw_list_rounded_rect_ex(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 20.0f, .height = 16.0f },
		6.0f,
		4,
		{ (char)0, (char)255, (char)255, (char)255 }
	);
	assert(render_draw_list_pop_transform(&list));
	assert(render_draw_list_push_transform(
		&list,
		{ .translation = { 100.0f, 75.0f }, .scale = { -1.0f, 1.0f }, .rotation_radians = 0.0f }
	));
	render_draw_list_circle(&list, { 10.0f, 0.0f }, 6.0f, { (char)255, (char)255, (char)0, (char)255 });
	assert(render_draw_list_pop_transform(&list));
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &pixels, &error));
	defer alloc::free(mem, pixels.ptr);
	assert(pixels.len == 128 * 96 * 4);
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		96,
		37,
		40,
		{ (char)255, (char)0, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		96,
		42,
		40,
		{ (char)0, (char)0, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		96,
		32,
		40,
		{ (char)0, (char)0, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		96,
		82,
		20,
		{ (char)0, (char)0, (char)255, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		96,
		86,
		20,
		{ (char)0, (char)0, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		96,
		12,
		83,
		{ (char)0, (char)255, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		96,
		22,
		83,
		{ (char)0, (char)0, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		96,
		40,
		78,
		{ (char)0, (char)255, (char)255, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		96,
		56,
		78,
		{ (char)0, (char)0, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		96,
		90,
		75,
		{ (char)255, (char)255, (char)0, (char)255 },
		2
	));
	assert(render_target_destroy(target));
}

fn void test_render_primitives_opengl_adaptive_segments_texture_flip_text_material_opacity()
{
	render_shutdown();
	defer render_shutdown();
	if (!render_text_helpers::display_available())
	{
		test_support::skip("OpenGL compatibility primitive extra test requires a display");
		return;
	}
	rl::set_trace_log_level(rl::RLTraceLogLevel.ERROR);
	defer rl::set_trace_log_level(rl::RLTraceLogLevel.INFO);
	rl::set_config_flags(rl::RLConfigFlag.WINDOW_HIDDEN);
	rl::init_window(240, 180, "Yun Primitives OpenGL Extra Test");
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
	RenderTexture texture = render_primitives_helpers::create_two_tone_texture(
		4,
		4,
		{ (char)255, (char)0, (char)0, (char)255 },
		{ (char)0, (char)0, (char)255, (char)255 },
		&error
	);
	assert(texture != 0);
	RenderTexture material_texture = render_material_helpers::create_solid_texture(
		8,
		8,
		{ (char)255, (char)255, (char)255, (char)255 },
		&error
	);
	assert(material_texture != 0);
	RenderMaterial material = render_material_create(
		{
			.kind = RenderMaterialKind.ROUNDED_SURFACE_CLIP,
			.params = {
				.rect = { .x = 70.0f, .y = 60.0f, .width = 32.0f, .height = 24.0f },
				.radius = 6.0f,
				.clip_mode = RenderMaterialClipMode.FULL,
			},
		},
		&error
	);
	assert(material != 0);
	RenderFont font = render_font_load({ .atlas_page_size = 128, .max_pages = 2, .max_glyphs = 128 }, &error);
	assert(font != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rounded_rect_ex(
		&list,
		{ .x = 4.0f, .y = 4.0f, .width = 24.0f, .height = 16.0f },
		7.0f,
		0,
		{ (char)255, (char)0, (char)0, (char)255 }
	);
	render_draw_list_rounded_rect_ex(
		&list,
		{ .x = 36.0f, .y = 4.0f, .width = 24.0f, .height = 16.0f },
		7.0f,
		2,
		{ (char)255, (char)0, (char)0, (char)255 }
	);
	render_draw_list_rounded_rect_ex(
		&list,
		{ .x = 68.0f, .y = 4.0f, .width = 24.0f, .height = 16.0f },
		7.0f,
		4,
		{ (char)0, (char)0, (char)255, (char)255 }
	);
	render_draw_list_texture_pro(
		&list,
		texture,
		{ .x = 0.0f, .y = 0.0f, .width = -4.0f, .height = 4.0f },
		{ .x = 4.0f, .y = 28.0f, .width = 24.0f, .height = 24.0f },
		{ 0.0f, 0.0f },
		0.0f,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_rect_lines(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 10.0f },
		2.0f,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_rounded_rect_lines(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 10.0f },
		4.0f,
		2.0f,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_rect(
		&list,
		{ .x = 112.0f, .y = 40.0f, .width = -12.0f, .height = 8.0f },
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_rect(
		&list,
		{ .x = 112.0f, .y = 52.0f, .width = 12.0f, .height = -8.0f },
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_rounded_rect_ex(
		&list,
		{ .x = 112.0f, .y = 40.0f, .width = -12.0f, .height = 8.0f },
		3.0f,
		4,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_rect_lines(
		&list,
		{ .x = 112.0f, .y = 40.0f, .width = -12.0f, .height = 8.0f },
		2.0f,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_rounded_rect_lines(
		&list,
		{ .x = 112.0f, .y = 52.0f, .width = -12.0f, .height = 8.0f },
		3.0f,
		2.0f,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_set_opacity(&list, 0.5f);
	assert(render_draw_text(
		&list,
		font,
		16,
		"H",
		44.0f,
		34.0f,
		{ (char)255, (char)255, (char)255, (char)255 },
		&error
	));
	render_draw_list_material_texture(
		&list,
		material,
		material_texture,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_set_opacity(&list, 1.0f);
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &pixels, &error));
	defer alloc::free(mem, pixels.ptr);
	assert(pixels.len == 128 * 96 * 4);
	assert(render_primitives_helpers::count_pixels_matching(
		pixels,
		128,
		96,
		96,
		24,
		128,
		60,
		{ (char)0, (char)0, (char)0, (char)255 },
		0
	) == 32 * 36);
	RenderColor red  = { (char)255, (char)0, (char)0, (char)255 };
	RenderColor blue = { (char)0, (char)0, (char)255, (char)255 };
	int red0         = render_primitives_helpers::count_pixels_matching(pixels, 128, 96, 4, 4, 28, 20, red, 2);
	int red2         = render_primitives_helpers::count_pixels_matching(pixels, 128, 96, 36, 4, 60, 20, red, 2);
	int blue4        = render_primitives_helpers::count_pixels_matching(pixels, 128, 96, 68, 4, 92, 20, blue, 2);
	assert(red0 > 100 && red0 == red2 && red2 < blue4);
	for (int y = 4; y < 20; y++)
	{
		for (int x = 4; x < 28; x++)
		{
			usz left  = ((usz)y * 128 + (usz)x) * 4;
			usz right = ((usz)y * 128 + (usz)(x + 32)) * 4;
			for (int c = 0; c < 4; c++) assert(pixels[left + (usz)c] == pixels[right + (usz)c]);
		}
	}
	assert(render_material_helpers::pixel_matches(pixels, 128, 96, 8, 40, blue, 2));
	assert(render_material_helpers::pixel_matches(pixels, 128, 96, 20, 40, red, 2));
	int text_max = 0;
	for (int y = 32; y < 54; y++)
	{
		for (int x = 40; x < 68; x++)
		{
			usz index = ((usz)y * 128 + (usz)x) * 4;
			for (int c = 0; c < 3; c++)
			{
				int value = (int)pixels[index + (usz)c] & 0xFF;
				if (value > text_max) text_max = value;
			}
		}
	}
	assert(text_max >= 80 && text_max <= 165);
	int material_value = (int)pixels[((usz)72 * 128 + (usz)86) * 4] & 0xFF;
	assert(material_value >= 110 && material_value <= 145);
	int material_alpha = (int)pixels[((usz)72 * 128 + (usz)86) * 4 + 3] & 0xFF;
	assert(material_alpha >= 185 && material_alpha <= 198);
	RenderDrawList malformed;
	render_draw_list_init(&malformed, mem);
	float nan_value = math::sqrt(-1.0f);
	for (int mode = 0; mode < 4; mode++)
	{
		render_draw_list_begin(&malformed, 0, 0);
		render_draw_list_end(&malformed);
		if (mode == 0)
		{
			malformed.commands.push(
				{
					.kind = RenderDrawCommandKind.TRANSFORM_PUSH,
					.transform = { .translation = { nan_value, 0.0f } },
				}
			);
			malformed.commands.push({ .kind = RenderDrawCommandKind.TRANSFORM_POP });
		}
		else if (mode == 1)
		{
			for (int i = 0; i < RENDER_MAX_TRANSFORMS + 1; i++)
			{
				malformed.commands.push({ .kind = RenderDrawCommandKind.TRANSFORM_PUSH });
			}
			for (int i = 0; i < RENDER_MAX_TRANSFORMS + 1; i++)
			{
				malformed.commands.push({ .kind = RenderDrawCommandKind.TRANSFORM_POP });
			}
		}
		else if (mode == 2)
		{
			malformed.commands.push({ .kind = RenderDrawCommandKind.TRANSFORM_POP });
		}
		else
		{
			malformed.commands.push({ .kind = RenderDrawCommandKind.TRANSFORM_PUSH });
		}
		assert(render_begin_frame_target(target, { 0, 0, 0, 255 }, &error));
		assert(!g_render.backend.submit(g_render.backend.ctx, &malformed, &error));
		assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
		assert(render_end_frame(&error));
	}
	render_draw_list_destroy(&malformed);
	assert(render_material_destroy(material));
	assert(render_font_destroy(font));
	assert(render_texture_destroy(material_texture));
	assert(render_texture_destroy(texture));
	assert(render_target_destroy(target));
}