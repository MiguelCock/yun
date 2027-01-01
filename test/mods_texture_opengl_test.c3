module yun::render @test;

import raylib6::rl;
import std::core::mem;
import std::core::mem::alloc;
import std::math::geometry;
import yun::mods;
import yun::mods_texture_helpers;
import yun::notify;
import yun::project;
import yun::render_text_helpers;
import yun::render_workspace_helpers;
import yun::test_support;

fn void test_mod_texture_opengl_packed_draw_and_above_no_clear()
{
	render::render_shutdown();
	if (!render_text_helpers::display_available())
	{
		test_support::skip("mod texture OpenGL test requires a display");
		return;
	}
	rl::set_trace_log_level(rl::RLTraceLogLevel.ERROR);
	defer rl::set_trace_log_level(rl::RLTraceLogLevel.INFO);
	rl::set_config_flags(rl::RLConfigFlag.WINDOW_HIDDEN);
	rl::init_window(160, 120, "Yun Mod Texture OpenGL Test");
	if (!rl::is_window_ready())
	{
		test_support::skip("mod texture OpenGL window/context is unavailable");
		return;
	}
	defer rl::close_window();
	RenderError error;
	assert(render::render_init("opengl", true, "", false, &error));
	defer render::render_shutdown();
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "mods-texture-opengl");
		defer test_support::temp_dir_cleanup(&dir);
		mods_texture_helpers::write_plain_image_mod(&dir, "pic.bmp", 20, 20, 24, 24);
		mods_texture_helpers::write_two_tone_bmp(&dir, ".yun/mods/pic.bmp", 4, 4, { 255, 0, 0 }, { 0, 0, 255 });

		project::Project project;
		test_support::init_project(&project, mem, dir.path);
		defer project.destroy();
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		bool project_open = true;
		mods::Mods registry;
		test_support::init_mods(&registry, &project, &notifier, &project_open);
		defer registry.destroy();
		registry.load_project((String)project.root);
		registry.apply_settings(true, true, false);
		assert(registry.mods.len() == 1);

		assert(render::render_workspace_begin({ 0, 0, 0, 255 }, &error));
		registry.draw(mods::ModOverlay.ABOVE);
		render::render_workspace_end();
		assert(registry.mods[0].textures.len() == 1);
		registry.prepare_draw();
		assert(registry.mods[0].textures[0].texture != 0);

		assert(render::render_workspace_begin({ 0, 0, 0, 255 }, &error));
		registry.draw(mods::ModOverlay.ABOVE);
		render::render_workspace_end();
		char[] pixels;
		int width;
		int height;
		assert(render_workspace_helpers::workspace_capture_screen(&pixels, &width, &height));
		defer alloc::free(mem, pixels.ptr);
		assert(width == 160 && height == 120);
		assert(render_workspace_helpers::workspace_pixel_near(pixels, width, height, 24, 30, { 255, 0, 0, 255 }, 4));
		assert(render_workspace_helpers::workspace_pixel_near(pixels, width, height, 39, 30, { 0, 0, 255, 255 }, 4));
		assert(render_workspace_helpers::workspace_pixel_near(pixels, width, height, 4, 4, { 0, 0, 0, 255 }, 4));
		RenderWorkspaceDiagnostics diag = render::render_workspace_diagnostics();
		assert(diag.legacy_blocks == 0 && diag.submit_failures == 0);

		assert(render::render_workspace_begin({ 0, 0, 0, 255 }, &error));
		render::render_workspace_rect(
			{ .x = 0.0f, .y = 0.0f, .width = 12.0f, .height = 12.0f },
			{ (char)255, (char)255, (char)0, (char)255 }
		);
		render::render_workspace_end();
		assert(render::render_workspace_begin_no_clear(&error));
		registry.draw(mods::ModOverlay.ABOVE);
		render::render_workspace_end();
		char[] above;
		int aw;
		int ah;
		assert(render_workspace_helpers::workspace_capture_screen(&above, &aw, &ah));
		defer alloc::free(mem, above.ptr);
		assert(render_workspace_helpers::workspace_pixel_near(above, aw, ah, 4, 4, { 255, 255, 0, 255 }, 4));
		assert(render_workspace_helpers::workspace_pixel_near(above, aw, ah, 24, 30, { 255, 0, 0, 255 }, 4));
		assert(render_workspace_helpers::workspace_pixel_near(above, aw, ah, 39, 30, { 0, 0, 255, 255 }, 4));
	};
}