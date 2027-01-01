module yun::render @test;

import std::core::mem::alloc;
import yun::render_material_helpers;
import yun::test_support;

macro bool material_vulkan_init(e)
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
	assert((render_device_info().capabilities.mask & RENDER_CAPABILITY_MATERIALS) != 0);
	return true;
}

fn void test_render_material_vulkan_rounded_clip_pixels_and_clip_stack()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!material_vulkan_init(&error)) return;
	assert(render_configure_target(64, 48, &error));
	RenderTexture texture = render_material_helpers::create_solid_texture(
		32,
		32,
		{ (char)255, (char)0, (char)0, (char)255 },
		&error
	);
	assert(texture != 0);
	RenderMaterial material = render_material_create(
		{
			.kind = RenderMaterialKind.ROUNDED_SURFACE_CLIP,
			.params = {
				.rect = { .x = 8.0f, .y = 8.0f, .width = 32.0f, .height = 32.0f },
				.radius = 12.0f,
				.clip_mode = RenderMaterialClipMode.FULL,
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
	render_draw_list_material_texture(&list, material, texture, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 0 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, &error));
	defer alloc::free(mem, pixels.ptr);
	assert(pixels.len == 64 * 48 * 4);
	assert(render_material_helpers::pixel_matches(
		pixels,
		64,
		48,
		24,
		24,
		{ (char)255, (char)0, (char)0, (char)255 },
		1
	));
	int red_count = 0;
	for (int y = 0; y < 48; y++)
	{
		for (int x = 0; x < 64; x++)
		{
			if (render_material_helpers::pixel_red(pixels, 64, x, y) >= 250) red_count++;
		}
	}
	assert(red_count >= 700 && red_count < 32 * 32);
	assert(render_material_helpers::pixel_matches(pixels, 64, 48, 9, 9, { (char)0, (char)0, (char)0, (char)0 }, 0));
	assert(render_material_helpers::pixel_matches(
		pixels,
		64,
		48,
		8,
		24,
		{ (char)255, (char)0, (char)0, (char)255 },
		1
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		64,
		48,
		24,
		8,
		{ (char)255, (char)0, (char)0, (char)255 },
		1
	));
	assert(render_material_helpers::pixel_matches(pixels, 64, 48, 40, 24, { (char)0, (char)0, (char)0, (char)0 }, 0));
	assert(render_material_helpers::pixel_matches(pixels, 64, 48, 50, 40, { (char)0, (char)0, (char)0, (char)0 }, 0));

	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_list_push_clip(&list, { .x = 8.0f, .y = 8.0f, .width = 12.0f, .height = 32.0f }));
	render_draw_list_material_texture(&list, material, texture, white);
	assert(render_draw_list_pop_clip(&list));
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 0 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] clipped;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &clipped, &error));
	defer alloc::free(mem, clipped.ptr);
	assert(render_material_helpers::pixel_matches(
		clipped,
		64,
		48,
		12,
		24,
		{ (char)255, (char)0, (char)0, (char)255 },
		1
	));
	assert(render_material_helpers::pixel_matches(clipped, 64, 48, 30, 24, { (char)0, (char)0, (char)0, (char)0 }, 0));

	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_list_push_clip(&list, { .x = 100.0f, .y = 100.0f, .width = 10.0f, .height = 10.0f }));
	render_draw_list_material_texture(&list, material, texture, white);
	assert(render_draw_list_pop_clip(&list));
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 0 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] empty_pixels;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &empty_pixels, &error));
	defer alloc::free(mem, empty_pixels.ptr);
	assert(render_material_helpers::pixel_matches(
		empty_pixels,
		64,
		48,
		24,
		24,
		{ (char)0, (char)0, (char)0, (char)0 },
		0
	));
	assert(render_material_destroy(material));
	assert(render_texture_destroy(texture));
	RenderMaterialDiagnostics diagnostics = render_material_diagnostics();
	assert(diagnostics.created == 1 && diagnostics.destroyed == 1 && diagnostics.draws == 2 && diagnostics.active == 0);
}

fn void test_render_material_vulkan_rounded_clip_modes()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!material_vulkan_init(&error)) return;
	assert(render_configure_target(64, 48, &error));
	RenderTexture texture = render_material_helpers::create_solid_texture(
		32,
		32,
		{ (char)0, (char)255, (char)0, (char)255 },
		&error
	);
	assert(texture != 0);
	RenderMaterial top = render_material_create(
		{
			.kind = RenderMaterialKind.ROUNDED_SURFACE_CLIP,
			.params = {
				.rect = { .x = 8.0f, .y = 8.0f, .width = 32.0f, .height = 24.0f },
				.radius = 8.0f,
				.clip_mode = RenderMaterialClipMode.TOP_ONLY,
			},
		},
		&error
	);
	RenderMaterial bottom = render_material_create(
		{
			.kind = RenderMaterialKind.ROUNDED_SURFACE_CLIP,
			.params = {
				.rect = { .x = 8.0f, .y = 8.0f, .width = 32.0f, .height = 24.0f },
				.radius = 8.0f,
				.clip_mode = RenderMaterialClipMode.BOTTOM_ONLY,
			},
		},
		&error
	);
	assert(top != 0 && bottom != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor white = { (char)255, (char)255, (char)255, (char)255 };
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, top, texture, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 0 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] top_pixels;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &top_pixels, &error));
	defer alloc::free(mem, top_pixels.ptr);
	assert(render_material_helpers::pixel_matches(top_pixels, 64, 48, 9, 9, { (char)0, (char)0, (char)0, (char)0 }, 0));
	assert(render_material_helpers::pixel_matches(
		top_pixels,
		64,
		48,
		9,
		29,
		{ (char)0, (char)255, (char)0, (char)255 },
		1
	));
	assert(render_material_helpers::pixel_matches(
		top_pixels,
		64,
		48,
		24,
		31,
		{ (char)0, (char)255, (char)0, (char)255 },
		1
	));

	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, bottom, texture, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 0 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] bottom_pixels;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &bottom_pixels, &error));
	defer alloc::free(mem, bottom_pixels.ptr);
	assert(render_material_helpers::pixel_matches(
		bottom_pixels,
		64,
		48,
		9,
		10,
		{ (char)0, (char)255, (char)0, (char)255 },
		1
	));
	assert(render_material_helpers::pixel_matches(
		bottom_pixels,
		64,
		48,
		9,
		29,
		{ (char)0, (char)0, (char)0, (char)0 },
		0
	));
	assert(render_material_helpers::pixel_matches(
		bottom_pixels,
		64,
		48,
		24,
		8,
		{ (char)0, (char)255, (char)0, (char)255 },
		1
	));
	assert(render_material_destroy(top) && render_material_destroy(bottom));
	assert(render_texture_destroy(texture));
}

fn void test_render_material_vulkan_inner_shadow_gradient_and_clip()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!material_vulkan_init(&error)) return;
	assert(render_configure_target(64, 48, &error));
	RenderMaterial shadow = render_material_create(
		{
			.kind = RenderMaterialKind.INNER_SHADOW,
			.params = {
				.rect = { .x = 8.0f, .y = 8.0f, .width = 48.0f, .height = 32.0f },
				.radius = 6.0f,
				.color = { (char)0, (char)0, (char)0, (char)255 },
				.fade = 12.0f,
			},
		},
		&error
	);
	assert(shadow != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor white = { (char)255, (char)255, (char)255, (char)255 };
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_rect(&list, shadow, white);
	render_draw_list_end(&list);
	assert(render_begin_frame({ (char)255, (char)255, (char)255, (char)255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, &error));
	defer alloc::free(mem, pixels.ptr);
	int bottom_edge = render_material_helpers::pixel_red(pixels, 64, 32, 39);
	int near_edge   = render_material_helpers::pixel_red(pixels, 64, 32, 37);
	int inward      = render_material_helpers::pixel_red(pixels, 64, 32, 33);
	int center      = render_material_helpers::pixel_red(pixels, 64, 32, 24);
	int right_edge  = render_material_helpers::pixel_red(pixels, 64, 55, 24);
	int top_edge    = render_material_helpers::pixel_red(pixels, 64, 32, 8);
	int corner      = render_material_helpers::pixel_red(pixels, 64, 9, 39);
	assert(bottom_edge < near_edge && near_edge < inward && inward < center);
	assert(bottom_edge < 80 && center == 255 && top_edge == 255 && corner == 255);
	assert(right_edge < 90);
	assert(render_material_helpers::pixel_matches(
		pixels,
		64,
		48,
		9,
		24,
		{ (char)255, (char)255, (char)255, (char)255 },
		0
	));

	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_list_push_clip(&list, { .x = 32.0f, .y = 0.0f, .width = 32.0f, .height = 48.0f }));
	render_draw_list_material_rect(&list, shadow, white);
	assert(render_draw_list_pop_clip(&list));
	render_draw_list_end(&list);
	assert(render_begin_frame({ (char)255, (char)255, (char)255, (char)255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] clipped;
	assert(render_read_pixels(RenderPixelFormat.RGBA8, mem, &clipped, &error));
	defer alloc::free(mem, clipped.ptr);
	assert(render_material_helpers::pixel_matches(
		clipped,
		64,
		48,
		20,
		39,
		{ (char)255, (char)255, (char)255, (char)255 },
		0
	));
	assert(render_material_helpers::pixel_red(clipped, 64, 40, 39) < 80);
	assert(render_material_destroy(shadow));
}

fn void test_render_material_vulkan_target_resize_and_handles()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!material_vulkan_init(&error)) return;
	RenderTexture texture = render_material_helpers::create_solid_texture(
		32,
		32,
		{ (char)255, (char)0, (char)0, (char)255 },
		&error
	);
	assert(texture != 0);
	RenderTexture unuploaded = render_texture_create(
		{ .width = 2, .height = 2, .format = RenderPixelFormat.RGBA8, .usage = RENDER_TEXTURE_USAGE_SAMPLED },
		&error
	);
	RenderTexture transfer_only = render_texture_create(
		{
			.width = 2,
			.height = 2,
			.format = RenderPixelFormat.RGBA8,
			.usage = RENDER_TEXTURE_USAGE_TRANSFER_DST | RENDER_TEXTURE_USAGE_TRANSFER_SRC,
		},
		&error
	);
	assert(unuploaded != 0 && transfer_only != 0);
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
	RenderMaterial rounded = render_material_create(
		{
			.kind = RenderMaterialKind.ROUNDED_SURFACE_CLIP,
			.params = {
				.rect = { .x = 8.0f, .y = 8.0f, .width = 32.0f, .height = 32.0f },
				.radius = 8.0f,
			},
		},
		&error
	);
	RenderMaterial shadow = render_material_create(
		{
			.kind = RenderMaterialKind.INNER_SHADOW,
			.params = {
				.rect = { .x = 8.0f, .y = 8.0f, .width = 32.0f, .height = 32.0f },
				.radius = 4.0f,
				.color = { (char)0, (char)0, (char)0, (char)200 },
				.fade = 8.0f,
			},
		},
		&error
	);
	assert(rounded != 0 && shadow != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor white = { (char)255, (char)255, (char)255, (char)255 };
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, rounded, texture, white);
	render_draw_list_material_rect(&list, shadow, white);
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 0 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &pixels, &error));
	defer alloc::free(mem, pixels.ptr);
	assert(render_material_helpers::pixel_matches(
		pixels,
		64,
		48,
		24,
		24,
		{ (char)255, (char)0, (char)0, (char)255 },
		1
	));
	assert(render_material_helpers::pixel_matches(pixels, 64, 48, 9, 9, { (char)0, (char)0, (char)0, (char)0 }, 0));
	assert(render_target_resize(target, 48, 32, &error));
	assert(render_material_set_params(
		rounded,
		{
			.rect = { .x = 4.0f, .y = 4.0f, .width = 24.0f, .height = 24.0f },
			.radius = 6.0f,
			.color = { (char)255, (char)255, (char)255, (char)255 },
		},
		&error
	));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, rounded, texture, white);
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 0 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] resized;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &resized, &error));
	defer alloc::free(mem, resized.ptr);
	assert(resized.len == 48 * 32 * 4);
	assert(render_material_helpers::pixel_matches(
		resized,
		48,
		32,
		16,
		16,
		{ (char)255, (char)0, (char)0, (char)255 },
		1
	));
	assert(render_material_helpers::pixel_matches(resized, 48, 32, 5, 5, { (char)0, (char)0, (char)0, (char)0 }, 0));

	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_rect(&list, rounded, white);
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 0 }, &error));
	assert(!render_submit_draw_list(&list, &error) && error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(render_end_frame(&error));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, shadow, texture, white);
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 0 }, &error));
	assert(!render_submit_draw_list(&list, &error) && error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(render_end_frame(&error));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, rounded, unuploaded, white);
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 0 }, &error));
	assert(!render_submit_draw_list(&list, &error) && error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(render_end_frame(&error));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, rounded, transfer_only, white);
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 0 }, &error));
	assert(!render_submit_draw_list(&list, &error) && error.kind == RenderErrorKind.UNSUPPORTED);
	assert(render_end_frame(&error));

	assert(render_material_destroy(shadow));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_rect(&list, shadow, white);
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 0 }, &error));
	assert(!render_submit_draw_list(&list, &error) && error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(render_end_frame(&error));
	assert(render_material_destroy(rounded));
	assert(render_target_destroy(target));
	assert(render_texture_destroy(texture));
	assert(render_texture_destroy(unuploaded));
	assert(render_texture_destroy(transfer_only));
	render_shutdown();
	assert(render_material_destroy(rounded) == false);
	if (!material_vulkan_init(&error)) return;
	RenderMaterial fresh = render_material_create({ .kind = RenderMaterialKind.INNER_SHADOW }, &error);
	assert(fresh != 0 && fresh != rounded);
	RenderMaterialDiagnostics diagnostics = render_material_diagnostics();
	assert(diagnostics.created == 1 && diagnostics.active == 1);
	assert(render_material_destroy(fresh));
}