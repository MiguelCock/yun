module yun::connections @test;

import raylib6::rl;
import std::collections::list;
import std::io::path;
import std::math::geometry;
import yun::imports;
import yun::project;
import yun::symbols;
import yun::test_support;
import yun::ui;

macro bool connections_pointer_consumed_in_layer(layer, order)
{
	ui::interaction_push_layer(ui::interaction_widget_id((uint)layer, 98004), order);
	bool result = ui::interaction_pointer_consumed();
	ui::interaction_pop_layer();
	return result;
}

macro ui::InteractionInput connections_press_at(x, y, now)
{
	ui::InteractionInput input = ui::interaction_input({ x, y }, now);
	input.set_button(rl::RLMouseButton.LEFT, true, true, false);
	return input;
}

fn void test_connections_panel_interaction_scroll_clip_focus_and_empty_state()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	test_support::reset_theme();
	defer test_support::reset_theme();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "connections-interaction");
		defer test_support::temp_dir_cleanup(&tmp);
		String html = "";
		for (int i = 0; i < 20; i++)
		{
			html = string::format(tmem, "%s<link rel=\"stylesheet\" href=\"styles%02d.css\">\n", html, (long)i);
		}
		Path source_path = tmp.write_text(tmem, "index.html", html);
		project::Project project;
		test_support::init_project(&project, tmem, tmp.path);
		defer project.destroy();
		int source_card = project.append_card((String)source_path, { 0.0f, 0.0f });
		assert(source_card >= 0);
		project.focused = source_card;
		imports::ImportIndex index;
		index.init(tmem);
		defer index.destroy();
		List{imports::ImportRef} refs;
		refs.init(tmem);
		for (int i = 0; i < 20; i++)
		{
			String name     = string::format(tmem, "styles%02d.css", (long)i);
			Path target     = tmp.write_text(tmem, name, "body {}\n");
			String target_s = (String)target;
			refs.push(
				{
					.specifier = name,
					.target_path = target_s.copy(tmem),
					.kind = "href".copy(tmem),
					.resolved = true,
					.line = (usz)i,
					.column = 0,
				}
			);
		}
		index.store((String)source_path, &refs, "".copy(tmem), false);
		symbols::Symbols syms;
		syms.init(tmem);
		defer syms.destroy();
		syms.auto_scan = true;
		syms.known_cards = (usz)project.cards.len();
		Connections conns;
		conns.init(tmem);
		defer conns.destroy();
		ui::set_animations(false);
		conns.motion.update(true);
		ui::WidgetId prior = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 81);
		ui::interaction_focus_set(prior);
		conns.show();
		assert(conns.focus_capture != 0);
		assert(ui::interaction_focus_scope() == conns.focus_capture);
		assert(ui::interaction_focused() == 0);
		ui::interaction_begin_frame_parked(1.0);
		ConnectionTarget target = conns.update_input(&project, &index, &syms);
		assert(!target.valid);
		assert(conns.rows.len() > conns.visible_rows());
		Rect found;
		assert(ui::interaction_target_rect("connections", &found));
		assert(ui::interaction_target_rect("connections.list", &found));
		assert(ui::interaction_target_rect("connections.row.1", &found));
		Rect panel          = conns.content_panel_rect();
		ui::ScrollList list = conns.list_scroll();
		Rect row1           = list.row_rect(1);
		conns.motion.value = 0.5f;
		float offset = conns.motion.offset(ui::pxf(12.0f));
		assert(offset > 0.0f);
		ui::interaction_begin_frame_parked(1.5);
		conns.update_input(&project, &index, &syms);
		Rect shifted_panel = conns.content_panel_rect();
		assert(shifted_panel.x == panel.x + offset);
		ui::ScrollList shifted_list = conns.list_scroll();
		Rect shifted_row1           = shifted_list.row_rect(1);
		assert(shifted_list.bounds.x == shifted_panel.x + 2.0f);
		assert(shifted_row1.x == list.row_rect(1).x + offset);
		assert(ui::interaction_target_rect("connections.row.1", &found));
		assert(found.x == shifted_row1.x && found.y == shifted_row1.y);
		assert(found.width == shifted_row1.width && found.height == shifted_row1.height);
		int selected_before_offset = conns.selected;
		RLVector2 old_left = {
			list.row_rect(1).x + 1.0f,
			shifted_row1.y + shifted_row1.height * 0.5f,
		};
		ui::interaction_begin_frame(connections_press_at(old_left[0], old_left[1], 1.6));
		conns.update_input(&project, &index, &syms);
		assert(conns.selected == selected_before_offset);
		RLVector2 shifted_point = {
			shifted_row1.x + shifted_row1.width * 0.5f,
			shifted_row1.y + shifted_row1.height * 0.5f,
		};
		ui::interaction_begin_frame(connections_press_at(shifted_point[0], shifted_point[1], 1.7));
		conns.update_input(&project, &index, &syms);
		assert(conns.selected == 1);
		assert(ui::interaction_pointer_consumed());
		conns.motion.value = 1.0f;
		ui::interaction_begin_frame_parked(1.8);
		conns.update_input(&project, &index, &syms);
		list = conns.list_scroll();
		row1 = list.row_rect(1);
		RLVector2 row1_point = {
			row1.x + row1.width * 0.5f,
			row1.y + row1.height * 0.5f,
		};
		ui::interaction_begin_frame(ui::interaction_input(row1_point, 2.0));
		conns.update_input(&project, &index, &syms);
		assert(ui::interaction_is_hovered(connections_row_widget(1)));
		assert(ui::interaction_hovered() == connections_row_widget(1));
		assert(!ui::interaction_pointer_consumed());
		Rect row2 = list.row_rect(2);
		RLVector2 row2_point = {
			row2.x + row2.width * 0.5f,
			row2.y + row2.height * 0.5f,
		};
		ui::InteractionInput press = connections_press_at(row2_point[0], row2_point[1], 3.0);
		ui::interaction_begin_frame(press);
		ui::reset_cursor();
		conns.update_input(&project, &index, &syms);
		assert(conns.selected == 2);
		assert(conns.focused);
		assert(ui::interaction_pointer_consumed());
		assert(ui::cursor_requested() == rl::RLMouseCursor.POINTING_HAND);
		assert(connections_pointer_consumed_in_layer(ui::InteractionLayer.DOCK, (int)ui::InteractionLayer.DOCK));
		assert(!connections_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 888),
			(int)ui::InteractionLayer.CANVAS
		);
		assert(ui::interaction_pointer_consumed());
		assert(!ui::interaction_pointer_in(row2));
		ui::interaction_pop_layer();

		ui::InteractionInput blocked = connections_press_at(row1_point[0], row1_point[1], 4.0);
		ui::interaction_begin_frame(blocked);
		ui::interaction_push_layer(ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 889), 4);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		conns.update_input(&project, &index, &syms);
		assert(conns.selected == 2);
		assert(connections_pointer_consumed_in_layer(ui::InteractionLayer.DOCK, (int)ui::InteractionLayer.DOCK));
		assert(!connections_pointer_consumed_in_layer(ui::InteractionLayer.TOOLTIP, (int)ui::InteractionLayer.TOOLTIP));

		ui::InteractionInput lower_press = connections_press_at(row1_point[0], row1_point[1], 4.5);
		ui::interaction_begin_frame(lower_press);
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 887),
			(int)ui::InteractionLayer.CANVAS
		);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		conns.update_input(&project, &index, &syms);
		assert(conns.selected == 1);
		assert(ui::interaction_pointer_consumed());
		assert(connections_pointer_consumed_in_layer(ui::InteractionLayer.DOCK, (int)ui::InteractionLayer.DOCK));
		assert(!connections_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));

		RLVector2 outside = { panel.x - 10.0f, panel.y + panel.height * 0.5f };
		if (outside[0] < 0.0f) outside[0] = panel.x + panel.width + 10.0f;
		ui::InteractionInput outside_press = connections_press_at(outside[0], outside[1], 5.0);
		ui::interaction_begin_frame(outside_press);
		conns.update_input(&project, &index, &syms);
		assert(!conns.focused);
		assert(!ui::interaction_pointer_consumed());
		assert(conns.selected == 1);

		Rect list_rect = scroll_list_for(panel, (int)conns.rows.len(), 0).bounds;
		conns.scroll = 0;
		ui::interaction_begin_frame_parked(6.0);
		conns.update_input(&project, &index, &syms);
		ui::ScrollList expected = scroll_list_for(panel, (int)conns.rows.len(), 3);
		Rect target_rect        = expected.row_rect(5);
		RLVector2 target_point = {
			target_rect.x + target_rect.width * 0.5f,
			target_rect.y + target_rect.height * 0.5f,
		};
		ui::InteractionInput both = connections_press_at(target_point[0], target_point[1], 7.0);
		both.wheel_y = -1.0f;
		ui::interaction_begin_frame(both);
		ui::reset_cursor();
		conns.update_input(&project, &index, &syms);
		assert(conns.scroll == 3);
		assert(conns.selected == 5);
		assert(ui::interaction_is_hovered(connections_row_widget(5)));
		assert(ui::cursor_requested() == rl::RLMouseCursor.POINTING_HAND);
		assert(ui::interaction_pointer_consumed());
		assert(ui::interaction_target_rect("connections.row.5", &found));
		assert(!ui::interaction_target_rect("connections.row.1", &found));

		conns.scroll = 0;
		ui::interaction_begin_frame_parked(8.0);
		conns.update_input(&project, &index, &syms);
		ui::InteractionInput clipped = connections_press_at(target_point[0], target_point[1], 9.0);
		ui::interaction_begin_frame(clipped);
		ui::interaction_push_clip({ .x = list_rect.x, .y = list_rect.y, .width = 4.0f, .height = list_rect.height });
		conns.update_input(&project, &index, &syms);
		ui::interaction_pop_clip();
		assert(conns.scroll == 0);
		assert(conns.selected == 5);
		ui::InteractionInput clipped_wheel = ui::interaction_input(target_point, 10.0);
		clipped_wheel.wheel_y = -1.0f;
		ui::interaction_begin_frame(clipped_wheel);
		ui::interaction_push_clip({ .x = list_rect.x, .y = list_rect.y, .width = 4.0f, .height = list_rect.height });
		conns.update_input(&project, &index, &syms);
		ui::interaction_pop_clip();
		assert(conns.scroll == 0);

		ui::InteractionInput big_wheel = ui::interaction_input(target_point, 11.0);
		big_wheel.wheel_y = -100.0f;
		ui::interaction_begin_frame(big_wheel);
		conns.update_input(&project, &index, &syms);
		int max_scroll = (int)conns.rows.len() - conns.visible_rows();
		if (max_scroll < 0) max_scroll = 0;
		assert(conns.scroll == max_scroll && max_scroll > 0);

		conns.close();
		assert(!conns.open);
		assert(conns.focus_capture == 0);
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);
		assert(!ui::interaction_target_rect("connections", &found));

		ui::interaction_focus_set(prior);
		Connections destroyed;
		destroyed.init(tmem);
		ui::set_animations(false);
		destroyed.motion.update(true);
		destroyed.show();
		assert(destroyed.focus_capture != 0);
		destroyed.destroy();
		assert(destroyed.focus_capture == 0);
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);
		assert(!ui::interaction_target_rect("connections", &found));

		ui::interaction_focus_set(prior);
		Connections buried;
		buried.init(tmem);
		ui::set_animations(false);
		buried.motion.update(true);
		buried.show();
		assert(buried.focus_capture != 0);
		ui::InteractionScope outer_scope = ui::interaction_focus_capture_overlay();
		assert(outer_scope != 0 && ui::interaction_focus_scope() == outer_scope);
		buried.close();
		assert(buried.focus_capture == 0);
		assert(ui::interaction_focus_scope() == outer_scope);
		ui::interaction_focus_release(outer_scope);
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);
		buried.destroy();

		project.focused = -1;
		project.selected = -1;
		imports::ImportIndex empty_index;
		empty_index.init(tmem);
		defer empty_index.destroy();
		Connections empty;
		empty.init(tmem);
		defer empty.destroy();
		ui::set_animations(false);
		empty.motion.update(true);
		ui::interaction_focus_set(prior);
		empty.show();
		ui::interaction_begin_frame_parked(12.0);
		ConnectionTarget none = empty.update_input(&project, &empty_index, &syms);
		assert(!none.valid);
		assert(empty.rows.len() == 0);
		assert(ui::interaction_target_rect("connections", &found));
		assert(ui::interaction_target_rect("connections.list", &found));
		assert(!ui::interaction_target_rect("connections.row.1", &found));
		empty.close();
		assert(ui::interaction_focused() == prior);
	};
}