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

				skin::SurfaceBackdrop panel = palette::palette_panel_backdrop();
				ui::TextFieldStyle field    = palette::palette_field_style();
				assert(surface_alpha(field.bg) == ui::SURFACE_CONTROL_ALPHA);
				skin::SurfaceBackdrop field_bg = skin::surface_backdrop_fill(panel, field.bg);
				ui_surface_helpers::surface_assert_contrast_pair(field.text, field_bg, 4.5f);
				ui_surface_helpers::surface_assert_contrast_pair(field.caret, field_bg, 4.5f);
				ui_surface_helpers::surface_assert_contrast_pair(field.placeholder, field_bg, 3.2f);

				ui::ListRowStyle row = palette::palette_row_style();
				assert(surface_alpha(row.hover) == ui::SURFACE_ROW_ALPHA);
				assert(surface_alpha(row.pressed) == ui::SURFACE_ROW_ALPHA);
				assert(surface_alpha(row.selected) == ui::SURFACE_SELECTED_ALPHA);
				assert(surface_alpha(row.disabled) == ui::SURFACE_ROW_ALPHA);
				skin::SurfaceBackdrop hover_bd    = palette::palette_row_backdrop(ui::ControlState.HOVER, row);
				skin::SurfaceBackdrop selected_bd = palette::palette_row_backdrop(ui::ControlState.SELECTED, row);
				skin::SurfaceBackdrop normal_bd   = palette::palette_row_backdrop(ui::ControlState.NORMAL, row);
				assert(theme::contrast(row.text, hover_bd.dark) >= 4.5f);
				assert(theme::contrast(row.text_selected, selected_bd.dark) >= 4.5f);
				ui_surface_helpers::surface_assert_contrast_pair(row.meta, normal_bd, 3.2f);
				RLColor match_color = palette::palette_match_color(selected_bd);
				ui_surface_helpers::surface_assert_contrast_pair(match_color, selected_bd, 4.5f);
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

fn void test_menu_surface_tint_scrim_contrast_matrix()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "menu-surface-matrix");
		defer test_support::temp_dir_cleanup(&tmp);
		String menu_image = (String)tmp.write_small_png(tmem, "menu.png");
		test_support::reset_ui();
		test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer test_support::reset_ui();
		defer test_support::reset_theme();
		defer skin::shutdown();

		ui_surface_helpers::SurfaceContrastScenario[6] scenarios = {
			{
				.name = "white-scrim",
				.tint = { 255, 255, 255, 255 },
				.scrim = { 255, 255, 255, 255 },
			},
			{
				.name = "black-scrim",
				.tint = { 255, 255, 255, 255 },
				.scrim = { 0, 0, 0, 255 },
			},
			{
				.name = "bright-tint",
				.tint = { 255, 255, 255, 255 },
				.scrim = { 0, 0, 0, 0 },
			},
			{
				.name = "dark-tint",
				.tint = { 0, 0, 0, 255 },
				.scrim = { 0, 0, 0, 0 },
			},
			{
				.name = "bright-partial-scrim",
				.tint = { 255, 220, 180, 255 },
				.scrim = { 255, 255, 255, 128 },
			},
			{
				.name = "dark-partial-scrim",
				.tint = { 40, 60, 90, 255 },
				.scrim = { 0, 0, 0, 160 },
			},
		};
		RLColor clear = { 0, 0, 0, 0 };
		skin::set_surface_image(skin::SurfaceId.MENU, menu_image, settings::SettingLayer.PROJECT);
		int[2] theme_indices = {
			theme::index_by_name("yun_dark"),
			theme::index_by_name("yun_light"),
		};
		for (usz ti = 0; ti < theme_indices.len; ti++)
		{
			theme::set_index(theme_indices[ti]);
			for (usz pi = 0; pi < SURFACE_TEST_PRESETS.len; pi++)
			{
				skin::set_preset(SURFACE_TEST_PRESETS[pi], settings::SettingLayer.PROJECT);
				for (usz si = 0; si < scenarios.len; si++)
				{
					ui_surface_helpers::SurfaceContrastScenario scenario = scenarios[si];
					skin::set_surface_tint(skin::SurfaceId.MENU, scenario.tint, settings::SettingLayer.PROJECT);
					skin::set_surface_scrim(skin::SurfaceId.MENU, scenario.scrim, settings::SettingLayer.PROJECT);
					style::sync_chrome();
					Theme* t                    = theme::current();
					ui::PanelStyle style        = menu::menu_panel_style();
					RLColor base                = theme::blend(style.fill, t.window_bg);
					skin::SurfaceConfig cfg     = skin::surface(skin::SurfaceId.MENU);
					skin::SurfaceBackdrop panel = menu::menu_panel_backdrop();
					ui_surface_helpers::surface_assert_contrast_pair(menu::menu_text_color(), panel, 4.5f);
					ui_surface_helpers::surface_assert_contrast_pair(menu::menu_disabled_text_color(), panel, 2.2f);
					RLColor selected_fill          = menu::menu_selected_fill();
					skin::SurfaceBackdrop selected = skin::surface_backdrop_fill(panel, selected_fill);
					ui_surface_helpers::surface_assert_contrast_pair(menu::menu_selected_text_color(), selected, 4.5f);
					ui_surface_helpers::surface_assert_overlay_contrast(
						cfg,
						base,
						clear,
						menu::menu_text_color(),
						4.5f
					);
					ui_surface_helpers::surface_assert_overlay_contrast(
						cfg,
						base,
						clear,
						menu::menu_disabled_text_color(),
						2.2f
					);
					ui_surface_helpers::surface_assert_overlay_contrast(
						cfg,
						base,
						selected_fill,
						menu::menu_selected_text_color(),
						4.5f
					);
					if (((int)scenario.scrim[3] & 0xFF) == 255)
					{
						assert(test_support::color_same_rgba(panel.dark, scenario.scrim));
						assert(test_support::color_same_rgba(panel.bright, scenario.scrim));
					}
				}
			}
		}
	};
}

fn void test_palette_surface_tint_scrim_contrast_matrix()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "palette-surface-matrix");
		defer test_support::temp_dir_cleanup(&tmp);
		String panel_image = (String)tmp.write_small_png(tmem, "panel.png");
		test_support::reset_ui();
		test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer test_support::reset_ui();
		defer test_support::reset_theme();
		defer skin::shutdown();

		ui_surface_helpers::SurfaceContrastScenario[6] scenarios = {
			{
				.name = "white-scrim",
				.tint = { 255, 255, 255, 255 },
				.scrim = { 255, 255, 255, 255 },
			},
			{
				.name = "black-scrim",
				.tint = { 255, 255, 255, 255 },
				.scrim = { 0, 0, 0, 255 },
			},
			{
				.name = "bright-tint",
				.tint = { 255, 255, 255, 255 },
				.scrim = { 0, 0, 0, 0 },
			},
			{
				.name = "dark-tint",
				.tint = { 0, 0, 0, 255 },
				.scrim = { 0, 0, 0, 0 },
			},
			{
				.name = "bright-partial-scrim",
				.tint = { 255, 220, 180, 255 },
				.scrim = { 255, 255, 255, 128 },
			},
			{
				.name = "dark-partial-scrim",
				.tint = { 40, 60, 90, 255 },
				.scrim = { 0, 0, 0, 160 },
			},
		};
		RLColor clear = { 0, 0, 0, 0 };
		skin::set_surface_image(skin::SurfaceId.PANEL, panel_image, settings::SettingLayer.PROJECT);
		int[2] theme_indices = {
			theme::index_by_name("yun_dark"),
			theme::index_by_name("yun_light"),
		};
		for (usz ti = 0; ti < theme_indices.len; ti++)
		{
			theme::set_index(theme_indices[ti]);
			for (usz pi = 0; pi < SURFACE_TEST_PRESETS.len; pi++)
			{
				skin::set_preset(SURFACE_TEST_PRESETS[pi], settings::SettingLayer.PROJECT);
				for (usz si = 0; si < scenarios.len; si++)
				{
					ui_surface_helpers::SurfaceContrastScenario scenario = scenarios[si];
					skin::set_surface_tint(skin::SurfaceId.PANEL, scenario.tint, settings::SettingLayer.PROJECT);
					skin::set_surface_scrim(skin::SurfaceId.PANEL, scenario.scrim, settings::SettingLayer.PROJECT);
					style::sync_chrome();
					Theme* t                    = theme::current();
					ui::PanelStyle panel_style  = palette::palette_panel_style();
					RLColor base                = theme::blend(panel_style.fill, t.window_bg);
					skin::SurfaceConfig cfg     = skin::surface(skin::SurfaceId.PANEL);
					skin::SurfaceBackdrop panel = palette::palette_panel_backdrop();
					if (((int)scenario.scrim[3] & 0xFF) == 255)
					{
						assert(test_support::color_same_rgba(panel.dark, scenario.scrim));
						assert(test_support::color_same_rgba(panel.bright, scenario.scrim));
					}
					ui::TextFieldStyle field = palette::palette_field_style();
					ui_surface_helpers::surface_assert_overlay_contrast(cfg, base, field.bg, field.text, 4.5f);
					ui_surface_helpers::surface_assert_overlay_contrast(cfg, base, field.bg, field.placeholder, 3.2f);
					ui_surface_helpers::surface_assert_overlay_contrast(cfg, base, field.bg, field.caret, 4.5f);

					ui::ListRowStyle row            = palette::palette_row_style();
					skin::SurfaceBackdrop normal_bd = palette::palette_row_backdrop(ui::ControlState.NORMAL, row);
					ui_surface_helpers::surface_assert_contrast_pair(row.meta, normal_bd, 3.2f);
					ui_surface_helpers::surface_assert_overlay_contrast(cfg, base, clear, row.meta, 3.2f);
					skin::SurfaceBackdrop hover_bd = palette::palette_row_backdrop(ui::ControlState.HOVER, row);
					ui_surface_helpers::surface_assert_contrast_pair(row.text, hover_bd, 4.5f);
					ui_surface_helpers::surface_assert_overlay_contrast(
						cfg,
						base,
						ui::list_row_fill(ui::ControlState.SELECTED, row),
						row.text_selected,
						4.5f
					);
					ui_surface_helpers::surface_assert_overlay_contrast(
						cfg,
						base,
						ui::list_row_fill(ui::ControlState.DISABLED, row),
						row.text_disabled,
						2.2f
					);

					ui::ControlState[6] states = {
						ui::ControlState.NORMAL,
						ui::ControlState.HOVER,
						ui::ControlState.PRESSED,
						ui::ControlState.SELECTED,
						ui::ControlState.TOGGLED,
						ui::ControlState.DISABLED,
					};
					for (usz st = 0; st < states.len; st++)
					{
						ui::ControlState state       = states[st];
						skin::SurfaceBackdrop row_bd = palette::palette_row_backdrop(state, row);
						RLColor fill                 = ui::list_row_fill(state, row);
						RLColor match_color          = palette::palette_match_color(row_bd);
						ui_surface_helpers::surface_assert_overlay_contrast(cfg, base, fill, match_color, 4.5f);
						ui_surface_helpers::surface_assert_contrast_pair(match_color, row_bd, 4.5f);
						bool enabled        = state != ui::ControlState.DISABLED;
						RLColor label_color = palette::palette_label_color(enabled, state, row, row_bd);
						float label_ratio   = enabled ? 4.5f : 2.2f;
						ui_surface_helpers::surface_assert_contrast_pair(label_color, row_bd, label_ratio);
						ui_surface_helpers::surface_assert_overlay_contrast(cfg, base, fill, label_color, label_ratio);
						RLColor shortcut_color = palette::palette_shortcut_color(state, enabled, row, row_bd);
						bool selected_state    = state == ui::ControlState.SELECTED
							|| state == ui::ControlState.TOGGLED;
						float shortcut_ratio   = selected_state && enabled ? 4.5f : (enabled ? 3.2f : 2.2f);
						ui_surface_helpers::surface_assert_contrast_pair(shortcut_color, row_bd, shortcut_ratio);
						ui_surface_helpers::surface_assert_overlay_contrast(
							cfg,
							base,
							fill,
							shortcut_color,
							shortcut_ratio
						);
					}

					palette::PaletteEmptyColors empty = palette::palette_empty_state_colors();
					ui_surface_helpers::surface_assert_overlay_contrast(cfg, base, clear, empty.title, 3.2f);
					ui_surface_helpers::surface_assert_overlay_contrast(cfg, base, clear, empty.hint, 2.2f);
					ui_surface_helpers::surface_assert_contrast_pair(empty.title, panel, 3.2f);
					ui_surface_helpers::surface_assert_contrast_pair(empty.hint, panel, 2.2f);
				}
			}
		}
	};
}

fn void test_palette_app_surface_tint_scrim_contrast()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "palette-app-matrix");
		defer test_support::temp_dir_cleanup(&tmp);
		String app_image = (String)tmp.write_small_png(tmem, "app.png");
		test_support::reset_ui();
		test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer test_support::reset_ui();
		defer test_support::reset_theme();
		defer skin::shutdown();

		ui_surface_helpers::SurfaceContrastScenario[4] scenarios = {
			{
				.name = "white-scrim",
				.tint = { 255, 255, 255, 255 },
				.scrim = { 255, 255, 255, 255 },
			},
			{
				.name = "black-scrim",
				.tint = { 255, 255, 255, 255 },
				.scrim = { 0, 0, 0, 255 },
			},
			{
				.name = "bright-tint",
				.tint = { 255, 255, 255, 255 },
				.scrim = { 0, 0, 0, 0 },
			},
			{
				.name = "dark-tint",
				.tint = { 0, 0, 0, 255 },
				.scrim = { 0, 0, 0, 0 },
			},
		};
		RLColor clear = { 0, 0, 0, 0 };
		skin::set_surface_image(skin::SurfaceId.APP, app_image, settings::SettingLayer.PROJECT);
		int[2] theme_indices = {
			theme::index_by_name("yun_dark"),
			theme::index_by_name("yun_light"),
		};
		for (usz ti = 0; ti < theme_indices.len; ti++)
		{
			theme::set_index(theme_indices[ti]);
			for (usz pi = 0; pi < SURFACE_TEST_PRESETS.len; pi++)
			{
				skin::set_preset(SURFACE_TEST_PRESETS[pi], settings::SettingLayer.PROJECT);
				for (usz si = 0; si < scenarios.len; si++)
				{
					ui_surface_helpers::SurfaceContrastScenario scenario = scenarios[si];
					skin::set_surface_tint(skin::SurfaceId.APP, scenario.tint, settings::SettingLayer.PROJECT);
					skin::set_surface_scrim(skin::SurfaceId.APP, scenario.scrim, settings::SettingLayer.PROJECT);
					style::sync_chrome();
					Theme* t                    = theme::current();
					ui::PanelStyle panel_style  = palette::palette_panel_style();
					skin::SurfaceConfig app_cfg = skin::surface(skin::SurfaceId.APP);
					skin::SurfaceBackdrop panel = palette::palette_panel_backdrop();
					if (((int)scenario.scrim[3] & 0xFF) == 255)
					{
						RLColor expected = theme::blend(panel_style.fill, scenario.scrim);
						assert(test_support::color_same_rgba(panel.dark, expected));
						assert(test_support::color_same_rgba(panel.bright, expected));
					}
					ui::TextFieldStyle field = palette::palette_field_style();
					ui_surface_helpers::surface_assert_app_panel_overlay_contrast(
						app_cfg,
						t.window_bg,
						panel_style.fill,
						field.bg,
						field.text,
						4.5f
					);
					ui_surface_helpers::surface_assert_app_panel_overlay_contrast(
						app_cfg,
						t.window_bg,
						panel_style.fill,
						field.bg,
						field.placeholder,
						3.2f
					);
					ui_surface_helpers::surface_assert_app_panel_overlay_contrast(
						app_cfg,
						t.window_bg,
						panel_style.fill,
						field.bg,
						field.caret,
						4.5f
					);
					ui::ListRowStyle row              = palette::palette_row_style();
					skin::SurfaceBackdrop selected_bd = palette::palette_row_backdrop(ui::ControlState.SELECTED, row);
					ui_surface_helpers::surface_assert_contrast_pair(row.text_selected, selected_bd, 4.5f);
					ui_surface_helpers::surface_assert_app_panel_overlay_contrast(
						app_cfg,
						t.window_bg,
						panel_style.fill,
						ui::list_row_fill(ui::ControlState.SELECTED, row),
						row.text_selected,
						4.5f
					);
					RLColor match_color = palette::palette_match_color(selected_bd);
					ui_surface_helpers::surface_assert_contrast_pair(match_color, selected_bd, 4.5f);
					ui_surface_helpers::surface_assert_app_panel_overlay_contrast(
						app_cfg,
						t.window_bg,
						panel_style.fill,
						ui::list_row_fill(ui::ControlState.SELECTED, row),
						match_color,
						4.5f
					);
					palette::PaletteEmptyColors empty = palette::palette_empty_state_colors();
					ui_surface_helpers::surface_assert_contrast_pair(empty.title, panel, 3.2f);
					ui_surface_helpers::surface_assert_contrast_pair(empty.hint, panel, 2.2f);
					ui_surface_helpers::surface_assert_app_panel_overlay_contrast(
						app_cfg,
						t.window_bg,
						panel_style.fill,
						clear,
						empty.title,
						3.2f
					);
					ui_surface_helpers::surface_assert_app_panel_overlay_contrast(
						app_cfg,
						t.window_bg,
						panel_style.fill,
						clear,
						empty.hint,
						2.2f
					);
				}
			}
		}
	};
}

fn void test_palette_shortcut_contrast_without_and_with_image()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "palette-shortcut-contrast");
		defer test_support::temp_dir_cleanup(&tmp);
		String panel_image = (String)tmp.write_small_png(tmem, "panel.png");
		test_support::reset_ui();
		test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer test_support::reset_ui();
		defer test_support::reset_theme();
		defer skin::shutdown();

		ui::ControlState[6] states = {
			ui::ControlState.NORMAL,
			ui::ControlState.HOVER,
			ui::ControlState.PRESSED,
			ui::ControlState.SELECTED,
			ui::ControlState.TOGGLED,
			ui::ControlState.DISABLED,
		};
		int[2] theme_indices = {
			theme::index_by_name("yun_dark"),
			theme::index_by_name("yun_light"),
		};
		for (usz ti = 0; ti < theme_indices.len; ti++)
		{
			theme::set_index(theme_indices[ti]);
			for (usz pi = 0; pi < SURFACE_TEST_PRESETS.len; pi++)
			{
				skin::set_preset(SURFACE_TEST_PRESETS[pi], settings::SettingLayer.PROJECT);
				style::sync_chrome();
				ui::ListRowStyle plain = palette::palette_row_style();
				for (usz si = 0; si < states.len; si++)
				{
					ui::ControlState state         = states[si];
					bool enabled                   = state != ui::ControlState.DISABLED;
					skin::SurfaceBackdrop backdrop = palette::palette_row_backdrop(state, plain);
					RLColor shortcut               = palette::palette_shortcut_color(state, enabled, plain, backdrop);
					bool selected_state            = state == ui::ControlState.SELECTED
						|| state == ui::ControlState.TOGGLED;
					float ratio                    = selected_state ? 4.5f : (enabled ? 3.2f : 2.2f);
					ui_surface_helpers::surface_assert_contrast_pair(shortcut, backdrop, ratio);
				}
				skin::SurfaceBackdrop selected_bd = palette::palette_row_backdrop(ui::ControlState.SELECTED, plain);
				RLColor disabled_selected = palette::palette_shortcut_color(
					ui::ControlState.SELECTED,
					false,
					plain,
					selected_bd
				);
				ui_surface_helpers::surface_assert_contrast_pair(disabled_selected, selected_bd, 2.2f);
			}
		}

		skin::set_surface_image(skin::SurfaceId.PANEL, panel_image, settings::SettingLayer.PROJECT);
		skin::set_surface_scrim(skin::SurfaceId.PANEL, { 255, 255, 255, 255 }, settings::SettingLayer.PROJECT);
		for (usz ti = 0; ti < theme_indices.len; ti++)
		{
			theme::set_index(theme_indices[ti]);
			for (usz pi = 0; pi < SURFACE_TEST_PRESETS.len; pi++)
			{
				skin::set_preset(SURFACE_TEST_PRESETS[pi], settings::SettingLayer.PROJECT);
				style::sync_chrome();
				Theme* t                   = theme::current();
				ui::PanelStyle panel_style = palette::palette_panel_style();
				RLColor base               = theme::blend(panel_style.fill, t.window_bg);
				skin::SurfaceConfig cfg    = skin::surface(skin::SurfaceId.PANEL);
				ui::ListRowStyle row       = palette::palette_row_style();
				for (usz si = 0; si < states.len; si++)
				{
					ui::ControlState state         = states[si];
					bool enabled                   = state != ui::ControlState.DISABLED;
					skin::SurfaceBackdrop backdrop = palette::palette_row_backdrop(state, row);
					RLColor shortcut               = palette::palette_shortcut_color(state, enabled, row, backdrop);
					bool selected_state            = state == ui::ControlState.SELECTED
						|| state == ui::ControlState.TOGGLED;
					float ratio                    = selected_state ? 4.5f : (enabled ? 3.2f : 2.2f);
					ui_surface_helpers::surface_assert_contrast_pair(shortcut, backdrop, ratio);
					ui_surface_helpers::surface_assert_overlay_contrast(
						cfg,
						base,
						ui::list_row_fill(state, row),
						shortcut,
						ratio
					);
				}
				skin::SurfaceBackdrop selected_bd = palette::palette_row_backdrop(ui::ControlState.SELECTED, row);
				RLColor disabled_selected = palette::palette_shortcut_color(
					ui::ControlState.SELECTED,
					false,
					row,
					selected_bd
				);
				ui_surface_helpers::surface_assert_contrast_pair(disabled_selected, selected_bd, 2.2f);
				ui_surface_helpers::surface_assert_overlay_contrast(
					cfg,
					base,
					ui::list_row_fill(ui::ControlState.SELECTED, row),
					disabled_selected,
					2.2f
				);
			}
		}
	};
}

fn void test_palette_query_match_highlight_readability()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "palette-match-contrast");
		defer test_support::temp_dir_cleanup(&tmp);
		String panel_image = (String)tmp.write_small_png(tmem, "panel.png");
		test_support::reset_ui();
		test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer test_support::reset_ui();
		defer test_support::reset_theme();
		defer skin::shutdown();

		theme::set_by_name("yun_dark");
		skin::set_surface_image(skin::SurfaceId.PANEL, panel_image, settings::SettingLayer.PROJECT);
		skin::set_surface_scrim(skin::SurfaceId.PANEL, { 255, 255, 255, 255 }, settings::SettingLayer.PROJECT);
		style::sync_chrome();
		ui::ListRowStyle row           = palette::palette_row_style();
		skin::SurfaceBackdrop selected = palette::palette_row_backdrop(ui::ControlState.SELECTED, row);
		RLColor adjusted               = palette::palette_match_color(selected);
		RLColor raw                    = theme::current().panel_match;
		assert(theme::contrast(raw, selected.dark) < 4.5f);
		assert(theme::contrast(adjusted, selected.dark) >= 4.5f);
		assert(theme::contrast(adjusted, selected.bright) >= 4.5f);

		skin::set_surface_scrim(skin::SurfaceId.PANEL, { 0, 0, 0, 255 }, settings::SettingLayer.PROJECT);
		theme::set_by_name("yun_light");
		style::sync_chrome();
		row = palette::palette_row_style();
		selected = palette::palette_row_backdrop(ui::ControlState.SELECTED, row);
		adjusted = palette::palette_match_color(selected);
		raw = theme::current().panel_match;
		assert(theme::contrast(raw, selected.dark) < 4.5f);
		assert(theme::contrast(adjusted, selected.dark) >= 4.5f);
		assert(theme::contrast(adjusted, selected.bright) >= 4.5f);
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