module yun::settings_panel @test;

import raylib6::rl;
import std::io::path;
import std::math::geometry;
import yun::config;
import yun::keymap;
import yun::settings;
import yun::test_support;
import yun::ui;

macro bool pointer_consumed_in_layer(layer, order)
{
	ui::interaction_push_layer(ui::interaction_widget_id((uint)layer, 99000), order);
	bool result = ui::interaction_pointer_consumed();
	ui::interaction_pop_layer();
	return result;
}

macro ui::InteractionInput panel_press_at(x, y, now)
{
	ui::InteractionInput input = ui::interaction_input({ x, y }, now);
	input.set_button(rl::RLMouseButton.LEFT, true, true, false);
	return input;
}

fn void test_settings_panel_click_through_and_parked_pointer()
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
		p.show_page(settings::SettingPage.GENERAL);
		Rect outer = p.outer_rect();
		Rect panel = p.panel_rect();
		assert(outer.width > 0.0f && outer.height > 0.0f);
		assert(panel.width > 0.0f && panel.height > 0.0f);

		RLVector2 footer            = { panel.x + 8.0f, panel.y + panel.height - 8.0f };
		ui::InteractionInput inside = panel_press_at(footer[0], footer[1], 0.0);
		ui::interaction_begin_frame(inside);
		p.update(&km, &cfg, true, "", null);
		assert(p.open);
		assert(ui::interaction_pointer_consumed());
		assert(pointer_consumed_in_layer(ui::InteractionLayer.PANEL, (int)ui::InteractionLayer.PANEL));
		assert(!pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 700),
			(int)ui::InteractionLayer.CANVAS
		);
		assert(ui::interaction_pointer_consumed());
		assert(!ui::interaction_pointer_in(outer));
		ui::interaction_pop_layer();

		RLVector2 outside = { outer.x - 12.0f, outer.y + outer.height * 0.5f };
		if (outside[0] < 0.0f) outside[0] = outer.x + outer.width + 12.0f;
		ui::InteractionInput outside_in = panel_press_at(outside[0], outside[1], 1.0);
		ui::interaction_begin_frame(outside_in);
		p.update(&km, &cfg, true, "", null);
		assert(!p.open);
		assert(ui::interaction_pointer_consumed());
		assert(pointer_consumed_in_layer(ui::InteractionLayer.PANEL, (int)ui::InteractionLayer.PANEL));
		assert(!pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(p.focus_capture == 0);

		p.show_page(settings::SettingPage.EDITOR);
		int selected                 = p.selected;
		settings::SettingPage page   = p.page;
		settings::SettingLayer scope = p.scope;
		ui::interaction_begin_frame_parked(2.0);
		p.update(&km, &cfg, true, "", null);
		assert(p.open);
		assert(p.selected == selected);
		assert(p.page == page);
		assert(p.scope == scope);
		assert(ui::interaction_hovered() == 0);
		assert(!ui::interaction_pointer_consumed());
	};
}

fn void test_settings_panel_scrolled_clip_and_row_hits()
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
		p.show_page(settings::SettingPage.APPEARANCE);
		int first  = -1;
		int target = -1;
		for (int i = 0; i < (int)p.rows.len(); i++)
		{
			if (p.rows[i].kind == RowKind.HEADER) continue;
			if (first < 0)
			{
				first = i;
			}
			else if (target < 0)
			{
				target = i;
				break;
			}
		}
		assert(first >= 0 && target >= 0);
		Rect bounds = { .x = 100.0f, .y = 80.0f, .width = 300.0f, .height = 220.0f };
		p.scroll_px = p.rows[target].grid_y - 40.0f;
		float screen_y  = bounds.y + p.rows[target].grid_y - p.scroll_px;
		float row_h     = row_view_height(p.rows[target].kind);
		RLVector2 point = { bounds.x + 40.0f, screen_y + row_h * 0.5f };
		assert(p.row_at_in_bounds(bounds, point) == target);
		ui::interaction_begin_frame(ui::interaction_input(point, 0.0));
		ui::interaction_push_clip({ .x = bounds.x, .y = bounds.y, .width = 12.0f, .height = bounds.height });
		assert(p.row_at_in_bounds(bounds, point) == -1);
		ui::interaction_pop_clip();
		assert(p.row_at_in_bounds(bounds, point) == target);
		assert(p.row_at_in_bounds(bounds, { bounds.x + 40.0f, bounds.y - 4.0f }) == -1);
		assert(p.row_at_in_bounds(bounds, { bounds.x + 40.0f, bounds.y + bounds.height + 4.0f }) == -1);
		assert(p.row_at_in_bounds(bounds, { bounds.x + bounds.width + 4.0f, point[1] }) == -1);

		p.scroll_px = 0.0f;
		p.clamp_scroll();
		Rect list = p.list_bounds();
		assert(list.height > 0.0f);
		Rect row_bounds            = p.row_hit_rect(target);
		Rect hit                   = row_bounds;
		RLVector2 click            = { hit.x + hit.width * 0.5f, hit.y + hit.height * 0.5f };
		ui::InteractionInput press = panel_press_at(click[0], click[1], 1.0);
		ui::interaction_begin_frame(press);
		p.selected = first;
		p.update(&km, &cfg, true, "", null);
		assert(p.selected == target);
		assert(ui::interaction_is_hovered(p.row_widget(target)));
		assert(ui::interaction_pointer_consumed());
		assert(!p.capturing);
		assert(row_bounds.width > 0.0f && row_bounds.height > 0.0f);

		ui::interaction_begin_frame_parked(2.0);
		p.update(&km, &cfg, true, "", null);
		assert(p.selected == target);
		assert(!ui::interaction_is_hovered(p.row_widget(target)));
	};
}

fn void test_settings_panel_hover_press_page_scope_filter()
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
		p.show_page(settings::SettingPage.APPEARANCE);
		Rect editor_page = p.page_rect((int)settings::SettingPage.EDITOR);
		RLVector2 page_point = {
			editor_page.x + editor_page.width * 0.5f,
			editor_page.y + editor_page.height * 0.5f,
		};
		ui::interaction_begin_frame(ui::interaction_input(page_point, 0.0));
		p.update(&km, &cfg, true, "", null);
		assert(p.page == settings::SettingPage.APPEARANCE);
		assert(ui::interaction_is_hovered(p.page_widget((int)settings::SettingPage.EDITOR)));
		assert(!ui::interaction_pointer_consumed());

		ui::InteractionInput page_press = panel_press_at(page_point[0], page_point[1], 1.0);
		ui::interaction_begin_frame(page_press);
		p.update(&km, &cfg, true, "", null);
		assert(p.page == settings::SettingPage.EDITOR);
		assert(p.consumed);
		assert(ui::interaction_pointer_consumed());
		assert(pointer_consumed_in_layer(ui::InteractionLayer.PANEL, (int)ui::InteractionLayer.PANEL));

		Rect project_scope = p.scope_rect(true);
		RLVector2 project_point = {
			project_scope.x + project_scope.width * 0.5f,
			project_scope.y + project_scope.height * 0.5f,
		};
		ui::InteractionInput project_press = panel_press_at(project_point[0], project_point[1], 2.0);
		ui::interaction_begin_frame(project_press);
		p.update(&km, &cfg, true, "", null);
		assert(p.scope == settings::SettingLayer.PROJECT);
		assert(ui::interaction_pointer_consumed());

		Rect global_scope = p.scope_rect(false);
		RLVector2 global_point = {
			global_scope.x + global_scope.width * 0.5f,
			global_scope.y + global_scope.height * 0.5f,
		};
		ui::InteractionInput global_press = panel_press_at(global_point[0], global_point[1], 3.0);
		ui::interaction_begin_frame(global_press);
		p.update(&km, &cfg, true, "", null);
		assert(p.scope == settings::SettingLayer.GLOBAL);
		assert(ui::interaction_pointer_consumed());

		p.set_page(settings::SettingPage.KEYS);
		Rect conflicts = p.filter_rect((int)KeyFilter.CONFLICTS);
		RLVector2 filter_point = {
			conflicts.x + conflicts.width * 0.5f,
			conflicts.y + conflicts.height * 0.5f,
		};
		ui::interaction_begin_frame(ui::interaction_input(filter_point, 4.0));
		p.update(&km, &cfg, true, "", null);
		assert(ui::interaction_is_hovered(p.filter_widget((int)KeyFilter.CONFLICTS)));
		ui::InteractionInput filter_press = panel_press_at(filter_point[0], filter_point[1], 5.0);
		ui::interaction_begin_frame(filter_press);
		p.update(&km, &cfg, true, "", null);
		assert(p.key_filter == KeyFilter.CONFLICTS);
		assert(p.consumed);
		assert(ui::interaction_pointer_consumed());
	};
}

fn void test_settings_panel_dropdown_layer_outside_click_and_focus()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	test_support::reset_theme();
	defer test_support::reset_theme();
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

		ui::WidgetId prior = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 77);
		ui::interaction_focus_set(prior);
		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show_page(settings::SettingPage.APPEARANCE);
		assert(p.focus_capture != 0);
		assert(ui::interaction_focused() == 0);
		p.close();
		assert(p.focus_capture == 0);
		assert(ui::interaction_focused() == prior);

		p.show_page(settings::SettingPage.APPEARANCE);
		ui::WidgetId panel_focus = p.page_widget((int)settings::SettingPage.APPEARANCE);
		ui::interaction_focus_set(panel_focus);
		ui::WidgetId canvas_widget   = ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 501);
		ui::InteractionInput drag_in = panel_press_at(0.0f, 0.0f, 1.0);
		ui::interaction_begin_frame(drag_in);
		ui::interaction_capture_pointer(canvas_widget);
		assert(ui::interaction_pointer_captured_by(canvas_widget));
		p.open_theme_dropdown(&cfg);
		assert(p.dropdown_open);
		assert(p.dropdown_focus_capture != 0);
		assert(ui::interaction_focused() == 0);
		assert(ui::interaction_pointer_capture() == 0);
		assert(ui::interaction_press_origin() == 0);

		String[] options = settings::setting_options(settings::SettingId.APP_THEME);
		int count        = (int)options.len;
		Rect popup       = p.dropdown_popup_rect(count);
		Rect list        = p.dropdown_list_bounds(popup, count);
		assert(list.width > 0.0f && list.height > 0.0f);
		Rect row0 = p.dropdown_row_rect(popup, 0);
		RLVector2 row_point = {
			row0.x + row0.width * 0.5f,
			row0.y + row0.height * 0.5f,
		};
		ui::interaction_begin_frame(ui::interaction_input(row_point, 2.0));
		assert(p.dropdown_row_at(row_point, popup, count) == p.dropdown_scroll);
		ui::interaction_push_clip({ .x = list.x, .y = list.y, .width = 4.0f, .height = list.height });
		assert(p.dropdown_row_at(row_point, popup, count) == -1);
		ui::interaction_pop_clip();
		assert(p.dropdown_row_at(row_point, popup, count) == p.dropdown_scroll);

		RLVector2 outside               = { popup.x - 12.0f, popup.y + 12.0f };
		ui::InteractionInput outside_in = panel_press_at(outside[0], outside[1], 3.0);
		ui::interaction_begin_frame(outside_in);
		p.update(&km, &cfg, true, "", null);
		assert(!p.dropdown_open);
		assert(p.open);
		assert(p.dropdown_focus_capture == 0);
		assert(ui::interaction_focused() == panel_focus);
		assert(ui::interaction_pointer_consumed());
		assert(pointer_consumed_in_layer(ui::InteractionLayer.PANEL, (int)ui::InteractionLayer.PANEL));
		assert(pointer_consumed_in_layer(ui::InteractionLayer.POPUP, (int)ui::InteractionLayer.POPUP));
		assert(!pointer_consumed_in_layer(ui::InteractionLayer.TOOLTIP, (int)ui::InteractionLayer.TOOLTIP));

		p.close();
		assert(ui::interaction_focused() == prior);
		assert(p.focus_capture == 0);
	};
}

fn void test_settings_panel_picker_layer_outside_click_and_focus()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "settings-picker-interaction");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root = tmp.path;
		(void)tmp.make_dir(tmem, "sub");
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);

		ui::WidgetId prior = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 88);
		ui::interaction_focus_set(prior);
		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show_page(settings::SettingPage.SKIN);
		ui::WidgetId panel_focus = p.page_widget((int)settings::SettingPage.SKIN);
		ui::interaction_focus_set(panel_focus);
		assert(p.image_picker.open_at((String)root));
		assert(p.image_picker.open);
		assert(p.image_picker.focus_capture != 0);
		assert(ui::interaction_focused() == 0);

		Rect picker_panel = p.image_picker.panel_rect();
		assert(picker_panel.width > 0.0f && picker_panel.height > 0.0f);
		Rect list = p.image_picker.list_bounds(picker_panel);
		assert(list.width > 0.0f && list.height > 0.0f);
		int row = p.image_picker.row_at(
			picker_panel,
			{
				list.x + 10.0f,
				list.y + 4.0f,
			}
		);
		assert(row >= 0);
		ui::interaction_begin_frame(ui::interaction_input({ list.x + 10.0f, list.y + 4.0f }, 0.0));
		assert(p.image_picker.row_at(picker_panel, { list.x + 10.0f, list.y + 4.0f }) == row);
		ui::interaction_push_clip(
			{ .x = list.x + list.width - 4.0f, .y = list.y, .width = 4.0f, .height = list.height }
		);
		assert(p.image_picker.row_at(picker_panel, { list.x + 10.0f, list.y + 4.0f }) == -1);
		ui::interaction_pop_clip();

		RLVector2 outside = {
			picker_panel.x - 16.0f,
			picker_panel.y + picker_panel.height * 0.5f,
		};
		if (outside[0] < 0.0f) outside[0] = picker_panel.x + picker_panel.width + 16.0f;
		ui::InteractionInput outside_in = panel_press_at(outside[0], outside[1], 1.0);
		ui::interaction_begin_frame(outside_in);
		p.update(&km, &cfg, true, "", null);
		assert(!p.image_picker.open);
		assert(p.image_picker.focus_capture == 0);
		assert(p.open);
		assert(ui::interaction_focused() == panel_focus);
		assert(p.consumed);
		assert(ui::interaction_pointer_consumed());
		assert(pointer_consumed_in_layer(ui::InteractionLayer.PANEL, (int)ui::InteractionLayer.PANEL));
		assert(pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(!pointer_consumed_in_layer(ui::InteractionLayer.POPUP, (int)ui::InteractionLayer.POPUP));

		assert(p.image_picker.open_at((String)root));
		RLVector2 header_point = {
			picker_panel.x + picker_panel.width * 0.5f,
			picker_panel.y + 12.0f,
		};
		ui::InteractionInput inside_in = panel_press_at(header_point[0], header_point[1], 2.0);
		ui::interaction_begin_frame(inside_in);
		p.update(&km, &cfg, true, "", null);
		assert(p.image_picker.open);
		assert(p.open);
		assert(ui::interaction_focused() == 0);
		assert(ui::interaction_pointer_consumed());
		assert(!pointer_consumed_in_layer(ui::InteractionLayer.POPUP, (int)ui::InteractionLayer.POPUP));
		p.image_picker.cancel();
		assert(ui::interaction_focused() == panel_focus);
		p.close();
		assert(ui::interaction_focused() == prior);
		assert(p.focus_capture == 0);
	};
}

fn void test_settings_panel_focus_capture_clears_drag_and_destroy_restores()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	@pool()
	{
		ui::WidgetId prior         = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 99);
		ui::WidgetId canvas_widget = ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 902);
		ui::interaction_focus_set(prior);
		ui::InteractionInput drag_in = panel_press_at(0.0f, 0.0f, 1.0);
		ui::interaction_begin_frame(drag_in);
		ui::interaction_capture_pointer(canvas_widget);
		assert(ui::interaction_pointer_captured_by(canvas_widget));

		Panel p;
		p.init(tmem);
		p.show();
		assert(p.open && p.focus_capture != 0);
		assert(ui::interaction_focused() == 0);
		assert(ui::interaction_pointer_capture() == 0);
		p.destroy();
		assert(ui::interaction_focused() == prior);
		ui::interaction_focus_set(prior);
		Panel q;
		q.init(tmem);
		q.show_page(settings::SettingPage.APPEARANCE);
		assert(q.focus_capture != 0);
		q.destroy();
		assert(ui::interaction_focused() == prior);
	};
}