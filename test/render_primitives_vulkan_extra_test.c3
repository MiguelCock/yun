module yun::render @test;

import std::core::mem;
import std::core::mem::alloc;
import std::math;
import std::math::geometry;
import yun::render_material_helpers;
import yun::render_primitives_helpers;
import yun::test_support;

macro bool prim_vx_init(e)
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
	return true;
}

fn void test_render_primitives_vulkan_texture_regions_rotation_tint_and_flip()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!prim_vx_init(&error)) return;
	assert(render_configure_target(96, 64, &error));
	RenderColor red       = { (char)255, (char)0, (char)0, (char)255 };
	RenderColor blue      = { (char)0, (char)0, (char)255, (char)255 };
	RenderTexture texture = render_primitives_helpers::create_two_tone_texture(4, 4, red, blue, &error);
	assert(texture != 0);
	defer (void)render_texture_destroy(texture);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_texture_pro(
		&list,
		texture,
		{ .x = 2.0f, .y = 0.0f, .width = 2.0f, .height = 4.0f },
		{ .x = 4.0f, .y = 4.0f, .width = 16.0f, .height = 16.0f },
		{ 0.0f, 0.0f },
		0.0f,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_texture_pro(
		&list,
		texture,
		{ 0.0f, 0.0f, 0.0f, 0.0f },
		{ .x = 24.0f, .y = 4.0f, .width = 16.0f, .height = 16.0f },
		{ 0.0f, 0.0f },
		0.0f,
		{ (char)128, (char)255, (char)255, (char)255 }
	);
	render_draw_list_texture_pro(
		&list,
		texture,
		{ .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 0.0f },
		{ .x = 64.0f, .y = 20.0f, .width = 12.0f, .height = 8.0f },
		{ 0.0f, 0.0f },
		math::PI * 0.5f,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_texture_pro(
		&list,
		texture,
		{ .x = 0.0f, .y = 0.0f, .width = -4.0f, .height = 4.0f },
		{ .x = 4.0f, .y = 24.0f, .width = 16.0f, .height = 16.0f },
		{ 0.0f, 0.0f },
		0.0f,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, &error));
	defer alloc::free(mem, pixels.ptr);
	assert(render_material_helpers::pixel_matches(pixels, 96, 64, 12, 12, blue, 2));
	assert(render_material_helpers::pixel_matches(
		pixels,
		96,
		64,
		28,
		12,
		{ (char)128, (char)0, (char)0, (char)255 },
		3
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		96,
		64,
		36,
		12,
		{ (char)0, (char)0, (char)255, (char)255 },
		3
	));
	assert(render_material_helpers::pixel_matches(pixels, 96, 64, 61, 22, red, 3));
	assert(render_material_helpers::pixel_matches(pixels, 96, 64, 61, 28, blue, 3));
	assert(render_material_helpers::pixel_matches(pixels, 96, 64, 8, 30, blue, 2));
	assert(render_material_helpers::pixel_matches(pixels, 96, 64, 16, 30, red, 2));
}

fn void test_render_primitives_vulkan_render_target_and_text_integration()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!prim_vx_init(&error)) return;
	RenderTarget target = render_target_create(
		{
			.width = 64,
			.height = 48,
			.color_format = RenderPixelFormat.RGBA8,
			.depth_format = RenderPixelFormat.NONE,
			.samples = 1,
		},
		&error
	);
	assert(target != 0);
	defer (void)render_target_destroy(target);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rounded_rect_ex(
		&list,
		{ .x = 4.0f, .y = 4.0f, .width = 24.0f, .height = 16.0f },
		4.0f,
		4,
		{ (char)0, (char)128, (char)0, (char)255 }
	);
	render_draw_list_triangle(
		&list,
		{ 34.0f, 4.0f },
		{ 46.0f, 22.0f },
		{ 58.0f, 4.0f },
		{ (char)255, (char)0, (char)0, (char)255 }
	);
	render_draw_list_circle_lines(&list, { 16.0f, 36.0f }, 8.0f, { (char)0, (char)255, (char)255, (char)255 });
	render_draw_list_ring_lines(
		&list,
		{ 46.0f, 36.0f },
		3.0f,
		7.0f,
		0.0f,
		math::PI * 2.0f,
		12,
		{ (char)255, (char)255, (char)0, (char)255 }
	);
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &pixels, &error));
	defer alloc::free(mem, pixels.ptr);
	assert(render_material_helpers::pixel_matches(
		pixels,
		64,
		48,
		16,
		12,
		{ (char)0, (char)128, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		64,
		48,
		46,
		8,
		{ (char)255, (char)0, (char)0, (char)255 },
		2
	));
	assert(render_primitives_helpers::count_pixels_matching(
		pixels,
		64,
		48,
		6,
		26,
		26,
		46,
		{ (char)0, (char)255, (char)255, (char)255 },
		40
	) > 10);
	assert(render_primitives_helpers::count_pixels_matching(
		pixels,
		64,
		48,
		36,
		26,
		56,
		46,
		{ (char)255, (char)255, (char)0, (char)255 },
		40
	) > 10);

	RenderFont font = render_font_load({ .atlas_page_size = 128, .max_pages = 2, .max_glyphs = 128 }, &error);
	assert(font != 0);
	defer (void)render_font_destroy(font);
	assert(render_configure_target(96, 48, &error));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rect(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 96.0f, .height = 48.0f },
		{ (char)10, (char)20, (char)30, (char)255 }
	);
	assert(render_draw_text(&list, font, 16, "Hi", 8.0f, 8.0f, { (char)255, (char)255, (char)255, (char)255 }, &error));
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] text_pixels;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &text_pixels, &error));
	defer alloc::free(mem, text_pixels.ptr);
	assert(render_material_helpers::pixel_matches(
		text_pixels,
		96,
		48,
		90,
		40,
		{ (char)10, (char)20, (char)30, (char)255 },
		2
	));
	assert(render_primitives_helpers::count_pixels_matching(
		text_pixels,
		96,
		48,
		8,
		8,
		48,
		28,
		{ (char)255, (char)255, (char)255, (char)255 },
		160
	) > 5);
}

fn void test_render_primitives_vulkan_transforms_mirror_and_degenerate_outlines()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!prim_vx_init(&error)) return;
	assert(render_configure_target(128, 96, &error));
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
	render_draw_list_rect_lines(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 10.0f },
		2.0f,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_rounded_rect_lines(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 10.0f, .height = 10.0f },
		4.0f,
		0.0f,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, &error));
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
		82,
		20,
		{ (char)0, (char)0, (char)255, (char)255 },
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
		40,
		78,
		{ (char)0, (char)255, (char)255, (char)255 },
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
}

fn void test_render_primitives_vulkan_alpha_and_malformed_transform_validation()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!prim_vx_init(&error)) return;
	assert(render_configure_target(64, 48, &error));
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_set_opacity(&list, 0.5f);
	render_draw_list_rect(
		&list,
		{ .x = 8.0f, .y = 8.0f, .width = 16.0f, .height = 16.0f },
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_set_opacity(&list, 1.0f);
	render_draw_list_rect(
		&list,
		{ .x = 32.0f, .y = 8.0f, .width = 16.0f, .height = 16.0f },
		{ (char)255, (char)255, (char)255, (char)128 }
	);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, &error));
	defer alloc::free(mem, pixels.ptr);
	for (int i = 0; i < 2; i++)
	{
		int cx    = i == 0 ? 16 : 40;
		usz index = ((usz)16 * 64 + (usz)cx) * 4;
		for (int c = 0; c < 3; c++)
		{
			int rgb = (int)pixels[index + (usz)c] & 0xFF;
			assert(rgb >= 125 && rgb <= 131);
		}
		int alpha = (int)pixels[index + 3] & 0xFF;
		assert(alpha >= 187 && alpha <= 195);
	}

	float nan_value = math::sqrt(-1.0f);
	for (int mode = 0; mode < 4; mode++)
	{
		render_draw_list_begin(&list, 0, 0);
		render_draw_list_end(&list);
		if (mode == 0)
		{
			list.commands.push(
				{
					.kind = RenderDrawCommandKind.TRANSFORM_PUSH,
					.transform = { .translation = { nan_value, 0.0f } },
				}
			);
			list.commands.push({ .kind = RenderDrawCommandKind.TRANSFORM_POP });
		}
		else if (mode == 1)
		{
			for (int i = 0; i < RENDER_MAX_TRANSFORMS + 1; i++)
			{
				list.commands.push({ .kind = RenderDrawCommandKind.TRANSFORM_PUSH });
			}
			for (int i = 0; i < RENDER_MAX_TRANSFORMS + 1; i++)
			{
				list.commands.push({ .kind = RenderDrawCommandKind.TRANSFORM_POP });
			}
		}
		else if (mode == 2)
		{
			list.commands.push({ .kind = RenderDrawCommandKind.TRANSFORM_POP });
		}
		else
		{
			list.commands.push({ .kind = RenderDrawCommandKind.TRANSFORM_PUSH });
		}
		assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
		assert(!g_render.backend.submit(g_render.backend.ctx, &list, &error));
		assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
		assert(render_end_frame(&error));
	}
}