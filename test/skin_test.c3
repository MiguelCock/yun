module yun::skin @test;
import raylib6::rl;
import std::collections::object;
import std::encoding::json;
import std::math;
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