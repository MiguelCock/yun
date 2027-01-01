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