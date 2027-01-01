module yun::ui @test;

import raylib6::rl;
import std::math::geometry;
import yun::render;
import yun::settings;
import yun::skin;
import yun::style;
import yun::test_support;
import yun::theme;

const String[] GLASS_TEST_PRESETS = {
	"classic",
	"paper",
	"blueprint",
	"terminal",
};

fn void test_glass_mode_names_resolution_and_fallback()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	assert(glass_mode() == GlassMode.OFF);
	set_glass_mode(GlassMode.FROSTED);
	assert(glass_mode() == GlassMode.FROSTED);
	assert(glass_mode_name(GlassMode.OFF).compare_to("off") == 0);
	assert(glass_mode_name(GlassMode.FROSTED).compare_to("frosted") == 0);
	assert(glass_mode_name(GlassMode.LIQUID).compare_to("liquid") == 0);
	assert(glass_mode_from_name("frosted") == GlassMode.FROSTED);
	assert(glass_mode_from_name("liquid") == GlassMode.LIQUID);
	assert(glass_mode_from_name("off") == GlassMode.OFF);
	assert(glass_mode_from_name("bogus") == GlassMode.OFF);

	GlassResolution off = glass_resolve(GlassMode.OFF, false, true);
	assert(off.effective == GlassMode.OFF && off.reason.compare_to("disabled") == 0);
	GlassResolution frosted = glass_resolve(GlassMode.FROSTED, false, true);
	assert(frosted.effective == GlassMode.FROSTED && frosted.reason.len == 0);
	GlassResolution frosted_reduced = glass_resolve(GlassMode.FROSTED, true, true);
	assert(frosted_reduced.effective == GlassMode.FROSTED && frosted_reduced.reason.len == 0);
	GlassResolution liquid = glass_resolve(GlassMode.LIQUID, false, true);
	assert(liquid.effective == GlassMode.LIQUID && liquid.reason.len == 0);
	GlassResolution liquid_reduced = glass_resolve(GlassMode.LIQUID, true, true);
	assert(liquid_reduced.effective == GlassMode.OFF && liquid_reduced.reason.compare_to("reduced_motion") == 0);
	GlassResolution unsupported = glass_resolve(GlassMode.FROSTED, false, false);
	assert(unsupported.effective == GlassMode.OFF && unsupported.reason.compare_to("unsupported") == 0);
	GlassResolution liquid_unsupported = glass_resolve(GlassMode.LIQUID, false, false);
	assert(liquid_unsupported.effective == GlassMode.OFF && liquid_unsupported.reason.compare_to("unsupported") == 0);

	assert(glass_surface_supported(skin::SurfaceId.PANEL, 8.0f));
	assert(glass_surface_supported(skin::SurfaceId.MENU, 6.0f));
	assert(!glass_surface_supported(skin::SurfaceId.PANEL, 0.0f));
	assert(!glass_surface_supported(skin::SurfaceId.PANEL_HEADER, 8.0f));
	assert(!glass_surface_supported(skin::SurfaceId.APP, 8.0f));
	assert(!glass_surface_supported(skin::SurfaceId.TOPBAR, 8.0f));
	assert(!glass_surface_supported(skin::SurfaceId.CONSOLE, 8.0f));
	assert(!glass_surface_supported(skin::SurfaceId.CARD, 8.0f));
	glass_reset();
	assert(glass_mode() == GlassMode.OFF);
}

fn void test_glass_surface_params_tokens_and_validation()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	Theme* t = theme::current();
	assert(((int)t.glass_tint[3] & 0xFF) >= 128);
	assert(((int)t.glass_tint[3] & 0xFF) <= 255);
	assert(theme::contrast(t.glass_edge, t.panel_bg) >= 2.0f);
	Rect r                            = { .x = 10.0f, .y = 20.0f, .width = 300.0f, .height = 200.0f };
	render::RenderGlassParams frosted = glass_surface_params(r, 10.0f, GlassMode.FROSTED);
	render::RenderGlassParams liquid  = glass_surface_params(r, 10.0f, GlassMode.LIQUID);
	assert(frosted.rect.x == 10.0f && frosted.rect.width == 300.0f && frosted.radius == 10.0f);
	assert(frosted.blur_radius == 12.0f && frosted.refraction == 0.0f && frosted.edge_highlight > 0.0f);
	assert(liquid.blur_radius >= frosted.blur_radius && liquid.refraction > 0.0f
		&& liquid.edge_highlight >= frosted.edge_highlight);
	assert(test_support::color_same_rgba(frosted.tint, t.glass_tint));
	assert(test_support::color_same_rgba(liquid.edge_color, t.glass_edge));
	render::RenderError error;
	assert(render::render_glass_validate_params(frosted, &error));
	assert(render::render_glass_validate_params(liquid, &error));
	render::RenderGlassParams bad = frosted;
	bad.rect.width = 0.0f;
	assert(!render::render_glass_validate_params(
		bad,
		&error
	) && error.kind == render::RenderErrorKind.INVALID_ARGUMENT);
	bad = frosted;
	bad.blur_radius = -1.0f;
	assert(!render::render_glass_validate_params(
		bad,
		&error
	) && error.kind == render::RenderErrorKind.INVALID_ARGUMENT);
	bad = frosted;
	bad.blur_radius = render::RENDER_GLASS_MAX_BLUR_RADIUS + 1.0f;
	assert(!render::render_glass_validate_params(bad, &error) && error.kind == render::RenderErrorKind.LIMIT);
	bad = frosted;
	bad.refraction = render::RENDER_GLASS_MAX_REFRACTION + 1.0f;
	assert(!render::render_glass_validate_params(bad, &error) && error.kind == render::RenderErrorKind.LIMIT);
	bad = frosted;
	bad.edge_highlight = 1.5f;
	assert(!render::render_glass_validate_params(
		bad,
		&error
	) && error.kind == render::RenderErrorKind.INVALID_ARGUMENT);
}

fn void test_glass_contrast_across_themes_presets_and_skins()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		RLColor dark_backdrop  = { (char)8, (char)8, (char)12, (char)255 };
		RLColor light_backdrop = { (char)248, (char)248, (char)252, (char)255 };
		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			for (usz pi = 0; pi < GLASS_TEST_PRESETS.len; pi++)
			{
				skin::set_preset(GLASS_TEST_PRESETS[pi], settings::SettingLayer.PROJECT);
				style::sync_chrome();
				Theme* t                = theme::current();
				RLColor dark_composite  = theme::blend(t.glass_tint, dark_backdrop);
				RLColor light_composite = theme::blend(t.glass_tint, light_backdrop);
				assert(theme::contrast(t.panel_text, dark_composite) >= 4.5f);
				assert(theme::contrast(t.panel_text, light_composite) >= 4.5f);
				assert(theme::contrast(t.panel_dim, dark_composite) >= 3.2f);
				assert(theme::contrast(t.panel_dim, light_composite) >= 3.2f);
				assert(theme::contrast(t.focus_ring, dark_composite) >= 3.0f);
				assert(theme::contrast(t.focus_ring, light_composite) >= 3.0f);
				assert(theme::contrast(t.glass_edge, dark_composite) >= 2.0f);
				assert(theme::contrast(t.glass_edge, light_composite) >= 2.0f);
			}
		}
	};
}