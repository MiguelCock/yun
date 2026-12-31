module yun::menu @test;

import raylib6::rl;
import std::math::geometry;
import yun::card;
import yun::config;
import yun::keymap;
import yun::test_support;
import yun::ui;

fn void test_menu_selection()
{
	@pool()
	{
		Menu m;
		m.init(tmem);
		defer m.destroy();
		String[2] items = { "New file", "New folder" };
		m.open_at({ 0.0f, 0.0f }, items[..]);
		assert(m.open);
		assert(m.rows() == 2);
		assert(m.selected == 0);

		m.move_selection(5);
		assert(m.selected == 1);
		m.move_selection(-5);
		assert(m.selected == 0);

		m.close();
		assert(!m.open);
	};
}
fn void test_menu_disabled_items()
{
	@pool()
	{
		Menu m;
		m.init(tmem);
		defer m.destroy();
		String[3] items = { "A", "B", "C" };
		bool[3] enabled = { true, false, true };
		m.open_with({ 0.0f, 0.0f }, items[..], enabled[..]);
		assert(m.rows() == 3);
		assert(m.is_enabled(0));
		assert(!m.is_enabled(1));
		assert(m.is_enabled(2));
		assert(m.selected == 0);

		m.move_selection(1);
		assert(m.selected == 2);
		m.move_selection(1);
		assert(m.selected == 0);
		m.move_selection(-1);
		assert(m.selected == 2);
	};
}
fn void test_menu_color_swatch_row_geometry()
{
	@pool()
	{
		Menu m;
		m.init(tmem);
		defer m.destroy();
		String[2] items = { "Open", "Rename" };
		m.open_at({ 0.0f, 0.0f }, items[..]);
		int rows_width    = m.width();
		float rows_height = m.panel_rect().height;
		m.set_color_row((int)card::ColorTag.BLUE);
		assert(m.color_row && !m.color_focused);
		assert(m.color_current == (int)card::ColorTag.BLUE);
		assert(m.color_selected == (int)card::ColorTag.BLUE);
		assert(m.width() >= rows_width);
		assert(m.panel_rect().height > rows_height);
		Rect first = m.swatch_rect(0);
		Rect last  = m.swatch_rect((int)card::ColorTag.COUNT - 1);
		assert(first.x < last.x && first.y == last.y && first.width == last.width);
		assert(m.swatch_at({ first.x + first.width * 0.5f, first.y + first.height * 0.5f }) == 0);
		assert(m.swatch_at(
			{ last.x + last.width * 0.5f, last.y + last.height * 0.5f }
		) == (int)card::ColorTag.COUNT - 1);
		assert(m.swatch_at({ -100.0f, -100.0f }) == -1);
		m.open_at({ 0.0f, 0.0f }, items[..]);
		assert(!m.color_row && !m.color_focused);
	};
}

fn void test_menu_pointer_uses_interaction_layers_and_focus_capture()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	@pool()
	{
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);

		Menu m;
		m.init(tmem);
		defer m.destroy();
		String[3] items    = { "New file", "New folder", "Rename" };
		ui::WidgetId prior = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 77);
		ui::interaction_focus_set(prior);
		m.open_at({ 0.0f, 0.0f }, items[..]);
		assert(m.open && m.focus_capture != 0);
		assert(ui::interaction_focused() == 0);
		Rect panel                    = m.panel_rect();
		float row0_y                  = panel.y + (float)ui::px(6) + (float)ui::px(26) * 0.5f;
		float row1_y                  = row0_y + (float)ui::px(26);
		RLVector2 row1                = { panel.x + 8.0f, row1_y };
		ui::InteractionInput hover_in = ui::interaction_input(row1, 1.0);
		ui::interaction_begin_frame(hover_in);
		assert(m.update(&km) == -1);
		assert(m.open && m.selected == 1);
		assert(ui::interaction_pointer_consumed() == false);

		ui::interaction_begin_frame_parked(2.0);
		assert(m.update(&km) == -1);
		assert(m.selected == 1);

		RLVector2 row0                = { panel.x + 8.0f, row0_y };
		ui::InteractionInput click_in = ui::interaction_input(row0, 3.0);
		click_in.set_button(rl::RLMouseButton.LEFT, true, true, false);
		ui::interaction_begin_frame(click_in);
		assert(m.update(&km) == 0);
		assert(!m.open && m.focus_capture == 0);
		assert(ui::interaction_focused() == prior);

		ui::interaction_focus_set(prior);
		m.open_at({ 0.0f, 0.0f }, items[..]);
		panel = m.panel_rect();
		RLVector2 outside               = { panel.x - 30.0f, panel.y - 30.0f };
		ui::InteractionInput outside_in = ui::interaction_input(outside, 4.0);
		outside_in.set_button(rl::RLMouseButton.LEFT, true, true, false);
		ui::interaction_begin_frame(outside_in);
		assert(m.update(&km) == -1);
		assert(!m.open && ui::interaction_pointer_consumed());
		assert(ui::interaction_focused() == prior);
	};
}