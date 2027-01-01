module yun::render @test;

import raylib6::rl;
import yun::render_glass_helpers;

fn void test_render_glass_opengl_backdrop_orientation_crop_and_blur_pixels()
{
	RenderError error;
	if (!render_glass_helpers::glass_opengl_begin(&error, true)) return;
	defer render_glass_helpers::glass_opengl_end();
	render_glass_reset();
	rl::begin_drawing();
	rl::clear_background({ 0, 0, 0, 255 });
	render_glass_begin_frame();
	render_glass_helpers::draw_quadrant_backdrop();
	RenderGlassParams params = render_glass_helpers::glass_pixel_params(
		{ .x = 160.0f, .y = 120.0f, .width = 320.0f, .height = 240.0f },
		0.0f,
		0.0f,
		0.0f
	);
	assert(render_glass_draw(params, &error));
	RenderGlassDiagnostics diagnostics = render_glass_diagnostics();
	assert(diagnostics.backdrop_width == 160 && diagnostics.backdrop_height == 120);
	RLImage image = render_glass_helpers::capture_screen();
	assert(image.is_valid());
	assert(render_glass_helpers::color_near(
		render_glass_helpers::image_pixel(image, 180, 140),
		render_glass_helpers::GLASS_PIXEL_RED,
		12
	));
	assert(render_glass_helpers::color_near(
		render_glass_helpers::image_pixel(image, 460, 140),
		render_glass_helpers::GLASS_PIXEL_GREEN,
		12
	));
	assert(render_glass_helpers::color_near(
		render_glass_helpers::image_pixel(image, 180, 340),
		render_glass_helpers::GLASS_PIXEL_BLUE,
		12
	));
	assert(render_glass_helpers::color_near(
		render_glass_helpers::image_pixel(image, 460, 340),
		render_glass_helpers::GLASS_PIXEL_YELLOW,
		12
	));
	rl::unload_image(image);

	render_glass_begin_frame();
	rl::clear_background({ 0, 0, 0, 255 });
	render_glass_helpers::draw_quadrant_backdrop();
	RenderGlassParams blurred = params;
	blurred.blur_radius = 16.0f;
	assert(render_glass_draw(blurred, &error));
	RLImage blurred_image = render_glass_helpers::capture_screen();
	RLColor boundary      = render_glass_helpers::image_pixel(blurred_image, 320, 140);
	assert(((int)boundary[0] & 0xFF) > 40 && ((int)boundary[1] & 0xFF) > 40);
	assert(((int)boundary[2] & 0xFF) < 80);
	rl::unload_image(blurred_image);
	rl::end_drawing();
	render_glass_reset();
}

fn void test_render_glass_opengl_backdrop_partial_offscreen_pixels()
{
	RenderError error;
	if (!render_glass_helpers::glass_opengl_begin(&error, true)) return;
	defer render_glass_helpers::glass_opengl_end();
	render_glass_reset();
	rl::begin_drawing();
	rl::clear_background({ 0, 0, 0, 255 });
	render_glass_begin_frame();
	RLColor[6] colors = {
		{ (char)230, (char)30, (char)30, (char)255 },
		{ (char)30, (char)230, (char)30, (char)255 },
		{ (char)30, (char)30, (char)230, (char)255 },
		{ (char)230, (char)230, (char)30, (char)255 },
		{ (char)230, (char)30, (char)230, (char)255 },
		{ (char)30, (char)230, (char)230, (char)255 },
	};
	for (int gy = 0; gy < 4; gy++)
	{
		for (int gx = 0; gx < 5; gx++)
		{
			int index = (gy * 2 + gx) % 6;
			rl::draw_rectangle_rec(
				{
					.x = (float)(gx * 128),
					.y = (float)(gy * 128),
					.width = 128.0f,
					.height = 128.0f,
				},
				colors[index]
			);
		}
	}
	RenderGlassParams params = render_glass_helpers::glass_pixel_params(
		{ .x = -60.0f, .y = -40.0f, .width = 250.0f, .height = 200.0f },
		0.0f,
		0.0f,
		0.0f
	);
	assert(render_glass_draw(params, &error));
	RLImage image = render_glass_helpers::capture_screen();
	assert(image.is_valid());
	assert(render_glass_helpers::color_near(render_glass_helpers::image_pixel(image, 30, 30), colors[0], 14));
	assert(render_glass_helpers::color_near(render_glass_helpers::image_pixel(image, 150, 30), colors[1], 14));
	assert(render_glass_helpers::color_near(render_glass_helpers::image_pixel(image, 30, 150), colors[2], 14));
	assert(render_glass_helpers::color_near(render_glass_helpers::image_pixel(image, 150, 150), colors[3], 14));
	rl::unload_image(image);
	rl::end_drawing();
	render_glass_reset();
}

fn void test_render_glass_opengl_backdrop_throttle_gap_resize_pixels()
{
	RenderError error;
	if (!render_glass_helpers::glass_opengl_begin(&error, true)) return;
	defer render_glass_helpers::glass_opengl_end();
	render_glass_reset();
	RenderGlassParams params = render_glass_helpers::glass_pixel_params(
		{ .x = 120.0f, .y = 90.0f, .width = 240.0f, .height = 160.0f },
		0.0f,
		0.0f,
		0.0f
	);
	render_glass_begin_frame();
	render_glass_begin_frame();
	rl::begin_drawing();
	rl::clear_background(render_glass_helpers::GLASS_PIXEL_RED);
	assert(render_glass_draw(params, &error));
	RenderGlassDiagnostics start_even = render_glass_diagnostics();
	assert(start_even.frame_captures == 1);
	RLImage first = render_glass_helpers::capture_screen();
	assert(render_glass_helpers::color_near(
		render_glass_helpers::image_pixel(first, 200, 140),
		render_glass_helpers::GLASS_PIXEL_RED,
		10
	));
	rl::unload_image(first);
	rl::end_drawing();

	render_glass_begin_frame();
	rl::begin_drawing();
	rl::clear_background(render_glass_helpers::GLASS_PIXEL_BLUE);
	assert(render_glass_draw(params, &error));
	RenderGlassDiagnostics reused = render_glass_diagnostics();
	assert(reused.frame_captures == 1);
	RLImage cached = render_glass_helpers::capture_screen();
	assert(render_glass_helpers::color_near(
		render_glass_helpers::image_pixel(cached, 200, 140),
		render_glass_helpers::GLASS_PIXEL_RED,
		10
	));
	rl::unload_image(cached);
	rl::end_drawing();

	render_glass_begin_frame();
	rl::begin_drawing();
	rl::clear_background(render_glass_helpers::GLASS_PIXEL_GREEN);
	assert(render_glass_draw(params, &error));
	RenderGlassDiagnostics refreshed = render_glass_diagnostics();
	assert(refreshed.frame_captures == 2);
	RLImage green = render_glass_helpers::capture_screen();
	assert(render_glass_helpers::color_near(
		render_glass_helpers::image_pixel(green, 200, 140),
		render_glass_helpers::GLASS_PIXEL_GREEN,
		10
	));
	rl::unload_image(green);
	rl::end_drawing();

	render_glass_begin_frame();
	rl::begin_drawing();
	rl::clear_background(render_glass_helpers::GLASS_PIXEL_YELLOW);
	rl::end_drawing();

	render_glass_begin_frame();
	rl::begin_drawing();
	rl::clear_background(render_glass_helpers::GLASS_PIXEL_CYAN);
	assert(render_glass_draw(params, &error));
	RenderGlassDiagnostics gap = render_glass_diagnostics();
	assert(gap.frame_captures == 3);
	RLImage cyan = render_glass_helpers::capture_screen();
	assert(render_glass_helpers::color_near(
		render_glass_helpers::image_pixel(cyan, 200, 140),
		render_glass_helpers::GLASS_PIXEL_CYAN,
		10
	));
	rl::unload_image(cyan);
	rl::end_drawing();

	rl::set_window_state(rl::RLConfigFlag.WINDOW_RESIZABLE);
	rl::set_window_size(800, 600);
	for (int i = 0; i < 100 && (rl::get_render_width() != 800 || rl::get_render_height() != 600); i++)
	{
		rl::wait_time(0.01);
		rl::poll_input_events();
	}
	assert(rl::get_render_width() == 800 && rl::get_render_height() == 600);
	render_glass_begin_frame();
	rl::begin_drawing();
	rl::clear_background(render_glass_helpers::GLASS_PIXEL_MAGENTA);
	assert(render_glass_draw(params, &error));
	RenderGlassDiagnostics resized = render_glass_diagnostics();
	assert(resized.frame_captures == 4);
	assert(resized.backdrop_width == 200 && resized.backdrop_height == 150);
	RLImage magenta = render_glass_helpers::capture_screen();
	assert(render_glass_helpers::color_near(
		render_glass_helpers::image_pixel(magenta, 200, 140),
		render_glass_helpers::GLASS_PIXEL_MAGENTA,
		10
	));
	rl::unload_image(magenta);
	rl::end_drawing();
	render_glass_reset();
}