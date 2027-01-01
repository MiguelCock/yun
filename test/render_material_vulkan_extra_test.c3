module yun::render @test;

import std::collections::list;
import std::core::mem;
import std::core::mem::alloc;
import std::math::geometry;
import yun::render_material_helpers;
import yun::test_support;

macro bool material_vx_init(e)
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

fn void test_render_material_vulkan_gradient_uv_tint_and_transparent_color()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!material_vx_init(&error)) return;
	assert(render_configure_target(64, 48, &error));
	char[16] gradient_pixels = {
		(char)0,
		(char)0,
		(char)0,
		(char)255,
		(char)85,
		(char)85,
		(char)85,
		(char)255,
		(char)170,
		(char)170,
		(char)170,
		(char)255,
		(char)255,
		(char)255,
		(char)255,
		(char)255,
	};
	RenderTexture gradient = render_texture_create(
		{
			.width = 4,
			.height = 1,
			.format = RenderPixelFormat.RGBA8,
			.filter_linear = false,
			.clamp_to_edge = true,
			.mip_levels = 1,
		},
		&error
	);
	assert(gradient != 0);
	assert(render_texture_upload(
		gradient,
		{ .width = 4, .height = 1, .pixels = &gradient_pixels[0], .row_stride = 16 },
		&error
	));
	char[16] palette_pixels = {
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
	RenderTexture palette = render_texture_create(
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
	assert(palette != 0);
	assert(render_texture_upload(
		palette,
		{ .width = 2, .height = 2, .pixels = &palette_pixels[0], .row_stride = 8 },
		&error
	));
	RenderMaterial material = render_material_create(
		{
			.kind = RenderMaterialKind.ROUNDED_SURFACE_CLIP,
			.params = {
				.rect = { .x = 4.0f, .y = 4.0f, .width = 32.0f, .height = 16.0f },
				.radius = 0.0f,
			},
		},
		&error
	);
	assert(material != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor white = { (char)255, (char)255, (char)255, (char)255 };
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, material, gradient, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] gradient_out;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &gradient_out, &error));
	defer alloc::free(mem, gradient_out.ptr);
	int left   = render_material_helpers::pixel_red(gradient_out, 64, 6, 12);
	int middle = render_material_helpers::pixel_red(gradient_out, 64, 18, 12);
	int right  = render_material_helpers::pixel_red(gradient_out, 64, 34, 12);
	assert(left < 40 && middle > 60 && middle < 110 && right > 220);
	assert(left < middle && middle < right);

	assert(render_material_set_params(
		material,
		{
			.rect = { .x = 4.0f, .y = 4.0f, .width = 20.0f, .height = 20.0f },
			.radius = 0.0f,
			.color = { (char)255, (char)255, (char)255, (char)255 },
		},
		&error
	));
	RenderColor tint = { (char)255, (char)128, (char)255, (char)255 };
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, material, palette, tint);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] tint_out;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &tint_out, &error));
	defer alloc::free(mem, tint_out.ptr);
	assert(render_material_helpers::pixel_matches(tint_out, 64, 48, 8, 8, { (char)255, 0, 0, 255 }, 2));
	assert(render_material_helpers::pixel_matches(tint_out, 64, 48, 18, 8, { 0, (char)128, 0, 255 }, 2));
	assert(render_material_helpers::pixel_matches(tint_out, 64, 48, 8, 18, { 0, 0, (char)255, 255 }, 2));
	assert(render_material_helpers::pixel_matches(
		tint_out,
		64,
		48,
		18,
		18,
		{ (char)255, (char)128, (char)255, 255 },
		2
	));

	assert(render_material_set_vec4(material, "color", { 0.5f, 0.5f, 0.5f, 1.0f }, &error));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, material, palette, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] color_out;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &color_out, &error));
	defer alloc::free(mem, color_out.ptr);
	assert(render_material_helpers::pixel_matches(color_out, 64, 48, 8, 8, { (char)128, 0, 0, 255 }, 3));
	assert(render_material_helpers::pixel_matches(color_out, 64, 48, 18, 8, { 0, (char)128, 0, 255 }, 3));
	assert(render_material_helpers::pixel_matches(color_out, 64, 48, 8, 18, { 0, 0, (char)128, 255 }, 3));
	assert(render_material_helpers::pixel_matches(
		color_out,
		64,
		48,
		18,
		18,
		{ (char)128, (char)128, (char)128, 255 },
		3
	));

	assert(render_material_set_vec4(material, "color", { 0.0f, 0.0f, 0.0f, 0.0f }, &error));
	RenderMaterialParams transparent_params;
	assert(render_material_get_params(material, &transparent_params, &error));
	assert(render_material_color_is_zero(transparent_params.color));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, material, palette, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ (char)255, (char)255, (char)255, (char)255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] transparent_out;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &transparent_out, &error));
	defer alloc::free(mem, transparent_out.ptr);
	assert(render_material_helpers::pixel_matches(
		transparent_out,
		64,
		48,
		12,
		12,
		{ (char)255, (char)255, (char)255, (char)255 },
		0
	));
	assert(render_material_destroy(material));
	assert(render_texture_destroy(palette));
	assert(render_texture_destroy(gradient));
}

fn void test_render_material_vulkan_transforms_fade_and_shadow_modes()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!material_vx_init(&error)) return;
	assert(render_configure_target(64, 48, &error));
	RenderTexture texture = render_material_helpers::create_solid_texture(
		32,
		32,
		{ (char)255, (char)0, (char)0, (char)255 },
		&error
	);
	assert(texture != 0);
	RenderMaterial rounded = render_material_create(
		{
			.kind = RenderMaterialKind.ROUNDED_SURFACE_CLIP,
			.params = {
				.rect = { .x = 0.0f, .y = 0.0f, .width = 16.0f, .height = 16.0f },
				.radius = 4.0f,
				.transform = { .translation = { 20.0f, 10.0f } },
			},
		},
		&error
	);
	assert(rounded != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor white = { (char)255, (char)255, (char)255, (char)255 };
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, rounded, texture, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 0 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] translated;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &translated, &error));
	defer alloc::free(mem, translated.ptr);
	assert(render_material_helpers::pixel_matches(translated, 64, 48, 28, 18, { (char)255, 0, 0, 255 }, 1));
	assert(render_material_helpers::pixel_matches(translated, 64, 48, 10, 10, { 0, 0, 0, 0 }, 0));
	assert(render_material_helpers::pixel_matches(translated, 64, 48, 42, 18, { 0, 0, 0, 0 }, 0));
	assert(render_material_destroy(rounded));

	RenderMaterial shadow = render_material_create(
		{
			.kind = RenderMaterialKind.INNER_SHADOW,
			.params = {
				.rect = { .x = 0.0f, .y = 0.0f, .width = 32.0f, .height = 20.0f },
				.radius = 4.0f,
				.color = { 0, 0, 0, (char)255 },
				.fade = 6.0f,
				.transform = { .scale = { 2.0f, 2.0f } },
			},
		},
		&error
	);
	assert(shadow != 0);
	RenderMaterialParams effective;
	assert(render_material_effective(shadow, &effective, &error));
	assert(effective.rect.width == 64.0f && effective.rect.height == 40.0f);
	assert(effective.radius == 8.0f && effective.fade == 12.0f);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_rect(&list, shadow, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ (char)255, (char)255, (char)255, (char)255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] scaled_shadow;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &scaled_shadow, &error));
	defer alloc::free(mem, scaled_shadow.ptr);
	int scaled_edge = render_material_helpers::pixel_red(scaled_shadow, 64, 32, 39);
	int scaled_in   = render_material_helpers::pixel_red(scaled_shadow, 64, 32, 36);
	int scaled_mid  = render_material_helpers::pixel_red(scaled_shadow, 64, 32, 20);
	assert(scaled_edge < 80 && scaled_in < 180 && scaled_in > 20 && scaled_mid == 255);
	assert(render_material_helpers::pixel_matches(scaled_shadow, 64, 48, 32, 20, { 255, 255, 255, 255 }, 0));

	RenderMaterialParams top_params = {
		.rect = { .x = 8.0f, .y = 8.0f, .width = 32.0f, .height = 24.0f },
		.radius = 8.0f,
		.clip_mode = RenderMaterialClipMode.TOP_ONLY,
		.color = { 0, 0, 0, (char)255 },
		.fade = 8.0f,
	};
	assert(render_material_set_params(shadow, top_params, &error));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_rect(&list, shadow, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ (char)255, (char)255, (char)255, (char)255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] top_out;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &top_out, &error));
	defer alloc::free(mem, top_out.ptr);
	assert(render_material_helpers::pixel_matches(top_out, 64, 48, 9, 9, { 255, 255, 255, 255 }, 0));
	assert(render_material_helpers::pixel_red(top_out, 64, 39, 29) < 180);
	top_params.clip_mode = RenderMaterialClipMode.BOTTOM_ONLY;
	assert(render_material_set_params(shadow, top_params, &error));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_rect(&list, shadow, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ (char)255, (char)255, (char)255, (char)255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] bottom_out;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &bottom_out, &error));
	defer alloc::free(mem, bottom_out.ptr);
	assert(render_material_helpers::pixel_matches(bottom_out, 64, 48, 39, 29, { 255, 255, 255, 255 }, 0));
	assert(render_material_helpers::pixel_red(bottom_out, 64, 39, 10) < 180);
	assert(render_material_destroy(shadow));
	assert(render_texture_destroy(texture));
}

fn void test_render_material_vulkan_dpi_clip_contract()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!material_vx_init(&error)) return;
	assert(render_configure_target(64, 48, &error));
	RenderTexture texture = render_material_helpers::create_solid_texture(
		16,
		16,
		{ (char)255, (char)0, (char)0, (char)255 },
		&error
	);
	assert(texture != 0);
	RenderMaterial material = render_material_create(
		{
			.kind = RenderMaterialKind.ROUNDED_SURFACE_CLIP,
			.params = {
				.rect = { .x = 4.0f, .y = 4.0f, .width = 16.0f, .height = 8.0f },
				.transform = { .scale = { 2.0f, 2.0f } },
			},
		},
		&error
	);
	assert(material != 0);
	Rect physical_clip = render_clip_to_physical({ .x = 4.0f, .y = 4.0f, .width = 10.0f, .height = 8.0f }, 2.0f);
	assert(physical_clip.x == 8.0f && physical_clip.y == 8.0f && physical_clip.width == 20.0f
		&& physical_clip.height == 16.0f);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor white = { (char)255, (char)255, (char)255, (char)255 };
	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_list_push_clip(&list, physical_clip));
	render_draw_list_material_texture(&list, material, texture, white);
	assert(render_draw_list_pop_clip(&list));
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 0 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, &error));
	defer alloc::free(mem, pixels.ptr);
	assert(render_material_helpers::pixel_matches(
		pixels,
		64,
		48,
		12,
		12,
		{ (char)255, (char)0, (char)0, (char)255 },
		1
	));
	assert(render_material_helpers::pixel_matches(pixels, 64, 48, 32, 12, { 0, 0, 0, 0 }, 0));
	assert(render_material_destroy(material));
	assert(render_texture_destroy(texture));
}