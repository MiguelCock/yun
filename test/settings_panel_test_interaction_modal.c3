module yun::settings_panel @test;

import raylib6::rl;
import std::io::path;
import std::math::geometry;
import yun::config;
import yun::keymap;
import yun::settings;
import yun::test_support;
import yun::ui;

macro bool modal_pointer_consumed_in_layer(layer, order)
{
	ui::interaction_push_layer(ui::interaction_widget_id((uint)layer, 98000), order);
	bool result = ui::interaction_pointer_consumed();
	ui::interaction_pop_layer();
	return result;
}

macro ui::InteractionInput modal_press_at(x, y, now)
{
	ui::InteractionInput input = ui::interaction_input({ x, y }, now);
	input.set_button(rl::RLMouseButton.LEFT, true, true, false);
	return input;
}

fn void test_settings_modal_preconsumed_pointer_respects_higher_layer()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	test_support::reset_theme();
	defer test_support::reset_theme();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "settings-preconsumed-modal");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root = tmp.make_dir(tmem, "pics");
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show_page(settings::SettingPage.GENERAL);
		Rect outer        = p.outer_rect();
		RLVector2 outside = { outer.x - 12.0f, outer.y + outer.height * 0.5f };
		if (outside[0] < 0.0f) outside[0] = outer.x + outer.width + 12.0f;

		ui::InteractionInput outside_press = modal_press_at(outside[0], outside[1], 0.0);
		ui::interaction_begin_frame(outside_press);
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 501),
			(int)ui::InteractionLayer.POPUP
		);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		p.update(&km, &cfg, true, "", null);
		assert(p.open);
		assert(modal_pointer_consumed_in_layer(ui::InteractionLayer.PANEL, (int)ui::InteractionLayer.PANEL));
		assert(modal_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(!modal_pointer_consumed_in_layer(ui::InteractionLayer.TOOLTIP, (int)ui::InteractionLayer.TOOLTIP));

		ui::InteractionInput lower_press = modal_press_at(outside[0], outside[1], 1.0);
		ui::interaction_begin_frame(lower_press);
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 502),
			(int)ui::InteractionLayer.CANVAS
		);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		p.update(&km, &cfg, true, "", null);
		assert(!p.open);
		assert(modal_pointer_consumed_in_layer(ui::InteractionLayer.PANEL, (int)ui::InteractionLayer.PANEL));
		assert(!modal_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));

		p.show_page(settings::SettingPage.APPEARANCE);
		p.open_theme_dropdown(&cfg);
		assert(p.dropdown_open);
		Rect popup = p.dropdown_popup_rect((int)settings::setting_options(settings::SettingId.APP_THEME).len);
		RLVector2 dropdown_outside = { popup.x - 12.0f, popup.y + 12.0f };
		ui::InteractionInput dropdown_press = modal_press_at(dropdown_outside[0], dropdown_outside[1], 2.0);
		ui::interaction_begin_frame(dropdown_press);
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.TOOLTIP, 503),
			(int)ui::InteractionLayer.TOOLTIP
		);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		p.update(&km, &cfg, true, "", null);
		assert(p.dropdown_open);
		assert(modal_pointer_consumed_in_layer(ui::InteractionLayer.POPUP, (int)ui::InteractionLayer.POPUP));
		assert(modal_pointer_consumed_in_layer(ui::InteractionLayer.TOOLTIP, (int)ui::InteractionLayer.TOOLTIP));

		p.close_dropdown();
		assert(p.image_picker.open_at((String)root));
		Rect picker_panel = p.image_picker.panel_rect();
		RLVector2 picker_outside = {
			picker_panel.x - 16.0f,
			picker_panel.y + picker_panel.height * 0.5f,
		};
		if (picker_outside[0] < 0.0f)
		{
			picker_outside[0] = picker_panel.x + picker_panel.width + 16.0f;
		}
		ui::InteractionInput picker_press = modal_press_at(picker_outside[0], picker_outside[1], 3.0);
		ui::interaction_begin_frame(picker_press);
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 504),
			(int)ui::InteractionLayer.POPUP
		);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		p.update(&km, &cfg, true, "", null);
		assert(p.image_picker.open);
		assert(modal_pointer_consumed_in_layer(ui::InteractionLayer.PANEL, (int)ui::InteractionLayer.PANEL));
		assert(modal_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(!modal_pointer_consumed_in_layer(ui::InteractionLayer.TOOLTIP, (int)ui::InteractionLayer.TOOLTIP));
	};
}

fn void test_settings_wheel_scroll_and_scrolled_row_routing()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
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

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.set_sources(&km, &cfg);
		p.show_page(settings::SettingPage.KEYS);
		assert(p.content_height > p.view_height());
		Rect bounds = p.list_bounds();
		assert(bounds.height > 0.0f);
		float step     = (float)ui::px(ROW_HEIGHT * SCROLL_WHEEL_ROWS);
		float expected = scroll_list_by(0.0f, -1.0f, step, p.content_height, p.view_height());
		assert(expected > 0.0f);

		p.scroll_px = expected;
		int target    = -1;
		Rect chip     =  { };
		Rect row_rect =  { };
		for (int i = 0; i < (int)p.rows.len(); i++)
		{
			if (p.rows[i].kind != RowKind.COMMAND) continue;
			Rect r = p.key_rect(i);
			if (r.y < bounds.y + 2.0f || r.y + r.height > bounds.y + bounds.height - 2.0f) continue;
			Rect c = p.key_chip_rect(i, &km);
			if (c.y < bounds.y + 2.0f || c.y + c.height > bounds.y + bounds.height - 2.0f) continue;
			target = i;
			chip = c;
			row_rect = r;
			break;
		}
		assert(target >= 0);
		RLVector2 chip_point = { chip.x + chip.width * 0.5f, chip.y + chip.height * 0.5f };
		RLVector2 row_point = {
			row_rect.x + row_rect.width * 0.75f,
			row_rect.y + row_rect.height * 0.5f,
		};

		p.scroll_px = 0.0f;
		p.selected = 0;
		ui::reset_cursor();
		ui::InteractionInput wheel_in = ui::interaction_input(row_point, 1.0);
		wheel_in.wheel_y = -1.0f;
		ui::interaction_begin_frame(wheel_in);
		p.update(&km, &cfg, true, "", null);
		assert(p.scroll_px == expected);
		assert(p.selected == target);
		assert(ui::interaction_is_hovered(p.row_widget(target)));
		assert(ui::cursor_requested() == rl::RLMouseCursor.POINTING_HAND);
		assert(p.consumed);
		assert(ui::interaction_pointer_consumed());
		assert(modal_pointer_consumed_in_layer(ui::InteractionLayer.PANEL, (int)ui::InteractionLayer.PANEL));
		assert(!modal_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));

		p.scroll_px = 0.0f;
		p.selected = 0;
		p.capturing = false;
		ui::reset_cursor();
		ui::InteractionInput both_in = modal_press_at(chip_point[0], chip_point[1], 2.0);
		both_in.wheel_y = -1.0f;
		ui::interaction_begin_frame(both_in);
		p.update(&km, &cfg, true, "", null);
		assert(p.scroll_px == expected);
		assert(p.selected == target);
		assert(p.capturing);
		assert(p.capture_id == p.rows[target].command);
		assert(ui::interaction_is_hovered(p.row_widget(target)));
		assert(ui::cursor_requested() == rl::RLMouseCursor.POINTING_HAND);
		assert(ui::interaction_pointer_consumed());

		p.scroll_px = expected;
		p.selected = 0;
		p.capturing = false;
		ui::reset_cursor();
		ui::InteractionInput click_in = modal_press_at(row_point[0], row_point[1], 3.0);
		ui::interaction_begin_frame(click_in);
		p.update(&km, &cfg, true, "", null);
		assert(p.scroll_px == expected);
		assert(p.selected == target);
		assert(!p.capturing);
		assert(ui::interaction_is_hovered(p.row_widget(target)));
		assert(ui::cursor_requested() == rl::RLMouseCursor.POINTING_HAND);
		assert(ui::interaction_pointer_consumed());
		assert(modal_pointer_consumed_in_layer(ui::InteractionLayer.PANEL, (int)ui::InteractionLayer.PANEL));
	};
}

fn void test_settings_focus_scopes_release_reverse_order()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	test_support::reset_theme();
	defer test_support::reset_theme();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "settings-reverse-focus");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root = tmp.path;
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);

		ui::WidgetId prior       = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 77);
		ui::WidgetId panel_focus = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 78);
		ui::interaction_focus_set(prior);
		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show_page(settings::SettingPage.APPEARANCE);
		ui::interaction_focus_set(panel_focus);
		assert(p.image_picker.open_at((String)root));
		p.open_theme_dropdown(&cfg);
		assert(p.focus_capture != 0);
		assert(p.image_picker.focus_capture != 0);
		assert(p.dropdown_focus_capture != 0);

		p.image_picker.cancel();
		assert(!p.image_picker.open);
		assert(p.image_picker.focus_capture != 0);
		p.close();
		assert(!p.open);
		assert(!p.dropdown_open);
		assert(!p.image_picker.open);
		assert(p.focus_capture == 0);
		assert(p.dropdown_focus_capture == 0);
		assert(p.image_picker.focus_capture == 0);
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);

		ui::interaction_focus_set(prior);
		Panel q;
		q.init(tmem);
		q.show_page(settings::SettingPage.APPEARANCE);
		ui::interaction_focus_set(panel_focus);
		assert(q.image_picker.open_at((String)root));
		q.open_theme_dropdown(&cfg);
		q.show_page(settings::SettingPage.APPEARANCE);
		assert(q.dropdown_focus_capture == 0);
		assert(q.image_picker.focus_capture == 0);
		assert(q.focus_capture != 0);
		assert(!q.dropdown_open);
		assert(!q.image_picker.open);
		assert(ui::interaction_focus_scope() == q.focus_capture);
		assert(ui::interaction_focused() == 0);
		q.close();
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);

		ui::interaction_focus_set(prior);
		Panel r;
		r.init(tmem);
		r.show_page(settings::SettingPage.APPEARANCE);
		ui::interaction_focus_set(panel_focus);
		assert(r.image_picker.open_at((String)root));
		r.open_theme_dropdown(&cfg);
		r.destroy();
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);
	};
}