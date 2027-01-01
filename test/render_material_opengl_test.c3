module yun::render @test;

import raylib6::rl;
import std::core::mem::alloc;
import yun::render_material_helpers;
import yun::render_text_helpers;
import yun::test_support;

fn void test_render_material_opengl_rounded_shadow_and_cleanup()
{
	render_shutdown();
	defer render_shutdown();
	if (!render_text_helpers::display_available())
	{
		test_support::skip("OpenGL compatibility material test requires a display");
		return;
	}
	rl::set_trace_log_level(rl::RLTraceLogLevel.ERROR);
	defer rl::set_trace_log_level(rl::RLTraceLogLevel.INFO);
	rl::set_config_flags(rl::RLConfigFlag.WINDOW_HIDDEN);
	rl::init_window(800, 600, "Yun Material OpenGL Test");
	if (!rl::is_window_ready())
	{
		test_support::skip("OpenGL window/context is unavailable");
		return;
	}
	defer rl::close_window();
	RenderError error;
	assert(render_init("opengl", true, "", false, &error));
	RenderDeviceInfo info = render_device_info();
	assert((info.capabilities.mask & RENDER_CAPABILITY_MATERIALS) != 0);
	assert((info.capabilities.mask & RENDER_CAPABILITY_TEXTURES) != 0);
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
				.rect = { .x = 8.0f, .y = 8.0f, .width = 32.0f, .height = 32.0f },
				.radius = 12.0f,
				.clip_mode = RenderMaterialClipMode.FULL,
			},
		},
		&error
	);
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
	assert(rounded != 0 && shadow != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor white = { (char)255, (char)255, (char)255, (char)255 };
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, rounded, texture, white);
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 0 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &pixels, &error));
	defer alloc::free(mem, pixels.ptr);
	assert(pixels.len == 64 * 48 * 4);
	assert(render_material_helpers::pixel_matches(
		pixels,
		64,
		48,
		24,
		24,
		{ (char)255, (char)0, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(pixels, 64, 48, 9, 9, { (char)0, (char)0, (char)0, (char)0 }, 0));
	assert(render_material_helpers::pixel_matches(
		pixels,
		64,
		48,
		8,
		24,
		{ (char)255, (char)0, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(pixels, 64, 48, 40, 24, { (char)0, (char)0, (char)0, (char)0 }, 0));
	int red_count = 0;
	for (int y = 0; y < 48; y++)
	{
		for (int x = 0; x < 64; x++)
		{
			if (render_material_helpers::pixel_red(pixels, 64, x, y) >= 250) red_count++;
		}
	}
	assert(red_count >= 700 && red_count < 32 * 32);

	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_list_push_clip(&list, { .x = 8.0f, .y = 8.0f, .width = 12.0f, .height = 32.0f }));
	render_draw_list_material_texture(&list, rounded, texture, white);
	assert(render_draw_list_pop_clip(&list));
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 0 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] clipped;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &clipped, &error));
	defer alloc::free(mem, clipped.ptr);
	assert(render_material_helpers::pixel_matches(
		clipped,
		64,
		48,
		12,
		24,
		{ (char)255, (char)0, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(clipped, 64, 48, 30, 24, { (char)0, (char)0, (char)0, (char)0 }, 0));

	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_rect(&list, shadow, white);
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { (char)255, (char)255, (char)255, (char)255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] shadow_pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &shadow_pixels, &error));
	defer alloc::free(mem, shadow_pixels.ptr);
	int bottom_edge = render_material_helpers::pixel_red(shadow_pixels, 64, 32, 39);
	int near_edge   = render_material_helpers::pixel_red(shadow_pixels, 64, 32, 37);
	int inward      = render_material_helpers::pixel_red(shadow_pixels, 64, 32, 33);
	int center      = render_material_helpers::pixel_red(shadow_pixels, 64, 32, 24);
	int corner      = render_material_helpers::pixel_red(shadow_pixels, 64, 9, 39);
	assert(bottom_edge < near_edge && near_edge < inward && inward < center);
	assert(bottom_edge < 90 && center == 255 && corner == 255);
	assert(render_material_helpers::pixel_red(shadow_pixels, 64, 55, 24) < 95);

	RenderMaterialDiagnostics diagnostics = render_material_diagnostics();
	assert(diagnostics.created == 2 && diagnostics.destroyed == 0 && diagnostics.draws == 3);
	assert(diagnostics.shader_loads == 1 && diagnostics.shader_failures == 0);
	assert(diagnostics.active == 2);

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

	assert(render_material_destroy(shadow));
	assert(render_material_destroy(rounded));
	assert(render_target_destroy(target));
	assert(render_texture_destroy(texture));
	render_shutdown();
	assert(!render_material_destroy(rounded));
	assert(render_init("opengl", true, "", false, &error));
	RenderMaterial fresh = render_material_create({ .kind = RenderMaterialKind.ROUNDED_SURFACE_CLIP }, &error);
	assert(fresh != 0 && fresh != rounded);
	RenderMaterialParams stale_params;
	assert(!render_material_get_params(rounded, &stale_params, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(render_material_destroy(fresh));
}