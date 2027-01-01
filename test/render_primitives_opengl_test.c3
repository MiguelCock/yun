module yun::render @test;

import raylib6::rl;
import std::core::mem;
import std::core::mem::alloc;
import std::math;
import std::math::geometry;
import yun::render_material_helpers;
import yun::render_primitives_helpers;
import yun::render_text_helpers;
import yun::test_support;

fn void test_render_primitives_opengl_pixels_transform_texture_and_clip()
{
	render_shutdown();
	defer render_shutdown();
	if (!render_text_helpers::display_available())
	{
		test_support::skip("OpenGL compatibility primitives test requires a display");
		return;
	}
	rl::set_trace_log_level(rl::RLTraceLogLevel.ERROR);
	defer rl::set_trace_log_level(rl::RLTraceLogLevel.INFO);
	rl::set_config_flags(rl::RLConfigFlag.WINDOW_HIDDEN);
	rl::init_window(160, 120, "Yun Primitives OpenGL Test");
	if (!rl::is_window_ready())
	{
		test_support::skip("OpenGL window/context is unavailable");
		return;
	}
	defer rl::close_window();
	RenderError error;
	assert(render_init("opengl", true, "", false, &error));
	assert((render_device_info().capabilities.mask & RENDER_CAPABILITY_PRIMITIVES) != 0);
	RenderTarget target = render_target_create(
		{
			.width = 96,
			.height = 64,
			.color_format = RenderPixelFormat.RGBA8,
			.depth_format = RenderPixelFormat.NONE,
			.samples = 1,
		},
		&error
	);
	assert(target != 0);
	RenderTexture texture = render_primitives_helpers::create_two_tone_texture(
		4,
		4,
		{ (char)255, (char)0, (char)0, (char)255 },
		{ (char)0, (char)0, (char)255, (char)255 },
		&error
	);
	assert(texture != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rect(
		&list,
		{ .x = 4.0f, .y = 4.0f, .width = 16.0f, .height = 12.0f },
		{ (char)255, (char)0, (char)0, (char)255 }
	);
	render_draw_list_rounded_rect_ex(
		&list,
		{ .x = 24.0f, .y = 4.0f, .width = 24.0f, .height = 16.0f },
		6.0f,
		4,
		{ (char)0, (char)255, (char)0, (char)255 }
	);
	render_draw_list_circle(&list, { 40.0f, 44.0f }, 6.0f, { (char)255, (char)255, (char)0, (char)255 });
	render_draw_list_texture_pro(
		&list,
		texture,
		{ .x = 2.0f, .y = 0.0f, .width = 2.0f, .height = 4.0f },
		{ .x = 4.0f, .y = 28.0f, .width = 16.0f, .height = 16.0f },
		{ 0.0f, 0.0f },
		0.0f,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	assert(render_draw_list_push_transform(
		&list,
		{
			.translation = { 64.0f, 4.0f },
			.scale = { 2.0f, 2.0f },
			.rotation_radians = 0.0f,
		}
	));
	render_draw_list_rect(&list, { .width = 8.0f, .height = 8.0f }, { (char)255, (char)0, (char)0, (char)255 });
	assert(render_draw_list_pop_transform(&list));
	assert(render_draw_list_push_camera(
		&list,
		{
			.offset = { 64.0f, 28.0f },
			.target = { 0.0f, 0.0f },
			.rotation_radians = 0.0f,
			.zoom = 2.0f,
		}
	));
	render_draw_list_rect(&list, { .width = 8.0f, .height = 4.0f }, { (char)0, (char)0, (char)255, (char)255 });
	assert(render_draw_list_pop_transform(&list));
	render_draw_list_set_opacity(&list, 0.5f);
	render_draw_list_rect(
		&list,
		{ .x = 84.0f, .y = 4.0f, .width = 8.0f, .height = 8.0f },
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_set_opacity(&list, 1.0f);
	assert(render_draw_list_push_transform(
		&list,
		{
			.translation = { 80.0f, 40.0f },
			.scale = { 1.0f, 1.0f },
			.rotation_radians = math::PI * 0.5f,
		}
	));
	render_draw_list_rect(&list, { .width = 8.0f, .height = 4.0f }, { (char)255, (char)0, (char)0, (char)255 });
	assert(render_draw_list_pop_transform(&list));
	assert(render_draw_list_push_clip(&list, { .x = 24.0f, .y = 28.0f, .width = 12.0f, .height = 12.0f }));
	render_draw_list_circle(&list, { 30.0f, 34.0f }, 8.0f, { (char)255, (char)255, (char)0, (char)255 });
	assert(render_draw_list_pop_clip(&list));
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &pixels, &error));
	defer alloc::free(mem, pixels.ptr);
	assert(pixels.len == 96 * 64 * 4);
	assert(render_material_helpers::pixel_matches(pixels, 96, 64, 8, 8, { (char)255, (char)0, (char)0, (char)255 }, 2));
	assert(render_material_helpers::pixel_matches(
		pixels,
		96,
		64,
		36,
		12,
		{ (char)0, (char)255, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		96,
		64,
		40,
		44,
		{ (char)255, (char)255, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		96,
		64,
		12,
		36,
		{ (char)0, (char)0, (char)255, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		96,
		64,
		72,
		12,
		{ (char)255, (char)0, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(
		pixels,
		96,
		64,
		72,
		32,
		{ (char)0, (char)0, (char)255, (char)255 },
		2
	));
	sz opacity_index  = ((sz)8 * 96 + 88) * 4;
	int opacity_value = (int)pixels[opacity_index] & 0xFF;
	assert(opacity_value >= 120 && opacity_value <= 132);
	assert(render_material_helpers::pixel_matches(
		pixels,
		96,
		64,
		28,
		32,
		{ (char)255, (char)255, (char)0, (char)255 },
		2
	));
	assert(render_material_helpers::pixel_matches(pixels, 96, 64, 42, 34, { (char)0, (char)0, (char)0, (char)255 }, 2));
	assert(render_target_destroy(target));
	assert(render_texture_destroy(texture));
}

fn void test_render_primitives_opengl_parity_with_raylib()
{
	render_shutdown();
	defer render_shutdown();
	if (!render_text_helpers::display_available())
	{
		test_support::skip("OpenGL raylib parity test requires a display");
		return;
	}
	rl::set_trace_log_level(rl::RLTraceLogLevel.ERROR);
	defer rl::set_trace_log_level(rl::RLTraceLogLevel.INFO);
	rl::set_config_flags(rl::RLConfigFlag.WINDOW_HIDDEN);
	rl::init_window(200, 160, "Yun Primitives OpenGL Parity Test");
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
			.width = 128,
			.height = 96,
			.color_format = RenderPixelFormat.RGBA8,
			.depth_format = RenderPixelFormat.NONE,
			.samples = 1,
		},
		&error
	);
	assert(target != 0);
	RenderTexture texture = render_primitives_helpers::create_two_tone_texture(
		4,
		4,
		{ (char)255, (char)0, (char)0, (char)255 },
		{ (char)0, (char)0, (char)255, (char)255 },
		&error
	);
	assert(texture != 0);
	RenderTexture reference_tex = render_primitives_helpers::create_two_tone_texture(
		4,
		4,
		{ (char)255, (char)0, (char)0, (char)255 },
		{ (char)0, (char)0, (char)255, (char)255 },
		&error
	);
	assert(reference_tex != 0);
	char[64] raw_tex;
	for (int y = 0; y < 4; y++)
	{
		for (int x = 0; x < 4; x++)
		{
			int offset = (y * 4 + x) * 4;
			raw_tex[offset] = (char)(x < 2 ? 255 : 0);
			raw_tex[offset + 1] = 0;
			raw_tex[offset + 2] = (char)(x < 2 ? 0 : 255);
			raw_tex[offset + 3] = (char)255;
		}
	}
	rl::RLImage image = {
		.data = &raw_tex[0],
		.width = 4,
		.height = 4,
		.mipmaps = 1,
		.format = rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8,
	};
	rl::RLTexture2D rl_tex = rl::load_texture_from_image(image);
	assert(rl_tex.is_valid());
	rl_tex.set_filter(rl::RLTextureFilter.POINT);
	rl_tex.set_wrap(rl::RLTextureWrap.CLAMP);
	RenderColor red     = { (char)255, (char)0, (char)0, (char)255 };
	RenderColor green   = { (char)0, (char)255, (char)0, (char)255 };
	RenderColor blue    = { (char)0, (char)0, (char)255, (char)255 };
	RenderColor yellow  = { (char)255, (char)255, (char)0, (char)255 };
	RenderColor cyan    = { (char)0, (char)255, (char)255, (char)255 };
	RenderColor magenta = { (char)255, (char)0, (char)255, (char)255 };
	RenderColor white   = { (char)255, (char)255, (char)255, (char)255 };
	RenderColor orange  = { (char)255, (char)128, (char)0, (char)255 };
	RenderColor violet  = { (char)128, (char)0, (char)255, (char)255 };
	RenderColor teal    = { (char)0, (char)128, (char)128, (char)255 };
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rect(&list, { .x = 4.0f, .y = 4.0f, .width = 16.0f, .height = 12.0f }, red);
	render_draw_list_rounded_rect_ex(&list, { .x = 24.0f, .y = 4.0f, .width = 20.0f, .height = 14.0f }, 7.0f, 4, green);
	render_draw_list_rounded_rect_lines(
		&list,
		{ .x = 48.0f, .y = 4.0f, .width = 20.0f, .height = 14.0f },
		7.0f,
		2.0f,
		blue
	);
	render_draw_list_rounded_rect_lines(
		&list,
		{ .x = 72.0f, .y = 4.0f, .width = 20.0f, .height = 14.0f },
		7.0f,
		1.0f,
		yellow
	);
	render_draw_list_rect_lines(&list, { .x = 4.0f, .y = 24.0f, .width = 16.0f, .height = 10.0f }, 2.0f, white);
	render_draw_list_line(&list, { 24.0f, 26.0f }, { 42.0f, 32.0f }, 4.0f, cyan);
	render_draw_list_hairline(&list, { 24.0f, 36.0f }, { 42.0f, 36.0f }, magenta);
	render_draw_list_circle(&list, { 16.0f, 54.0f }, 8.0f, orange);
	render_draw_list_circle_sector(&list, { 40.0f, 54.0f }, 10.0f, 0.5f, 2.5f, 12, violet);
	render_draw_list_circle_lines(&list, { 64.0f, 54.0f }, 8.0f, cyan);
	render_draw_list_ring(&list, { 86.0f, 54.0f }, 4.0f, 8.0f, 0.0f, math::PI * 2.0f, 16, teal);
	render_draw_list_ring_lines(&list, { 110.0f, 54.0f }, 3.0f, 7.0f, 0.0f, math::PI * 2.0f, 12, magenta);
	render_draw_list_triangle(&list, { 4.0f, 68.0f }, { 12.0f, 84.0f }, { 20.0f, 68.0f }, red);
	render_draw_list_rect_gradient(
		&list,
		{ .x = 28.0f, .y = 68.0f, .width = 24.0f, .height = 16.0f },
		red,
		green,
		blue,
		white
	);
	render_draw_list_quad(&list, { { 58.0f, 68.0f }, { 58.0f, 76.0f }, { 66.0f, 76.0f }, { 66.0f, 68.0f } }, yellow);
	render_draw_list_quad(&list, { { 70.0f, 68.0f }, { 70.0f, 76.0f }, { 78.0f, 76.0f }, { 78.0f, 68.0f } }, cyan);
	render_draw_list_texture_pro(
		&list,
		texture,
		{ .x = 2.0f, .y = 0.0f, .width = 2.0f, .height = 4.0f },
		{ .x = 84.0f, .y = 68.0f, .width = 16.0f, .height = 16.0f },
		{ 0.0f, 0.0f },
		0.0f,
		white
	);
	render_draw_list_texture_pro(
		&list,
		texture,
		{ .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 0.0f },
		{ .x = 104.0f, .y = 68.0f, .width = 16.0f, .height = 8.0f },
		{ 0.0f, 0.0f },
		0.5f,
		{ (char)255, (char)200, (char)150, (char)255 }
	);
	render_draw_list_set_opacity(&list, 0.5f);
	render_draw_list_rect(&list, { .x = 4.0f, .y = 90.0f, .width = 16.0f, .height = 4.0f }, white);
	render_draw_list_set_opacity(&list, 1.0f);
	assert(render_draw_list_push_clip(&list, { .x = 110.0f, .y = 24.0f, .width = 14.0f, .height = 14.0f }));
	render_draw_list_circle(&list, { 117.0f, 31.0f }, 8.0f, blue);
	assert(render_draw_list_pop_clip(&list));
	render_draw_list_end(&list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	char[] actual;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &actual, &error));
	defer alloc::free(mem, actual.ptr);

	rl::RLRenderTexture2D ref_target = rl::load_render_texture(128, 96);
	assert(ref_target.is_valid());
	defer rl::unload_render_texture(ref_target);
	rl::begin_texture_mode(ref_target);
	rl::clear_background({ 0, 0, 0, 255 });
	rl::draw_rectangle_rec({ .x = 4.0f, .y = 4.0f, .width = 16.0f, .height = 12.0f }, red);
	rl::draw_rectangle_rounded({ .x = 24.0f, .y = 4.0f, .width = 20.0f, .height = 14.0f }, 1.0f, 4, green);
	rl::draw_rectangle_rounded_lines_ex(
		{ .x = 48.0f, .y = 4.0f, .width = 20.0f, .height = 14.0f },
		1.0f,
		4,
		2.0f,
		blue
	);
	rl::draw_rectangle_rounded_lines_ex(
		{ .x = 72.0f, .y = 4.0f, .width = 20.0f, .height = 14.0f },
		1.0f,
		4,
		1.0f,
		yellow
	);
	rl::draw_rectangle_lines_ex({ .x = 4.0f, .y = 24.0f, .width = 16.0f, .height = 10.0f }, 2.0f, white);
	rl::draw_line_ex({ 24.0f, 26.0f }, { 42.0f, 32.0f }, 4.0f, cyan);
	rl::draw_line_v({ 24.0f, 36.0f }, { 42.0f, 36.0f }, magenta);
	rl::draw_circle_v({ 16.0f, 54.0f }, 8.0f, orange);
	rl::draw_circle_sector({ 40.0f, 54.0f }, 10.0f, math::rad_to_deg(0.5f), math::rad_to_deg(2.5f), 12, violet);
	rl::draw_circle_lines_v({ 64.0f, 54.0f }, 8.0f, cyan);
	rl::draw_ring({ 86.0f, 54.0f }, 4.0f, 8.0f, 0.0f, 360.0f, 16, teal);
	rl::draw_ring_lines({ 110.0f, 54.0f }, 3.0f, 7.0f, 0.0f, 360.0f, 12, magenta);
	rl::draw_triangle({ 4.0f, 68.0f }, { 12.0f, 84.0f }, { 20.0f, 68.0f }, red);
	rl::draw_rectangle_gradient_ex(
		{ .x = 28.0f, .y = 68.0f, .width = 24.0f, .height = 16.0f },
		red,
		green,
		blue,
		white
	);
	rl::draw_rectangle_rec({ .x = 58.0f, .y = 68.0f, .width = 8.0f, .height = 8.0f }, yellow);
	rl::draw_rectangle_rec({ .x = 70.0f, .y = 68.0f, .width = 8.0f, .height = 8.0f }, cyan);
	rl::draw_texture_pro(
		rl_tex,
		{ .x = 2.0f, .y = 0.0f, .width = 2.0f, .height = 4.0f },
		{ .x = 84.0f, .y = 68.0f, .width = 16.0f, .height = 16.0f },
		{ 0.0f, 0.0f },
		0.0f,
		white
	);
	rl::draw_texture_pro(
		rl_tex,
		{ .x = 0.0f, .y = 0.0f, .width = 4.0f, .height = 4.0f },
		{ .x = 104.0f, .y = 68.0f, .width = 16.0f, .height = 8.0f },
		{ 0.0f, 0.0f },
		math::rad_to_deg(0.5f),
		{ (char)255, (char)200, (char)150, (char)255 }
	);
	rl::draw_rectangle_rec(
		{ .x = 4.0f, .y = 90.0f, .width = 16.0f, .height = 4.0f },
		{ (char)255, (char)255, (char)255, (char)128 }
	);
	rl::begin_scissor_mode(110, 24, 14, 14);
	rl::draw_circle_v({ 117.0f, 31.0f }, 8.0f, blue);
	rl::end_scissor_mode();
	rl::end_texture_mode();
	rl::RLImage ref_image = rl::load_image_from_texture(ref_target.texture);
	assert(ref_image.is_valid());
	if (ref_image.format != rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8)
	{
		rl::image_format(&ref_image, rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8);
	}
	usz stride      = 128 * 4;
	char[] expected = alloc::alloc_array(mem, char, 128 * 96 * 4);
	defer alloc::free(mem, expected.ptr);
	for (int row = 0; row < 96; row++)
	{
		mem::copy(expected.ptr + (usz)row * stride, (char*)ref_image.data + (usz)(95 - row) * stride, (sz)stride);
	}
	rl::unload_image(ref_image);
	int mismatched = 0;
	for (int y = 0; y < 96; y++)
	{
		for (int x = 0; x < 128; x++)
		{
			usz index = ((usz)y * 128 + (usz)x) * 4;
			for (int c = 0; c < 4; c++)
			{
				int diff = (int)actual[index + (usz)c] - (int)expected[index + (usz)c];
				if (diff < 0) diff = -diff;
				if (diff > 2) mismatched++;
			}
		}
	}
	assert(mismatched == 0);
	rl::unload_texture(rl_tex);
	assert(render_texture_destroy(texture));
	assert(render_texture_destroy(reference_tex));
	assert(render_target_destroy(target));
}