module yun::render @test;

import raylib6::rl;
import yun::render_material_helpers;
import yun::render_text_helpers;
import yun::test_support;

fn void test_render_material_diagnostics_null_parity()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	assert(render_configure_target(64, 48, &error));
	render_material_helpers::material_diagnostics_scenario(false, 0);
}

fn void test_render_material_diagnostics_vulkan_parity()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	if (!render_init_kind(RenderBackendKind.VULKAN, &error))
	{
		if (error.kind == RenderErrorKind.UNSUPPORTED)
		{
			test_support::skip(error.message);
			return;
		}
		assert(false);
	}
	assert(render_configure_target(64, 48, &error));
	render_material_helpers::material_diagnostics_scenario(false, 0);
}

fn void test_render_material_diagnostics_opengl_parity()
{
	render_shutdown();
	defer render_shutdown();
	if (!render_text_helpers::display_available())
	{
		test_support::skip("OpenGL compatibility material diagnostics test requires a display");
		return;
	}
	rl::set_trace_log_level(rl::RLTraceLogLevel.ERROR);
	defer rl::set_trace_log_level(rl::RLTraceLogLevel.INFO);
	rl::set_config_flags(rl::RLConfigFlag.WINDOW_HIDDEN);
	rl::init_window(800, 600, "Yun Material Diagnostics OpenGL Test");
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
	render_material_helpers::material_diagnostics_scenario(true, target);
	assert(render_target_destroy(target));
}

fn void test_render_material_null_target_out_of_bounds_not_counted()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	RenderTarget target = render_target_create(
		{
			.width = 16,
			.height = 16,
			.color_format = RenderPixelFormat.RGBA8,
			.depth_format = RenderPixelFormat.NONE,
			.samples = 1,
		},
		&error
	);
	assert(target != 0);
	RenderTexture texture = render_material_helpers::create_solid_texture(
		4,
		4,
		{ (char)255, (char)0, (char)0, (char)255 },
		&error
	);
	assert(texture != 0);
	RenderMaterial material = render_material_create(
		{
			.kind = RenderMaterialKind.ROUNDED_SURFACE_CLIP,
			.params = {
				.rect = { .x = 20.0f, .y = 20.0f, .width = 4.0f, .height = 4.0f },
				.radius = 0.0f,
			},
		},
		&error
	);
	assert(material != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, material, texture, { (char)255, (char)255, (char)255, (char)255 });
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	assert(render_material_diagnostics().draws == 0);
	assert(render_material_set_params(
		material,
		{
			.rect = { .x = 4.0f, .y = 4.0f, .width = 4.0f, .height = 4.0f },
			.radius = 0.0f,
			.color = { (char)255, (char)255, (char)255, (char)255 },
		},
		&error
	));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, material, texture, { (char)255, (char)255, (char)255, (char)255 });
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	assert(render_material_diagnostics().draws == 1);
	assert(render_material_destroy(material));
	assert(render_texture_destroy(texture));
	assert(render_target_destroy(target));
}