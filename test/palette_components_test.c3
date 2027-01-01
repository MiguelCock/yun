module yun::palette @test;

import std::math::geometry;
import yun::commands;
import yun::test_support;
import yun::ui;

fn void test_palette_overlay_geometry_targets_and_hit_are_pinned()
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
		float row_h    = (float)ui::px(ROW_HEIGHT);
		float pad      = (float)ui::px(PADDING);
		int total_rows = (int)p.results.len();
		int visible    = total_rows < MAX_VISIBLE_ROWS ? total_rows : MAX_VISIBLE_ROWS;
		if (visible < 1) visible = 1;
		Rect bounds = p.list_bounds(panel);
		assert(bounds.x == 102.0f);
		assert(bounds.y == panel.y + (float)ui::px(PADDING + ROW_HEIGHT + 6));
		assert(bounds.width == 396.0f);
		assert(bounds.height == (float)visible * row_h);
		for (int slot = 0; slot < visible; slot++)
		{
			Rect row = p.row_bounds(panel, 2 + slot);
			assert(row.x == 102.0f);
			assert(row.y == bounds.y + (float)slot * row_h);
			assert(row.width == 396.0f);
			assert(row.height == row_h);
		}
		ui::OverlayList list = p.overlay_list(panel);
		assert(list.viewport.x == bounds.x && list.viewport.y == bounds.y);
		assert(list.viewport.width == bounds.width && list.viewport.height == bounds.height);
		assert(list.row_height == row_h && list.count == total_rows);
		assert(list.max_visible == MAX_VISIBLE_ROWS && list.scroll == 2);

		ui::interaction_reset();
		ui::interaction_begin_frame(ui::interaction_input({ panel.x + 20.0f, bounds.y + 4.0f }, 0.0));
		assert(p.row_at(panel, { panel.x + 20.0f, bounds.y + 4.0f }) == 2);
		assert(p.row_at(panel, { panel.x + 1.0f, bounds.y + 4.0f }) == -1);
		assert(p.row_at(panel, { panel.x + 20.0f, bounds.y - 1.0f }) == -1);
		ui::interaction_push_clip({ .x = panel.x, .y = panel.y, .width = 3.0f, .height = panel.height });
		assert(p.row_at(panel, { panel.x + 20.0f, bounds.y + 4.0f }) == -1);
		ui::interaction_pop_clip();

		p.scroll = 2;
		p.register_targets();
		Rect target;
		Rect palette_panel = p.panel_rect();
		float motion       = p.motion_offset();
		float viewport_y   = palette_panel.y - motion + (float)ui::px(PADDING + ROW_HEIGHT + 6);
		assert(ui::interaction_target_rect("palette.row.2", &target));
		assert(target.x == palette_panel.x + 2.0f);
		assert(target.y == viewport_y);
		assert(target.width == palette_panel.width - 4.0f);
		assert(target.height == row_h);
		WidgetId id;
		assert(ui::interaction_target_find("palette.row.2", &id, null));
		assert(id == palette_row_widget(2));
		assert(!ui::interaction_target_find("palette.row.0", null, null));
		p.close();
		assert(!ui::interaction_target_find("palette.row.2", null, null));
	};
}

fn void test_palette_row_state_precedence_and_empty_rows()
{
	assert(ui::list_row_state(true, false, false, false) == ui::ControlState.DISABLED);
	assert(ui::list_row_state(true, false, false, true) == ui::ControlState.SELECTED);
	assert(ui::list_row_state(true, true, false, true) == ui::ControlState.HOVER);
	assert(ui::list_row_state(true, true, true, true) == ui::ControlState.PRESSED);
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