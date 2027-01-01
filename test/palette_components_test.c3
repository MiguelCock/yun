module yun::palette @test;

import std::math::geometry;
import yun::commands;
import yun::test_support;
import yun::ui;

fn void test_palette_overlay_list_geometry_and_targets_parity()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	@pool()
	{
		Palette p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.filter();
		Rect panel = { .x = 100.0f, .y = 80.0f, .width = 400.0f, .height = 400.0f };
		p.scroll = 2;
		ui::OverlayList list = p.overlay_list(panel);
		assert(list.viewport.x == panel.x + 2.0f);
		assert(list.viewport.width == panel.width - 4.0f);
		assert(list.row_height == (float)ui::px(ROW_HEIGHT));
		assert(list.count == (int)p.results.len());
		assert(list.max_visible == MAX_VISIBLE_ROWS);
		assert(list.scroll == 2);
		Rect bounds = p.list_bounds(panel);
		assert(bounds.x == list.viewport.x && bounds.y == list.viewport.y);
		assert(bounds.width == list.viewport.width && bounds.height == list.viewport.height);
		for (int slot = 0; slot < list.visible_count(); slot++)
		{
			Rect expected = p.row_bounds(panel, 2 + slot);
			Rect actual   = list.row_rect(slot, 0.0f);
			assert(expected.x == actual.x && expected.y == actual.y);
			assert(expected.width == actual.width && expected.height == actual.height);
		}

		ui::interaction_reset();
		ui::interaction_begin_frame(ui::interaction_input({ panel.x + 20.0f, list.viewport.y + 4.0f }, 0.0));
		assert(p.row_at(panel, { panel.x + 20.0f, list.viewport.y + 4.0f }) == 2);
		assert(list.row_at({ panel.x + 20.0f, list.viewport.y + 4.0f }, 0.0f) == 2);
		ui::interaction_push_clip({ .x = panel.x, .y = panel.y, .width = 3.0f, .height = panel.height });
		assert(p.row_at(panel, { panel.x + 20.0f, list.viewport.y + 4.0f }) == -1);
		assert(list.row_at({ panel.x + 20.0f, list.viewport.y + 4.0f }, 0.0f) == -1);
		ui::interaction_pop_clip();

		p.register_targets();
		Rect target;
		Rect palette_panel = p.panel_rect();
		palette_panel.y -= p.motion_offset();
		Rect row0 = p.overlay_list(palette_panel).row_rect(0, 0.0f);
		assert(ui::interaction_target_rect("palette.row.2", &target));
		assert(target.x == row0.x && target.y == row0.y);
		assert(target.width == row0.width && target.height == row0.height);
		WidgetId id;
		assert(ui::interaction_target_find("palette.row.2", &id, null));
		assert(id == palette_row_widget(2));
		assert(!ui::interaction_target_find("palette.row.0", null, null));
		p.close();
		assert(!ui::interaction_target_find("palette.row.2", null, null));
	};
}

fn void test_palette_row_state_parity_and_empty_rows()
{
	assert(ui::list_row_state(true, false, false, true) == ui::ControlState.SELECTED);
	assert(ui::list_row_state(true, true, true, true) == ui::ControlState.SELECTED);
	assert(ui::list_row_state(false, true, false, true) == ui::ControlState.HOVER);
	assert(ui::list_row_state(false, true, true, true) == ui::ControlState.PRESSED);
	assert(ui::list_row_state(false, false, false, false) == ui::ControlState.DISABLED);
	assert(ui::list_row_state(false, false, false, true) == ui::ControlState.NORMAL);

	@pool()
	{
		Palette p;
		p.init(tmem);
		defer p.destroy();
		Rect panel            = { .x = 0.0f, .y = 0.0f, .width = 200.0f, .height = 200.0f };
		ui::OverlayList empty = p.overlay_list(panel);
		assert(empty.count == 0 && empty.visible_count() == 1);
		assert(p.list_bounds(panel).height == (float)ui::px(ROW_HEIGHT));
		test_support::reset_ui();
		defer test_support::reset_ui();
		p.show();
		p.filter();
		assert(p.results.len() > 0);
	};
}