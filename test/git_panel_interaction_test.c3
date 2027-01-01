module yun::git @test;

import raylib6::rl;
import std::math::geometry;
import yun::canvas;
import yun::git_test_helpers;
import yun::test_support;
import yun::ui;

macro bool git_pointer_consumed_in_layer(layer, order)
{
	ui::interaction_push_layer(ui::interaction_widget_id((uint)layer, 98000), order);
	bool result = ui::interaction_pointer_consumed();
	ui::interaction_pop_layer();
	return result;
}

macro ui::InteractionInput git_press_at(x, y, now)
{
	ui::InteractionInput input = ui::interaction_input({ x, y }, now);
	input.set_button(rl::RLMouseButton.LEFT, true, true, false);
	return input;
}

fn void test_git_panel_interaction_routing_focus_and_modal_consumption()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	test_support::reset_theme();
	defer test_support::reset_theme();
	String data = "1 .M N... 100644 100644 100644 a a changed.c3\0"
		"1 M. N... 100644 100644 100644 a a staged.c3\0"
		"? untracked.c3\0"
		"u UU N... 100644 100644 100644 100644 a b c conflict.c3\0";
	State state;
	Panel panel;
	git_test_helpers::init_panel_fixture(&state, &panel, data);
	defer state.destroy();
	defer panel.destroy();
	canvas::Canvas canvas = { };
	ui::WidgetId prior    = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 77);
	ui::interaction_focus_set(prior);
	panel.open();
	assert(panel.focus_capture != 0);
	assert(ui::interaction_focused() == 0);
	ui::interaction_begin_frame_parked(1.0);
	(void)panel.update(&state, &canvas, 1.0, true, false);
	Rect target;
	assert(ui::interaction_target_rect("git.panel", &target));
	assert(ui::interaction_target_rect("git.branch", &target));
	assert(ui::interaction_target_rect("git.refresh", &target));
	ui::ScrollList list =  panel.list_scroll(&canvas);
	int row             = -1;
	for (int i = list.scroll; i < list.scroll + list.visible_rows() && i < (int)panel.rows.len(); i++)
	{
		if (row_is_file(panel.rows[i].kind) && i != panel.selected)
		{
			row = i;
			break;
		}
	}
	assert(row >= 0);
	assert(ui::interaction_target_rect(string::format(tmem, "git.row.%d", (long)row), &target));
	Rect row_rect = list.row_rect(row);
	RLVector2 point = {
		row_rect.x + row_rect.width * 0.5f,
		row_rect.y + row_rect.height * 0.5f,
	};
	ui::InteractionInput press = git_press_at(point[0], point[1], 2.0);
	ui::interaction_begin_frame(press);
	ui::reset_cursor();
	(void)panel.update(&state, &canvas, 2.0, true, false);
	assert(panel.selected == row);
	assert(ui::interaction_is_hovered(git_row_widget(row)));
	assert(ui::interaction_is_pressed(git_row_widget(row)));
	assert(ui::interaction_pointer_consumed());
	assert(git_pointer_consumed_in_layer(ui::InteractionLayer.DOCK, (int)ui::InteractionLayer.DOCK));
	assert(!git_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
	assert(ui::cursor_requested() == rl::RLMouseCursor.POINTING_HAND);
	ui::interaction_push_layer(
		ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 999),
		(int)ui::InteractionLayer.CANVAS
	);
	assert(ui::interaction_pointer_consumed());
	assert(!ui::interaction_pointer_in(row_rect));
	ui::interaction_pop_layer();
	ui::InteractionInput release = ui::interaction_input(point, 2.5);
	release.set_button(rl::RLMouseButton.LEFT, false, false, true);
	ui::interaction_begin_frame(release);
	(void)panel.update(&state, &canvas, 2.5, true, false);
	assert(ui::interaction_click_target() == git_row_widget(row));
	assert(!ui::interaction_is_pressed(git_row_widget(row)));

	panel.open_branch_picker(&state);
	assert(panel.branch_open && panel.branch_focus_capture != 0);
	Rect modal        = panel.branch_modal_rect(&canvas);
	RLVector2 outside = { modal.x - 4.0f, modal.y + modal.height * 0.5f };
	if (outside[0] < 0.0f) outside[0] = modal.x + modal.width + 4.0f;
	ui::InteractionInput blocked = git_press_at(outside[0], outside[1], 3.0);
	ui::interaction_begin_frame(blocked);
	ui::interaction_push_layer(ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 555), 4);
	ui::interaction_consume_pointer();
	ui::interaction_pop_layer();
	(void)panel.update(&state, &canvas, 3.0, true, false);
	assert(panel.branch_open);
	assert(panel.branch_focus_capture != 0);
	assert(git_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
	assert(!git_pointer_consumed_in_layer(ui::InteractionLayer.TOOLTIP, (int)ui::InteractionLayer.TOOLTIP));

	ui::InteractionInput dismiss = git_press_at(outside[0], outside[1], 4.0);
	ui::interaction_begin_frame(dismiss);
	(void)panel.update(&state, &canvas, 4.0, true, false);
	assert(!panel.branch_open);
	assert(panel.branch_focus_capture == 0);
	assert(ui::interaction_pointer_consumed());
	assert(git_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
	assert(!git_pointer_consumed_in_layer(ui::InteractionLayer.TOOLTIP, (int)ui::InteractionLayer.TOOLTIP));
	assert(ui::interaction_focus_scope() == panel.focus_capture);
	assert(ui::interaction_target_count() > 0);
	panel.close();
	assert(ui::interaction_focus_scope() == 0);
	assert(ui::interaction_focused() == prior);
	assert(panel.focus_capture == 0);

	ui::interaction_focus_set(prior);
	Panel nested;
	nested.init(mem);
	nested.open();
	assert(nested.focus_capture != 0);
	nested.open_branch_picker(&state);
	assert(nested.branch_focus_capture != 0);
	assert(ui::interaction_focus_scope() == nested.branch_focus_capture);
	nested.open_confirm_modal();
	assert(nested.confirm_focus_capture != 0);
	assert(ui::interaction_focus_scope() == nested.confirm_focus_capture);
	nested.destroy();
	assert(ui::interaction_focus_scope() == 0);
	assert(ui::interaction_focused() == prior);
	assert(nested.focus_capture == 0);
	assert(nested.branch_focus_capture == 0);
	assert(nested.confirm_focus_capture == 0);
}

fn void test_git_panel_buried_focus_release()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	test_support::reset_theme();
	defer test_support::reset_theme();
	String data = "? untracked.c3\0";
	State state;
	Panel outer;
	Panel inner;
	git_test_helpers::init_panel_fixture(&state, &outer, data);
	inner.init(mem);
	ui::WidgetId prior = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 79);
	ui::interaction_focus_set(prior);
	outer.open();
	assert(outer.focus_capture != 0);
	inner.open();
	assert(inner.focus_capture != 0);
	assert(ui::interaction_focus_scope() == inner.focus_capture);
	outer.close();
	assert(outer.focus_capture == 0);
	assert(inner.focus_capture != 0);
	assert(ui::interaction_focus_scope() == inner.focus_capture);
	assert(ui::interaction_focused() == 0);
	inner.close();
	assert(inner.focus_capture == 0);
	assert(ui::interaction_focus_scope() == 0);
	assert(ui::interaction_focused() == prior);
	outer.destroy();
	inner.destroy();
	state.destroy();
}