module yun::search @test;

import raylib6::rl;
import std::math::geometry;
import std::math::vector;
import yun::config;
import yun::input;
import yun::keymap;
import yun::test_support;
import yun::ui;

macro bool search_consumed_in_layer(layer, order)
{
	ui::interaction_push_layer(ui::interaction_widget_id((uint)layer, 99000), order);
	bool result = ui::interaction_pointer_consumed();
	ui::interaction_pop_layer();
	return result;
}

macro ui::InteractionInput search_press_at(x, y, now)
{
	ui::InteractionInput input = ui::interaction_input({ x, y }, now);
	input.set_button(rl::RLMouseButton.LEFT, true, true, false);
	return input;
}

macro void search_add_group(s, path, first_line, count)
{
	SearchGroup group;
	group.path = path.copy((*s).allocator);
	group.matches.init((*s).allocator);
	for (int i = 0; i < count; i++)
	{
		group.matches.push({ .line = (usz)(first_line + i), .column = 0, .preview = "" });
	}
	(*s).groups.push(group);
	(*s).total_matches += (usz)count;
}

fn void test_search_layers_focus_outside_click_and_parked_pointer()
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

		ui::WidgetId prior = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 77);
		ui::interaction_focus_set(prior);
		Search s;
		s.init(mem);
		defer s.destroy();
		s.show();
		assert(s.open);
		assert(s.focus_capture != 0);
		assert(ui::interaction_focused() == 0);
		Rect panel = s.panel_rect();
		assert(panel.width > 0.0f && panel.height > 0.0f);

		ui::interaction_begin_frame_parked(1.0);
		s.update(&km, null, 1.0);
		assert(s.open);
		assert(!s.consumed);
		assert(ui::interaction_hovered() == 0);
		assert(!ui::interaction_pointer_consumed());
		Rect target;
		assert(ui::interaction_target_rect("search", &target));
		assert(ui::interaction_target_rect("search.query", &target));
		assert(ui::interaction_target_rect("search.case", &target));
		assert(ui::interaction_target_rect("search.word", &target));
		assert(!ui::interaction_target_rect("search.replace", &target));
		assert(!ui::interaction_target_rect("search.row.0", &target));

		RLVector2 outside = { panel.x + panel.width + 12.0f, panel.y + panel.height * 0.5f };
		ui::interaction_begin_frame(search_press_at(outside[0], outside[1], 2.0));
		s.update(&km, null, 2.0);
		assert(s.open);
		assert(s.consumed);
		assert(ui::interaction_pointer_consumed());
		assert(search_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(!search_consumed_in_layer(ui::InteractionLayer.POPUP, (int)ui::InteractionLayer.POPUP));

		ui::interaction_begin_frame(search_press_at(outside[0], outside[1], 3.0));
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 501),
			(int)ui::InteractionLayer.POPUP
		);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		s.update(&km, null, 3.0);
		assert(s.open);
		assert(!s.consumed);
		assert(search_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(!search_consumed_in_layer(ui::InteractionLayer.TOOLTIP, (int)ui::InteractionLayer.TOOLTIP));

		ui::interaction_focus_set(ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, 77));
		ui::WidgetId extra = ui::interaction_focus_capture_overlay();
		assert(extra != 0);
		s.close();
		assert(!s.open);
		assert(s.focus_capture == 0);
		assert(ui::interaction_focus_scope() == extra);
		assert(ui::interaction_focused() == 0);
		ui::interaction_focus_release(extra);
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);
		assert(!ui::interaction_target_rect("search", &target));
		assert(!ui::interaction_target_rect("search.query", &target));

		ui::interaction_focus_set(prior);
		Search q;
		q.init(mem);
		q.show();
		assert(q.focus_capture != 0);
		assert(ui::interaction_focused() == 0);
		q.destroy();
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);

		ui::interaction_focus_set(prior);
		Search r;
		r.init(mem);
		r.show();
		ui::WidgetId buried = ui::interaction_focus_capture_overlay();
		assert(buried != 0);
		r.destroy();
		assert(ui::interaction_focus_scope() == buried);
		assert(ui::interaction_focused() == 0);
		ui::interaction_focus_release(buried);
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);
	};
}

fn void test_search_scrolled_clipped_rows_hover_wheel_and_fields()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	@pool()
	{
		defer input::virtual_activate(false);
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);

		Search s;
		s.init(mem);
		defer s.destroy();
		s.show_replace();
		search_add_group(&s, "a.c3", 1, 2);
		search_add_group(&s, "b.c3", 20, 20);
		Rect list = s.list_bounds();
		assert(list.width > 0.0f && list.height > 100.0f);
		float row_h    = 20.0f * ui::scale();
		float header_h = 22.0f * ui::scale();
		RLVector2 row0 = { list.x + 12.0f, list.y + header_h + row_h * 0.5f };
		assert(s.row_at_mouse(row0) == 0);
		Rect hit_rect;
		assert(s.row_at_point(row0, &hit_rect) == 0);
		assert(hit_rect.width > 0.0f && hit_rect.height > 0.0f);

		ui::reset_cursor();
		ui::interaction_begin_frame(ui::interaction_input(row0, 1.0));
		s.update(&km, null, 1.0);
		assert(ui::interaction_is_hovered(s.row_widget(0)));
		assert(!s.consumed);
		assert(!ui::interaction_pointer_consumed());
		assert(ui::cursor_requested() == rl::RLMouseCursor.POINTING_HAND);
		Rect target_bounds;
		Rect row_target;
		assert(ui::interaction_target_rect("search", &target_bounds));
		assert(ui::interaction_target_rect("search.list", &target_bounds));
		assert(ui::interaction_target_rect("search.replace", &target_bounds));
		assert(ui::interaction_target_rect("search.row.0", &row_target));
		assert(row_target.y == list.y + header_h);
		assert(row_target.height == row_h);
		assert(ui::interaction_widget_name(s.row_widget(0)).compare_to("search.row.0") == 0);
		assert(ui::interaction_widget_name(s.query_widget()).compare_to("search.query") == 0);
		Vec2 row_center;
		assert(ui::interaction_target_center("search.row.0", &row_center));

		ui::interaction_begin_frame(search_press_at(row_center[0], row_center[1], 2.0));
		SearchTarget target = s.update(&km, null, 2.0);
		assert(target.valid && target.line == 1);
		assert(s.selected == 0);
		assert(s.consumed);
		assert(ui::interaction_is_hovered(s.row_widget(0)));
		assert(ui::interaction_is_pressed(s.row_widget(0)));
		assert(ui::interaction_pointer_consumed());
		assert(search_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));

		RLVector2 header_point = { list.x + 12.0f, list.y + header_h * 0.5f };
		ui::interaction_begin_frame(search_press_at(header_point[0], header_point[1], 3.0));
		target = s.update(&km, null, 3.0);
		assert(!target.valid);
		assert(s.selected == 0);
		assert(s.open);
		assert(s.consumed);

		s.scroll = 3;
		RLVector2 scrolled_row = { list.x + 12.0f, list.y + header_h + row_h * 0.5f };
		ui::interaction_begin_frame(search_press_at(scrolled_row[0], scrolled_row[1], 4.0));
		target = s.update(&km, null, 4.0);
		assert(target.valid && target.line == 20);
		assert(s.selected == 2);
		assert(ui::interaction_target_rect("search.row.2", &row_target));
		assert(!ui::interaction_target_rect("search.row.0", &row_target));

		s.scroll = 0;
		s.selected = 0;
		ui::interaction_begin_frame(ui::interaction_input(row0, 5.0));
		ui::interaction_push_clip({ .x = list.x, .y = list.y, .width = 4.0f, .height = list.height });
		assert(s.row_at_mouse(row0) == -1);
		ui::interaction_pop_clip();
		assert(s.row_at_mouse(row0) == 0);

		ui::interaction_begin_frame(search_press_at(row0[0], row0[1], 6.0));
		ui::interaction_push_clip({ .x = list.x, .y = list.y, .width = 4.0f, .height = list.height });
		target = s.update(&km, null, 6.0);
		assert(!target.valid);
		assert(s.selected == 0);
		assert(s.consumed);
		ui::interaction_pop_clip();

		s.scroll = 0;
		s.selected = 0;
		ui::InteractionInput clipped_wheel = ui::interaction_input(row0, 6.5);
		clipped_wheel.wheel_y = -1.0f;
		ui::interaction_begin_frame(clipped_wheel);
		ui::interaction_push_clip({ .x = list.x, .y = list.y, .width = 4.0f, .height = list.height });
		s.update(&km, null, 6.5);
		assert(s.scroll == 0);
		assert(!s.consumed);
		ui::interaction_pop_clip();

		s.scroll = 0;
		s.selected = 0;
		ui::InteractionInput wheel_click = search_press_at(row0[0], row0[1], 7.0);
		wheel_click.wheel_y = -1.0f;
		ui::interaction_begin_frame(wheel_click);
		ui::reset_cursor();
		target = s.update(&km, null, 7.0);
		assert(s.scroll == 3);
		assert(s.selected == 2);
		assert(target.valid && target.line == 20);
		assert(ui::interaction_is_hovered(s.row_widget(2)));
		assert(ui::cursor_requested() == rl::RLMouseCursor.POINTING_HAND);
		assert(s.consumed);
		assert(ui::interaction_pointer_consumed());

		s.scroll = 0;
		s.selected = 0;
		ui::InteractionInput end_wheel = ui::interaction_input(row0, 7.5);
		end_wheel.wheel_y = -10.0f;
		ui::interaction_begin_frame(end_wheel);
		s.update(&km, null, 7.5);
		int max_scroll = s.max_scroll();
		assert(max_scroll > 0);
		assert(s.scroll == max_scroll);
		Rect last_target;
		assert(ui::interaction_target_rect("search.row.21", &last_target));
		assert(last_target.y >= list.y && last_target.y + last_target.height <= list.y + list.height + 0.001f);
		RLVector2 last_point = { list.x + 12.0f, last_target.y + row_h * 0.5f };
		assert(s.row_at_mouse(last_point) == 21);
		assert(s.consumed);
		assert(ui::interaction_pointer_consumed());
		s.scroll = 0;

		s.clear_results();
		s.query[0] = 'z';
		s.query[1] = 0;
		s.query_len = 1;
		s.scanning = false;
		ui::interaction_begin_frame(search_press_at(row0[0], row0[1], 8.0));
		target = s.update(&km, null, 8.0);
		assert(!target.valid);
		assert(s.open);
		assert(s.consumed);
		assert(!ui::interaction_target_rect("search.row.0", &row_target));
		s.query[0] = 0;
		s.query_len = 0;

		Rect query   = s.query_rect();
		Rect replace = s.replace_rect();
		Rect case_rect;
		Rect word_rect;
		s.chip_rects(&case_rect, &word_rect);
		assert(query.width > 0.0f && replace.width > 0.0f);
		RLVector2 replace_point = { replace.x + 8.0f, replace.y + replace.height * 0.5f };
		ui::interaction_begin_frame(search_press_at(replace_point[0], replace_point[1], 9.0));
		s.update(&km, null, 9.0);
		assert(s.field == 1);
		assert(s.consumed);
		RLVector2 case_point = { case_rect.x + case_rect.width * 0.5f, case_rect.y + case_rect.height * 0.5f };
		ui::interaction_begin_frame(search_press_at(case_point[0], case_point[1], 10.0));
		s.update(&km, null, 10.0);
		assert(s.case_sensitive);
		assert(s.restart_pending);
		assert(ui::interaction_is_pressed(s.case_widget()));
		RLVector2 word_point = { word_rect.x + word_rect.width * 0.5f, word_rect.y + word_rect.height * 0.5f };
		ui::interaction_begin_frame(search_press_at(word_point[0], word_point[1], 11.0));
		s.update(&km, null, 11.0);
		assert(s.whole_word);
		assert(s.consumed);

		Rect query2           = s.query_rect();
		RLVector2 query_point = { query2.x + 8.0f, query2.y + query2.height * 0.5f };
		ui::interaction_begin_frame(search_press_at(query_point[0], query_point[1], 12.0));
		s.update(&km, null, 12.0);
		assert(s.field == 0);
		test_support::input_type_text("abc");
		ui::interaction_begin_frame_parked(13.0);
		s.update(&km, null, 13.0);
		assert(s.query_view().compare_to("abc") == 0);
		assert(s.field == 0);
		input::clipboard_mock_set(true);
		input::clipboard_set("X");
		test_support::input_press_key(rl::RLKeyboardKey.V, true);
		ui::interaction_begin_frame_parked(14.0);
		s.update(&km, null, 14.0);
		assert(s.query_view().compare_to("abcX") == 0);
		assert(s.field == 0);
	};
}

fn void test_search_variable_height_end_scroll_and_full_targets()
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

		Search s;
		s.init(mem);
		defer s.destroy();
		s.show();
		for (int i = 0; i < 12; i++) search_add_group(&s, "a.c3", 1, 1);
		Rect list       = s.list_bounds();
		float row_h     = 20.0f * ui::scale();
		RLVector2 point = { list.x + 12.0f, list.y + row_h * 0.5f };
		int max_scroll  = s.max_scroll();
		assert(max_scroll > 0);

		ui::InteractionInput end_wheel = ui::interaction_input(point, 1.0);
		end_wheel.wheel_y = -100.0f;
		ui::interaction_begin_frame(end_wheel);
		s.update(&km, null, 1.0);
		assert(s.scroll == max_scroll);

		for (int sc = 0; sc <= max_scroll; sc++)
		{
			s.scroll = sc;
			s.register_targets();
			int visible_targets = 0;
			for (int flat = 0; flat < 12; flat++)
			{
				String name = ui::interaction_widget_name(s.row_widget(flat));
				if (name.len == 0) continue;
				visible_targets++;
				Rect target;
				assert(ui::interaction_target_rect(name, &target));
				assert(target.y >= list.y - 0.001f);
				assert(target.y + target.height <= list.y + list.height + 0.001f);
				assert(target.x >= list.x - 0.001f);
				assert(target.x + target.width <= list.x + list.width + 0.001f);
				Vec2 center;
				assert(ui::interaction_target_center(name, &center));
				assert(center[0] >= list.x && center[0] <= list.x + list.width);
				assert(center[1] >= list.y && center[1] <= list.y + list.height);
			}
			assert(visible_targets > 0);
		}
		s.scroll = max_scroll;
		s.register_targets();
		Rect last_target;
		assert(ui::interaction_target_rect("search.row.11", &last_target));
		assert(!ui::interaction_target_rect("search.row.3", &last_target));
		RLVector2 last_center;
		assert(ui::interaction_target_center("search.row.11", &last_center));
		assert(s.row_at_mouse(last_center) == 11);
	};
}

fn void test_search_tab_replace_targets_immediate()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	@pool()
	{
		defer input::virtual_activate(false);
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);

		Search s;
		s.init(mem);
		defer s.destroy();
		s.show();
		assert(!s.replace_open);
		test_support::input_press_key(rl::RLKeyboardKey.TAB);
		ui::interaction_begin_frame_parked(1.0);
		s.update(&km, null, 1.0);
		assert(s.replace_open && s.field == 1);
		Rect target;
		assert(ui::interaction_target_rect("search.replace", &target));
		Rect expected = s.replace_rect();
		assert(target.x == expected.x && target.y == expected.y);
		assert(target.width == expected.width && target.height == expected.height);
	};
}