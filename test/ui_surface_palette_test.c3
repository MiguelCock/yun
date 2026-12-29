module yun::ui_surface @test;

import raylib6::rl;
import yun::palette;
import yun::settings;
import yun::skin;
import yun::style;
import yun::test_support;
import yun::theme;
import yun::ui;
import yun::ui_surface_helpers;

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