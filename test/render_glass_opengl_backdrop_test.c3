module yun::render @test;

import raylib6::rl;
import std::core::mem;
import std::core::mem::alloc;
import yun::render_glass_helpers;

fn void test_render_glass_opengl_backdrop_capture_reuse_budget_and_fallback()
{
	RenderError error;
	if (!render_glass_helpers::glass_opengl_begin(&error, true)) return;
	defer render_glass_helpers::glass_opengl_end();
	render_glass_reset();
	RenderGlassParams params = {
		.rect = { .x = 16.0f, .y = 16.0f, .width = 120.0f, .height = 80.0f },
		.radius = 8.0f,
		.blur_radius = 8.0f,
		.refraction = 2.0f,
		.edge_highlight = 0.5f,
		.tint = { (char)30, (char)32, (char)40, (char)224 },
		.edge_color = { (char)210, (char)225, (char)255, (char)255 },
	};
	rl::begin_drawing();
	rl::clear_background({ 12, 24, 48, 255 });
	rl::draw_rectangle_rec({ .x = 0.0f, .y = 0.0f, .width = 320.0f, .height = 240.0f }, { 180, 90, 40, 255 });
	rl::draw_rectangle_rec({ .x = 40.0f, .y = 40.0f, .width = 120.0f, .height = 80.0f }, { 40, 140, 220, 255 });
	rl::gl_draw_render_batch_active();
	render_glass_begin_frame();
	RenderGlassDiagnostics initial = render_glass_diagnostics();
	assert(initial.supported);
	assert(initial.frame_surfaces == 0 && !initial.captured_this_frame);
	assert(render_glass_draw(params, &error));
	RenderGlassDiagnostics after_first = render_glass_diagnostics();
	assert(after_first.frame_surfaces == 1 && after_first.captured_this_frame);
	assert(after_first.frame_captures == 1 && after_first.surfaces_drawn == 1);
	assert(after_first.backdrop_width > 0 && after_first.backdrop_width <= RENDER_GLASS_BACKDROP_MAX_DIMENSION);
	assert(after_first.backdrop_height > 0 && after_first.backdrop_height <= RENDER_GLASS_BACKDROP_MAX_DIMENSION);
	assert(after_first.backdrop_width * after_first.backdrop_height <= RENDER_GLASS_BACKDROP_MAX_PIXELS);
	assert(after_first.backdrop_uploads == 1);
	assert(after_first.backdrop_bytes_uploaded
		== (ulong)(RENDER_GLASS_SURFACE_TEXTURE_SIZE * RENDER_GLASS_SURFACE_TEXTURE_SIZE * 4));
	assert(after_first.last_reason.len == 0 && after_first.shader_failures == 0);
	RenderGlassParams second = params;
	second.rect = { .x = 180.0f, .y = 120.0f, .width = 140.0f, .height = 90.0f };
	assert(render_glass_draw(second, &error));
	RenderGlassDiagnostics after_second = render_glass_diagnostics();
	assert(after_second.frame_captures == 1);
	assert(after_second.frame_surfaces == 2 && after_second.surfaces_drawn == 2);
	assert(after_second.backdrop_uploads == 2);
	for (int i = 2; i < RENDER_GLASS_MAX_SURFACES_PER_FRAME; i++)
	{
		assert(render_glass_draw(params, &error));
	}
	RenderGlassDiagnostics at_budget = render_glass_diagnostics();
	assert(at_budget.frame_surfaces == RENDER_GLASS_MAX_SURFACES_PER_FRAME);
	assert(render_glass_draw(params, &error) == false);
	assert(error.kind == RenderErrorKind.LIMIT);
	RenderGlassDiagnostics over_budget = render_glass_diagnostics();
	assert(over_budget.budget_rejections == 1 && over_budget.fallbacks == 1);
	assert(over_budget.frame_surfaces == RENDER_GLASS_MAX_SURFACES_PER_FRAME);
	assert(over_budget.last_reason.compare_to("surface_budget") == 0);
	render_glass_begin_frame();
	RenderGlassDiagnostics next_frame = render_glass_diagnostics();
	assert(next_frame.frame_surfaces == 0 && !next_frame.captured_this_frame);
	assert(render_glass_draw(params, &error));
	RenderGlassDiagnostics reused = render_glass_diagnostics();
	assert(reused.frame_captures == 1 && reused.frame_surfaces == 1);
	render_glass_begin_frame();
	RenderGlassDiagnostics refresh_frame = render_glass_diagnostics();
	assert(refresh_frame.frame_surfaces == 0 && !refresh_frame.captured_this_frame);
	assert(render_glass_draw(params, &error));
	RenderGlassDiagnostics recaptured = render_glass_diagnostics();
	assert(recaptured.frame_captures == 2 && recaptured.frame_surfaces == 1);
	render_glass_begin_frame();
	RenderGlassParams offscreen = params;
	offscreen.rect = { .x = -400.0f, .y = -400.0f, .width = 20.0f, .height = 20.0f };
	assert(render_glass_draw(offscreen, &error) == false);
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	RenderGlassDiagnostics offscreen_diag = render_glass_diagnostics();
	assert(offscreen_diag.last_reason.compare_to("invalid_rect") == 0 && offscreen_diag.fallbacks == 2);
	render_glass_begin_frame();
	RenderGlassParams invalid = params;
	invalid.blur_radius = RENDER_GLASS_MAX_BLUR_RADIUS + 1.0f;
	assert(render_glass_draw(invalid, &error) == false);
	assert(error.kind == RenderErrorKind.LIMIT);
	rl::gl_draw_render_batch_active();
	RLImage shot = rl::load_image_from_screen();
	if (shot.is_valid())
	{
		assert(shot.width > 0 && shot.height > 0);
		rl::unload_image(shot);
	}
	rl::end_drawing();
	render_glass_reset();
	RenderGlassDiagnostics reset = render_glass_diagnostics();
	assert(reset.frame_captures == 0 && reset.surfaces_drawn == 0 && reset.fallbacks == 0);
}