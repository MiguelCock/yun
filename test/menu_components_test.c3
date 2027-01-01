module yun::menu @test;

import std::math::geometry;
import std::math::vector;
import yun::test_support;
import yun::theme;
import yun::ui;

fn void test_menu_shared_item_geometry_hit_and_color_parity()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	@pool()
	{
		Menu m;
		m.init(tmem);
		defer m.destroy();
		String[4] items = { "Open", "Disabled", "Rename", "Delete" };
		bool[4] enabled = { true, false, true, true };
		m.open_with({ 50.0f, 60.0f }, items[..], enabled[..]);
		Rect panel  = m.panel_rect();
		float pad_y = (float)ui::px(MENU_PADDING_Y);
		float row_h = (float)ui::px(MENU_ROW_HEIGHT);
		for (int i = 0; i < m.rows(); i++)
		{
			Rect shared = ui::menu_list_row_rect(panel, i, pad_y, row_h, 2.0f);
			float y     = panel.y + pad_y + (float)(i * ui::px(MENU_ROW_HEIGHT));
			assert(shared.x == panel.x + 2.0f);
			assert(shared.y == y && shared.height == row_h);
			assert(shared.width == panel.width - 4.0f);
			Vec2 point = { panel.x + 8.0f, y + row_h * 0.5f };
			assert(ui::menu_list_row_at(panel, point, pad_y, row_h, m.rows()) == i);
		}
		Vec2 padding_point = { panel.x + 8.0f, panel.y + 1.0f };
		assert(ui::menu_list_row_at(panel, padding_point, pad_y, row_h, m.rows()) == -1);
		Vec2 below_point = { panel.x + 8.0f, panel.y + panel.height - 1.0f };
		assert(ui::menu_list_row_at(panel, below_point, pad_y, row_h, m.rows()) == -1);

		ui::MenuItemStyle style = {
			.normal_fill = { 0, 0, 0, 0 },
			.hover_fill = menu_selected_fill(),
			.pressed_fill = menu_selected_fill(),
			.selected_fill = menu_selected_fill(),
			.disabled_fill = { 0, 0, 0, 0 },
			.text = menu_text_color(),
			.selected_text = menu_selected_text_color(),
			.disabled_text = menu_disabled_text_color(),
			.focus = theme::current().focus_ring,
			.radius = ui::row_radius(),
		};
		assert(test_support::color_same_rgba(
			ui::menu_item_fill(ui::ControlState.SELECTED, style),
			menu_selected_fill()
		));
		assert(test_support::color_same_rgba(
			ui::menu_item_text_color(ui::ControlState.NORMAL, style),
			menu_text_color()
		));
		assert(test_support::color_same_rgba(
			ui::menu_item_text_color(ui::ControlState.DISABLED, style),
			menu_disabled_text_color()
		));
		assert(test_support::color_same_rgba(
			ui::menu_item_text_color(ui::ControlState.SELECTED, style),
			menu_selected_text_color()
		));
		assert(ui::menu_item_state(true, false, false, true) == ui::ControlState.SELECTED);
		assert(ui::menu_item_state(false, false, false, false) == ui::ControlState.DISABLED);
		m.close();
	};
}