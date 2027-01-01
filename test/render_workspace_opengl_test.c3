module yun::render @test;

import raylib6::rl;
import std::core::mem;
import std::core::mem::alloc;
import std::math::geometry;
import yun::render_primitives_helpers;
import yun::render_workspace_helpers;
import yun::render_text_helpers;
import yun::test_support;

fn void test_workspace_opengl_primitives_clips_legacy_and_texture()
{
	render_shutdown();
	defer render_shutdown();
	if (!render_text_helpers::display_available())
	{
		test_support::skip("OpenGL workspace test requires a display");
		return;
	}
	rl::set_trace_log_level(rl::RLTraceLogLevel.ERROR);
	defer rl::set_trace_log_level(rl::RLTraceLogLevel.INFO);
	rl::set_config_flags(rl::RLConfigFlag.WINDOW_HIDDEN);
	rl::init_window(160, 120, "Yun Workspace OpenGL Test");
	if (!rl::is_window_ready())
	{
		test_support::skip("OpenGL workspace window/context is unavailable");
		return;
	}
	defer rl::close_window();
	RenderError error;
	assert(render_init("opengl", true, "", false, &error));
	RenderTexture texture = render_primitives_helpers::create_two_tone_texture(
		4,
		4,
		{ (char)255, (char)0, (char)0, (char)255 },
		{ (char)0, (char)0, (char)255, (char)255 },
		&error
	);
	assert(texture != 0);
	defer (void)render_texture_destroy(texture);
	assert(render_workspace_begin({ 0, 0, 0, 255 }, &error));
	render_workspace_rect(
		{ .x = 4.0f, .y = 4.0f, .width = 16.0f, .height = 12.0f },
		{ (char)255, (char)0, (char)0, (char)255 }
	);
	assert(render_workspace_push_transform(
		{
			.translation = { 40.0f, 4.0f },
			.scale = { 2.0f, 2.0f },
			.rotation_radians = 0.0f,
		}
	));
	render_workspace_rect(
		{ .x = 0.0f, .y = 0.0f, .width = 8.0f, .height = 8.0f },
		{ (char)0, (char)255, (char)0, (char)255 }
	);
	assert(render_workspace_pop_transform());
	assert(render_workspace_push_clip({ .x = 64.0f, .y = 4.0f, .width = 12.0f, .height = 12.0f }));
	render_workspace_rect(
		{ .x = 60.0f, .y = 0.0f, .width = 30.0f, .height = 24.0f },
		{ (char)0, (char)0, (char)255, (char)255 }
	);
	assert(render_workspace_pop_clip());
	render_workspace_texture_pro(
		texture,
		{ .x = 0.0f, .y = 0.0f, .width = 4.0f, .height = 4.0f },
		{ .x = 84.0f, .y = 4.0f, .width = 16.0f, .height = 16.0f },
		{ 0.0f, 0.0f },
		0.0f,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_workspace_legacy_begin();
	rl::draw_rectangle_rec(
		{ .x = 104.0f, .y = 4.0f, .width = 8.0f, .height = 12.0f },
		{ (char)255, (char)255, (char)0, (char)255 }
	);
	render_workspace_legacy_end();
	render_workspace_rect(
		{ .x = 108.0f, .y = 8.0f, .width = 12.0f, .height = 12.0f },
		{ (char)255, (char)0, (char)255, (char)255 }
	);
	render_workspace_end();
	RenderWorkspaceDiagnostics diag = render_workspace_diagnostics();
	assert(diag.frames == 1 && diag.legacy_blocks == 1 && diag.submit_failures == 0);
	char[] pixels;
	int width;
	int height;
	assert(render_workspace_helpers::workspace_capture_screen(&pixels, &width, &height));
	defer alloc::free(mem, pixels.ptr);
	assert(width == 160 && height == 120);
	RenderColor clear = { 0, 0, 0, 255 };
	assert(render_workspace_helpers::workspace_pixel_near(pixels, width, height, 8, 8, { 255, 0, 0, 255 }, 2));
	assert(render_workspace_helpers::workspace_pixel_near(pixels, width, height, 44, 8, { 0, 255, 0, 255 }, 2));
	assert(render_workspace_helpers::workspace_pixel_near(pixels, width, height, 62, 8, clear, 2));
	assert(render_workspace_helpers::workspace_pixel_near(pixels, width, height, 66, 8, { 0, 0, 255, 255 }, 2));
	assert(render_workspace_helpers::workspace_pixel_near(pixels, width, height, 78, 8, clear, 2));
	assert(render_workspace_helpers::workspace_pixel_near(pixels, width, height, 86, 8, { 255, 0, 0, 255 }, 2));
	assert(render_workspace_helpers::workspace_pixel_near(pixels, width, height, 96, 8, { 0, 0, 255, 255 }, 2));
	assert(render_workspace_helpers::workspace_pixel_near(pixels, width, height, 106, 6, { 255, 255, 0, 255 }, 2));
	assert(render_workspace_helpers::workspace_pixel_near(pixels, width, height, 114, 12, { 255, 0, 255, 255 }, 2));
	assert(render_workspace_helpers::workspace_pixel_near(pixels, width, height, 110, 10, { 255, 0, 255, 255 }, 2));
}

fn void test_workspace_opengl_legacy_island_preserves_clip_and_transform()
{
	render_shutdown();
	defer render_shutdown();
	if (!render_text_helpers::display_available())
	{
		test_support::skip("OpenGL workspace legacy bridge test requires a display");
		return;
	}
	rl::set_trace_log_level(rl::RLTraceLogLevel.ERROR);
	defer rl::set_trace_log_level(rl::RLTraceLogLevel.INFO);
	rl::set_config_flags(rl::RLConfigFlag.WINDOW_HIDDEN);
	rl::init_window(160, 120, "Yun Workspace Legacy Bridge OpenGL Test");
	if (!rl::is_window_ready())
	{
		test_support::skip("OpenGL workspace legacy bridge window/context is unavailable");
		return;
	}
	defer rl::close_window();
	RenderError error;
	assert(render_init("opengl", true, "", false, &error));
	assert(render_workspace_begin({ 0, 0, 0, 255 }, &error));
	assert(render_workspace_push_clip({ .x = 40.0f, .y = 10.0f, .width = 40.0f, .height = 40.0f }));
	assert(render_workspace_push_transform(
		{
			.translation = { 40.0f, 10.0f },
			.scale = { 2.0f, 2.0f },
			.rotation_radians = 0.0f,
		}
	));
	render_workspace_rect(
		{ .x = 0.0f, .y = 0.0f, .width = 4.0f, .height = 4.0f },
		{ (char)255, (char)0, (char)0, (char)255 }
	);
	render_workspace_legacy_begin();
	rl::draw_rectangle_rec(
		{ .x = 4.0f, .y = 0.0f, .width = 4.0f, .height = 4.0f },
		{ (char)0, (char)0, (char)255, (char)255 }
	);
	render_workspace_legacy_end();
	render_workspace_rect(
		{ .x = 12.0f, .y = 0.0f, .width = 4.0f, .height = 4.0f },
		{ (char)0, (char)255, (char)0, (char)255 }
	);
	render_workspace_rect(
		{ .x = 30.0f, .y = 0.0f, .width = 4.0f, .height = 4.0f },
		{ (char)255, (char)255, (char)0, (char)255 }
	);
	render_workspace_end();
	RenderWorkspaceDiagnostics diag = render_workspace_diagnostics();
	assert(diag.legacy_blocks == 1 && diag.submit_failures == 0);
	char[] pixels;
	int width;
	int height;
	assert(render_workspace_helpers::workspace_capture_screen(&pixels, &width, &height));
	defer alloc::free(mem, pixels.ptr);
	assert(width == 160 && height == 120);
	assert(render_workspace_helpers::workspace_pixel_near(pixels, width, height, 42, 12, { 255, 0, 0, 255 }, 2));
	assert(render_workspace_helpers::workspace_pixel_near(pixels, width, height, 50, 12, { 0, 0, 255, 255 }, 2));
	assert(render_workspace_helpers::workspace_pixel_near(pixels, width, height, 66, 12, { 0, 255, 0, 255 }, 2));
	assert(render_workspace_helpers::workspace_pixel_near(pixels, width, height, 100, 12, { 0, 0, 0, 255 }, 2));
}

fn void test_workspace_opengl_text_parity_with_raylib_padding()
{
	render_shutdown();
	defer render_shutdown();
	if (!render_text_helpers::display_available())
	{
		test_support::skip("OpenGL workspace text test requires a display");
		return;
	}
	rl::set_trace_log_level(rl::RLTraceLogLevel.ERROR);
	defer rl::set_trace_log_level(rl::RLTraceLogLevel.INFO);
	rl::set_config_flags(rl::RLConfigFlag.WINDOW_HIDDEN);
	rl::init_window(1200, 600, "Yun Workspace Text OpenGL Test");
	if (!rl::is_window_ready())
	{
		test_support::skip("OpenGL workspace text window/context is unavailable");
		return;
	}
	defer rl::close_window();
	RenderError error;
	assert(render_init("opengl", true, "", false, &error));
	RenderFont font = render_font_load(
		{
			.atlas_page_size = 1024,
			.max_pages = 1,
			.max_glyphs = 128,
			.atlas_padding = RENDER_TEXT_TTF_PADDING,
		},
		&error
	);
	assert(font != 0);
	defer (void)render_font_destroy(font);
	String sample = "Ag!";
	for (usz i = 0; i < sample.len; i++)
	{
		RenderGlyph glyph;
		assert(render_font_glyph_ex(font, 16, (int)sample[i], &glyph, &error));
	}
	RenderColor white = { (char)255, (char)255, (char)255, (char)255 };
	assert(render_workspace_begin({ 0, 0, 0, 255 }, &error));
	RenderTextDraw draw = {
		.font = font,
		.pixel_size = 16,
		.text = sample,
		.position = { 8.0f, 8.0f },
		.scale = 1.0f,
		.rotation_radians = 0.0f,
		.color = white,
	};
	assert(render_workspace_text(draw));
	render_workspace_end();
	char[] rendered;
	int rw;
	int rh;
	assert(render_workspace_helpers::workspace_capture_screen(&rendered, &rw, &rh));
	defer alloc::free(mem, rendered.ptr);

	int[95] codepoints;
	for (int i = 0; i < 95; i++) codepoints[i] = 32 + i;
	RLFont reference = rl::load_font_ex("assets/fonts/JetBrainsMono-Regular.ttf", 16, &codepoints[0], 95);
	assert(reference.is_valid());
	defer rl::unload_font(reference);
	reference.texture.set_filter(rl::RLTextureFilter.POINT);
	assert(render_workspace_begin({ 0, 0, 0, 255 }, &error));
	render_workspace_legacy_begin();
	rl::draw_text_ex(reference, "Ag!", { 8.0f, 8.0f }, 16.0f, 0.0f, white);
	render_workspace_legacy_end();
	render_workspace_end();
	char[] expected;
	int ew;
	int eh;
	assert(render_workspace_helpers::workspace_capture_screen(&expected, &ew, &eh));
	defer alloc::free(mem, expected.ptr);
	assert(rw == ew && rh == eh && rw == 1200 && rh == 600);
	int differing = 0;
	for (int y = 0; y < rh; y++)
	{
		for (int x = 0; x < rw; x++)
		{
			usz index = ((usz)y * (usz)rw + (usz)x) * 4;
			for (int c = 0; c < 4; c++)
			{
				if (rendered[index + (usz)c] != expected[index + (usz)c])
				{
					differing++;
					break;
				}
			}
		}
	}
	assert(differing == 0);
}