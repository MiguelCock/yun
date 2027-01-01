module yun::menu @test;

import raylib6::rl;
import std::math::geometry;
import std::math::vector;
import yun::test_support;
import yun::theme;
import yun::ui;

fn void test_menu_shared_item_geometry_hit_inset_and_colors_are_pinned()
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
			assert(ui::menu_list_row_at(panel, point, pad_y, row_h, m.rows(), 2.0f) == i);
		}
		Vec2 left_inside_panel = { panel.x + 1.0f, panel.y + pad_y + row_h * 0.5f };
		assert(ui::menu_list_row_at(panel, left_inside_panel, pad_y, row_h, m.rows(), 2.0f) == -1);
		Vec2 right_inside_panel = { panel.x + panel.width - 1.0f, panel.y + pad_y + row_h * 0.5f };
		assert(ui::menu_list_row_at(panel, right_inside_panel, pad_y, row_h, m.rows(), 2.0f) == -1);
		Vec2 padding_point = { panel.x + 8.0f, panel.y + 1.0f };
		assert(ui::menu_list_row_at(panel, padding_point, pad_y, row_h, m.rows(), 2.0f) == -1);
		Vec2 below_point = { panel.x + 8.0f, panel.y + panel.height - 1.0f };
		assert(ui::menu_list_row_at(panel, below_point, pad_y, row_h, m.rows(), 2.0f) == -1);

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
		assert(ui::menu_item_state(true, false, false, false) == ui::ControlState.DISABLED);
		assert(ui::menu_item_state(false, false, false, false) == ui::ControlState.DISABLED);
		assert(ui::menu_item_state(false, false, false, true, true) == ui::ControlState.FOCUSED);
		assert(ui::menu_item_state(true, false, false, true, true) == ui::ControlState.SELECTED);
		m.close();
	};
}
fn void test_menu_width_uses_shared_type_label_size()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	RLGlyphInfo[128] glyphs;
	for (int i = 0; i < 128; i++)
	{
		glyphs[i].value = i;
		glyphs[i].advance_x = 10;
	}
	RLFont metrics = {
		.base_size = 10,
		.glyph_count = 128,
		.texture = { .id = 1, .width = 128, .height = 128 },
		.glyphs = &glyphs[0],
	};
	ui::set_font(metrics, 16);
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	@pool()
	{
		Menu m;
		m.init(tmem);
		defer m.destroy();
		String[1] items = { "Command Palette" };
		m.open_at({ 10.0f, 10.0f }, items[..]);
		int label_width = (int)ui::measure_text(ui::font(), items[0], ui::type_label());
		int expected    = label_width + ui::px(MENU_PADDING_X) * 2;
		int stale       = (int)ui::measure_text_ex(
			ui::font(),
			items[0].zstr_tcopy(),
			(float)ui::tpx(16),
			0.0f
		)[0] + ui::px(MENU_PADDING_X) * 2;
		assert(expected > ui::px(MENU_MIN_WIDTH));
		assert(stale != expected);
		assert(m.width() == expected);
		m.close();
	};
}