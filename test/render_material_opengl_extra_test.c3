module yun::render @test;

import raylib6::rl;
import std::core::mem::alloc;
import yun::render_material_helpers;
import yun::render_text_helpers;
import yun::test_support;

fn void test_render_material_opengl_clip_modes_shadow_clip_and_transparent_color()
{
	render_shutdown();
	defer render_shutdown();
	if (!render_text_helpers::display_available())
	{
		test_support::skip("OpenGL compatibility material extra test requires a display");
		return;
	}
	rl::set_trace_log_level(rl::RLTraceLogLevel.ERROR);
	defer rl::set_trace_log_level(rl::RLTraceLogLevel.INFO);
	rl::set_config_flags(rl::RLConfigFlag.WINDOW_HIDDEN);
	rl::init_window(800, 600, "Yun Material OpenGL Extra Test");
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
		{ (char)0, (char)255, (char)0, (char)255 },
		&error
	);
	assert(texture != 0);
	RenderMaterial material = render_material_create(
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
	assert(material != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor white = { (char)255, (char)255, (char)255, (char)255 };
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, material, texture, white);
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 0 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] top_pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &top_pixels, &error));
	defer alloc::free(mem, top_pixels.ptr);
	assert(render_material_helpers::pixel_matches(top_pixels, 64, 48, 9, 9, { 0, 0, 0, 0 }, 0));
	assert(render_material_helpers::pixel_matches(top_pixels, 64, 48, 9, 29, { 0, (char)255, 0, 255 }, 2));
	assert(render_material_set_params(
		material,
		{
			.rect = { .x = 8.0f, .y = 8.0f, .width = 32.0f, .height = 24.0f },
			.radius = 8.0f,
			.clip_mode = RenderMaterialClipMode.BOTTOM_ONLY,
			.color = { (char)255, (char)255, (char)255, (char)255 },
		},
		&error
	));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, material, texture, white);
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 0 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] bottom_pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &bottom_pixels, &error));
	defer alloc::free(mem, bottom_pixels.ptr);
	assert(render_material_helpers::pixel_matches(bottom_pixels, 64, 48, 9, 10, { 0, (char)255, 0, 255 }, 2));
	assert(render_material_helpers::pixel_matches(bottom_pixels, 64, 48, 9, 29, { 0, 0, 0, 0 }, 0));

	assert(render_material_set_vec4(material, "color", { 0.0f, 0.0f, 0.0f, 0.0f }, &error));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, material, texture, white);
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { (char)255, (char)255, (char)255, (char)255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] transparent_pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &transparent_pixels, &error));
	defer alloc::free(mem, transparent_pixels.ptr);
	assert(render_material_helpers::pixel_matches(
		transparent_pixels,
		64,
		48,
		24,
		20,
		{ (char)255, (char)255, (char)255, (char)255 },
		0
	));
	assert(render_material_destroy(material));

	RenderMaterial shadow = render_material_create(
		{
			.kind = RenderMaterialKind.INNER_SHADOW,
			.params = {
				.rect = { .x = 8.0f, .y = 8.0f, .width = 48.0f, .height = 32.0f },
				.radius = 6.0f,
				.color = { 0, 0, 0, (char)255 },
				.fade = 12.0f,
			},
		},
		&error
	);
	assert(shadow != 0);
	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_list_push_clip(&list, { .x = 32.0f, .y = 0.0f, .width = 32.0f, .height = 48.0f }));
	render_draw_list_material_rect(&list, shadow, white);
	assert(render_draw_list_pop_clip(&list));
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { (char)255, (char)255, (char)255, (char)255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] clipped_pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &clipped_pixels, &error));
	defer alloc::free(mem, clipped_pixels.ptr);
	assert(render_material_helpers::pixel_matches(
		clipped_pixels,
		64,
		48,
		20,
		39,
		{ (char)255, (char)255, (char)255, (char)255 },
		0
	));
	assert(render_material_helpers::pixel_red(clipped_pixels, 64, 40, 39) < 95);
	assert(render_material_helpers::pixel_matches(
		clipped_pixels,
		64,
		48,
		32,
		24,
		{ (char)255, (char)255, (char)255, (char)255 },
		0
	));
	assert(render_material_destroy(shadow));
	assert(render_texture_destroy(texture));
	assert(render_target_destroy(target));
}

fn void test_render_material_opengl_clipped_draw_skips_shader_load()
{
	render_shutdown();
	defer render_shutdown();
	if (!render_text_helpers::display_available())
	{
		test_support::skip("OpenGL compatibility material visibility test requires a display");
		return;
	}
	rl::set_trace_log_level(rl::RLTraceLogLevel.ERROR);
	defer rl::set_trace_log_level(rl::RLTraceLogLevel.INFO);
	rl::set_config_flags(rl::RLConfigFlag.WINDOW_HIDDEN);
	rl::init_window(800, 600, "Yun Material Visibility OpenGL Test");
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
		8,
		8,
		{ (char)0, (char)0, (char)255, (char)255 },
		&error
	);
	assert(texture != 0);
	RenderMaterial material = render_material_create(
		{
			.kind = RenderMaterialKind.ROUNDED_SURFACE_CLIP,
			.params = {
				.rect = { .x = 8.0f, .y = 8.0f, .width = 16.0f, .height = 16.0f },
				.radius = 2.0f,
			},
		},
		&error
	);
	assert(material != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_list_push_clip(&list, { .x = 40.0f, .y = 8.0f, .width = 16.0f, .height = 16.0f }));
	render_draw_list_material_texture(&list, material, texture, { (char)255, (char)255, (char)255, (char)255 });
	assert(render_draw_list_pop_clip(&list));
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	RenderMaterialDiagnostics clipped = render_material_diagnostics();
	assert(clipped.shader_loads == 0 && clipped.shader_failures == 0 && clipped.draws == 0);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, material, texture, { (char)255, (char)255, (char)255, (char)255 });
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	RenderMaterialDiagnostics visible = render_material_diagnostics();
	assert(visible.shader_loads == 1 && visible.draws == 1);
	assert(render_material_destroy(material));
	assert(render_texture_destroy(texture));
	assert(render_target_destroy(target));
}