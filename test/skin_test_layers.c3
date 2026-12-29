module yun::skin @test;
import std::core::dstring;
import std::math;
import yun::settings;
import yun::test_support;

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