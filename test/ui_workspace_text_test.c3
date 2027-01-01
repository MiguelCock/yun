module yun::ui @test;

import raylib6::rl;
import std::core::mem;
import std::core::mem::alloc;
import std::math::geometry;
import yun::render;
import yun::render_text_helpers;
import yun::render_workspace_helpers;
import yun::test_support;

fn void test_workspace_ui_text_warm_fallback_dpi_and_scaled_parity()
{
	render::render_shutdown();
	if (!render_text_helpers::display_available())
	{
		test_support::skip("UI workspace text test requires a display");
		return;
	}
	rl::set_trace_log_level(rl::RLTraceLogLevel.ERROR);
	defer rl::set_trace_log_level(rl::RLTraceLogLevel.INFO);
	rl::set_config_flags(rl::RLConfigFlag.WINDOW_HIDDEN);
	rl::init_window(420, 160, "Yun UI Workspace Text Test");
	if (!rl::is_window_ready())
	{
		test_support::skip("UI workspace text window/context is unavailable");
		return;
	}
	defer rl::close_window();
	RenderError error;
	assert(render::render_init("opengl", true, "", false, &error));
	defer render::render_shutdown();
	test_support::reset_ui();
	defer test_support::reset_ui();
	configure_fonts(null, "JetBrains Mono");
	RLFont ui_font = load_bundled_font_asset(false, 16);
	set_font(ui_font, 16);
	defer rl::unload_font(ui_font);
	RenderColor white = { (char)255, (char)255, (char)255, (char)255 };
	RenderColor black = { 0, 0, 0, 255 };

	assert(render::render_workspace_begin(black, &error));
	ulong legacy = render::render_workspace_diagnostics().legacy_blocks;
	text_draw_ex(ui_font, "Hello", { 10.0f, 10.0f }, 16.0f, 0.0f, white);
	render::render_workspace_end();
	assert(render::render_workspace_diagnostics().legacy_blocks == legacy + 1);
	prepare_workspace_text();

	assert(render::render_workspace_begin(black, &error));
	legacy = render::render_workspace_diagnostics().legacy_blocks;
	text_draw_ex(ui_font, "Hello", { 10.0f, 10.0f }, 16.0f, 0.0f, white);
	render::render_workspace_end();
	assert(render::render_workspace_diagnostics().legacy_blocks == legacy);
	char[] rendered;
	int rw;
	int rh;
	assert(render_workspace_helpers::workspace_capture_screen(&rendered, &rw, &rh));
	defer alloc::free(mem, rendered.ptr);
	assert(render_workspace_helpers::workspace_nonzero_pixel_count(rendered) > 40);
	RLFont cached16 = load_cached_font_weight(16, false);
	assert(render::render_workspace_begin(black, &error));
	render::render_workspace_legacy_begin();
	rl::draw_text_ex(cached16, "Hello", { 10.0f, 10.0f }, 16.0f, 0.0f, white);
	render::render_workspace_legacy_end();
	render::render_workspace_end();
	char[] expected;
	int ew;
	int eh;
	assert(render_workspace_helpers::workspace_capture_screen(&expected, &ew, &eh));
	defer alloc::free(mem, expected.ptr);
	assert(render_workspace_helpers::workspace_pixel_difference_count(rendered, expected) == 0);

	set_dpi(2.0f, 1.0f);
	RLFont cached32 = load_cached_font_weight(32, false);
	assert(render::render_workspace_begin(black, &error));
	legacy = render::render_workspace_diagnostics().legacy_blocks;
	text_draw_ex(ui_font, "DPI", { 10.0f, 20.0f }, 16.0f, 0.0f, white);
	render::render_workspace_end();
	assert(render::render_workspace_diagnostics().legacy_blocks == legacy + 1);
	prepare_workspace_text();
	assert(render::render_workspace_begin(black, &error));
	legacy = render::render_workspace_diagnostics().legacy_blocks;
	text_draw_ex(ui_font, "DPI", { 10.0f, 20.0f }, 16.0f, 0.0f, white);
	render::render_workspace_end();
	assert(render::render_workspace_diagnostics().legacy_blocks == legacy);
	char[] dpi_rendered;
	int drw;
	int drh;
	assert(render_workspace_helpers::workspace_capture_screen(&dpi_rendered, &drw, &drh));
	defer alloc::free(mem, dpi_rendered.ptr);
	assert(render_workspace_helpers::workspace_nonzero_pixel_count(dpi_rendered) > 30);
	assert(render::render_workspace_begin(black, &error));
	render::render_workspace_legacy_begin();
	rl::draw_text_ex(cached32, "DPI", { 10.0f, 20.0f }, 16.0f, 0.0f, white);
	render::render_workspace_legacy_end();
	render::render_workspace_end();
	char[] dpi_expected;
	int dew;
	int deh;
	assert(render_workspace_helpers::workspace_capture_screen(&dpi_expected, &dew, &deh));
	defer alloc::free(mem, dpi_expected.ptr);
	assert(render_workspace_helpers::workspace_pixel_difference_count(dpi_rendered, dpi_expected) == 0);

	set_dpi(1.0f, 1.0f);
	assert(render::render_workspace_begin(black, &error));
	assert(render::render_workspace_push_transform(
		{
			.translation = { 0.0f, 0.0f },
			.scale = { 1.5f, 1.5f },
			.rotation_radians = 0.0f,
		}
	));
	legacy = render::render_workspace_diagnostics().legacy_blocks;
	text_draw_ex(ui_font, "Scale", { 6.0f, 8.0f }, 16.0f, 0.0f, white);
	render::render_workspace_end();
	assert(render::render_workspace_diagnostics().legacy_blocks == legacy);
	char[] scale_rendered;
	int srw;
	int srh;
	assert(render_workspace_helpers::workspace_capture_screen(&scale_rendered, &srw, &srh));
	defer alloc::free(mem, scale_rendered.ptr);
	assert(render_workspace_helpers::workspace_nonzero_pixel_count(scale_rendered) > 30);
	assert(render::render_workspace_begin(black, &error));
	assert(render::render_workspace_push_transform(
		{
			.translation = { 0.0f, 0.0f },
			.scale = { 1.5f, 1.5f },
			.rotation_radians = 0.0f,
		}
	));
	render::render_workspace_legacy_begin();
	rl::draw_text_ex(cached16, "Scale", { 6.0f, 8.0f }, 16.0f, 0.0f, white);
	render::render_workspace_legacy_end();
	render::render_workspace_end();
	char[] scale_expected;
	int sew;
	int seh;
	assert(render_workspace_helpers::workspace_capture_screen(&scale_expected, &sew, &seh));
	defer alloc::free(mem, scale_expected.ptr);
	assert(render_workspace_helpers::workspace_pixel_difference_count(scale_rendered, scale_expected) == 0);

	assert(render::render_workspace_begin(black, &error));
	assert(render::render_workspace_push_transform(
		{
			.translation = { 0.0f, 0.0f },
			.scale = { 1.5f, 1.5f },
			.rotation_radians = 0.0f,
		}
	));
	legacy = render::render_workspace_diagnostics().legacy_blocks;
	text_draw_ex(ui_font, "λ", { 6.0f, 8.0f }, 16.0f, 0.0f, white);
	render::render_workspace_end();
	assert(render::render_workspace_diagnostics().legacy_blocks == legacy + 1);

	RLFont custom = load_font_with_supported_glyphs("assets/fonts/JetBrainsMono-Regular.ttf", 16);
	defer rl::unload_font(custom);
	register_workspace_text_font(custom, "missing-custom-face.ttf", false);
	assert(render::render_workspace_begin(black, &error));
	legacy = render::render_workspace_diagnostics().legacy_blocks;
	text_draw_ex(custom, "Fallback", { 10.0f, 50.0f }, 16.0f, 0.0f, white);
	render::render_workspace_end();
	assert(render::render_workspace_diagnostics().legacy_blocks == legacy + 1);
	unregister_workspace_text_font(custom);

	RLFont padded = load_font_with_supported_glyphs("assets/fonts/JetBrainsMono-Regular.ttf", 18);
	defer rl::unload_font(padded);
	padded.glyph_padding = 8;
	register_workspace_text_font(padded, "assets/fonts/JetBrainsMono-Regular.ttf", false);
	assert(render::render_workspace_begin(black, &error));
	legacy = render::render_workspace_diagnostics().legacy_blocks;
	text_draw_ex(padded, "Padding", { 10.0f, 70.0f }, 18.0f, 0.0f, white);
	render::render_workspace_end();
	assert(render::render_workspace_diagnostics().legacy_blocks == legacy + 1);
	prepare_workspace_text();
	assert(render::render_workspace_font_lookup("assets/fonts/JetBrainsMono-Regular.ttf", 18) == 0);
	assert(render::render_workspace_begin(black, &error));
	legacy = render::render_workspace_diagnostics().legacy_blocks;
	text_draw_ex(padded, "Padding", { 10.0f, 70.0f }, 18.0f, 0.0f, white);
	render::render_workspace_end();
	assert(render::render_workspace_diagnostics().legacy_blocks == legacy + 1);
	unregister_workspace_text_font(padded);

	RLFont real = load_font_with_supported_glyphs("assets/fonts/JetBrainsMono-Regular.ttf", 20);
	defer rl::unload_font(real);
	assert((int)real.glyph_padding == render::RENDER_TEXT_TTF_PADDING);
	register_workspace_text_font(real, "assets/fonts/JetBrainsMono-Regular.ttf", false);
	assert(render::render_workspace_begin(black, &error));
	legacy = render::render_workspace_diagnostics().legacy_blocks;
	text_draw_ex(real, "RealFace", { 10.0f, 95.0f }, 20.0f, 0.0f, white);
	render::render_workspace_end();
	assert(render::render_workspace_diagnostics().legacy_blocks == legacy + 1);
	prepare_workspace_text();
	assert(render::render_workspace_font_lookup("assets/fonts/JetBrainsMono-Regular.ttf", 20) != 0);
	assert(render::render_workspace_begin(black, &error));
	legacy = render::render_workspace_diagnostics().legacy_blocks;
	text_draw_ex(real, "RealFace", { 10.0f, 95.0f }, 20.0f, 0.0f, white);
	render::render_workspace_end();
	assert(render::render_workspace_diagnostics().legacy_blocks == legacy);
	register_workspace_text_font(real, "assets/fonts/JetBrainsMono-Regular.ttf", false);
	assert(workspace_text_font_path(real).len > 0);
	clear_workspace_text_fonts();
	assert(workspace_text_font_path(real).len == 0);
}