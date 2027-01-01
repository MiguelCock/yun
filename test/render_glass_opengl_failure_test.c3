module yun::render @test;

import raylib6::rl;
import std::math::geometry;
import std::core::mem;
import yun::render_glass_helpers;
import yun::skin;
import yun::test_support;
import yun::theme;
import yun::ui;

fn void test_render_glass_opengl_backdrop_shader_failure_falls_back()
{
	RenderError error;
	if (!render_glass_helpers::glass_opengl_begin(&error, true)) return;
	defer render_glass_helpers::glass_opengl_end();
	defer test_support::reset_ui();
	test_support::reset_ui();
	render_glass_reset();
	render::g_test_fail_glass_shader = true;
	defer render::g_test_fail_glass_shader = false;
	render_glass_begin_frame();
	rl::begin_drawing();
	rl::clear_background({ 10, 20, 30, 255 });
	RenderGlassParams params = {
		.rect = { .x = 20.0f, .y = 20.0f, .width = 200.0f, .height = 120.0f },
		.radius = 8.0f,
		.blur_radius = 12.0f,
		.tint = { (char)30, (char)32, (char)40, (char)224 },
		.edge_color = { (char)210, (char)225, (char)255, (char)255 },
	};
	assert(!render_glass_draw(params, &error));
	assert(error.kind == RenderErrorKind.BACKEND_FAILURE);
	RenderGlassDiagnostics diagnostics = render_glass_diagnostics();
	assert(!diagnostics.supported);
	assert(diagnostics.shader_failures == 1 && diagnostics.shader_loads == 0);
	assert(diagnostics.fallbacks == 1 && diagnostics.surfaces_drawn == 0 && diagnostics.frame_captures == 0);
	assert(diagnostics.last_reason.compare_to("shader_failed") == 0);

	ui::set_glass_mode(ui::GlassMode.FROSTED);
	ui::GlassStatus status = ui::glass_status();
	assert(!status.supported && status.effective == ui::GlassMode.OFF);
	assert(status.reason.compare_to("shader_failed") == 0);
	RLColor fill = { (char)20, (char)90, (char)200, (char)255 };
	Rect panel   = { .x = 260.0f, .y = 80.0f, .width = 180.0f, .height = 120.0f };
	ui::surface_draw(panel, fill, 8.0f, skin::SurfaceId.PANEL);
	RLImage image = render_glass_helpers::capture_screen();
	assert(image.is_valid());
	assert(render_glass_helpers::color_near(render_glass_helpers::image_pixel(image, 350, 140), fill, 2));
	rl::unload_image(image);
	diagnostics = render_glass_diagnostics();
	assert(diagnostics.fallbacks >= 2 && diagnostics.surfaces_drawn == 0);
	assert(diagnostics.last_reason.compare_to("shader_failed") == 0);
	ui::glass_reset();
	rl::end_drawing();
	render_glass_reset();
}

fn void test_render_glass_opengl_material_shader_failure_preserves_backend()
{
	RenderError error;
	if (!render_glass_helpers::glass_opengl_begin(&error, true)) return;
	defer render_glass_helpers::glass_opengl_end();
	render_glass_reset();
	render::g_test_fail_glass_shader = true;
	defer render::g_test_fail_glass_shader = false;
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
	RenderTexture split = render_glass_helpers::create_split_texture(16, 16, &error);
	assert(split != 0);
	RenderMaterial rounded = render_material_create(
		{
			.kind = RenderMaterialKind.ROUNDED_SURFACE_CLIP,
			.params = {
				.rect = { .x = 8.0f, .y = 8.0f, .width = 32.0f, .height = 32.0f },
				.radius = 0.0f,
				.color = { (char)255, (char)255, (char)255, (char)255 },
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
				.color = { (char)220, (char)20, (char)20, (char)220 },
				.fade = 4.0f,
			},
		},
		&error
	);
	RenderMaterial glass = render_glass_helpers::create_glass_material(
		RenderMaterialKind.GLASS_BACKDROP,
		{
			.rect = { .x = 8.0f, .y = 8.0f, .width = 32.0f, .height = 32.0f },
			.radius = 4.0f,
			.color = { (char)20, (char)20, (char)30, (char)200 },
			.edge_color = { (char)220, (char)230, (char)255, (char)255 },
			.blur_radius = 4.0f,
		},
		&error
	);
	assert(rounded != 0 && shadow != 0 && glass != 0);
	char[] rounded_pixels;
	assert(render_glass_helpers::glass_opengl_render_material(
		target,
		rounded,
		split,
		{ 0, 0, 0, 255 },
		mem,
		&rounded_pixels,
		&error
	));
	mem::free(rounded_pixels.ptr);
	char[] shadow_pixels;
	assert(render_glass_helpers::glass_opengl_render_material(
		target,
		shadow,
		0,
		{ (char)255, (char)255, (char)255, (char)255 },
		mem,
		&shadow_pixels,
		&error
	));
	mem::free(shadow_pixels.ptr);
	char[] glass_pixels;
	assert(!render_glass_helpers::glass_opengl_render_material(
		target,
		glass,
		split,
		{ 0, 0, 0, 255 },
		mem,
		&glass_pixels,
		&error
	));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	char[] rounded_after_pixels;
	assert(render_glass_helpers::glass_opengl_render_material(
		target,
		rounded,
		split,
		{ 0, 0, 0, 255 },
		mem,
		&rounded_after_pixels,
		&error
	));
	mem::free(rounded_after_pixels.ptr);
	RenderMaterialDiagnostics diagnostics = render_material_diagnostics();
	assert(diagnostics.shader_loads == 1 && diagnostics.shader_failures == 1);
	assert(diagnostics.draws == 3);
	assert(render_material_destroy(rounded));
	assert(render_material_destroy(shadow));
	assert(render_material_destroy(glass));
	assert(render_texture_destroy(split));
	assert(render_target_destroy(target));
}

fn void test_render_glass_opengl_no_window_reports_reason()
{
	RenderError error;
	if (!render_glass_helpers::glass_opengl_begin(&error, true)) return;
	render_glass_reset();
	rl::close_window();
	rl::set_trace_log_level(rl::RLTraceLogLevel.INFO);
	render_glass_begin_frame();
	assert(!render_glass_supported());
	RenderGlassDiagnostics diagnostics = render_glass_diagnostics();
	assert(!diagnostics.supported && diagnostics.last_reason.compare_to("no_window") == 0);
	render_glass_reset();
	render_glass_begin_frame();
	RenderGlassParams params = {
		.rect = { .x = 20.0f, .y = 20.0f, .width = 200.0f, .height = 120.0f },
		.radius = 8.0f,
		.blur_radius = 12.0f,
		.tint = { (char)30, (char)32, (char)40, (char)224 },
		.edge_color = { (char)210, (char)225, (char)255, (char)255 },
	};
	assert(!render_glass_draw(params, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	diagnostics = render_glass_diagnostics();
	assert(diagnostics.fallbacks == 1 && diagnostics.frame_captures == 0);
	assert(diagnostics.last_reason.compare_to("no_window") == 0);
	render_glass_reset();
	render_shutdown();
}