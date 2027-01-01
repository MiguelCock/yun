module yun::symbols @test;

import raylib6::rl;
import std::collections::list;
import std::math::geometry;
import std::math::vector;
import yun::config;
import yun::input;
import yun::keymap;
import yun::project;
import yun::test_support;
import yun::ui;

macro bool symbols_consumed_in_layer(layer, order)
{
	ui::interaction_push_layer(ui::interaction_widget_id((uint)layer, 99000), order);
	bool result = ui::interaction_pointer_consumed();
	ui::interaction_pop_layer();
	return result;
}

macro ui::InteractionInput symbols_press_at(x, y, now)
{
	ui::InteractionInput input = ui::interaction_input({ x, y }, now);
	input.set_button(rl::RLMouseButton.LEFT, true, true, false);
	return input;
}

macro void symbols_add_symbols(s, path, count)
{
	List{Symbol} syms;
	syms.init((*s).allocator);
	for (int i = 0; i < count; i++)
	{
		syms.push(
			{
				.name = string::format((*s).allocator, "sym%d", (long)i),
				.kind = SymbolKind.FUNCTION,
				.line = (usz)(10 + i),
				.column = 0,
			}
		);
	}
	(*s).store(path, &syms);
	(*s).dirty = true;
	(*s).refilter();
}

fn void test_symbols_layers_focus_outside_click_and_parked_pointer()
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
		project::Project p;
		p.init(mem);
		defer p.destroy();

		ui::WidgetId prior = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 88);
		ui::interaction_focus_set(prior);
		Symbols s;
		s.init(mem);
		defer s.destroy();
		s.auto_scan = true;
		s.show(&p);
		assert(s.open);
		assert(s.focus_capture != 0);
		assert(ui::interaction_focused() == 0);
		Rect panel = s.panel_rect();
		assert(panel.width > 0.0f && panel.height > 0.0f);
		ui::interaction_begin_frame_parked(1.0);
		s.update(&km, &p, 1.0);
		assert(s.open);
		assert(!s.consumed);
		assert(ui::interaction_hovered() == 0);
		assert(!ui::interaction_pointer_consumed());
		Rect target_bounds;
		assert(ui::interaction_target_rect("symbols", &target_bounds));
		assert(ui::interaction_target_rect("symbols.field", &target_bounds));
		assert(ui::interaction_target_rect("symbols.list", &target_bounds));
		assert(!ui::interaction_target_rect("symbols.row.0", &target_bounds));

		symbols_add_symbols(&s, "a.c3", 3);
		ui::ScrollList list = s.list_scroll();
		Rect row0           = list.row_rect(0);
		RLVector2 point     = { row0.x + 12.0f, row0.y + row0.height * 0.5f };
		ui::reset_cursor();
		ui::interaction_begin_frame(ui::interaction_input(point, 2.0));
		s.update(&km, &p, 2.0);
		assert(ui::interaction_is_hovered(s.row_widget(0)));
		assert(ui::cursor_requested() == rl::RLMouseCursor.POINTING_HAND);
		assert(!s.consumed);
		Rect row_target;
		assert(ui::interaction_target_rect("symbols.row.0", &row_target));
		assert(row_target.x == row0.x && row_target.y == row0.y && row_target.height == row0.height);

		ui::interaction_begin_frame(symbols_press_at(point[0], point[1], 3.0));
		SymbolTarget target = s.update(&km, &p, 3.0);
		assert(target.valid && target.line == 10);
		assert(s.selected == 0);
		assert(s.consumed);
		assert(ui::interaction_pointer_consumed());
		assert(symbols_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(!symbols_consumed_in_layer(ui::InteractionLayer.POPUP, (int)ui::InteractionLayer.POPUP));

		RLVector2 outside = { panel.x + panel.width + 12.0f, panel.y + panel.height * 0.5f };
		ui::interaction_begin_frame(symbols_press_at(outside[0], outside[1], 4.0));
		target = s.update(&km, &p, 4.0);
		assert(!target.valid);
		assert(s.open);
		assert(s.consumed);
		ui::interaction_begin_frame(symbols_press_at(outside[0], outside[1], 5.0));
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 602),
			(int)ui::InteractionLayer.POPUP
		);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		s.update(&km, &p, 5.0);
		assert(s.open);
		assert(!s.consumed);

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
		assert(!ui::interaction_target_rect("symbols", &target_bounds));
		assert(!ui::interaction_target_rect("symbols.row.0", &target_bounds));

		ui::interaction_focus_set(prior);
		Symbols r;
		r.init(mem);
		r.auto_scan = true;
		r.show(&p);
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

fn void test_symbols_scrolled_clipped_rows_wheel_field_and_text()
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
		project::Project p;
		p.init(mem);
		defer p.destroy();

		Symbols s;
		s.init(mem);
		defer s.destroy();
		s.auto_scan = true;
		s.show(&p);
		symbols_add_symbols(&s, "a.c3", 20);
		assert(s.matches.len() == 20);
		Rect field = s.field_rect();
		assert(field.width > 0.0f && field.height > 0.0f);
		RLVector2 field_point = { field.x + field.width * 0.5f, field.y + field.height * 0.5f };
		ui::reset_cursor();
		ui::interaction_begin_frame(ui::interaction_input(field_point, 1.0));
		s.update(&km, &p, 1.0);
		assert(ui::interaction_is_hovered(s.field_widget()));
		assert(ui::cursor_requested() == rl::RLMouseCursor.IBEAM);

		s.scroll = 5;
		ui::ScrollList list = s.list_scroll();
		Rect row            = list.row_rect(5);
		RLVector2 point     = { row.x + 12.0f, row.y + row.height * 0.5f };
		ui::interaction_begin_frame(ui::interaction_input(point, 2.0));
		ui::interaction_push_clip(
			{ .x = list.bounds.x, .y = list.bounds.y, .width = 4.0f, .height = list.bounds.height }
		);
		assert(s.row_at_mouse(point) == -1);
		ui::interaction_pop_clip();
		assert(s.row_at_mouse(point) == 5);

		ui::interaction_begin_frame(symbols_press_at(point[0], point[1], 3.0));
		ui::interaction_push_clip(
			{ .x = list.bounds.x, .y = list.bounds.y, .width = 4.0f, .height = list.bounds.height }
		);
		SymbolTarget target = s.update(&km, &p, 3.0);
		assert(!target.valid);
		assert(s.consumed);
		ui::interaction_pop_clip();

		ui::interaction_begin_frame(symbols_press_at(point[0], point[1], 4.0));
		target = s.update(&km, &p, 4.0);
		assert(target.valid && target.line == 15);
		assert(s.selected == 5);
		assert(s.scroll == 5);
		assert(s.consumed);
		assert(ui::interaction_is_hovered(s.row_widget(5)));
		assert(ui::interaction_is_pressed(s.row_widget(5)));
		Rect row_target;
		assert(ui::interaction_target_rect("symbols.row.5", &row_target));
		assert(row_target.y == row.y);
		assert(ui::interaction_widget_name(s.row_widget(5)).compare_to("symbols.row.5") == 0);
		assert(ui::interaction_widget_name(s.field_widget()).compare_to("symbols.field") == 0);

		s.scroll = 0;
		s.selected = 0;
		Rect first                         = s.list_scroll().row_rect(0);
		RLVector2 slot0                    = { first.x + 12.0f, first.y + first.height * 0.5f };
		ui::InteractionInput clipped_wheel = ui::interaction_input(slot0, 4.5);
		clipped_wheel.wheel_y = -1.0f;
		ui::interaction_begin_frame(clipped_wheel);
		ui::interaction_push_clip(
			{ .x = list.bounds.x, .y = list.bounds.y, .width = 4.0f, .height = list.bounds.height }
		);
		s.update(&km, &p, 4.5);
		assert(s.scroll == 0);
		assert(!s.consumed);
		ui::interaction_pop_clip();
		ui::InteractionInput wheel_click = symbols_press_at(slot0[0], slot0[1], 5.0);
		wheel_click.wheel_y = -1.0f;
		ui::interaction_begin_frame(wheel_click);
		ui::reset_cursor();
		target = s.update(&km, &p, 5.0);
		assert(s.scroll == 3);
		assert(s.selected == 3);
		assert(target.valid && target.line == 13);
		assert(ui::interaction_is_hovered(s.row_widget(3)));
		assert(ui::cursor_requested() == rl::RLMouseCursor.POINTING_HAND);
		assert(s.consumed);
		assert(ui::interaction_pointer_consumed());
		Rect wheel_target;
		assert(ui::interaction_target_rect("symbols.row.3", &wheel_target));
		assert(wheel_target.y == first.y);
		Rect stale_target;
		assert(!ui::interaction_target_rect("symbols.row.19", &stale_target));

		s.matches.clear();
		s.query[0] = 'z';
		s.query[1] = 0;
		s.query_len = 1;
		s.dirty = true;
		s.selected = 0;
		int before = s.selected;
		ui::interaction_begin_frame(symbols_press_at(slot0[0], slot0[1], 6.0));
		target = s.update(&km, &p, 6.0);
		assert(!target.valid);
		assert(s.selected == before);
		assert(s.open);
		assert(s.consumed);
		assert(s.matches.len() == 0);
		assert(!ui::interaction_target_rect("symbols.row.0", &stale_target));

		s.query[0] = 0;
		s.query_len = 0;
		s.dirty = true;
		symbols_add_symbols(&s, "b.c3", 2);
		assert(s.matches.len() == 22);
		test_support::input_type_text("sym");
		ui::interaction_begin_frame_parked(7.0);
		s.update(&km, &p, 7.0);
		assert(s.query_view().compare_to("sym") == 0);
		assert(s.matches.len() == 22);
	};
}