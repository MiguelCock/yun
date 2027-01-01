module yun::ui @test;

import raylib6::rl;
import std::math::geometry;
import yun::render;
import yun::settings;
import yun::skin;
import yun::style;
import yun::test_support;
import yun::theme;
import yun::ui_glass_helpers;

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
	assert(!glass_surface_supported(skin::SurfaceId.PANEL, 0.5f));
	assert(!glass_surface_supported(skin::SurfaceId.MENU, 0.0f));
	assert(!glass_surface_supported(skin::SurfaceId.PANEL_HEADER, 8.0f));
	assert(!glass_surface_supported(skin::SurfaceId.APP, 8.0f));
	assert(!glass_surface_supported(skin::SurfaceId.TOPBAR, 8.0f));
	assert(!glass_surface_supported(skin::SurfaceId.CONSOLE, 8.0f));
	assert(!glass_surface_supported(skin::SurfaceId.CARD, 8.0f));
	glass_reset();
	assert(glass_mode() == GlassMode.OFF);
}

fn void test_glass_style_radius_subset_and_presets()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		for (usz pi = 0; pi < ui_glass_helpers::PRESETS.len; pi++)
		{
			skin::set_preset(ui_glass_helpers::PRESETS[pi], settings::SettingLayer.PROJECT);
			style::sync_chrome();
			style::StyleGeometry geometry = style::geometry();
			bool rounded                  = geometry.panel_radius > 0.5f;
			if (ui_glass_helpers::PRESETS[pi].compare_to(
				"classic"
			) == 0 || ui_glass_helpers::PRESETS[pi].compare_to("paper") == 0)
			{
				assert(rounded);
				assert(glass_surface_supported(skin::SurfaceId.PANEL, geometry.panel_radius));
			}
			else
			{
				assert(!rounded);
				assert(!glass_surface_supported(skin::SurfaceId.PANEL, geometry.panel_radius));
			}
		}
	};
}

fn void test_glass_surface_params_tokens_and_validation()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	Theme* t = theme::current();
	assert(((int)t.glass_tint[3] & 0xFF) >= 200);
	assert(((int)t.glass_tint[3] & 0xFF) <= 255);
	assert(theme::contrast(t.glass_edge, t.panel_bg) >= 2.0f);
	Rect r                            = { .x = 10.0f, .y = 20.0f, .width = 300.0f, .height = 200.0f };
	render::RenderGlassParams frosted = glass_surface_params(r, 10.0f, GlassMode.FROSTED, t.panel_bg);
	render::RenderGlassParams liquid  = glass_surface_params(r, 10.0f, GlassMode.LIQUID, t.panel_bg);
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

fn void test_glass_surface_fills_preserve_state_and_contrast()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		Theme* t                          = theme::current();
		Rect r                            = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		render::RenderGlassParams panel   = glass_surface_params(r, 8.0f, GlassMode.FROSTED, t.panel_bg);
		render::RenderGlassParams menu    = glass_surface_params(r, 8.0f, GlassMode.FROSTED, t.panel_bg_alt);
		render::RenderGlassParams tooltip = glass_surface_params(r, 8.0f, GlassMode.FROSTED, t.tooltip_bg);
		render::RenderGlassParams notice  = glass_surface_params(r, 8.0f, GlassMode.FROSTED, t.notice_bg);
		RLColor ai_35                     = theme::with_alpha(t.panel_bg_alt, (char)(int)(255.0f * 0.35f));
		RLColor ai_92                     = theme::with_alpha(t.panel_bg_alt, (char)(int)(255.0f * 0.92f));
		render::RenderGlassParams ai_low  = glass_surface_params(r, 8.0f, GlassMode.FROSTED, ai_35);
		render::RenderGlassParams ai_high = glass_surface_params(r, 8.0f, GlassMode.FROSTED, ai_92);
		assert(!test_support::color_same_rgba(panel.tint, menu.tint));
		assert(!test_support::color_same_rgba(panel.tint, tooltip.tint));
		assert(!test_support::color_same_rgba(menu.tint, notice.tint));
		assert(!test_support::color_same_rgba(ai_low.tint, ai_high.tint));
		ui_glass_helpers::assert_contrast(t, t.panel_bg);
		ui_glass_helpers::assert_contrast(t, t.panel_bg_alt);
		ui_glass_helpers::assert_contrast(t, t.tooltip_bg);
		ui_glass_helpers::assert_contrast(t, t.notice_bg);
		ui_glass_helpers::assert_contrast(t, ai_35);
		ui_glass_helpers::assert_contrast(t, ai_92);
	};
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
		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			for (usz pi = 0; pi < ui_glass_helpers::PRESETS.len; pi++)
			{
				skin::set_preset(ui_glass_helpers::PRESETS[pi], settings::SettingLayer.PROJECT);
				style::sync_chrome();
				Theme* t = theme::current();
				ui_glass_helpers::assert_contrast(t, t.panel_bg);
				ui_glass_helpers::assert_contrast(t, t.panel_bg_alt);
				ui_glass_helpers::assert_contrast(t, t.tooltip_bg);
				ui_glass_helpers::assert_contrast(t, t.notice_bg);
				ui_glass_helpers::assert_contrast(t, theme::with_alpha(t.panel_bg_alt, (char)(int)(255.0f * 0.35f)));
				RLColor opaque_ai = theme::with_alpha(t.panel_bg_alt, (char)255);
				ui_glass_helpers::assert_contrast(t, opaque_ai);
			}
		}
	};
}