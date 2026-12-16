module yun::settings_panel @test;

import raylib6::rl;
import yun::settings;
import yun::skin;
import yun::style;
import yun::test_support;
import yun::theme;
import yun::ui;

const String[] SETTINGS_CONTRAST_PRESETS = {
	"classic",
	"paper",
	"glass",
	"blueprint",
	"clay",
	"terminal",
};

fn void test_settings_skin_edit_value_contrast_all_themes_and_states()
{
	@pool()
	{
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();

		ui::ControlState[] states = {
			ui::ControlState.NORMAL,
			ui::ControlState.HOVER,
			ui::ControlState.PRESSED,
			ui::ControlState.SELECTED,
		};
		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			for (usz pi = 0; pi < SETTINGS_CONTRAST_PRESETS.len; pi++)
			{
				skin::set_preset(SETTINGS_CONTRAST_PRESETS[pi], settings::SettingLayer.PROJECT);
				style::sync_chrome();
				for (usz si = 0; si < states.len; si++)
				{
					RLColor fill  = skin_row_fill(states[si]);
					RLColor color = skin_edit_value_color(states[si]);
					assert(theme::contrast(color, fill) >= 4.5f);
					Theme* t          = theme::current();
					RLColor panel_eff = theme::blend(t.panel_bg, theme::base().window_bg);
					RLColor row_eff   = theme::blend(fill, panel_eff);
					assert(theme::contrast(color, row_eff) >= 4.5f);
				}
			}
		}
	};
}

fn void test_settings_nav_button_state_contrast_all_themes_and_presets()
{
	@pool()
	{
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();

		ui::ControlState[] states = {
			ui::ControlState.NORMAL,
			ui::ControlState.HOVER,
			ui::ControlState.PRESSED,
			ui::ControlState.SELECTED,
			ui::ControlState.TOGGLED,
		};
		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			for (usz pi = 0; pi < SETTINGS_CONTRAST_PRESETS.len; pi++)
			{
				skin::set_preset(SETTINGS_CONTRAST_PRESETS[pi], settings::SettingLayer.PROJECT);
				style::sync_chrome();
				ui::ButtonStyle inactive = nav_button_style(false);
				ui::ButtonStyle active   = nav_button_style(true);
				for (usz si = 0; si < states.len; si++)
				{
					ui::ControlState state = states[si];
					RLColor inactive_fill  = ui::button_fill(state, inactive);
					RLColor inactive_text  = ui::button_text_color(state, inactive);
					assert(theme::contrast(inactive_text, inactive_fill) >= 4.5f);
					RLColor active_fill = ui::button_fill(state, active);
					RLColor active_text = ui::button_text_color(state, active);
					assert(theme::contrast(active_text, active_fill) >= 4.5f);
					Theme* t          = theme::current();
					RLColor panel_eff = theme::blend(t.panel_bg, theme::base().window_bg);
					assert(theme::contrast(inactive_text, theme::blend(inactive_fill, panel_eff)) >= 4.5f);
					assert(theme::contrast(active_text, theme::blend(active_fill, panel_eff)) >= 4.5f);
				}
			}
		}
	};
}

fn void test_settings_key_filter_chip_state_contrast_all_themes_and_presets()
{
	@pool()
	{
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();

		ui::ControlState[] states = {
			ui::ControlState.NORMAL,
			ui::ControlState.HOVER,
			ui::ControlState.PRESSED,
			ui::ControlState.SELECTED,
			ui::ControlState.TOGGLED,
		};
		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			for (usz pi = 0; pi < SETTINGS_CONTRAST_PRESETS.len; pi++)
			{
				skin::set_preset(SETTINGS_CONTRAST_PRESETS[pi], settings::SettingLayer.PROJECT);
				style::sync_chrome();
				ui::ChipStyle inactive = key_filter_chip_style(false);
				ui::ChipStyle active   = key_filter_chip_style(true);
				for (usz si = 0; si < states.len; si++)
				{
					ui::ControlState state = states[si];
					RLColor inactive_fill  = ui::chip_fill(state, inactive);
					RLColor inactive_text  = ui::chip_text_color(state, inactive);
					assert(theme::contrast(inactive_text, inactive_fill) >= 4.5f);
					RLColor active_fill = ui::chip_fill(state, active);
					RLColor active_text = ui::chip_text_color(state, active);
					assert(theme::contrast(active_text, active_fill) >= 4.5f);
					Theme* t          = theme::current();
					RLColor panel_eff = theme::blend(t.panel_bg, theme::base().window_bg);
					assert(theme::contrast(inactive_text, theme::blend(inactive_fill, panel_eff)) >= 4.5f);
					assert(theme::contrast(active_text, theme::blend(active_fill, panel_eff)) >= 4.5f);
				}
			}
		}
	};
}

fn void test_settings_key_card_fill_and_text_contrast_all_themes_and_presets()
{
	@pool()
	{
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();

		ui::ControlState[] states = {
			ui::ControlState.NORMAL,
			ui::ControlState.HOVER,
			ui::ControlState.PRESSED,
			ui::ControlState.SELECTED,
			ui::ControlState.TOGGLED,
		};
		String[] sources = { "default", "global", "project" };
		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			for (usz pi = 0; pi < SETTINGS_CONTRAST_PRESETS.len; pi++)
			{
				skin::set_preset(SETTINGS_CONTRAST_PRESETS[pi], settings::SettingLayer.PROJECT);
				style::sync_chrome();
				Theme* t = theme::current();
				for (usz si = 0; si < states.len; si++)
				{
					ui::ControlState state = states[si];
					RLColor fill           = key_card_fill(state);
					RLColor primary        = key_card_text_color(state, fill, t);
					RLColor secondary      = key_card_secondary_color(state, fill, t);
					RLColor accent         = key_card_accent_color(fill, t);
					RLColor raw_backdrop   = key_card_backdrop(fill, t);
					assert(theme::contrast(primary, raw_backdrop) >= 4.5f);
					assert(theme::contrast(secondary, raw_backdrop) >= 4.5f);
					assert(theme::contrast(accent, raw_backdrop) >= 4.5f);
					RLColor panel_eff = theme::blend(t.panel_bg, theme::base().window_bg);
					RLColor card_eff  = theme::blend(fill, panel_eff);
					assert(theme::contrast(primary, card_eff) >= 4.5f);
					assert(theme::contrast(secondary, card_eff) >= 4.5f);
					assert(theme::contrast(accent, card_eff) >= 4.5f);
					for (usz xi = 0; xi < sources.len; xi++)
					{
						RLColor source = key_card_source_color(state, fill, sources[xi], t);
						assert(theme::contrast(source, raw_backdrop) >= 4.5f);
						assert(theme::contrast(source, card_eff) >= 4.5f);
					}
				}
			}
		}
	};
}

fn void test_settings_modal_sidebar_draw_order_draws_border_and_ornament_once()
{
	assert(ui::PANEL_WITH_SIDEBAR_LAYERS.len == 4);
	int surface_count  = 0;
	int sidebar_count  = 0;
	int ornament_count = 0;
	int border_count   = 0;
	for (usz i = 0; i < ui::PANEL_WITH_SIDEBAR_LAYERS.len; i++)
	{
		ui::PanelDrawLayer layer = ui::PANEL_WITH_SIDEBAR_LAYERS[i];
		if (layer == ui::PanelDrawLayer.SURFACE) surface_count++;
		if (layer == ui::PanelDrawLayer.SIDEBAR) sidebar_count++;
		if (layer == ui::PanelDrawLayer.ORNAMENT) ornament_count++;
		if (layer == ui::PanelDrawLayer.BORDER) border_count++;
	}
	assert(surface_count == 1);
	assert(sidebar_count == 1);
	assert(ornament_count == 1);
	assert(border_count == 1);
	assert(ui::PANEL_WITH_SIDEBAR_LAYERS[0] == ui::PanelDrawLayer.SURFACE);
	assert(ui::PANEL_WITH_SIDEBAR_LAYERS[1] == ui::PanelDrawLayer.SIDEBAR);
	assert(ui::PANEL_WITH_SIDEBAR_LAYERS[2] == ui::PanelDrawLayer.ORNAMENT);
	assert(ui::PANEL_WITH_SIDEBAR_LAYERS[3] == ui::PanelDrawLayer.BORDER);
}
fn void test_settings_row_text_contrast_all_states_themes_and_presets()
{
	@pool()
	{
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();

		ui::ControlState[] states = {
			ui::ControlState.NORMAL,
			ui::ControlState.HOVER,
			ui::ControlState.PRESSED,
			ui::ControlState.SELECTED,
			ui::ControlState.TOGGLED,
		};
		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			for (usz pi = 0; pi < SETTINGS_CONTRAST_PRESETS.len; pi++)
			{
				skin::set_preset(SETTINGS_CONTRAST_PRESETS[pi], settings::SettingLayer.PROJECT);
				style::sync_chrome();
				Theme* t = theme::current();
				for (usz si = 0; si < states.len; si++)
				{
					ui::ControlState state = states[si];
					bool selected          = state == ui::ControlState.SELECTED || state == ui::ControlState.TOGGLED;
					RLColor primary        = settings_row_color(state, selected ? t.selection_text : t.list_text, 4.5f);
					RLColor secondary = settings_row_color(
						state,
						selected ? t.selection_text : t.panel_dim,
						selected ? 4.5f : 3.2f
					);
					RLColor backdrop = settings_row_backdrop(state);
					assert(theme::contrast(primary, backdrop) >= 4.5f);
					assert(theme::contrast(secondary, backdrop) >= (selected ? 4.5f : 3.2f));
					assert(theme::contrast(skin_edit_value_color(state), backdrop) >= 4.5f);
				}
			}
		}
	};
}