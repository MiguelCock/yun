module yun::render @test;

import std::core::mem;
import std::core::mem::alloc;
import std::math;
import std::math::geometry;
import yun::render_material_helpers;
import yun::render_primitives_helpers;
import yun::test_support;

macro bool prim_vk_init(e)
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

macro bool prim_vk_capture(RenderDrawList* list, RenderColor clear, char[]* out_pixels)
{
	RenderError error;
	assert(render_begin_frame(clear, &error));
	assert(render_submit_draw_list(list, &error));
	assert(render_end_frame(&error));
	return render_read_pixels(RenderPixelFormat.RGBA8, mem, out_pixels, &error);
}

fn void test_render_primitives_vulkan_rect_rounded_and_outlines()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!prim_vk_init(&error)) return;
	assert(render_configure_target(96, 64, &error));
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
	render_draw_list_rounded_rect_lines(
		&list,
		{ .x = 56.0f, .y = 4.0f, .width = 24.0f, .height = 16.0f },
		6.0f,
		2.0f,
		{ (char)0, (char)0, (char)255, (char)255 }
	);
	render_draw_list_rounded_rect_lines(
		&list,
		{ .x = 4.0f, .y = 28.0f, .width = 24.0f, .height = 16.0f },
		6.0f,
		1.0f,
		{ (char)255, (char)255, (char)0, (char)255 }
	);
	render_draw_list_rect_lines(
		&list,
		{ .x = 32.0f, .y = 28.0f, .width = 20.0f, .height = 12.0f },
		2.0f,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_end(&list);
	char[] pixels;
	assert(prim_vk_capture(&list, { 0, 0, 0, 255 }, &pixels));
	defer alloc::free(mem, pixels.ptr);
	assert(pixels.len == 96 * 64 * 4);
	assert(render_material_helpers::pixel_matches(pixels, 96, 64, 8, 8, { (char)255, (char)0, (char)0, (char)255 }, 2));
	assert(render_material_helpers::pixel_matches(
		pixels,
		96,
		64,
		36,
		12,
		{ (char)0, (char)255, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(pixels, 96, 64, 25, 5, { (char)0, (char)0, (char)0, (char)255 }, 2));
	assert(render_material_helpers::pixel_matches(pixels, 96, 64, 68, 12, { (char)0, (char)0, (char)0, (char)255 }, 2));
	assert(render_primitives_helpers::count_pixels_matching(
		pixels,
		96,
		64,
		54,
		1,
		82,
		9,
		{ (char)0, (char)0, (char)255, (char)255 },
		40
	) > 10);
	assert(render_primitives_helpers::count_pixels_matching(
		pixels,
		96,
		64,
		2,
		26,
		30,
		34,
		{ (char)255, (char)255, (char)0, (char)255 },
		60
	) > 5);
	assert(render_material_helpers::pixel_matches(
		pixels,
		96,
		64,
		42,
		29,
		{ (char)255, (char)255, (char)255, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(pixels, 96, 64, 42, 34, { (char)0, (char)0, (char)0, (char)255 }, 2));
}

fn void test_render_primitives_vulkan_curves_lines_and_triangles()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!prim_vk_init(&error)) return;
	assert(render_configure_target(128, 64, &error));
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_line(&list, { 4.0f, 58.0f }, { 28.0f, 58.0f }, 4.0f, { (char)255, (char)0, (char)0, (char)255 });
	render_draw_list_hairline(&list, { 4.0f, 62.0f }, { 28.0f, 62.0f }, { (char)0, (char)255, (char)0, (char)255 });
	render_draw_list_circle(&list, { 16.0f, 16.0f }, 8.0f, { (char)255, (char)255, (char)0, (char)255 });
	render_draw_list_circle_sector(
		&list,
		{ 44.0f, 16.0f },
		10.0f,
		math::PI,
		2.0f * math::PI,
		12,
		{ (char)0, (char)255, (char)255, (char)255 }
	);
	render_draw_list_circle_lines(&list, { 72.0f, 16.0f }, 8.0f, { (char)255, (char)0, (char)255, (char)255 });
	render_draw_list_ring(
		&list,
		{ 16.0f, 44.0f },
		4.0f,
		9.0f,
		0.0f,
		2.0f * math::PI,
		16,
		{ (char)0, (char)0, (char)255, (char)255 }
	);
	render_draw_list_ring_lines(
		&list,
		{ 44.0f, 44.0f },
		4.0f,
		8.0f,
		0.0f,
		2.0f * math::PI,
		16,
		{ (char)255, (char)128, (char)0, (char)255 }
	);
	render_draw_list_triangle(
		&list,
		{ 64.0f, 52.0f },
		{ 88.0f, 52.0f },
		{ 76.0f, 36.0f },
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_end(&list);
	char[] pixels;
	assert(prim_vk_capture(&list, { 0, 0, 0, 255 }, &pixels));
	defer alloc::free(mem, pixels.ptr);
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		64,
		16,
		58,
		{ (char)255, (char)0, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		64,
		16,
		53,
		{ (char)0, (char)0, (char)0, (char)255 },
		2
	));
	assert(render_primitives_helpers::count_pixels_matching(
		pixels,
		128,
		64,
		4,
		60,
		28,
		64,
		{ (char)0, (char)255, (char)0, (char)255 },
		30
	) > 10);
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		64,
		16,
		16,
		{ (char)255, (char)255, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		64,
		16,
		26,
		{ (char)0, (char)0, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		64,
		44,
		8,
		{ (char)0, (char)255, (char)255, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		64,
		44,
		24,
		{ (char)0, (char)0, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		64,
		40,
		12,
		{ (char)0, (char)255, (char)255, (char)255 },
		2
	));
	assert(render_primitives_helpers::count_pixels_matching(
		pixels,
		128,
		64,
		62,
		6,
		82,
		26,
		{ (char)255, (char)0, (char)255, (char)255 },
		40
	) > 20);
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		64,
		72,
		16,
		{ (char)0, (char)0, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		64,
		22,
		44,
		{ (char)0, (char)0, (char)255, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		64,
		16,
		44,
		{ (char)0, (char)0, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		64,
		28,
		44,
		{ (char)0, (char)0, (char)0, (char)255 },
		2
	));
	assert(render_primitives_helpers::count_pixels_matching(
		pixels,
		128,
		64,
		34,
		34,
		54,
		54,
		{ (char)255, (char)128, (char)0, (char)255 },
		50
	) > 20);
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		64,
		44,
		44,
		{ (char)0, (char)0, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		64,
		76,
		48,
		{ (char)255, (char)255, (char)255, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		128,
		64,
		64,
		36,
		{ (char)0, (char)0, (char)0, (char)255 },
		2
	));
}

fn void test_render_primitives_vulkan_quads_opacity_transform_and_clip()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!prim_vk_init(&error)) return;
	assert(render_configure_target(96, 64, &error));
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rect_gradient(
		&list,
		{ .x = 4.0f, .y = 4.0f, .width = 24.0f, .height = 16.0f },
		{ (char)255, (char)0, (char)0, (char)255 },
		{ (char)0, (char)255, (char)0, (char)255 },
		{ (char)0, (char)0, (char)255, (char)255 },
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	RenderQuad[2] quads = {
		{
			.positions = { { 36.0f, 4.0f }, { 36.0f, 12.0f }, { 44.0f, 12.0f }, { 44.0f, 4.0f } },
			.colors = {
				{ (char)255, (char)0, (char)0, (char)255 },
				{ (char)255, (char)0, (char)0, (char)255 },
				{ (char)255, (char)0, (char)0, (char)255 },
				{ (char)255, (char)0, (char)0, (char)255 },
			},
		},
		{
			.positions = { { 48.0f, 4.0f }, { 48.0f, 12.0f }, { 56.0f, 12.0f }, { 56.0f, 4.0f } },
			.colors = {
				{ (char)0, (char)255, (char)0, (char)255 },
				{ (char)0, (char)255, (char)0, (char)255 },
				{ (char)0, (char)255, (char)0, (char)255 },
				{ (char)0, (char)255, (char)0, (char)255 },
			},
		},
	};
	render_draw_list_quads(&list, quads[..]);
	render_draw_list_set_opacity(&list, 0.5f);
	render_draw_list_rect(
		&list,
		{ .x = 64.0f, .y = 4.0f, .width = 12.0f, .height = 12.0f },
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_set_opacity(&list, 1.0f);
	assert(render_draw_list_push_transform(
		&list,
		{
			.translation = { 80.0f, 4.0f },
			.scale = { 2.0f, 2.0f },
			.rotation_radians = 0.0f,
		}
	));
	render_draw_list_rect(&list, { .width = 8.0f, .height = 8.0f }, { (char)255, (char)0, (char)0, (char)255 });
	assert(render_draw_list_pop_transform(&list));
	assert(render_draw_list_push_camera(
		&list,
		{
			.offset = { 16.0f, 44.0f },
			.target = { 0.0f, 0.0f },
			.rotation_radians = 0.0f,
			.zoom = 2.0f,
		}
	));
	render_draw_list_rect(&list, { .width = 8.0f, .height = 4.0f }, { (char)0, (char)0, (char)255, (char)255 });
	assert(render_draw_list_pop_transform(&list));
	assert(render_draw_list_push_transform(
		&list,
		{
			.translation = { 80.0f, 40.0f },
			.scale = { 1.0f, 1.0f },
			.rotation_radians = math::PI * 0.5f,
		}
	));
	render_draw_list_rect(&list, { .width = 8.0f, .height = 4.0f }, { (char)255, (char)0, (char)0, (char)255 });
	assert(render_draw_list_pop_transform(&list));
	assert(render_draw_list_push_clip(&list, { .x = 4.0f, .y = 36.0f, .width = 12.0f, .height = 12.0f }));
	render_draw_list_circle(&list, { 10.0f, 42.0f }, 8.0f, { (char)255, (char)255, (char)0, (char)255 });
	assert(render_draw_list_pop_clip(&list));
	render_draw_list_end(&list);
	char[] pixels;
	assert(prim_vk_capture(&list, { 0, 0, 0, 255 }, &pixels));
	defer alloc::free(mem, pixels.ptr);
	sz red_index = ((sz)5 * 96 + 5) * 4;
	assert(((int)pixels[red_index] & 0xFF) > 170);
	assert(((int)pixels[red_index + 1] & 0xFF) < 60);
	assert(((int)pixels[red_index + 2] & 0xFF) < 60);
	sz green_index = ((sz)18 * 96 + 5) * 4;
	assert(((int)pixels[green_index + 1] & 0xFF) > 170);
	sz blue_index = ((sz)18 * 96 + 26) * 4;
	assert(((int)pixels[blue_index + 2] & 0xFF) > 170);
	sz white_index = ((sz)5 * 96 + 27) * 4;
	assert(((int)pixels[white_index] & 0xFF) > 150);
	assert(((int)pixels[white_index + 1] & 0xFF) > 150);
	assert(((int)pixels[white_index + 2] & 0xFF) > 150);
	assert(render_material_helpers::pixel_matches(
		pixels,
		96,
		64,
		40,
		8,
		{ (char)255, (char)0, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		96,
		64,
		52,
		8,
		{ (char)0, (char)255, (char)0, (char)255 },
		2
	));
	sz opacity_index  = ((sz)10 * 96 + 70) * 4;
	int opacity_value = (int)pixels[opacity_index] & 0xFF;
	int alpha_value   = (int)pixels[opacity_index + 3] & 0xFF;
	assert(opacity_value >= 122 && opacity_value <= 132 && alpha_value >= 185 && alpha_value <= 198);
	assert(render_material_helpers::pixel_matches(
		pixels,
		96,
		64,
		88,
		12,
		{ (char)255, (char)0, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		96,
		64,
		24,
		48,
		{ (char)0, (char)0, (char)255, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		96,
		64,
		8,
		40,
		{ (char)255, (char)255, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(pixels, 96, 64, 18, 42, { (char)0, (char)0, (char)0, (char)255 }, 2));
}