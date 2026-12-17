module yun::skin @test;
import raylib6::rl;
import std::collections::object;
import std::core::dstring;
import std::encoding::json;
import std::math;
import std::os::env;
import yun::settings;
import yun::test_support;

macro void apply_text(String text, String base, settings::SettingLayer layer)
{
	Object*? parsed = json::parse(tmem, text);
	if (catch err = parsed)
	{
		test_support::fail("test setup: invalid skin JSON fixture");
		return;
	}
	Object* obj = parsed;
	skin::apply_object(obj, base, layer);
	obj.free();
}

fn void test_surface_names()
{
	assert(surface_from_name("app") == (int)SurfaceId.APP);
	assert(surface_from_name("card") == (int)SurfaceId.CARD);
	assert(surface_from_name("folder_title") == (int)SurfaceId.FOLDER_TITLE);
	assert(surface_from_name("focus_backdrop") == (int)SurfaceId.FOCUS_BACKDROP);
	assert(surface_from_name("nope") == -1);
	for (int i = 0; i < (int)SurfaceId.COUNT; i++)
	{
		assert(surface_from_name(surface_name((SurfaceId)i)) == i);
	}
}

fn void test_parse_color()
{
	RLColor c = parse_color("#112233", { 0, 0, 0, 0 });
	assert(c[0] == 0x11 && c[1] == 0x22 && c[2] == 0x33 && c[3] == 255);
	RLColor a = parse_color("#11223344", { 0, 0, 0, 0 });
	assert(a[3] == 0x44);
	RLColor fallback = { 1, 2, 3, 4 };
	RLColor bad      = parse_color("nope", fallback);
	assert(bad[0] == 1 && bad[3] == 4);
	assert(color_valid("#112233"));
	assert(color_valid("#11223344"));
	assert(!color_valid("#11223"));
	assert(!color_valid("#1122334"));
	assert(!color_valid("#11223g"));
	assert(!color_valid("112233"));
}

fn void test_name_round_trips()
{
	@pool()
	{
		assert(fit_name(SurfaceFit.COVER).compare_to("cover") == 0);
		assert(fit_name(SurfaceFit.CONTAIN).compare_to("contain") == 0);
		assert(fit_name(SurfaceFit.STRETCH).compare_to("stretch") == 0);
		assert(fit_name(SurfaceFit.TILE).compare_to("tile") == 0);
		for (int i = 0; i < 4; i++)
		{
			assert((int)fit_for_name(fit_name((SurfaceFit)i)) == i);
		}
		assert(card_style_name(CardStyle.PAPER).compare_to("paper") == 0);
		assert(card_style_for_name("glass") == CardStyle.FLAT);
		assert(card_style_for_name("clay") == CardStyle.FLAT);
		assert(card_style_for_name("blueprint") == CardStyle.BLUEPRINT);
		assert(card_style_for_name("nope") == CardStyle.FLAT);
		assert(folder_style_name(FolderStyle.EXPLORER).compare_to("explorer") == 0);
		assert(folder_style_for_name("tray") == FolderStyle.TRAY);
		assert(folder_style_for_name("box") == FolderStyle.BOX);
		assert(folder_style_for_name("nope") == FolderStyle.CLASSIC);
		assert(style_profile_for_name("classic") == StyleProfile.MINIMAL);
		assert(style_profile_for_name("paper") == StyleProfile.PAPER);
		assert(style_profile_for_name("glass") == StyleProfile.MINIMAL);
		assert(style_profile_for_name("clay") == StyleProfile.MINIMAL);
		assert(style_profile_for_name("blueprint") == StyleProfile.BLUEPRINT);
		assert(style_profile_for_name("nope") == StyleProfile.MINIMAL);
		String color = format_color(tmem, { 0x11, 0x22, 0x33, 255 });
		assert(color.compare_to("#112233") == 0);
		String alpha = format_color(tmem, { 0x11, 0x22, 0x33, 0x44 });
		assert(alpha.compare_to("#11223344") == 0);
	};
}

fn void test_layer_precedence()
{
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		apply_text(
			"{\"preset\":\"paper\",\"cards\":{\"closed_height\":120},\"surfaces\":{\"card\":{\"image\":\"global.png\",\"opacity\":0.5,\"fps\":60,\"fit\":\"contain\"}}}",
			"/global",
			settings::SettingLayer.GLOBAL
		);
		assert(preset().compare_to("paper") == 0);
		assert(card_style() == CardStyle.PAPER);
		assert(folder_style() == FolderStyle.EXPLORER);
		assert(closed_height() == 120.0f);
		assert(surface(SurfaceId.CARD).image.compare_to("global.png") == 0);
		assert(surface(SurfaceId.CARD).path.compare_to("/global/global.png") == 0);
		assert(surface(SurfaceId.CARD).fit == SurfaceFit.CONTAIN);
		assert(math::abs(surface(SurfaceId.CARD).opacity - 0.5f) < 0.0001f);
		assert(math::abs(surface(SurfaceId.CARD).fps - 60.0f) < 0.0001f);
		assert(surface_source(SurfaceId.CARD, SurfaceField.OPACITY) == settings::SettingLayer.GLOBAL);
		assert(surface_source(SurfaceId.CARD, SurfaceField.FPS) == settings::SettingLayer.GLOBAL);
		assert(math::abs(surface(SurfaceId.APP).opacity - SURFACE_IMAGE_OPACITY) < 0.0001f);
		assert(math::abs(surface(SurfaceId.APP).fps - SURFACE_IMAGE_FPS) < 0.0001f);

		apply_text(
			"{\"cards\":{\"style\":\"glass\"},\"surfaces\":{\"card\":{\"opacity\":0.8,\"fps\":12,\"fit\":\"tile\"}}}",
			"/project",
			settings::SettingLayer.PROJECT
		);
		assert(card_style() == CardStyle.FLAT);
		assert(surface(SurfaceId.CARD).path.compare_to("/global/global.png") == 0);
		assert(surface(SurfaceId.CARD).fit == SurfaceFit.TILE);
		assert(math::abs(surface(SurfaceId.CARD).opacity - 0.8f) < 0.0001f);
		assert(math::abs(surface(SurfaceId.CARD).fps - 12.0f) < 0.0001f);
		assert(surface_source(SurfaceId.CARD, SurfaceField.IMAGE) == settings::SettingLayer.GLOBAL);
		assert(surface_source(SurfaceId.CARD, SurfaceField.OPACITY) == settings::SettingLayer.PROJECT);
		assert(surface_source(SurfaceId.CARD, SurfaceField.FPS) == settings::SettingLayer.PROJECT);
		assert(surface_source(SurfaceId.CARD, SurfaceField.TINT) == settings::SettingLayer.DEFAULT);
		assert(surface_source_any(SurfaceId.CARD) == settings::SettingLayer.PROJECT);
		assert(preset_source() == settings::SettingLayer.GLOBAL);
		assert(card_style_source() == settings::SettingLayer.PROJECT);
		assert(folder_style_source() == settings::SettingLayer.GLOBAL);
		assert(closed_height_source() == settings::SettingLayer.GLOBAL);
		assert(language_colors_source() == settings::SettingLayer.DEFAULT);
	};
}

fn void test_image_scope_layers()
{
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		assert(image_scope() == ImageScope.SELECTED);
		assert(!show_image(false));
		assert(show_image(true));
		apply_text("{\"image_scope\":\"all\"}", "/global", settings::SettingLayer.GLOBAL);
		assert(image_scope() == ImageScope.ALL);
		assert(show_image(false));
		assert(image_scope_source() == settings::SettingLayer.GLOBAL);
		apply_text("{\"image_scope\":\"selected\"}", "/project", settings::SettingLayer.PROJECT);
		assert(image_scope() == ImageScope.SELECTED);
		assert(!show_image(false));
		assert(image_scope_source() == settings::SettingLayer.PROJECT);
		clear_image_scope(settings::SettingLayer.PROJECT);
		assert(image_scope() == ImageScope.ALL);
		assert(image_scope_source() == settings::SettingLayer.GLOBAL);
		clear_layer(settings::SettingLayer.GLOBAL);
		assert(image_scope() == ImageScope.SELECTED);
		assert(image_scope_source() == settings::SettingLayer.DEFAULT);
	};
}

fn void test_preset_override_order()
{
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		apply_text("{\"preset\":\"paper\",\"cards\":{\"style\":\"flat\"}}", "/global", settings::SettingLayer.GLOBAL);
		assert(card_style() == CardStyle.FLAT);
		assert(folder_style() == FolderStyle.EXPLORER);
		apply_text(
			"{\"preset\":\"glass\",\"cards\":{\"closed_height\":130},\"folders\":{\"style\":\"classic\"}}",
			"/project",
			settings::SettingLayer.PROJECT
		);
		assert(preset().compare_to("classic") == 0);
		assert(card_style() == CardStyle.FLAT);
		assert(folder_style() == FolderStyle.CLASSIC);
		assert(closed_height() == 130.0f);
		clear_preset(settings::SettingLayer.PROJECT);
		assert(preset().compare_to("paper") == 0);
		assert(card_style() == CardStyle.FLAT);
		assert(folder_style() == FolderStyle.CLASSIC);
		assert(closed_height() == 130.0f);
		clear_folder_style(settings::SettingLayer.PROJECT);
		assert(folder_style() == FolderStyle.EXPLORER);
		clear_closed_height(settings::SettingLayer.PROJECT);
		assert(closed_height() == 112.0f);
	};
}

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

fn void test_clamping_and_clear_inherits()
{
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		apply_text(
			"{\"cards\":{\"closed_height\":10},\"surfaces\":{\"app\":{\"opacity\":0.4,\"speed\":-2,\"fps\":0}}}",
			"/global",
			settings::SettingLayer.GLOBAL
		);
		assert(closed_height() >= 40.0f);
		assert(closed_height() <= 240.0f);
		assert(surface(SurfaceId.APP).speed == 0.0f);
		assert(math::abs(surface(SurfaceId.APP).opacity - 0.4f) < 0.0001f);
		assert(math::abs(surface(SurfaceId.APP).fps - SURFACE_FPS_MIN) < 0.0001f);
		assert(surface_source(SurfaceId.APP, SurfaceField.OPACITY) == settings::SettingLayer.GLOBAL);
		assert(surface_source(SurfaceId.APP, SurfaceField.FPS) == settings::SettingLayer.GLOBAL);
		apply_text(
			"{\"cards\":{\"closed_height\":999},\"surfaces\":{\"app\":{\"opacity\":2.0,\"fps\":999}}}",
			"/project",
			settings::SettingLayer.PROJECT
		);
		assert(closed_height() == 240.0f);
		assert(surface(SurfaceId.APP).opacity == SURFACE_OPACITY_MAX);
		assert(surface(SurfaceId.APP).fps == SURFACE_FPS_MAX);
		assert(surface_source(SurfaceId.APP, SurfaceField.OPACITY) == settings::SettingLayer.PROJECT);
		assert(surface_source(SurfaceId.APP, SurfaceField.FPS) == settings::SettingLayer.PROJECT);
		clear_surface_field(SurfaceId.APP, SurfaceField.OPACITY, settings::SettingLayer.PROJECT);
		clear_surface_field(SurfaceId.APP, SurfaceField.FPS, settings::SettingLayer.PROJECT);
		assert(math::abs(surface(SurfaceId.APP).opacity - 0.4f) < 0.0001f);
		assert(math::abs(surface(SurfaceId.APP).fps - SURFACE_FPS_MIN) < 0.0001f);
		assert(surface_source(SurfaceId.APP, SurfaceField.OPACITY) == settings::SettingLayer.GLOBAL);
		assert(surface_source(SurfaceId.APP, SurfaceField.FPS) == settings::SettingLayer.GLOBAL);
		clear_surface_field(SurfaceId.APP, SurfaceField.OPACITY, settings::SettingLayer.GLOBAL);
		clear_surface_field(SurfaceId.APP, SurfaceField.FPS, settings::SettingLayer.GLOBAL);
		assert(math::abs(surface(SurfaceId.APP).opacity - SURFACE_IMAGE_OPACITY) < 0.0001f);
		assert(math::abs(surface(SurfaceId.APP).fps - SURFACE_IMAGE_FPS) < 0.0001f);
		assert(surface_source(SurfaceId.APP, SurfaceField.OPACITY) == settings::SettingLayer.DEFAULT);
		assert(surface_source(SurfaceId.APP, SurfaceField.FPS) == settings::SettingLayer.DEFAULT);
	};
}

fn void test_surface_opacity_fps_clamp_invalid()
{
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		float nan = bitcast((uint)0x7fc00000, float);
		float inf = bitcast((uint)0x7f800000, float);
		set_surface_opacity(SurfaceId.APP, -0.5f, settings::SettingLayer.PROJECT);
		assert(surface(SurfaceId.APP).opacity == SURFACE_OPACITY_MIN);
		set_surface_opacity(SurfaceId.APP, 1.5f, settings::SettingLayer.PROJECT);
		assert(surface(SurfaceId.APP).opacity == SURFACE_OPACITY_MAX);
		set_surface_opacity(SurfaceId.APP, inf, settings::SettingLayer.PROJECT);
		assert(surface(SurfaceId.APP).opacity == SURFACE_OPACITY_MAX);
		set_surface_opacity(SurfaceId.APP, -inf, settings::SettingLayer.PROJECT);
		assert(surface(SurfaceId.APP).opacity == SURFACE_OPACITY_MIN);
		set_surface_opacity(SurfaceId.APP, nan, settings::SettingLayer.PROJECT);
		assert(!math::is_nan(surface(SurfaceId.APP).opacity));
		assert(math::abs(surface(SurfaceId.APP).opacity - SURFACE_IMAGE_OPACITY) < 0.0001f);
		assert(surface(SurfaceId.APP).opacity >= SURFACE_OPACITY_MIN);
		assert(surface(SurfaceId.APP).opacity <= SURFACE_OPACITY_MAX);

		set_surface_fps(SurfaceId.APP, 0.0f, settings::SettingLayer.PROJECT);
		assert(surface(SurfaceId.APP).fps == SURFACE_FPS_MIN);
		set_surface_fps(SurfaceId.APP, -5.0f, settings::SettingLayer.PROJECT);
		assert(surface(SurfaceId.APP).fps == SURFACE_FPS_MIN);
		set_surface_fps(SurfaceId.APP, 500.0f, settings::SettingLayer.PROJECT);
		assert(surface(SurfaceId.APP).fps == SURFACE_FPS_MAX);
		set_surface_fps(SurfaceId.APP, inf, settings::SettingLayer.PROJECT);
		assert(surface(SurfaceId.APP).fps == SURFACE_FPS_MAX);
		set_surface_fps(SurfaceId.APP, -inf, settings::SettingLayer.PROJECT);
		assert(surface(SurfaceId.APP).fps == SURFACE_FPS_MIN);
		set_surface_fps(SurfaceId.APP, nan, settings::SettingLayer.PROJECT);
		assert(!math::is_nan(surface(SurfaceId.APP).fps));
		assert(math::abs(surface(SurfaceId.APP).fps - SURFACE_IMAGE_FPS) < 0.0001f);
		assert(surface(SurfaceId.APP).fps >= SURFACE_FPS_MIN);
		assert(surface(SurfaceId.APP).fps <= SURFACE_FPS_MAX);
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

fn void test_setters_and_clear_layer()
{
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		set_preset("paper", settings::SettingLayer.PROJECT);
		assert(preset().compare_to("paper") == 0);
		set_card_style(CardStyle.PAPER, settings::SettingLayer.PROJECT);
		assert(card_style() == CardStyle.PAPER);
		set_folder_style(FolderStyle.TRAY, settings::SettingLayer.PROJECT);
		assert(folder_style() == FolderStyle.TRAY);
		set_closed_height(500.0f, settings::SettingLayer.PROJECT);
		assert(closed_height() == 240.0f);
		set_language_colors(false, settings::SettingLayer.PROJECT);
		assert(!language_colors());
		set_surface_image(SurfaceId.CARD, "card.png", settings::SettingLayer.GLOBAL);
		assert(surface(SurfaceId.CARD).path.compare_to("card.png") == 0);
		assert(has_image(SurfaceId.CARD));
		set_surface_fit(SurfaceId.CARD, SurfaceFit.STRETCH, settings::SettingLayer.PROJECT);
		set_surface_opacity(SurfaceId.CARD, 0.9f, settings::SettingLayer.PROJECT);
		set_surface_tint(SurfaceId.CARD, { 1, 2, 3, 255 }, settings::SettingLayer.PROJECT);
		set_surface_scrim(SurfaceId.CARD, { 4, 5, 6, 128 }, settings::SettingLayer.PROJECT);
		set_surface_speed(SurfaceId.CARD, 3.0f, settings::SettingLayer.PROJECT);
		set_surface_fps(SurfaceId.CARD, 30.0f, settings::SettingLayer.PROJECT);
		assert(surface(SurfaceId.CARD).fit == SurfaceFit.STRETCH);
		assert(math::abs(surface(SurfaceId.CARD).opacity - 0.9f) < 0.0001f);
		assert(surface(SurfaceId.CARD).tint[1] == 2);
		assert(surface(SurfaceId.CARD).scrim[3] == (char)128);
		assert(surface(SurfaceId.CARD).speed == 3.0f);
		assert(math::abs(surface(SurfaceId.CARD).fps - 30.0f) < 0.0001f);
		assert(surface_source(SurfaceId.CARD, SurfaceField.OPACITY) == settings::SettingLayer.PROJECT);
		assert(surface_source(SurfaceId.CARD, SurfaceField.FPS) == settings::SettingLayer.PROJECT);
		clear_surface(SurfaceId.CARD, settings::SettingLayer.PROJECT);
		assert(surface(SurfaceId.CARD).path.compare_to("card.png") == 0);
		assert(surface(SurfaceId.CARD).fit == SurfaceFit.COVER);
		assert(math::abs(surface(SurfaceId.CARD).opacity - SURFACE_IMAGE_OPACITY) < 0.0001f);
		assert(math::abs(surface(SurfaceId.CARD).fps - SURFACE_IMAGE_FPS) < 0.0001f);
		assert(surface_source(SurfaceId.CARD, SurfaceField.IMAGE) == settings::SettingLayer.GLOBAL);
		assert(surface_source(SurfaceId.CARD, SurfaceField.FIT) == settings::SettingLayer.DEFAULT);
		assert(surface_source(SurfaceId.CARD, SurfaceField.OPACITY) == settings::SettingLayer.DEFAULT);
		assert(surface_source(SurfaceId.CARD, SurfaceField.FPS) == settings::SettingLayer.DEFAULT);
		clear_layer(settings::SettingLayer.GLOBAL);
		assert(surface(SurfaceId.CARD).path.len == 0);
		assert(!has_image(SurfaceId.CARD));
		clear_layer(settings::SettingLayer.PROJECT);
		assert(preset().compare_to("classic") == 0);
		assert(card_style() == CardStyle.FLAT);
		assert(language_colors());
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

fn void test_write_json_round_trip()
{
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		apply_text(
			"{\"preset\":\"paper\",\"image_scope\":\"all\",\"cards\":{\"closed_height\":120,\"language_colors\":false},\"folders\":{\"style\":\"explorer\"},\"surfaces\":{\"card\":{\"image\":\"pics/card.png\",\"fit\":\"tile\",\"opacity\":0.5,\"tint\":\"#11223344\",\"scrim\":\"#00000080\",\"speed\":2,\"fps\":60}}}",
			"/global",
			settings::SettingLayer.GLOBAL
		);
		assert(has_output(settings::SettingLayer.GLOBAL));
		assert(!has_output(settings::SettingLayer.PROJECT));
		DString out;
		out.init(tmem, 256);
		write_json(&out, settings::SettingLayer.GLOBAL);
		String text = out.str_view();
		assert(text.starts_with("{\"preset\":\"paper\""));
		assert(text.contains("\"image_scope\":\"all\""));
		assert(text.contains("\"cards\":{"));
		assert(text.contains("\"closed_height\":120.0"));
		assert(text.contains("\"language_colors\":false"));
		assert(text.contains("\"folders\":{\"style\":\"explorer\"}"));
		assert(text.contains("\"image\":\"pics/card.png\""));
		assert(text.contains("\"opacity\":0.500"));
		assert(text.contains("\"tint\":\"#11223344\""));
		assert(text.contains("\"scrim\":\"#00000080\""));
		assert(text.contains("\"speed\":2.000"));
		assert(text.contains("\"fps\":60.000"));

		DString project;
		project.init(tmem, 64);
		write_json(&project, settings::SettingLayer.PROJECT);
		assert(project.str_view().compare_to("{}") == 0);

		skin::reset();
		apply_text(text, "/reload", settings::SettingLayer.GLOBAL);
		assert(preset().compare_to("paper") == 0);
		assert(image_scope() == ImageScope.ALL);
		assert(closed_height() == 120.0f);
		assert(!language_colors());
		assert(folder_style() == FolderStyle.EXPLORER);
		assert(surface(SurfaceId.CARD).image.compare_to("pics/card.png") == 0);
		assert(surface(SurfaceId.CARD).path.compare_to("/reload/pics/card.png") == 0);
		assert(surface(SurfaceId.CARD).fit == SurfaceFit.TILE);
		assert(math::abs(surface(SurfaceId.CARD).opacity - 0.5f) < 0.0001f);
		assert(surface(SurfaceId.CARD).tint[0] == 0x11);
		assert(surface(SurfaceId.CARD).tint[3] == 0x44);
		assert(surface(SurfaceId.CARD).scrim[3] == (char)0x80);
		assert(surface(SurfaceId.CARD).speed == 2.0f);
		assert(math::abs(surface(SurfaceId.CARD).fps - 60.0f) < 0.0001f);
		skin::reset();
		assert(math::abs(surface(SurfaceId.APP).opacity - SURFACE_IMAGE_OPACITY) < 0.0001f);
		assert(math::abs(surface(SurfaceId.APP).fps - SURFACE_IMAGE_FPS) < 0.0001f);
		assert(surface_source(SurfaceId.APP, SurfaceField.OPACITY) == settings::SettingLayer.DEFAULT);
		assert(surface_source(SurfaceId.APP, SurfaceField.FPS) == settings::SettingLayer.DEFAULT);
		out.free();
		project.free();
	};
}

fn void test_surface_opacity_fps_apply_to_all_surfaces()
{
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		assert(math::abs(SURFACE_IMAGE_OPACITY - 0.25f) < 0.0001f);
		assert(math::abs(SURFACE_IMAGE_FPS - 24.0f) < 0.0001f);
		for (int i = 0; i < (int)SurfaceId.COUNT; i++)
		{
			SurfaceConfig cfg = surface((SurfaceId)i);
			assert(math::abs(cfg.opacity - SURFACE_IMAGE_OPACITY) < 0.0001f);
			assert(math::abs(cfg.fps - SURFACE_IMAGE_FPS) < 0.0001f);
			assert(surface_source((SurfaceId)i, SurfaceField.OPACITY) == settings::SettingLayer.DEFAULT);
			assert(surface_source((SurfaceId)i, SurfaceField.FPS) == settings::SettingLayer.DEFAULT);
		}
		DString json_text;
		json_text.init(tmem, 512);
		json_text.append_string("{\"surfaces\":{");
		for (int i = 0; i < (int)SurfaceId.COUNT; i++)
		{
			if (i > 0) json_text.append_char(',');
			(void)json_text.appendf("\"%s\":{\"opacity\":0.9,\"fps\":90,\"fit\":\"tile\"}", surface_name((SurfaceId)i));
		}
		json_text.append_string("}}");
		apply_text(json_text.str_view(), "/custom", settings::SettingLayer.GLOBAL);
		for (int i = 0; i < (int)SurfaceId.COUNT; i++)
		{
			SurfaceConfig cfg = surface((SurfaceId)i);
			assert(math::abs(cfg.opacity - 0.9f) < 0.0001f);
			assert(math::abs(cfg.fps - 90.0f) < 0.0001f);
			assert(cfg.fit == SurfaceFit.TILE);
			assert(surface_source((SurfaceId)i, SurfaceField.OPACITY) == settings::SettingLayer.GLOBAL);
			assert(surface_source((SurfaceId)i, SurfaceField.FPS) == settings::SettingLayer.GLOBAL);
			assert(surface_source((SurfaceId)i, SurfaceField.FIT) == settings::SettingLayer.GLOBAL);
		}
		json_text.free();
		for (int i = 0; i < (int)SurfaceId.COUNT; i++)
		{
			set_surface_opacity((SurfaceId)i, 0.75f, settings::SettingLayer.PROJECT);
			set_surface_fps((SurfaceId)i, 60.0f, settings::SettingLayer.PROJECT);
			SurfaceConfig cfg = surface((SurfaceId)i);
			assert(math::abs(cfg.opacity - 0.75f) < 0.0001f);
			assert(math::abs(cfg.fps - 60.0f) < 0.0001f);
			assert(surface_source((SurfaceId)i, SurfaceField.OPACITY) == settings::SettingLayer.PROJECT);
			assert(surface_source((SurfaceId)i, SurfaceField.FPS) == settings::SettingLayer.PROJECT);
			clear_surface_field((SurfaceId)i, SurfaceField.OPACITY, settings::SettingLayer.PROJECT);
			clear_surface_field((SurfaceId)i, SurfaceField.FPS, settings::SettingLayer.PROJECT);
			cfg = surface((SurfaceId)i);
			assert(math::abs(cfg.opacity - 0.9f) < 0.0001f);
			assert(math::abs(cfg.fps - 90.0f) < 0.0001f);
			assert(surface_source((SurfaceId)i, SurfaceField.OPACITY) == settings::SettingLayer.GLOBAL);
			assert(surface_source((SurfaceId)i, SurfaceField.FPS) == settings::SettingLayer.GLOBAL);
			clear_surface_field((SurfaceId)i, SurfaceField.OPACITY, settings::SettingLayer.GLOBAL);
			clear_surface_field((SurfaceId)i, SurfaceField.FPS, settings::SettingLayer.GLOBAL);
			cfg = surface((SurfaceId)i);
			assert(math::abs(cfg.opacity - SURFACE_IMAGE_OPACITY) < 0.0001f);
			assert(math::abs(cfg.fps - SURFACE_IMAGE_FPS) < 0.0001f);
			assert(surface_source((SurfaceId)i, SurfaceField.OPACITY) == settings::SettingLayer.DEFAULT);
			assert(surface_source((SurfaceId)i, SurfaceField.FPS) == settings::SettingLayer.DEFAULT);
		}
	};
}

fn void test_language_colors()
{
	RLColor c3      = language_color("a.c3");
	RLColor md      = language_color("a.md");
	RLColor unknown = language_color("a.unknown");
	assert(c3[2] > c3[0]);
	assert(md[2] > md[0]);
	assert(c3[0] != md[0] || c3[1] != md[1] || c3[2] != md[2]);
	assert(unknown[3] == 255);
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
fn void test_blueprint_preset_and_profile()
{
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		assert(style_profile() == StyleProfile.MINIMAL);
		set_preset("blueprint", settings::SettingLayer.PROJECT);
		assert(preset().compare_to("blueprint") == 0);
		assert(card_style() == CardStyle.BLUEPRINT);
		assert(folder_style() == FolderStyle.BOX);
		assert(style_profile() == StyleProfile.BLUEPRINT);
		set_preset("clay", settings::SettingLayer.PROJECT);
		assert(preset().compare_to("classic") == 0);
		assert(card_style() == CardStyle.FLAT);
		assert(style_profile() == StyleProfile.MINIMAL);
		set_preset("terminal", settings::SettingLayer.PROJECT);
		assert(card_style() == CardStyle.TERMINAL);
		assert(folder_style() == FolderStyle.BOX);
		assert(style_profile() == StyleProfile.TERMINAL);
		assert(card_style_for_name("clay") == CardStyle.FLAT);
		assert(card_style_for_name("terminal") == CardStyle.TERMINAL);
		assert(style_profile_for_name("clay") == StyleProfile.MINIMAL);
		assert(style_profile_for_name("terminal") == StyleProfile.TERMINAL);
	};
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