module yun::problems @test;

import raylib6::rl;
import std::math::geometry;
import yun::config;
import yun::keymap;
import yun::lsp;
import yun::test_support;
import yun::ui;

macro bool problems_consumed_in_layer(layer, order)
{
	ui::interaction_push_layer(ui::interaction_widget_id((uint)layer, 99000), order);
	bool result = ui::interaction_pointer_consumed();
	ui::interaction_pop_layer();
	return result;
}

macro ui::InteractionInput problems_press_at(x, y, now)
{
	ui::InteractionInput input = ui::interaction_input({ x, y }, now);
	input.set_button(rl::RLMouseButton.LEFT, true, true, false);
	return input;
}

macro void problems_add_entries(p, count)
{
	for (int i = 0; i < count; i++)
	{
		ProblemEntry e;
		e.path = (i < 8 ? "a.c" : "b.c").copy((*p).allocator);
		e.line = (uint)i;
		e.character = (uint)(i + 1);
		e.severity = lsp::DIAGNOSTIC_ERROR;
		e.message = string::format((*p).allocator, "msg%d", (long)i);
		(*p).entries.push(e);
	}
	(*p).build_rows();
}

fn void test_problems_layers_focus_outside_click_and_rows()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	test_support::reset_lsp();
	defer test_support::reset_lsp();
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

		ui::WidgetId prior = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 99);
		ui::interaction_focus_set(prior);
		Problems p;
		p.init(mem);
		defer p.destroy();
		p.show();
		assert(p.open);
		assert(p.focus_capture != 0);
		assert(ui::interaction_focused() == 0);
		problems_add_entries(&p, 3);
		assert(p.rows.len() == 4);
		Rect panel = p.panel_rect();
		assert(panel.width > 0.0f && panel.height > 0.0f);

		ui::interaction_begin_frame_parked(1.0);
		p.update(&km, 1.0);
		assert(p.open);
		assert(!p.consumed);
		assert(ui::interaction_hovered() == 0);

		Rect row1            = p.row_hit_rect(1);
		RLVector2 row1_point = { row1.x + 12.0f, row1.y + row1.height * 0.5f };
		ui::reset_cursor();
		ui::interaction_begin_frame(ui::interaction_input(row1_point, 2.0));
		assert(p.update(&km, 2.0) == -1);
		assert(p.open);
		assert(p.selected == 1);
		assert(ui::interaction_is_hovered(p.row_widget(1)));
		assert(ui::cursor_requested() == rl::RLMouseCursor.POINTING_HAND);
		assert(!p.consumed);

		Rect header0           = p.row_hit_rect(0);
		RLVector2 header_point = { header0.x + 12.0f, header0.y + header0.height * 0.5f };
		ui::interaction_begin_frame(problems_press_at(header_point[0], header_point[1], 3.0));
		assert(p.update(&km, 3.0) == -1);
		assert(p.open);
		assert(p.selected == 1);
		assert(p.consumed);
		assert(ui::interaction_pointer_consumed());

		ui::interaction_begin_frame(problems_press_at(row1_point[0], row1_point[1], 4.0));
		int entry = p.update(&km, 4.0);
		assert(entry == 0);
		assert(!p.open);
		assert(p.focus_capture == 0);
		assert(ui::interaction_focused() == prior);
		assert(p.consumed);
		assert(ui::interaction_pointer_consumed());
		assert(problems_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(!problems_consumed_in_layer(ui::InteractionLayer.POPUP, (int)ui::InteractionLayer.POPUP));

		p.show();
		assert(p.open && p.focus_capture != 0);
		ui::interaction_focus_set(prior);
		Rect outside_panel = p.panel_rect();
		RLVector2 outside = {
			outside_panel.x + outside_panel.width + 12.0f,
			outside_panel.y + outside_panel.height * 0.5f,
		};
		ui::interaction_begin_frame(problems_press_at(outside[0], outside[1], 5.0));
		assert(p.update(&km, 5.0) == -1);
		assert(!p.open);
		assert(p.focus_capture == 0);
		assert(ui::interaction_focused() == prior);
		assert(p.consumed);
		assert(ui::interaction_pointer_consumed());
		assert(problems_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));

		p.show();
		ui::interaction_begin_frame(problems_press_at(outside[0], outside[1], 6.0));
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 701),
			(int)ui::InteractionLayer.POPUP
		);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		assert(p.update(&km, 6.0) == -1);
		assert(p.open);
		assert(!p.consumed);

		ui::WidgetId extra = ui::interaction_focus_capture_overlay();
		assert(extra != 0);
		p.close();
		assert(!p.open);
		assert(p.focus_capture != 0);
		ui::interaction_focus_release(extra);
		p.close();
		assert(p.focus_capture == 0);
		assert(ui::interaction_focused() == prior);

		ui::interaction_focus_set(prior);
		Problems q;
		q.init(mem);
		q.show();
		assert(q.focus_capture != 0);
		q.destroy();
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);
	};
}

fn void test_problems_scrolled_clipped_rows_wheel_and_empty_state()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	test_support::reset_lsp();
	defer test_support::reset_lsp();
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

		Problems p;
		p.init(mem);
		defer p.destroy();
		p.show();
		problems_add_entries(&p, 20);
		assert(p.rows.len() == 22);

		p.scroll = 5;
		Rect row        = p.row_hit_rect(7);
		RLVector2 point = { row.x + 12.0f, row.y + row.height * 0.5f };
		ui::interaction_begin_frame(ui::interaction_input(point, 1.0));
		ui::interaction_push_clip({ .x = row.x, .y = row.y, .width = 4.0f, .height = row.height });
		assert(p.row_at(point) == -1);
		ui::interaction_pop_clip();
		assert(p.row_at(point) == 7);

		p.selected = 1;
		ui::interaction_begin_frame(problems_press_at(point[0], point[1], 2.0));
		ui::interaction_push_clip({ .x = row.x, .y = row.y, .width = 4.0f, .height = row.height });
		assert(p.update(&km, 2.0) == -1);
		assert(p.selected == 1);
		assert(p.open);
		assert(p.consumed);
		ui::interaction_pop_clip();

		p.scroll = 0;
		p.selected = 0;
		Rect bounds                      = p.list_bounds();
		float row_h                      = (float)ROW_HEIGHT * ui::scale();
		RLVector2 slot0                  = { bounds.x + 12.0f, bounds.y + row_h * 0.5f };
		ui::InteractionInput wheel_click = problems_press_at(slot0[0], slot0[1], 3.0);
		wheel_click.wheel_y = -1.0f;
		ui::interaction_begin_frame(wheel_click);
		ui::reset_cursor();
		int entry = p.update(&km, 3.0);
		assert(p.scroll == 3);
		assert(entry == 2);
		assert(!p.open);
		assert(ui::interaction_is_hovered(p.row_widget(3)));
		assert(ui::cursor_requested() == rl::RLMouseCursor.POINTING_HAND);
		assert(p.consumed);
		assert(ui::interaction_pointer_consumed());

		p.show();
		assert(p.rows.len() == 0);
		Rect panel       = p.panel_rect();
		RLVector2 center = { panel.x + 20.0f, panel.y + panel.height * 0.5f };
		ui::interaction_begin_frame(problems_press_at(center[0], center[1], 4.0));
		assert(p.update(&km, 4.0) == -1);
		assert(p.open);
		assert(p.consumed);
		assert(ui::interaction_pointer_consumed());
		p.close();
	};
}