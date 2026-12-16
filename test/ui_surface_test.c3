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

const String[] SURFACE_TEST_PRESETS = {
	"classic",
	"paper",
	"glass",
	"blueprint",
	"clay",
	"terminal",
};

macro bool surface_same_rgba(a, b)
{
	return (a)[0] == (b)[0] && (a)[1] == (b)[1] && (a)[2] == (b)[2] && (a)[3] == (b)[3];
}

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
		assert(surface_same_rgba(unchanged, base));

		skin::set_surface_image(skin::SurfaceId.MENU, menu_image, settings::SettingLayer.PROJECT);
		RLColor menu_overlay = ui::surface_overlay_fill(base, ui::SURFACE_ROW_ALPHA, skin::SurfaceId.MENU);
		assert(menu_overlay[0] == 10 && menu_overlay[1] == 20 && menu_overlay[2] == 30);
		assert(surface_alpha(menu_overlay) == ui::SURFACE_ROW_ALPHA);

		RLColor panel_untouched = ui::surface_overlay_fill(base, ui::SURFACE_ROW_ALPHA, skin::SurfaceId.PANEL);
		assert(surface_same_rgba(panel_untouched, base));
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
		assert(surface_same_rgba(corrupt_overlay, base));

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
				assert(surface_same_rgba(style.fill, t.panel_bg_alt));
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
				RLColor backdrop      = theme::blend(selected_fill, t.panel_bg_alt);
				RLColor selected_text = menu::menu_selected_text_color();
				assert(theme::contrast(selected_text, backdrop) >= 4.5f);
				assert(theme::contrast(t.panel_text, style.fill) >= 4.5f);
			}
		}
	};
}

fn void test_palette_surface_compositing_translucency_and_contrast()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ui-palette-surface");
		defer test_support::temp_dir_cleanup(&tmp);
		String menu_image  = (String)tmp.write_small_png(tmem, "menu.png");
		String app_image   = (String)tmp.write_small_png(tmem, "app.png");
		String panel_image = (String)tmp.write_small_png(tmem, "panel.png");
		test_support::reset_ui();
		test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer test_support::reset_ui();
		defer test_support::reset_theme();
		defer skin::shutdown();

		ui::PanelStyle base_panel     = ui::modal_style();
		ui::TextFieldStyle base_field = palette::palette_field_style();
		ui::ListRowStyle base_row     = palette::palette_row_style();
		assert(surface_alpha(base_panel.fill) == 255);
		assert(surface_alpha(base_field.bg) == 255);
		assert(surface_alpha(base_row.hover) == 255);
		assert(surface_alpha(base_row.selected) == 255);

		skin::set_surface_image(skin::SurfaceId.MENU, menu_image, settings::SettingLayer.PROJECT);
		ui::PanelStyle menu_only = palette::palette_panel_style();
		assert(menu_only.surface == skin::SurfaceId.PANEL);
		assert(surface_alpha(menu_only.fill) == 255);

		skin::set_surface_image(skin::SurfaceId.APP, app_image, settings::SettingLayer.PROJECT);
		ui::PanelStyle app_panel = palette::palette_panel_style();
		assert(app_panel.surface == skin::SurfaceId.PANEL);
		assert(surface_alpha(app_panel.fill) == ui::SURFACE_PANEL_ALPHA);
		ui::TextFieldStyle app_field = palette::palette_field_style();
		assert(surface_alpha(app_field.bg) == ui::SURFACE_CONTROL_ALPHA);
		ui::ListRowStyle app_row = palette::palette_row_style();
		assert(surface_alpha(app_row.hover) == ui::SURFACE_ROW_ALPHA);
		assert(surface_alpha(app_row.selected) == ui::SURFACE_SELECTED_ALPHA);

		skin::set_surface_image(skin::SurfaceId.PANEL, panel_image, settings::SettingLayer.PROJECT);
		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			for (usz pi = 0; pi < SURFACE_TEST_PRESETS.len; pi++)
			{
				skin::set_preset(SURFACE_TEST_PRESETS[pi], settings::SettingLayer.PROJECT);
				style::sync_chrome();
				Theme* t = theme::current();

				ui::PanelStyle panel_style = palette::palette_panel_style();
				assert(panel_style.surface == skin::SurfaceId.PANEL);
				assert(surface_alpha(panel_style.fill) == ui::SURFACE_PANEL_ALPHA);

				ui::TextFieldStyle field = palette::palette_field_style();
				assert(surface_alpha(field.bg) == ui::SURFACE_CONTROL_ALPHA);
				RLColor field_preview = theme::blend(field.bg, t.panel_bg);
				assert(theme::contrast(field.text, field_preview) >= 4.5f);
				assert(theme::contrast(field.caret, field_preview) >= 4.5f);
				assert(theme::contrast(field.placeholder, field_preview) >= 3.2f);

				ui::ListRowStyle row = palette::palette_row_style();
				assert(surface_alpha(row.hover) == ui::SURFACE_ROW_ALPHA);
				assert(surface_alpha(row.pressed) == ui::SURFACE_ROW_ALPHA);
				assert(surface_alpha(row.selected) == ui::SURFACE_SELECTED_ALPHA);
				assert(surface_alpha(row.disabled) == ui::SURFACE_ROW_ALPHA);
				RLColor hover_preview    = theme::blend(row.hover, t.panel_bg);
				RLColor selected_preview = theme::blend(row.selected, t.panel_bg);
				assert(theme::contrast(row.text, hover_preview) >= 4.5f);
				assert(theme::contrast(row.text_selected, selected_preview) >= 4.5f);
				assert(theme::contrast(row.meta, t.panel_bg) >= 3.2f);
			}
		}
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