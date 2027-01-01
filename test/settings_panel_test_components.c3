module yun::settings_panel @test;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::config;
import yun::settings;
import yun::test_support;
import yun::ui;

fn void test_settings_scroll_helpers_match_explicit_expectations()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	assert(clamp_list_scroll(40.0f, 500.0f, 200.0f) == 40.0f);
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
	assert(scroll_list_by(100.0f, 0.0f, 50.0f, 500.0f, 200.0f) == 100.0f);
	assert(math::abs(scroll_list_by(100.0f, -4.0f, 50.0f, 500.0f, 200.0f) - 300.0f) < 0.001f);
}

fn void test_settings_dropdown_geometry_and_scroll_are_pinned()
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
		assert(DROPDOWN_MAX_VISIBLE == 9 && DROPDOWN_PADDING == 4 && DROPDOWN_ROW_HEIGHT == 28);
		for (int count = 0; count <= 14; count++)
		{
			int expected_visible = count < DROPDOWN_MAX_VISIBLE ? count : DROPDOWN_MAX_VISIBLE;
			if (expected_visible < 1) expected_visible = 1;
			p.dropdown_selected = 0;
			p.dropdown_scroll = 0;
			assert(p.dropdown_visible(count) == expected_visible);
			for (int selected = -2; selected <= count + 2; selected++)
			{
				for (int scroll = -1; scroll <= count + 1; scroll++)
				{
					p.dropdown_selected = selected;
					p.dropdown_scroll = scroll;
					p.dropdown_clamp(count);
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
						int local_visible = count < DROPDOWN_MAX_VISIBLE ? count : DROPDOWN_MAX_VISIBLE;
						if (local_visible < 1) local_visible = 1;
						if (expected_selected < expected_scroll) expected_scroll = expected_selected;
						if (expected_selected >= expected_scroll + local_visible)
						{
							expected_scroll = expected_selected - local_visible + 1;
						}
						int max_scroll = count - local_visible;
						if (max_scroll < 0) max_scroll = 0;
						if (expected_scroll < 0) expected_scroll = 0;
						if (expected_scroll > max_scroll) expected_scroll = max_scroll;
					}
					assert(p.dropdown_selected == expected_selected);
					assert(p.dropdown_scroll == expected_scroll);
				}
			}
		}
		p.dropdown_selected = 13;
		p.dropdown_scroll = 0;
		p.dropdown_clamp(14);
		assert(p.dropdown_selected == 13 && p.dropdown_scroll == 5);
		p.dropdown_selected = 4;
		p.dropdown_scroll = 5;
		p.dropdown_clamp(14);
		assert(p.dropdown_selected == 4 && p.dropdown_scroll == 4);
		p.dropdown_selected = 5;
		p.dropdown_scroll = 7;
		p.dropdown_clamp(0);
		assert(p.dropdown_selected == 0 && p.dropdown_scroll == 0);

		float row_h = (float)ui::px(DROPDOWN_ROW_HEIGHT);
		float pad   = (float)ui::px(DROPDOWN_PADDING);
		Rect popup  = { .x = 100.0f, .y = 80.0f, .width = (float)ui::px(280), .height = 300.0f };
		int count   = 12;
		int visible = count < DROPDOWN_MAX_VISIBLE ? count : DROPDOWN_MAX_VISIBLE;
		if (visible < 1) visible = 1;
		Rect bounds = p.dropdown_list_bounds(popup, count);
		assert(bounds.x == 100.0f);
		assert(bounds.y == 84.0f);
		assert(bounds.width == (float)ui::px(280));
		assert(bounds.height == (float)visible * row_h);
		for (int slot = 0; slot < visible; slot++)
		{
			Rect row = p.dropdown_row_rect(popup, slot);
			assert(row.x == 100.0f);
			assert(row.y == 84.0f + (float)slot * row_h);
			assert(row.width == (float)ui::px(280));
			assert(row.height == row_h);
		}
		RLVector2 point = { 200.0f, 84.0f + row_h * 2.5f };
		ui::interaction_reset();
		ui::interaction_begin_frame(ui::interaction_input(point, 0.0));
		assert(p.dropdown_row_at(point, popup, count) == 2);
		ui::interaction_push_clip({ .x = 0.0f, .y = 0.0f, .width = 120.0f, .height = 400.0f });
		assert(p.dropdown_row_at(point, popup, count) == -1);
		ui::interaction_pop_clip();
		RLVector2 padding_point = { 200.0f, 81.0f };
		RLVector2 edge_point    = { 100.5f, 84.0f + row_h * 0.5f };
		assert(p.dropdown_row_at(padding_point, popup, count) == -1);
		assert(p.dropdown_row_at(edge_point, popup, count) == -1);
		RLVector2 inner_point = { 104.0f, 84.0f + row_h * 0.5f };
		assert(p.dropdown_row_at(inner_point, popup, count) == 0);
		ui::interaction_begin_frame(ui::interaction_input({ 105.0f, 450.0f }, 0.0));
		assert(p.dropdown_row_at({ 105.0f, 450.0f }, popup, count) == -1);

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
		String[] options  = settings::setting_options(settings::SettingId.APP_THEME);
		int theme_count   = (int)options.len;
		Rect theme_popup  = q.dropdown_popup_rect(theme_count);
		int theme_visible = theme_count < DROPDOWN_MAX_VISIBLE ? theme_count : DROPDOWN_MAX_VISIBLE;
		if (theme_visible < 1) theme_visible = 1;
		ui::OverlayList list = q.dropdown_overlay_list(theme_popup, theme_count);
		assert(list.viewport.x == theme_popup.x);
		assert(list.viewport.y == theme_popup.y + pad);
		assert(list.viewport.width == theme_popup.width);
		assert(list.viewport.height == (float)theme_visible * row_h);
		assert(list.row_height == row_h && list.count == theme_count);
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

fn void test_settings_dropdown_fractional_wheel_accumulates()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	@pool()
	{
		Panel p;
		p.init(tmem);
		defer p.destroy();
		Rect popup      = { .x = 100.0f, .y = 80.0f, .width = (float)ui::px(280), .height = 300.0f };
		int count       = 12;
		float row_h     = (float)ui::px(DROPDOWN_ROW_HEIGHT);
		RLVector2 point = { 200.0f, 84.0f + row_h * 0.5f };
		p.dropdown_selected = 0;
		p.dropdown_scroll = 0;
		p.dropdown_wheel_accum = 0.0f;
		ui::interaction_reset();
		ui::interaction_begin_frame(ui::interaction_input(point, 0.0));
		assert(!p.dropdown_wheel(popup, count, point, -0.3f));
		assert(!p.dropdown_wheel(popup, count, point, -0.3f));
		assert(!p.dropdown_wheel(popup, count, point, -0.3f));
		assert(p.dropdown_scroll == 0 && p.dropdown_selected == 0);
		assert(p.dropdown_wheel(popup, count, point, -0.3f));
		assert(p.dropdown_scroll == 3 && p.dropdown_selected == 3);
		p.close_dropdown();
		assert(p.dropdown_wheel_accum == 0.0f);

		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		Panel q;
		q.init(tmem);
		defer q.destroy();
		q.dropdown_wheel_accum = 0.5f;
		q.show_page(settings::SettingPage.APPEARANCE);
		q.open_theme_dropdown(&cfg);
		assert(q.dropdown_open && q.dropdown_wheel_accum == 0.0f);
		q.close();
	};
}
fn void test_settings_filter_and_key_chip_hit_rects_follow_tokens()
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
		p.show();
		p.set_page(settings::SettingPage.KEYS);
		float filter_size = ui::type_body();
		ui::interaction_reset();
		ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 0.0));
		for (int i = 0; i < (int)KEY_FILTER_LABELS.len; i++)
		{
			Rect r         = p.filter_rect(i);
			float expected = ui::measure_text(ui::font(), KEY_FILTER_LABELS[i], filter_size) + (float)ui::px(20);
			assert(r.height == (float)ui::px(KEY_FILTER_HEIGHT));
			assert(r.width == expected);
			RLVector2 point = { r.x + 2.0f, r.y + r.height * 0.5f };
			assert(p.filter_at(point) == i);
		}
		int command_row = -1;
		for (int i = 0; i < (int)p.rows.len(); i++)
		{
			if (p.rows[i].kind == RowKind.COMMAND)
			{
				command_row = i;
				break;
			}
		}
		assert(command_row >= 0);
		Rect card        = p.key_rect(command_row);
		Rect chip        = p.key_chip_rect(command_row, null);
		float chip_size  = ui::type_small();
		String chord     = p.key_chip_text(p.rows[command_row].command, null);
		float expected_w = ui::measure_text(ui::font(), chord, chip_size) + (float)ui::px(16);
		if (expected_w < (float)ui::px(54)) expected_w = (float)ui::px(54);
		float max_w = card.width - (float)ui::px(20);
		if (expected_w > max_w) expected_w = max_w;
		assert(card.height == (float)ui::px(CARD_HEIGHT));
		assert(chip.x == card.x + (float)ui::px(10));
		assert(chip.y == card.y + (float)ui::px(44));
		assert(chip.width == expected_w);
		assert(chip.height == (float)ui::px(KEY_CHIP_HEIGHT));
		p.close();
	};
}