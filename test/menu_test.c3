module yun::menu @test;

import raylib6::rl;
import std::math::geometry;
import yun::card;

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