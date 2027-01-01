module yun @test;

import std::math::geometry;
import std::math::vector;
import yun::ai;
import yun::test_support;
import yun::ui;

fn void test_ai_panel_shared_overlay_list_geometry_parity()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	Rect popup = { .x = 100.0f, .y = 80.0f, .width = 220.0f, .height = 260.0f };
	for (int count = 1; count <= 9; count++)
	{
		for (int slot = 0; slot < ai_panel_chooser_visible_rows(count); slot++)
		{
			Rect legacy          = ai_panel_chooser_row_rect(popup, slot, AiPanelChooserKind.ACP_MODEL);
			ui::OverlayList list = ai_panel_chooser_overlay_list(popup, AiPanelChooserKind.ACP_MODEL, count);
			Rect shared          = list.row_rect(slot, ai_panel_pxf(3.0f));
			assert(legacy.x == shared.x && legacy.y == shared.y);
			assert(legacy.width == shared.width && legacy.height == shared.height);
			Rect legacy_slash          = ai_panel_slash_row_rect(popup, slot);
			ui::OverlayList slash_list = ai_panel_slash_overlay_list(popup, count);
			Rect shared_slash          = slash_list.row_rect(slot, ai_panel_pxf(2.0f));
			assert(legacy_slash.x == shared_slash.x && legacy_slash.y == shared_slash.y);
			assert(legacy_slash.width == shared_slash.width && legacy_slash.height == shared_slash.height);
		}
	}
	Rect menu   = { .x = 140.0f, .y = 90.0f, .width = 180.0f, .height = 240.0f };
	Rect legacy = ai_panel_menu_row_rect(menu, 2);
	Rect shared = ui::menu_list_row_rect(menu, 2, ai_panel_pxf(4.0f), ai_panel_pxf(24.0f), ai_panel_pxf(2.0f));
	assert(legacy.x == shared.x && legacy.y == shared.y);
	assert(legacy.width == shared.width && legacy.height == shared.height);
	ui::interaction_reset();
	ui::interaction_begin_frame(
		ui::interaction_input(
			{
				menu.x + ai_panel_pxf(20.0f),
				menu.y + ai_panel_pxf(4.0f) + ai_panel_pxf(24.0f) * 2.5f,
			},
			0.0
		)
	);
	int row = ui::menu_list_row_at(menu, ui::interaction_pointer(), ai_panel_pxf(4.0f), ai_panel_pxf(24.0f), 5);
	assert(row == 2);
	Vec2 padding = { menu.x + 4.0f, menu.y + 1.0f };
	assert(ui::menu_list_row_at(menu, padding, ai_panel_pxf(4.0f), ai_panel_pxf(24.0f), 5) == -1);
}

fn void test_ai_panel_sync_scroll_matches_overlay_list_clamp()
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
				ui::OverlayList expected = {
					.row_height = ai_panel_pxf(30.0f),
					.count = count,
					.selected = selected,
					.scroll = scroll,
					.max_visible = AI_PANEL_CHOOSER_MAX_VISIBLE,
				};
				expected.clamp();
				assert(panel.chooser_selected == expected.selected);
				assert(panel.chooser_scroll == expected.scroll);

				panel.slash_selected = selected;
				panel.slash_scroll = scroll;
				ai_panel_slash_sync_scroll(&panel, count);
				ui::OverlayList slash_expected = {
					.row_height = ai_panel_pxf(32.0f),
					.count = count,
					.selected = selected,
					.scroll = scroll,
					.max_visible = AI_PANEL_SLASH_MAX_VISIBLE,
				};
				slash_expected.clamp();
				assert(panel.slash_selected == slash_expected.selected);
				assert(panel.slash_scroll == slash_expected.scroll);
			}
		}
	}
	panel.slash_scroll = 1;
	ai_panel_slash_scroll_by(&panel, 12, 3);
	assert(panel.slash_scroll == 4);
	ai_panel_slash_scroll_by(&panel, 12, -99);
	assert(panel.slash_scroll == 0);
	ai_panel_slash_scroll_by(&panel, 12, 99);
	assert(panel.slash_scroll == 6);
}

fn void test_ai_panel_loading_glyph_uses_shared_state_helper()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	assert(ai_panel_loading_glyph(0.0, true).compare_to(ui::state_loading_glyph_for(0.0, true)) == 0);
	assert(ai_panel_loading_glyph(0.2, false).compare_to(ui::state_loading_glyph_for(0.2, false)) == 0);
	assert(ai_panel_loading_glyph(0.4, false).compare_to("-") == 0);
	assert(ai_panel_loading_glyph(2.0, false).compare_to("|") == 0);
}