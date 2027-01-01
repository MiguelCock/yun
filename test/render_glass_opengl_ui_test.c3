module yun::render @test;

import raylib6::rl;
import std::math::geometry;
import yun::render_glass_helpers;
import yun::skin;
import yun::test_support;
import yun::theme;
import yun::ui;

fn void test_render_glass_opengl_ui_surface_budget_and_fallback()
{
	RenderError error;
	if (!render_glass_helpers::glass_opengl_begin(&error, true)) return;
	defer render_glass_helpers::glass_opengl_end();
	defer test_support::reset_ui();
	test_support::reset_ui();
	render_glass_reset();
	ui::set_glass_mode(ui::GlassMode.FROSTED);
	render_glass_begin_frame();
	RLColor fill = { (char)30, (char)180, (char)70, (char)255 };
	RLImage image;
	rl::begin_drawing();
	rl::clear_background({ 0, 0, 0, 255 });
	for (int i = 0; i < RENDER_GLASS_MAX_SURFACES_PER_FRAME; i++)
	{
		Rect r = { .x = 20.0f + (float)(i * 18), .y = 20.0f, .width = 100.0f, .height = 80.0f };
		ui::surface_draw(r, fill, 8.0f, skin::SurfaceId.PANEL);
	}
	RenderGlassDiagnostics full_frame = render_glass_diagnostics();
	assert(full_frame.frame_surfaces == RENDER_GLASS_MAX_SURFACES_PER_FRAME);
	assert(full_frame.surfaces_drawn == RENDER_GLASS_MAX_SURFACES_PER_FRAME);
	assert(full_frame.fallbacks == 0);
	Rect overflow = { .x = 300.0f, .y = 160.0f, .width = 120.0f, .height = 90.0f };
	ui::surface_draw(overflow, fill, 8.0f, skin::SurfaceId.PANEL);
	RenderGlassDiagnostics over = render_glass_diagnostics();
	assert(over.frame_surfaces == RENDER_GLASS_MAX_SURFACES_PER_FRAME);
	assert(over.budget_rejections == 1 && over.fallbacks == 1);
	assert(over.last_reason.compare_to("surface_budget") == 0);
	ui::GlassStatus status = ui::glass_status();
	assert(status.effective == ui::GlassMode.FROSTED && status.budget_rejections == 1);
	assert(status.reason.compare_to("surface_budget") == 0);
	image = render_glass_helpers::capture_screen();
	assert(image.is_valid());
	assert(render_glass_helpers::color_near(render_glass_helpers::image_pixel(image, 360, 205), fill, 2));
	rl::unload_image(image);
	rl::end_drawing();

	render_glass_begin_frame();
	rl::begin_drawing();
	rl::clear_background({ 0, 0, 0, 255 });
	RenderGlassParams offscreen = ui::glass_surface_params(
		{ .x = -500.0f, .y = -500.0f, .width = 100.0f, .height = 80.0f },
		8.0f,
		ui::GlassMode.FROSTED,
		theme::current().panel_bg
	);
	assert(!render_glass_draw(offscreen, &error));
	RenderGlassDiagnostics invalid = render_glass_diagnostics();
	assert(invalid.frame_captures == over.frame_captures && invalid.fallbacks == over.fallbacks + 1);
	assert(invalid.last_reason.compare_to("invalid_rect") == 0);
	rl::end_drawing();
	ui::glass_reset();
	render_glass_reset();
}

fn void test_render_glass_opengl_ui_reduced_motion_fallback_counts()
{
	RenderError error;
	if (!render_glass_helpers::glass_opengl_begin(&error, true)) return;
	defer render_glass_helpers::glass_opengl_end();
	defer test_support::reset_ui();
	test_support::reset_ui();
	render_glass_reset();
	ui::set_animations(false);
	ui::set_glass_mode(ui::GlassMode.LIQUID);
	render_glass_begin_frame();
	RLColor fill = { (char)180, (char)70, (char)30, (char)255 };
	rl::begin_drawing();
	rl::clear_background({ 0, 0, 0, 255 });
	Rect panel = { .x = 40.0f, .y = 40.0f, .width = 200.0f, .height = 140.0f };
	ui::surface_draw(panel, fill, 8.0f, skin::SurfaceId.PANEL);
	RenderGlassDiagnostics diagnostics = render_glass_diagnostics();
	assert(diagnostics.fallbacks == 1 && diagnostics.surfaces_drawn == 0);
	assert(diagnostics.last_reason.compare_to("reduced_motion") == 0);
	ui::GlassStatus status = ui::glass_status();
	assert(status.configured == ui::GlassMode.LIQUID && status.effective == ui::GlassMode.OFF);
	assert(status.reason.compare_to("reduced_motion") == 0);
	RLImage image = render_glass_helpers::capture_screen();
	assert(image.is_valid());
	assert(render_glass_helpers::color_near(render_glass_helpers::image_pixel(image, 140, 110), fill, 2));
	rl::unload_image(image);
	ui::set_animations(true);
	ui::glass_reset();
	rl::end_drawing();
	render_glass_reset();
}