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