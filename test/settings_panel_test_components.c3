module yun::settings_panel @test;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::config;
import yun::settings;
import yun::test_support;
import yun::ui;

fn void test_settings_scroll_helpers_match_shared_scroll_area()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	assert(clamp_list_scroll(40.0f, 500.0f, 200.0f) == ui::scroll_clamp(40.0f, 500.0f, 200.0f));
	assert(clamp_list_scroll(-10.0f, 500.0f, 200.0f) == 0.0f);
	assert(clamp_list_scroll(400.0f, 500.0f, 200.0f) == 300.0f);
	assert(clamp_list_scroll(40.0f, 500.0f, 0.0f) == 0.0f);
	assert(reveal_list_scroll(100.0f, 20.0f, 60.0f, 200.0f) == 20.0f);
	assert(reveal_list_scroll(100.0f, 250.0f, 320.0f, 200.0f) == 120.0f);
	assert(reveal_list_scroll(100.0f, 150.0f, 220.0f, 200.0f) == 100.0f);
	assert(reveal_list_scroll(100.0f, 0.0f, 10.0f, 0.0f) == 0.0f);
	assert(scroll_list_by(100.0f, -1.0f, 50.0f, 500.0f, 200.0f) == 150.0f);
	assert(scroll_list_by(100.0f, 1.0f, 50.0f, 500.0f, 200.0f) == 50.0f);
	assert(scroll_list_by(250.0f, -4.0f, 50.0f, 500.0f, 200.0f) == 300.0f);
	ui::ScrollArea area = ui::scroll_area({ .height = 200.0f }, 500.0f, 100.0f, 50.0f);
	area.scroll_by(-(-1.0f) * 50.0f);
	assert(area.scroll == 150.0f);
	assert(scroll_list_by(100.0f, 0.0f, 50.0f, 500.0f, 200.0f) == 100.0f);
	assert(math::abs(scroll_list_by(100.0f, -4.0f, 50.0f, 500.0f, 200.0f) - 300.0f) < 0.001f);
}

fn void test_settings_dropdown_overlay_list_parity()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	@pool()
	{
		Panel p;
		p.init(tmem);
		defer p.destroy();
		for (int count = 0; count <= 14; count++)
		{
			int visible = p.dropdown_visible(count);
			assert(visible == ui::overlay_visible_rows(count, DROPDOWN_MAX_VISIBLE));
			for (int selected = -2; selected <= count + 2; selected++)
			{
				for (int scroll = -1; scroll <= count + 1; scroll++)
				{
					p.dropdown_selected = selected;
					p.dropdown_scroll = scroll;
					p.dropdown_clamp(count);
					ui::OverlayList list = {
						.row_height = p.dropdown_row_height(),
						.count = count,
						.selected = selected,
						.scroll = scroll,
						.max_visible = DROPDOWN_MAX_VISIBLE,
					};
					list.clamp();
					assert(p.dropdown_selected == list.selected);
					assert(p.dropdown_scroll == list.scroll);
				}
			}
		}
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		Panel q;
		q.init(tmem);
		defer q.destroy();
		q.show_page(settings::SettingPage.APPEARANCE);
		q.open_theme_dropdown(&cfg);
		assert(q.dropdown_open);
		String[] options     = settings::setting_options(settings::SettingId.APP_THEME);
		int count            = (int)options.len;
		Rect popup           = q.dropdown_popup_rect(count);
		ui::OverlayList list = q.dropdown_overlay_list(popup, count);
		assert(list.viewport.x == popup.x && list.viewport.y == popup.y + (float)ui::px(DROPDOWN_PADDING));
		assert(list.viewport.width == popup.width);
		assert(list.viewport.height == (float)list.visible_count() * q.dropdown_row_height());
		for (int slot = 0; slot < list.visible_count(); slot++)
		{
			Rect expected = q.dropdown_row_rect(popup, slot);
			Rect actual   = list.row_rect(slot, 0.0f);
			assert(expected.x == actual.x && expected.y == actual.y);
			assert(expected.width == actual.width && expected.height == actual.height);
		}
		RLVector2 point = {
			popup.x + popup.width * 0.5f,
			popup.y + (float)ui::px(DROPDOWN_PADDING) + q.dropdown_row_height() * 1.5f,
		};
		ui::interaction_reset();
		ui::interaction_begin_frame(ui::interaction_input(point, 0.0));
		assert(q.dropdown_row_at(point, popup, count) == 1);
		assert(list.row_at(point, 0.0f) == 1);
		ui::interaction_push_clip({ .x = popup.x - 100.0f, .y = popup.y, .width = 4.0f, .height = popup.height });
		assert(q.dropdown_row_at(point, popup, count) == -1);
		assert(list.row_at(point, 0.0f) == -1);
		ui::interaction_pop_clip();
		RLVector2 padding_point = { popup.x + 10.0f, popup.y + 1.0f };
		assert(q.dropdown_row_at(padding_point, popup, count) == -1);
		q.close();
	};
}

fn void test_settings_key_chip_surface_uses_shared_chip_style()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	ui::ChipStyle style = ui::chip_style();
	assert(ui::chip_fill(ui::ControlState.NORMAL, style)[3] == style.bg[3]);
	assert(ui::chip_fill(ui::ControlState.SELECTED, style)[0] == style.selected[0]);
	assert(ui::chip_fill(ui::ControlState.DISABLED, style)[0] == style.disabled[0]);
	assert(ui::chip_fill(ui::ControlState.ERROR, style)[0] == style.error[0]);
}