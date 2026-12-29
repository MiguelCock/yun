module yun::ui_surface @test;

import raylib6::rl;
import yun::menu;
import yun::palette;
import yun::settings;
import yun::skin;
import yun::style;
import yun::test_support;
import yun::theme;
import yun::ui;
import yun::ui_surface_helpers;

const String[] SURFACE_TEST_PRESETS = {
	"classic",
	"paper",
	"blueprint",
	"terminal",
};

macro int surface_alpha(color)
{
	return (int)(color)[3] & 0xFF;
}

fn void test_surface_overlay_fill_respects_configured_surface_image()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ui-surface-overlay");
		defer test_support::temp_dir_cleanup(&tmp);
		String menu_image  = (String)tmp.write_small_png(tmem, "menu.png");
		String panel_image = (String)tmp.write_small_png(tmem, "panel.png");
		test_support::reset_ui();
		test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer test_support::reset_ui();
		defer test_support::reset_theme();
		defer skin::shutdown();

		RLColor base      = { 10, 20, 30, 255 };
		RLColor unchanged = ui::surface_overlay_fill(base, ui::SURFACE_ROW_ALPHA, skin::SurfaceId.MENU);
		assert(test_support::color_same_rgba(unchanged, base));

		skin::set_surface_image(skin::SurfaceId.MENU, menu_image, settings::SettingLayer.PROJECT);
		RLColor menu_overlay = ui::surface_overlay_fill(base, ui::SURFACE_ROW_ALPHA, skin::SurfaceId.MENU);
		assert(menu_overlay[0] == 10 && menu_overlay[1] == 20 && menu_overlay[2] == 30);
		assert(surface_alpha(menu_overlay) == ui::SURFACE_ROW_ALPHA);

		RLColor panel_untouched = ui::surface_overlay_fill(base, ui::SURFACE_ROW_ALPHA, skin::SurfaceId.PANEL);
		assert(test_support::color_same_rgba(panel_untouched, base));
		skin::set_surface_image(skin::SurfaceId.PANEL, panel_image, settings::SettingLayer.PROJECT);
		RLColor panel_overlay = ui::surface_overlay_fill(base, ui::SURFACE_ROW_ALPHA, skin::SurfaceId.PANEL);
		assert(surface_alpha(panel_overlay) == ui::SURFACE_ROW_ALPHA);
	};
}

fn void test_surface_decisions_ignore_unready_images()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ui-surface-unready");
		defer test_support::temp_dir_cleanup(&tmp);
		String missing = (String)tmp.child(tmem, "missing.png");
		String corrupt = (String)tmp.write_text(tmem, "corrupt.png", "not an image");
		String valid   = (String)tmp.write_small_png(tmem, "valid.png");
		test_support::reset_ui();
		test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer test_support::reset_ui();
		defer test_support::reset_theme();
		defer skin::shutdown();

		RLColor base = { 10, 20, 30, 255 };
		skin::set_surface_image(skin::SurfaceId.MENU, corrupt, settings::SettingLayer.PROJECT);
		assert(!skin::surface_ready(skin::SurfaceId.MENU));
		RLColor corrupt_overlay = ui::surface_overlay_fill(base, ui::SURFACE_ROW_ALPHA, skin::SurfaceId.MENU);
		assert(test_support::color_same_rgba(corrupt_overlay, base));

		skin::set_surface_image(skin::SurfaceId.APP, missing, settings::SettingLayer.PROJECT);
		assert(!skin::surface_ready(skin::SurfaceId.APP));
		ui::PanelStyle missing_panel = palette::palette_panel_style();
		assert(surface_alpha(missing_panel.fill) == 255);
		ui::TextFieldStyle missing_field = palette::palette_field_style();
		assert(surface_alpha(missing_field.bg) == 255);
		ui::ListRowStyle missing_row = palette::palette_row_style();
		assert(surface_alpha(missing_row.hover) == 255);
		assert(surface_alpha(missing_row.selected) == 255);

		skin::set_surface_image(skin::SurfaceId.APP, valid, settings::SettingLayer.PROJECT);
		assert(skin::surface_ready(skin::SurfaceId.APP));
		ui::PanelStyle valid_panel = palette::palette_panel_style();
		assert(surface_alpha(valid_panel.fill) == ui::SURFACE_PANEL_ALPHA);
		ui::TextFieldStyle valid_field = palette::palette_field_style();
		assert(surface_alpha(valid_field.bg) == ui::SURFACE_CONTROL_ALPHA);
		ui::ListRowStyle valid_row = palette::palette_row_style();
		assert(surface_alpha(valid_row.hover) == ui::SURFACE_ROW_ALPHA);
		assert(surface_alpha(valid_row.selected) == ui::SURFACE_SELECTED_ALPHA);
	};
}

fn void test_menu_surface_routing_and_selected_row_contrast()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ui-menu-surface");
		defer test_support::temp_dir_cleanup(&tmp);
		String menu_image = (String)tmp.write_small_png(tmem, "menu.png");
		test_support::reset_ui();
		test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer test_support::reset_ui();
		defer test_support::reset_theme();
		defer skin::shutdown();

		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			for (usz pi = 0; pi < SURFACE_TEST_PRESETS.len; pi++)
			{
				skin::set_preset(SURFACE_TEST_PRESETS[pi], settings::SettingLayer.PROJECT);
				style::sync_chrome();
				Theme* t = theme::current();

				ui::PanelStyle style = menu::menu_panel_style();
				assert(style.surface == skin::SurfaceId.MENU);
				assert(style.shadow_enabled);
				assert(test_support::color_same_rgba(style.fill, t.panel_bg_alt));
				RLColor fill = menu::menu_selected_fill();
				assert(surface_alpha(fill) == 255);
				RLColor text = menu::menu_selected_text_color();
				assert(theme::contrast(text, fill) >= 4.5f);
			}
		}

		skin::set_surface_image(skin::SurfaceId.MENU, menu_image, settings::SettingLayer.PROJECT);
		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			for (usz pi = 0; pi < SURFACE_TEST_PRESETS.len; pi++)
			{
				skin::set_preset(SURFACE_TEST_PRESETS[pi], settings::SettingLayer.PROJECT);
				style::sync_chrome();
				Theme* t = theme::current();

				ui::PanelStyle style = menu::menu_panel_style();
				assert(style.surface == skin::SurfaceId.MENU);
				assert(surface_alpha(style.fill) == 255);
				RLColor selected_fill = menu::menu_selected_fill();
				assert(surface_alpha(selected_fill) == ui::SURFACE_SELECTED_ALPHA);
				skin::SurfaceBackdrop panel    = menu::menu_panel_backdrop();
				skin::SurfaceBackdrop selected = skin::surface_backdrop_fill(panel, selected_fill);
				ui_surface_helpers::surface_assert_contrast_pair(menu::menu_selected_text_color(), selected, 4.5f);
				ui_surface_helpers::surface_assert_contrast_pair(menu::menu_text_color(), panel, 4.5f);
				ui_surface_helpers::surface_assert_contrast_pair(menu::menu_disabled_text_color(), panel, 2.2f);
				assert(theme::contrast(menu::menu_selected_text_color(), t.panel_bg_alt) >= 4.5f);
			}
		}
	};
}

fn void test_surface_backdrop_tracks_25_percent_image_tint_and_scrim()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "surface-backdrop");
		defer test_support::temp_dir_cleanup(&tmp);
		String menu_image = (String)tmp.write_small_png(tmem, "menu.png");
		test_support::reset_skin(tmem);
		defer skin::shutdown();

		RLColor base                = { 40, 50, 60, 255 };
		skin::SurfaceBackdrop solid = skin::surface_backdrop_solid(base);
		assert(test_support::color_same_rgba(solid.dark, base));
		assert(test_support::color_same_rgba(solid.bright, base));

		skin::set_surface_image(skin::SurfaceId.MENU, menu_image, settings::SettingLayer.PROJECT);
		skin::set_surface_tint(skin::SurfaceId.MENU, { 255, 255, 255, 255 }, settings::SettingLayer.PROJECT);
		skin::set_surface_scrim(skin::SurfaceId.MENU, { 0, 0, 0, 0 }, settings::SettingLayer.PROJECT);
		skin::SurfaceConfig cfg = skin::surface(skin::SurfaceId.MENU);
		int alpha               = ui_surface_helpers::surface_test_image_alpha(cfg);
		assert(alpha == (int)(255.0f * skin::SURFACE_IMAGE_OPACITY));
		RLColor dark_px                  = { 0, 0, 0, (char)alpha };
		RLColor bright_px                = { 255, 255, 255, (char)alpha };
		skin::SurfaceBackdrop image_only = skin::surface_backdrop_apply(solid, base, skin::SurfaceId.MENU);
		assert(test_support::color_same_rgba(image_only.dark, theme::blend(dark_px, base)));
		assert(test_support::color_same_rgba(image_only.bright, theme::blend(bright_px, base)));

		skin::set_surface_tint(skin::SurfaceId.MENU, { 200, 120, 80, 255 }, settings::SettingLayer.PROJECT);
		skin::set_surface_scrim(skin::SurfaceId.MENU, { 20, 30, 40, 128 }, settings::SettingLayer.PROJECT);
		cfg = skin::surface(skin::SurfaceId.MENU);
		alpha = ui_surface_helpers::surface_test_image_alpha(cfg);
		dark_px = { 0, 0, 0, (char)alpha };
		RLColor tinted_px            = { 200, 120, 80, (char)alpha };
		RLColor scrim                = { 20, 30, 40, 128 };
		RLColor expected_dark        = theme::blend(scrim, theme::blend(dark_px, base));
		RLColor expected_bright      = theme::blend(scrim, theme::blend(tinted_px, base));
		skin::SurfaceBackdrop tinted = skin::surface_backdrop_apply(solid, base, skin::SurfaceId.MENU);
		assert(test_support::color_same_rgba(tinted.dark, expected_dark));
		assert(test_support::color_same_rgba(tinted.bright, expected_bright));

		skin::set_surface_scrim(skin::SurfaceId.MENU, { 255, 255, 255, 255 }, settings::SettingLayer.PROJECT);
		skin::SurfaceBackdrop opaque = skin::surface_backdrop_apply(solid, base, skin::SurfaceId.MENU);
		RLColor white                = { 255, 255, 255, 255 };
		assert(test_support::color_same_rgba(opaque.dark, white));
		assert(test_support::color_same_rgba(opaque.bright, white));
	};
}

fn void test_surface_image_tint_and_frame_use_surface_config()
{
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();

		skin::SurfaceConfig cfg = skin::surface(skin::SurfaceId.MENU);
		cfg.opacity = 0.25f;
		cfg.tint = { 200, 100, 50, 240 };
		RLColor tint = skin::surface_image_tint(cfg);
		assert(tint[0] == 200 && tint[1] == 100 && tint[2] == 50);
		assert(surface_alpha(tint) == (int)((float)240 * 0.25f));

		cfg.opacity = 2.0f;
		cfg.tint = { 10, 20, 30, 250 };
		assert(surface_alpha(skin::surface_image_tint(cfg)) == 255);
		cfg.opacity = 0.0f;
		assert(surface_alpha(skin::surface_image_tint(cfg)) == 0);

		cfg.fps = 24.0f;
		cfg.speed = 1.0f;
		assert(skin::animated_frame(1.0, 48, cfg.fps, cfg.speed, false) == 24);
		assert(skin::animated_frame(1.0, 48, cfg.fps, cfg.speed, true) == 0);
		cfg.fps = 12.0f;
		assert(skin::animated_frame(1.0, 48, cfg.fps, cfg.speed, false) == 12);
		cfg.speed = 2.0f;
		assert(skin::animated_frame(1.0, 48, cfg.fps, cfg.speed, false) == 24);
		cfg.speed = 0.0f;
		assert(skin::animated_frame(1.0, 48, cfg.fps, cfg.speed, false) == 0);
	};
}