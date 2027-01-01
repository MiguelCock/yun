module yun @test;

import raylib6::rl;
import std::math::geometry;
import std::math::vector;
import yun::ai;
import yun::settings;
import yun::skin;
import yun::style;
import yun::test_support;
import yun::theme;
import yun::ui;

fn void test_ai_panel_popup_geometry_insets_and_hits_are_pinned()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	Rect popup        = { .x = 100.0f, .y = 80.0f, .width = 220.0f, .height = 260.0f };
	float popup_inset = ai_panel_pxf(3.0f);
	float title_h     = ai_panel_pxf(20.0f);
	float filter_h    = ai_panel_pxf(24.0f);
	float row_h       = ai_panel_pxf(30.0f);
	for (int count = 1; count <= 9; count++)
	{
		int visible = count < AI_PANEL_CHOOSER_MAX_VISIBLE ? count : AI_PANEL_CHOOSER_MAX_VISIBLE;
		if (visible < 1) visible = 1;
		ui::OverlayList list = ai_panel_chooser_overlay_list(popup, AiPanelChooserKind.ACP_MODEL, count);
		assert(list.viewport.x == 100.0f);
		assert(list.viewport.y == 80.0f + title_h + filter_h);
		assert(list.viewport.width == 220.0f);
		assert(list.viewport.height == (float)visible * row_h);
		for (int slot = 0; slot < visible; slot++)
		{
			float expected_y = popup.y + title_h + filter_h + (float)slot * row_h;
			Rect helper_row  = ai_panel_chooser_row_rect(popup, slot, AiPanelChooserKind.ACP_MODEL);
			Rect list_row    = list.row_rect(slot, popup_inset);
			assert(helper_row.x == popup.x + popup_inset);
			assert(helper_row.x == list_row.x);
			assert(helper_row.y == expected_y && list_row.y == expected_y);
			assert(helper_row.width == popup.width - popup_inset * 2.0f);
			assert(helper_row.width == list_row.width);
			assert(helper_row.height == row_h && list_row.height == row_h);
		}
	}
	Rect unfiltered = ai_panel_chooser_row_rect(popup, 0, AiPanelChooserKind.CONTEXT);
	assert(unfiltered.y == 80.0f + title_h);

	for (int count = 1; count <= 9; count++)
	{
		int visible = count < AI_PANEL_SLASH_MAX_VISIBLE ? count : AI_PANEL_SLASH_MAX_VISIBLE;
		if (visible < 1) visible = 1;
		float slash_inset          = ai_panel_pxf(2.0f);
		float slash_row_h          = ai_panel_pxf(32.0f);
		float slash_pad            = ai_panel_pxf(2.0f);
		ui::OverlayList slash_list = ai_panel_slash_overlay_list(popup, count);
		assert(slash_list.viewport.x == 100.0f);
		assert(slash_list.viewport.y == 80.0f + slash_pad);
		assert(slash_list.viewport.width == 220.0f);
		assert(slash_list.viewport.height == (float)visible * slash_row_h);
		for (int slot = 0; slot < visible; slot++)
		{
			float expected_y = popup.y + slash_pad + (float)slot * slash_row_h;
			Rect helper_row  = ai_panel_slash_row_rect(popup, slot);
			Rect list_row    = slash_list.row_rect(slot, slash_inset);
			assert(helper_row.x == popup.x + slash_inset && list_row.x == helper_row.x);
			assert(helper_row.y == expected_y && list_row.y == expected_y);
			assert(helper_row.width == popup.width - slash_inset * 2.0f);
			assert(helper_row.width == list_row.width);
			assert(helper_row.height == slash_row_h && list_row.height == slash_row_h);
		}
	}

	Rect menu             = { .x = 140.0f, .y = 90.0f, .width = 180.0f, .height = 240.0f };
	float menu_inset      = ai_panel_pxf(2.0f);
	float menu_pad_y      = ai_panel_pxf(4.0f);
	float menu_row_h      = ai_panel_pxf(24.0f);
	Rect menu_row2        = ai_panel_menu_row_rect(menu, 2);
	float expected_menu_y = 90.0f + menu_pad_y + 2.0f * menu_row_h;
	assert(menu_row2.x == 140.0f + menu_inset);
	assert(menu_row2.y == expected_menu_y);
	assert(menu_row2.width == 180.0f - menu_inset * 2.0f);
	assert(menu_row2.height == menu_row_h);
	ui::interaction_reset();
	Vec2 center = { menu.x + ai_panel_pxf(20.0f), expected_menu_y + menu_row_h * 0.5f };
	ui::interaction_begin_frame(ui::interaction_input(center, 0.0));
	int row = ui::menu_list_row_at(menu, ui::interaction_pointer(), menu_pad_y, menu_row_h, 5, menu_inset);
	assert(row == 2);
	Vec2 left_edge = { menu.x + ai_panel_pxf(1.0f), expected_menu_y + menu_row_h * 0.5f };
	assert(ui::menu_list_row_at(menu, left_edge, menu_pad_y, menu_row_h, 5, menu_inset) == -1);
	Vec2 inner_edge = { menu.x + menu_inset + 0.25f, expected_menu_y + menu_row_h * 0.5f };
	assert(ui::menu_list_row_at(menu, inner_edge, menu_pad_y, menu_row_h, 5, menu_inset) == 2);
	Vec2 padding = { menu.x + 4.0f, menu.y + 1.0f };
	assert(ui::menu_list_row_at(menu, padding, menu_pad_y, menu_row_h, 5, menu_inset) == -1);
}

fn void test_ai_panel_sync_scroll_matches_legacy_clamp()
{
	ai::AiPanel panel;
	panel.init(tmem);
	defer panel.destroy();
	for (int count = 0; count <= 8; count++)
	{
		for (int selected = -2; selected <= count + 1; selected++)
		{
			for (int scroll = -1; scroll <= count + 1; scroll++)
			{
				panel.chooser_selected = selected;
				panel.chooser_scroll = scroll;
				ai_panel_chooser_sync_scroll(&panel, count);
				int expected_selected = selected;
				int expected_scroll   = scroll;
				if (count <= 0)
				{
					expected_selected = 0;
					expected_scroll = 0;
				}
				else
				{
					if (expected_selected < 0) expected_selected = 0;
					if (expected_selected >= count) expected_selected = count - 1;
					int expected_visible = count < AI_PANEL_CHOOSER_MAX_VISIBLE ? count : AI_PANEL_CHOOSER_MAX_VISIBLE;
					if (expected_visible < 1) expected_visible = 1;
					if (expected_selected < expected_scroll) expected_scroll = expected_selected;
					if (expected_selected >= expected_scroll + expected_visible)
					{
						expected_scroll = expected_selected - expected_visible + 1;
					}
					int max_scroll = count - expected_visible;
					if (max_scroll < 0) max_scroll = 0;
					if (expected_scroll < 0) expected_scroll = 0;
					if (expected_scroll > max_scroll) expected_scroll = max_scroll;
				}
				assert(panel.chooser_selected == expected_selected);
				assert(panel.chooser_scroll == expected_scroll);

				panel.slash_selected = selected;
				panel.slash_scroll = scroll;
				ai_panel_slash_sync_scroll(&panel, count);
				expected_selected = selected;
				expected_scroll = scroll;
				if (count <= 0)
				{
					expected_selected = 0;
					expected_scroll = 0;
				}
				else
				{
					if (expected_selected < 0) expected_selected = 0;
					if (expected_selected >= count) expected_selected = count - 1;
					int expected_visible = count < AI_PANEL_SLASH_MAX_VISIBLE ? count : AI_PANEL_SLASH_MAX_VISIBLE;
					if (expected_visible < 1) expected_visible = 1;
					if (expected_selected < expected_scroll) expected_scroll = expected_selected;
					if (expected_selected >= expected_scroll + expected_visible)
					{
						expected_scroll = expected_selected - expected_visible + 1;
					}
					int max_scroll = count - expected_visible;
					if (max_scroll < 0) max_scroll = 0;
					if (expected_scroll < 0) expected_scroll = 0;
					if (expected_scroll > max_scroll) expected_scroll = max_scroll;
				}
				assert(panel.slash_selected == expected_selected);
				assert(panel.slash_scroll == expected_scroll);
			}
		}
	}
	panel.chooser_selected = 11;
	panel.chooser_scroll = 0;
	ai_panel_chooser_sync_scroll(&panel, 12);
	assert(panel.chooser_selected == 11 && panel.chooser_scroll == 6);
	panel.slash_scroll = 1;
	ai_panel_slash_scroll_by(&panel, 12, 3);
	assert(panel.slash_scroll == 4);
	ai_panel_slash_scroll_by(&panel, 12, -99);
	assert(panel.slash_scroll == 0);
	ai_panel_slash_scroll_by(&panel, 12, 99);
	assert(panel.slash_scroll == 6);
}

fn void test_ai_panel_loading_glyph_uses_shared_motion_helper()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	assert(ai_panel_loading_glyph(0.0, true).compare_to(ui::loading_glyph_for(0.0, true)) == 0);
	assert(ai_panel_loading_glyph(0.2, false).compare_to(ui::loading_glyph_for(0.2, false)) == 0);
	assert(ai_panel_loading_glyph(0.4, false).compare_to("-") == 0);
	assert(ai_panel_loading_glyph(2.0, false).compare_to("|") == 0);
}

fn void test_ai_panel_fractional_wheel_uses_overlay_list()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	ai::AiPanel panel;
	panel.init(tmem);
	defer panel.destroy();
	Rect popup = { .x = 100.0f, .y = 80.0f, .width = 220.0f, .height = 260.0f };
	int count  = 12;
	Vec2 chooser_point = {
		popup.x + popup.width * 0.5f,
		popup.y + ai_panel_pxf(20.0f) + ai_panel_pxf(24.0f) + ai_panel_pxf(15.0f),
	};
	panel.chooser_selected = 0;
	panel.chooser_scroll = 0;
	panel.chooser_wheel_accum = 0.0f;
	assert(!ai_panel_chooser_wheel(&panel, popup, AiPanelChooserKind.ACP_MODEL, count, chooser_point, -0.3f));
	assert(!ai_panel_chooser_wheel(&panel, popup, AiPanelChooserKind.ACP_MODEL, count, chooser_point, -0.3f));
	assert(!ai_panel_chooser_wheel(&panel, popup, AiPanelChooserKind.ACP_MODEL, count, chooser_point, -0.3f));
	assert(panel.chooser_scroll == 0);
	assert(ai_panel_chooser_wheel(&panel, popup, AiPanelChooserKind.ACP_MODEL, count, chooser_point, -0.3f));
	assert(panel.chooser_scroll == 1 && panel.chooser_selected == 1);
	panel.chooser_wheel_accum = 0.5f;
	panel.close_popups();
	assert(panel.chooser_wheel_accum == 0.0f);

	Vec2 slash_point = {
		popup.x + popup.width * 0.5f,
		popup.y + ai_panel_pxf(2.0f) + ai_panel_pxf(32.0f) * 0.5f,
	};
	panel.slash_selected = 0;
	panel.slash_scroll = 0;
	panel.slash_wheel_accum = 0.0f;
	assert(!ai_panel_slash_wheel(&panel, popup, count, slash_point, -0.3f));
	assert(!ai_panel_slash_wheel(&panel, popup, count, slash_point, -0.3f));
	assert(!ai_panel_slash_wheel(&panel, popup, count, slash_point, -0.3f));
	assert(panel.slash_scroll == 0 && panel.slash_selected == 0);
	assert(ai_panel_slash_wheel(&panel, popup, count, slash_point, -0.3f));
	assert(panel.slash_scroll == 1 && panel.slash_selected == 0);
}
fn void test_ai_tab_underline_contrast_across_themes_and_presets()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		ai_panel_style_reset();
		String[4] presets  = { "classic", "paper", "blueprint", "terminal" };
		float[3] opacities = { 0.35f, 0.6f, 1.0f };
		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			for (usz pi = 0; pi < presets.len; pi++)
			{
				skin::set_preset(presets[pi], settings::SettingLayer.PROJECT);
				style::sync_chrome();
				Theme* t                   = theme::current();
				ui::ListRowStyle row_style = ui::list_row_style();
				RLColor selected           = ui::list_row_fill(ui::ControlState.SELECTED, row_style);
				RLColor selected_alpha     = ai_panel_alpha_color(selected);
				RLColor ring               = ai_panel_tab_underline_color(selected_alpha, t);
				RLColor backdrop           = theme::blend(selected_alpha, t.panel_bg);
				assert(theme::contrast(ring, backdrop) >= 3.0f);
				for (usz oi = 0; oi < opacities.len; oi++)
				{
					g_ai_panel_style_opacity = opacities[oi];
					RLColor faded          = ai_panel_alpha_color(selected);
					RLColor faded_ring     = ai_panel_tab_underline_color(faded, t);
					RLColor faded_backdrop = theme::blend(faded, t.panel_bg);
					assert(theme::contrast(faded_ring, faded_backdrop) >= 3.0f);
				}
				ai_panel_style_reset();
			}
		}
		assert(theme::set_by_name("yun_light"));
		skin::set_preset("classic", settings::SettingLayer.PROJECT);
		style::sync_chrome();
		Theme* light          = theme::current();
		ui::ListRowStyle lrow = ui::list_row_style();
		RLColor lfill         = ai_panel_alpha_color(ui::list_row_fill(ui::ControlState.SELECTED, lrow));
		RLColor lring         = ai_panel_tab_underline_color(lfill, light);
		RLColor lbackdrop     = theme::blend(lfill, light.panel_bg);
		assert(theme::contrast(lring, lbackdrop) >= 3.0f);
	};
}