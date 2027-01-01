module yun @test;

import raylib6::rl;
import std::io::path;
import std::math::geometry;
import yun::canvas;
import yun::project;
import yun::test_support;
import yun::ui;

macro bool explorer_pointer_consumed_in_layer(layer, order)
{
	ui::interaction_push_layer(ui::interaction_widget_id((uint)layer, 98006), order);
	bool result = ui::interaction_pointer_consumed();
	ui::interaction_pop_layer();
	return result;
}

macro ui::InteractionInput explorer_press_at(x, y, now)
{
	ui::InteractionInput input = ui::interaction_input({ x, y }, now);
	input.set_button(rl::RLMouseButton.LEFT, true, true, false);
	return input;
}

fn void test_explorer_interaction_scroll_clip_hover_press_focus_and_empty_state()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_editor();
	defer test_support::reset_editor();
	test_support::reset_canvas();
	defer test_support::reset_canvas();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "explorer-interaction");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project project;
		test_support::init_project(&project, tmem, tmp.path);
		defer project.destroy();
		for (int i = 0; i < 35; i++)
		{
			Path file = tmp.write_text(
				tmem,
				string::format(tmem, "file%02d.c3", (long)i),
				string::format(tmem, "module file%02d;\n", (long)i)
			);
			int card = project.append_card((String)file, { (float)i * 10.0f, 0.0f });
			assert(card >= 0);
			project.cards[(sz)card].rect = {
				.x = (float)i * 260.0f,
				.y = 100.0f,
				.width = 240.0f,
				.height = 160.0f,
			};
		}
		project.cards_revision++;
		project.order_revision++;
		canvas::Canvas canvas = { };
		canvas.init();
		UiMode mode = UiMode.MOVE;
		int grace   = 0;
		App app = {
			.project = &project,
			.canvas = &canvas,
			.ui_mode = &mode,
			.edit_grace_frames = &grace,
		};
		Explorer explorer;
		explorer.init(mem);
		defer explorer.destroy();
		ui::WidgetId prior = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 83);
		ui::interaction_focus_set(prior);
		explorer.set_open(&app, true);
		assert(explorer.open && explorer.focused);
		assert(explorer.focus_capture != 0);
		assert(ui::interaction_focus_scope() == explorer.focus_capture);
		assert(ui::interaction_focused() == 0);
		ui::interaction_begin_frame_parked(1.0);
		explorer.update_input(&app, { 0.0f, 0.0f }, 1.0);
		assert(explorer.rows.len() == 35);
		ui::ScrollList list = explorer.list_for(&project);
		assert(explorer.rows.len() > list.visible_rows());
		Rect found;
		assert(ui::interaction_target_rect("explorer", &found));
		assert(ui::interaction_target_rect("explorer.list", &found));
		assert(ui::interaction_target_rect("explorer.row.0", &found));
		Rect row1 = list.row_rect(1);
		RLVector2 row1_point = {
			row1.x + row1.width * 0.5f,
			row1.y + row1.height * 0.5f,
		};
		ui::interaction_begin_frame(ui::interaction_input(row1_point, 2.0));
		explorer.update_input(&app, { 0.0f, 0.0f }, 2.0);
		assert(ui::interaction_is_hovered(explorer_row_widget(1)));
		assert(ui::cursor_requested() == rl::RLMouseCursor.POINTING_HAND);
		assert(!ui::interaction_pointer_consumed());

		Rect row2 = list.row_rect(2);
		RLVector2 row2_point = {
			row2.x + row2.width * 0.5f,
			row2.y + row2.height * 0.5f,
		};
		ui::InteractionInput press = explorer_press_at(row2_point[0], row2_point[1], 3.0);
		ui::interaction_begin_frame(press);
		ui::reset_cursor();
		explorer.update_input(&app, { 0.0f, 0.0f }, 3.0);
		assert(explorer.selected_row == 2);
		assert(project.selected == 2);
		assert(ui::interaction_is_hovered(explorer_row_widget(2)));
		assert(ui::interaction_is_pressed(explorer_row_widget(2)));
		assert(ui::interaction_pointer_consumed());
		assert(explorer_pointer_consumed_in_layer(ui::InteractionLayer.DOCK, (int)ui::InteractionLayer.DOCK));
		assert(!explorer_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 777),
			(int)ui::InteractionLayer.CANVAS
		);
		assert(ui::interaction_pointer_consumed());
		assert(!ui::interaction_pointer_in(row2));
		ui::interaction_pop_layer();
		ui::InteractionInput dbl = explorer_press_at(row2_point[0], row2_point[1], 3.2);
		ui::interaction_begin_frame(dbl);
		explorer.update_input(&app, { 0.0f, 0.0f }, 3.2);
		assert(mode == UiMode.EDIT);
		assert(grace == 2);
		assert(project.cards[2].buffer != null);

		mode = UiMode.MOVE;
		grace = 0;
		explorer.scroll = 0;
		ui::interaction_begin_frame_parked(4.0);
		explorer.update_input(&app, { 0.0f, 0.0f }, 4.0);
		Rect bounds = explorer.list_for(&project).bounds;
		ui::ScrollList expected = {
			.bounds = bounds,
			.row_height = ui::pxf(EXPLORER_ROW_HEIGHT),
			.row_count = (int)explorer.rows.len(),
			.scroll = 3,
		};
		Rect row5 = expected.row_rect(5);
		RLVector2 row5_point = {
			row5.x + row5.width * 0.5f,
			row5.y + row5.height * 0.5f,
		};
		ui::InteractionInput both = explorer_press_at(row5_point[0], row5_point[1], 5.0);
		both.wheel_y = -1.0f;
		ui::interaction_begin_frame(both);
		ui::reset_cursor();
		explorer.update_input(&app, { 0.0f, 0.0f }, 5.0);
		assert(explorer.scroll == 3);
		assert(explorer.selected_row == 5);
		assert(project.selected == 5);
		assert(ui::interaction_is_hovered(explorer_row_widget(5)));
		assert(ui::cursor_requested() == rl::RLMouseCursor.POINTING_HAND);
		assert(ui::interaction_pointer_consumed());
		assert(ui::interaction_target_rect("explorer.row.5", &found));
		assert(!ui::interaction_target_rect("explorer.row.0", &found));

		explorer.scroll = 0;
		ui::interaction_begin_frame_parked(6.0);
		explorer.update_input(&app, { 0.0f, 0.0f }, 6.0);
		int selected_before  = project.selected;
		Rect row5_unscrolled = explorer.list_for(&project).row_rect(5);
		RLVector2 unscrolled_point = {
			row5_unscrolled.x + row5_unscrolled.width * 0.5f,
			row5_unscrolled.y + row5_unscrolled.height * 0.5f,
		};
		ui::InteractionInput clipped = explorer_press_at(unscrolled_point[0], unscrolled_point[1], 7.0);
		ui::interaction_begin_frame(clipped);
		ui::interaction_push_clip({ .x = bounds.x, .y = bounds.y, .width = 4.0f, .height = bounds.height });
		explorer.update_input(&app, { 0.0f, 0.0f }, 7.0);
		ui::interaction_pop_clip();
		assert(explorer.scroll == 0);
		assert(project.selected == selected_before);
		ui::InteractionInput clipped_wheel = ui::interaction_input(unscrolled_point, 8.0);
		clipped_wheel.wheel_y = -1.0f;
		ui::interaction_begin_frame(clipped_wheel);
		ui::interaction_push_clip({ .x = bounds.x, .y = bounds.y, .width = 4.0f, .height = bounds.height });
		explorer.update_input(&app, { 0.0f, 0.0f }, 8.0);
		ui::interaction_pop_clip();
		assert(explorer.scroll == 0);
		ui::InteractionInput big_wheel = ui::interaction_input(unscrolled_point, 9.0);
		big_wheel.wheel_y = -100.0f;
		ui::interaction_begin_frame(big_wheel);
		explorer.update_input(&app, { 0.0f, 0.0f }, 9.0);
		int max_scroll = (int)explorer.rows.len() - list.visible_rows();
		assert(max_scroll > 0);
		assert(explorer.scroll == max_scroll);

		explorer.scroll = 0;
		explorer.focused = true;
		ui::interaction_begin_frame_parked(10.0);
		explorer.update_input(&app, { 0.0f, 0.0f }, 10.0);
		Rect panel        = explorer.panel_rect();
		RLVector2 outside = { panel.x - 12.0f, panel.y + panel.height * 0.5f };
		if (outside[0] < 0.0f) outside[0] = panel.x + panel.width + 12.0f;
		ui::InteractionInput blocked = explorer_press_at(outside[0], outside[1], 11.0);
		ui::interaction_begin_frame(blocked);
		ui::interaction_push_layer(ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 888), 4);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		explorer.update_input(&app, { 0.0f, 0.0f }, 11.0);
		assert(explorer.focused);
		assert(explorer_pointer_consumed_in_layer(ui::InteractionLayer.DOCK, (int)ui::InteractionLayer.DOCK));
		assert(!explorer_pointer_consumed_in_layer(ui::InteractionLayer.TOOLTIP, (int)ui::InteractionLayer.TOOLTIP));
		ui::InteractionInput outside_press = explorer_press_at(outside[0], outside[1], 12.0);
		ui::interaction_begin_frame(outside_press);
		explorer.update_input(&app, { 0.0f, 0.0f }, 12.0);
		assert(!explorer.focused);
		assert(!ui::interaction_pointer_consumed());

		explorer.scroll = 0;
		explorer.focused = true;
		ui::interaction_begin_frame_parked(12.5);
		explorer.update_input(&app, { 0.0f, 0.0f }, 12.5);
		RLVector2 lower_point = { };
		assert(ui::interaction_target_center("explorer.row.1", &lower_point));
		ui::InteractionInput lower_press = explorer_press_at(lower_point[0], lower_point[1], 12.6);
		ui::interaction_begin_frame(lower_press);
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 776),
			(int)ui::InteractionLayer.CANVAS
		);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		explorer.update_input(&app, { 0.0f, 0.0f }, 12.6);
		assert(explorer.selected_row == 1);
		assert(project.selected == 1);
		assert(ui::interaction_pointer_consumed());
		assert(explorer_pointer_consumed_in_layer(ui::InteractionLayer.DOCK, (int)ui::InteractionLayer.DOCK));
		assert(!explorer_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));

		explorer.set_open(&app, false);
		assert(!explorer.open);
		assert(explorer.focus_capture == 0);
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);
		assert(!ui::interaction_target_rect("explorer", &found));

		ui::interaction_focus_set(prior);
		Explorer destroyed;
		destroyed.init(mem);
		destroyed.set_open(&app, true);
		assert(destroyed.focus_capture != 0);
		destroyed.destroy();
		assert(destroyed.focus_capture == 0);
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);
		assert(!ui::interaction_target_rect("explorer", &found));

		project::Project empty_project;
		test_support::init_project(&empty_project, tmem, tmp.path);
		defer empty_project.destroy();
		UiMode empty_mode = UiMode.MOVE;
		int empty_grace   = 0;
		App empty_app = {
			.project = &empty_project,
			.canvas = &canvas,
			.ui_mode = &empty_mode,
			.edit_grace_frames = &empty_grace,
		};
		Explorer empty;
		empty.init(mem);
		defer empty.destroy();
		ui::interaction_focus_set(prior);
		empty.set_open(&empty_app, true);
		ui::interaction_begin_frame_parked(13.0);
		empty.update_input(&empty_app, { 0.0f, 0.0f }, 13.0);
		assert(empty.rows.len() == 0);
		assert(ui::interaction_target_rect("explorer", &found));
		assert(ui::interaction_target_rect("explorer.list", &found));
		assert(!ui::interaction_target_rect("explorer.row.0", &found));
		empty.set_open(&empty_app, false);
		assert(ui::interaction_focused() == prior);
		assert(!ui::interaction_target_rect("explorer", &found));

		ui::interaction_focus_set(prior);
		Explorer buried;
		buried.init(mem);
		buried.set_open(&app, true);
		assert(buried.focus_capture != 0);
		ui::InteractionScope outer_scope = ui::interaction_focus_capture_overlay();
		assert(outer_scope != 0 && ui::interaction_focus_scope() == outer_scope);
		buried.set_open(&app, false);
		assert(buried.focus_capture == 0);
		assert(ui::interaction_focus_scope() == outer_scope);
		ui::interaction_focus_release(outer_scope);
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);
		buried.destroy();
	};
}