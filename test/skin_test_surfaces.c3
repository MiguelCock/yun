module yun::skin @test;
import raylib6::rl;
import std::math;
import yun::settings;
import yun::test_support;

fn void test_image_base_resolution()
{
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		apply_text(
			"{\"surfaces\":{\"folder\":{\"image\":\"pics/a.png\"}}}",
			"/home/user/.config/yun",
			settings::SettingLayer.GLOBAL
		);
		assert(surface(SurfaceId.FOLDER).path.compare_to("/home/user/.config/yun/pics/a.png") == 0);
		apply_text(
			"{\"surfaces\":{\"folder\":{\"image\":\"pics/b.png\"}}}",
			"/home/user/project/.yun",
			settings::SettingLayer.PROJECT
		);
		assert(surface(SurfaceId.FOLDER).path.compare_to("/home/user/project/.yun/pics/b.png") == 0);
		apply_text(
			"{\"surfaces\":{\"folder\":{\"image\":\"/abs/c.png\"}}}",
			"/ignored",
			settings::SettingLayer.PROJECT
		);
		assert(surface(SurfaceId.FOLDER).path.compare_to("/abs/c.png") == 0);
	};
}

fn void test_surface_tint_and_animation_use_configured_values()
{
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		set_surface_opacity(SurfaceId.APP, 0.5f, settings::SettingLayer.GLOBAL);
		set_surface_fps(SurfaceId.APP, 12.0f, settings::SettingLayer.GLOBAL);
		SurfaceConfig cfg = surface(SurfaceId.APP);
		RLColor tint      = surface_image_tint(cfg);
		assert(((int)tint[3] & 0xFF) == (int)(255.0f * cfg.opacity));
		assert(animated_frame(1.0, 120, cfg.fps, cfg.speed, false) == 12);
		set_surface_fps(SurfaceId.APP, 60.0f, settings::SettingLayer.GLOBAL);
		cfg = surface(SurfaceId.APP);
		assert(animated_frame(1.0, 120, cfg.fps, cfg.speed, false) == 60);
	};
}

fn void test_image_path_classification_and_resolution()
{
	assert(image_path_absolute("C:\\pics\\a.png", true));
	assert(image_path_absolute("C:/pics/a.png", true));
	assert(image_path_absolute("\\\\server\\share\\pic.png", true));
	assert(image_path_absolute("\\pics\\pic.png", true));
	assert(image_path_absolute("\\\\?\\C:\\pics\\pic.png", true));
	assert(image_path_absolute("\\\\?\\UNC\\server\\share\\pic.png", true));
	assert(!image_path_absolute("C:photo.png", true));
	assert(!image_path_absolute("a:b.png", true));
	assert(image_path_absolute("/tmp/a.png", true));
	assert(image_path_absolute("/tmp/a.png", false));
	assert(!image_path_absolute("a:b.png", false));
	assert(!image_path_absolute("\\pics\\pic.png", false));

	String unc      = "\\\\server\\share\\pic.png";
	String resolved = resolve_image_path(tmem, unc, "C:\\base", true);
	assert(resolved.compare_to(unc) == 0);
	String device = "\\\\?\\C:\\pics\\pic.png";
	resolved = resolve_image_path(tmem, device, "C:\\base", true);
	assert(resolved.compare_to(device) == 0);
	String root_relative = "\\pics\\pic.png";
	resolved = resolve_image_path(tmem, root_relative, "C:\\base", true);
	assert(resolved.compare_to(root_relative) == 0);
	String colon = resolve_image_path(tmem, "a:b.png", "/base", false);
	assert(colon.compare_to("/base/a:b.png") == 0);
	String backslash = resolve_image_path(tmem, "pic\\one.png", "/base", false);
	assert(backslash.compare_to("/base/pic\\one.png") == 0);
}

fn void test_surface_readiness_and_focus_fallback()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "skin-surface-ready");
		defer test_support::temp_dir_cleanup(&tmp);
		String valid   = (String)tmp.write_small_png(tmem, "valid.png");
		String corrupt = (String)tmp.write_text(tmem, "corrupt.png", "not an image");
		String missing = (String)tmp.child(tmem, "missing.png");
		test_support::reset_skin(tmem);
		defer skin::shutdown();

		assert(!surface_ready(SurfaceId.APP));
		assert(!surface_ready(SurfaceId.FOCUS_BACKDROP));
		assert(focus_backdrop_surface() == SurfaceId.APP);

		set_surface_image(SurfaceId.FOCUS_BACKDROP, corrupt, settings::SettingLayer.PROJECT);
		assert(has_image(SurfaceId.FOCUS_BACKDROP));
		assert(!surface_ready(SurfaceId.FOCUS_BACKDROP));
		assert(focus_backdrop_surface() == SurfaceId.APP);

		set_surface_image(SurfaceId.APP, valid, settings::SettingLayer.PROJECT);
		assert(surface_ready(SurfaceId.APP));
		assert(!surface_ready(SurfaceId.FOCUS_BACKDROP));
		assert(focus_backdrop_surface() == SurfaceId.APP);

		set_surface_image(SurfaceId.FOCUS_BACKDROP, valid, settings::SettingLayer.PROJECT);
		assert(surface_ready(SurfaceId.FOCUS_BACKDROP));
		assert(focus_backdrop_surface() == SurfaceId.FOCUS_BACKDROP);

		set_surface_image(SurfaceId.FOCUS_BACKDROP, missing, settings::SettingLayer.PROJECT);
		assert(!surface_ready(SurfaceId.FOCUS_BACKDROP));
		assert(focus_backdrop_surface() == SurfaceId.APP);

		set_surface_image(SurfaceId.APP, corrupt, settings::SettingLayer.PROJECT);
		assert(!surface_ready(SurfaceId.APP));
		assert(focus_backdrop_surface() == SurfaceId.APP);
	};
}

fn void test_surface_layer_path_scopes()
{
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		apply_text("{\"surfaces\":{\"app\":{\"image\":\"global.png\"}}}", "/global", settings::SettingLayer.GLOBAL);
		assert(surface_layer_path(tmem, SurfaceId.APP, settings::SettingLayer.GLOBAL)
			.compare_to("/global/global.png") == 0);
		assert(surface_layer_path(tmem, SurfaceId.APP, settings::SettingLayer.PROJECT).len == 0);

		apply_text("{\"surfaces\":{\"app\":{\"image\":\"project.png\"}}}", "/project", settings::SettingLayer.PROJECT);
		assert(surface(SurfaceId.APP).path.compare_to("/project/project.png") == 0);
		assert(surface_layer_path(tmem, SurfaceId.APP, settings::SettingLayer.GLOBAL)
			.compare_to("/global/global.png") == 0);
		assert(surface_layer_path(tmem, SurfaceId.APP, settings::SettingLayer.PROJECT)
			.compare_to("/project/project.png") == 0);

		clear_surface(SurfaceId.APP, settings::SettingLayer.PROJECT);
		assert(surface_layer_path(tmem, SurfaceId.APP, settings::SettingLayer.PROJECT).len == 0);
		assert(surface_layer_path(tmem, SurfaceId.APP, settings::SettingLayer.GLOBAL)
			.compare_to("/global/global.png") == 0);
		assert(surface_layer_path(tmem, SurfaceId.APP, settings::SettingLayer.DEFAULT).len == 0);
	};
}

fn void test_set_image_native_path_handling()
{
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		if (!image_path_windows_style())
		{
			SurfaceConfig cfg = default_surface();
			set_image(&cfg, "a:b.png", "/base");
			assert(cfg.path.compare_to("/base/a:b.png") == 0);
			set_image(&cfg, "pic\\one.png", "/base");
			assert(cfg.path.compare_to("/base/pic\\one.png") == 0);
			set_image(&cfg, "/abs/a.png", "/base");
			assert(cfg.path.compare_to("/abs/a.png") == 0);
		}
	};
}

fn void test_frame_view_uses_full_frame_height()
{
	char[64] data;
	RLImage image = {
		.data = (char*)&data,
		.width = 2,
		.height = 2,
		.mipmaps = 1,
		.format = rl::RLPixelFormat.UNCOMPRESSED_R8G8B8,
	};
	int frame_bytes = rl::get_pixel_data_size(2, 2, image.format);
	assert(frame_bytes == 12);
	for (int i = 0; i < 3; i++)
	{
		RLImage frame = frame_view(image, i);
		assert(frame.width == 2);
		assert(frame.height == 2);
		assert(frame.format == image.format);
		assert((char*)frame.data == (char*)&data + i * frame_bytes);
	}
	RLImage rgba = {
		.data = (char*)&data,
		.width = 3,
		.height = 5,
		.mipmaps = 1,
		.format = rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8,
	};
	assert(rl::get_pixel_data_size(3, 5, rgba.format) == 60);
	RLImage second = frame_view(rgba, 1);
	assert(second.width == 3);
	assert(second.height == 5);
	assert((char*)second.data == (char*)&data + 60);
}

fn void test_reassigning_surface_image_reprobes_fixed_file()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "skin-fixed-asset");
		defer test_support::temp_dir_cleanup(&tmp);
		String path = (String)tmp.write_text(tmem, "fixed.png", "not an image");
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		skin::set_surface_image(skin::SurfaceId.APP, path, settings::SettingLayer.PROJECT);
		assert(!skin::surface_ready(skin::SurfaceId.APP));
		(void)tmp.write_small_png(tmem, "fixed.png");
		skin::set_surface_image(skin::SurfaceId.APP, path, settings::SettingLayer.PROJECT);
		assert(skin::surface_ready(skin::SurfaceId.APP));
	};
}