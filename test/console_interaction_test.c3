module yun::console @test;

import raylib6::rl;
import std::math::geometry;
import yun::console_interaction_helpers;
import yun::editor;
import yun::input;
import yun::test_support;
import yun::ui;

fn void test_console_layers_focus_and_outside_click()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	test_support::reset_console();
	defer test_support::reset_console();
	@pool()
	{
		ui::set_ui_scale(1.0f);
		ui::set_dpi(1.0f, 1.0f);
		ConsoleManager manager;
		manager.init(tmem);
		defer manager.destroy();
		manager.reset(".");
		Console* console      = manager.active_console();
		ConsolePanel* panel   = manager.active_panel();
		EditorMetrics metrics = console_interaction_helpers::console_metrics();
		console.buffer.append_stdout("hello\nworld\n");
		ui::WidgetId prior = ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 77);
		ui::interaction_focus_set(prior);
		manager.open();
		assert(panel.focus_capture != 0);
		assert(ui::interaction_focus_scope() == panel.focus_capture);
		assert(ui::interaction_focused() == console_input_widget());

		ui::interaction_begin_frame_parked(1.0);
		panel.update_mouse(&manager, console, metrics, 1.0);
		assert(!panel.consumed);
		assert(!panel.focus_requested);
		assert(ui::interaction_hovered() == 0);
		assert(panel.targets_registered);
		Rect target;
		assert(ui::interaction_target_rect("console", &target));
		assert(ui::interaction_target_rect("console.header", &target));
		assert(ui::interaction_target_rect("console.path", &target));
		assert(ui::interaction_target_rect("console.input", &target));
		assert(ui::interaction_target_rect("console.output", &target));
		assert(ui::interaction_target_rect("console.resize", &target));
		assert(ui::interaction_target_rect("console.run", &target));
		assert(ui::interaction_target_rect("console.copy", &target));
		assert(ui::interaction_target_rect("console.row.0", &target));
		assert(ui::interaction_target_rect("console.row.1", &target));
		assert(!ui::interaction_target_rect("console.row.2", &target));
		assert(!ui::interaction_target_rect("console.find", &target));
		assert(!ui::interaction_target_rect("console.terminal", &target));
		assert(ui::interaction_widget_name(console_path_widget()).compare_to("console.path") == 0);
		assert(ui::interaction_widget_name(console_input_widget()).compare_to("console.input") == 0);
		assert(ui::interaction_widget_name(ui::interaction_focused()).compare_to("console.input") == 0);

		Rect path = panel.path_rect();
		RLVector2 path_center = {
			path.x + path.width * 0.5f,
			path.y + path.height * 0.5f,
		};
		ui::InteractionInput blocked = console_interaction_helpers::console_press_at(
			path_center[0],
			path_center[1],
			2.0
		);
		ui::interaction_begin_frame(blocked);
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 900),
			(int)ui::InteractionLayer.POPUP
		);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		panel.update_mouse(&manager, console, metrics, 2.0);
		assert(!panel.path_editing);
		assert(!panel.focus_requested);
		assert(!panel.consumed);
		assert(console_interaction_helpers::console_consumed_in_layer(
			(uint)ui::InteractionLayer.PANEL,
			(int)ui::InteractionLayer.PANEL
		));
		assert(console_interaction_helpers::console_consumed_in_layer(
			(uint)ui::InteractionLayer.OVERLAY,
			(int)ui::InteractionLayer.OVERLAY
		));
		assert(!console_interaction_helpers::console_consumed_in_layer(
			(uint)ui::InteractionLayer.TOOLTIP,
			(int)ui::InteractionLayer.TOOLTIP
		));

		ui::reset_cursor();
		ui::interaction_begin_frame(ui::interaction_input(path_center, 3.0));
		panel.update_mouse(&manager, console, metrics, 3.0);
		assert(ui::interaction_is_hovered(console_path_widget()));
		assert(ui::cursor_requested() == rl::RLMouseCursor.IBEAM);
		assert(!panel.path_editing);
		assert(!panel.consumed);

		ui::interaction_begin_frame(blocked);
		panel.update_mouse(&manager, console, metrics, 4.0);
		assert(panel.path_editing);
		assert(panel.focus_requested);
		assert(panel.consumed);
		assert(ui::interaction_focus_scope() == panel.focus_capture);
		assert(ui::interaction_focused() == console_path_widget());
		assert(ui::interaction_is_pressed(console_path_widget()));
		assert(ui::interaction_pointer_consumed());
		assert(console_interaction_helpers::console_consumed_in_layer(
			(uint)ui::InteractionLayer.PANEL,
			(int)ui::InteractionLayer.PANEL
		));
		assert(!console_interaction_helpers::console_consumed_in_layer(
			(uint)ui::InteractionLayer.OVERLAY,
			(int)ui::InteractionLayer.OVERLAY
		));

		Rect bounds                    = panel.rect();
		RLVector2 outside              = { bounds.x + 40.0f, bounds.y - 20.0f };
		ui::InteractionInput out_press = console_interaction_helpers::console_press_at(outside[0], outside[1], 5.0);
		ui::interaction_begin_frame(out_press);
		panel.update_mouse(&manager, console, metrics, 5.0);
		assert(panel.leave_requested);
		assert(!panel.path_editing);
		assert(!panel.focused);
		assert(panel.focus_capture == 0);
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);
		assert(panel.consumed);
		assert(ui::interaction_pointer_consumed());
		assert(console_interaction_helpers::console_consumed_in_layer(
			(uint)ui::InteractionLayer.PANEL,
			(int)ui::InteractionLayer.PANEL
		));
		assert(!console_interaction_helpers::console_consumed_in_layer(
			(uint)ui::InteractionLayer.OVERLAY,
			(int)ui::InteractionLayer.OVERLAY
		));

		ui::interaction_begin_frame(out_press);
		panel.update_mouse(&manager, console, metrics, 6.0);
		assert(!panel.leave_requested);
		assert(!panel.consumed);
		assert(!ui::interaction_pointer_consumed());
		manager.close();
		assert(panel.focus_capture == 0);
		assert(!ui::interaction_target_rect("console", &target));
	};
}

fn void test_console_focus_capture_buried_reverse_and_drag_cancel()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	test_support::reset_console();
	defer test_support::reset_console();
	@pool()
	{
		ui::set_ui_scale(1.0f);
		ui::set_dpi(1.0f, 1.0f);
		EditorMetrics metrics = console_interaction_helpers::console_metrics();
		ui::WidgetId prior    = ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 88);
		Rect target;

		ConsoleManager buried_manager;
		buried_manager.init(tmem);
		defer buried_manager.destroy();
		buried_manager.reset(".");
		ui::interaction_focus_set(prior);
		buried_manager.open();
		ConsolePanel* buried = buried_manager.active_panel();
		assert(buried.focus_capture != 0);
		assert(ui::interaction_focused() == console_input_widget());
		ui::interaction_begin_frame_parked(1.0);
		buried.update_mouse(&buried_manager, buried_manager.active_console(), metrics, 1.0);
		assert(ui::interaction_target_rect("console", &target));
		ui::WidgetId extra = ui::interaction_focus_capture_overlay();
		assert(extra != 0);
		buried_manager.close();
		assert(buried.focus_capture == 0);
		assert(ui::interaction_focus_scope() == extra);
		assert(ui::interaction_focused() == 0);
		assert(!ui::interaction_target_rect("console", &target));
		ui::interaction_focus_release(extra);
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);

		ui::interaction_focus_set(prior);
		ConsoleManager reverse_manager;
		reverse_manager.init(tmem);
		defer reverse_manager.destroy();
		reverse_manager.reset(".");
		reverse_manager.open();
		ConsolePanel* reverse = reverse_manager.active_panel();
		assert(reverse.focus_capture != 0);
		ui::WidgetId top = ui::interaction_focus_capture_overlay();
		assert(top != 0);
		reverse.destroy();
		assert(reverse.focus_capture == 0);
		assert(ui::interaction_focus_scope() == top);
		assert(ui::interaction_focused() == 0);
		ui::interaction_focus_release(top);
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);

		ui::interaction_focus_set(prior);
		ConsoleManager cancel_manager;
		cancel_manager.init(tmem);
		defer cancel_manager.destroy();
		cancel_manager.reset(".");
		ui::WidgetId canvas_widget = ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 501);
		ui::InteractionInput press = console_interaction_helpers::console_press_at(0.0f, 0.0f, 2.0);
		ui::interaction_begin_frame(press);
		ui::interaction_capture_pointer(canvas_widget);
		assert(ui::interaction_pointer_capture() == canvas_widget);
		cancel_manager.open();
		assert(cancel_manager.active_panel().focus_capture != 0);
		assert(ui::interaction_pointer_capture() == 0);
		assert(ui::interaction_press_origin() == 0);
		assert(ui::interaction_focused() == console_input_widget());
	};
}

fn void test_console_tabs_find_and_focus_transitions()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	test_support::reset_console();
	defer test_support::reset_console();
	@pool()
	{
		ui::set_ui_scale(1.0f);
		ui::set_dpi(1.0f, 1.0f);
		EditorMetrics metrics = console_interaction_helpers::console_metrics();
		ConsoleManager manager;
		manager.init(tmem);
		defer manager.destroy();
		manager.reset(".");
		Console* first = manager.active_console();
		first.buffer.append_stdout("first\n");
		manager.open();
		(void)manager.add_session_named("Two");
		manager.open();
		Console* active_console = manager.active_console();
		ConsolePanel* active    = manager.active_panel();
		assert(manager.sessions.len() == 2);
		assert(active.focus_capture != 0);

		ui::interaction_begin_frame_parked(1.0);
		active.update_mouse(&manager, active_console, metrics, 1.0);
		Rect target;
		assert(ui::interaction_target_rect("console.tab.0", &target));
		assert(ui::interaction_target_rect("console.tab.1", &target));
		assert(ui::interaction_target_rect("console.tab.close.0", &target));
		assert(ui::interaction_target_rect("console.new-tab", &target));

		Rect tab0 = console_tab_rect(active.header_rect(), 0);
		RLVector2 tab_point = {
			tab0.x + tab0.width * 0.4f,
			tab0.y + tab0.height * 0.5f,
		};
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(tab_point[0], tab_point[1], 2.0));
		active.update_mouse(&manager, active_console, metrics, 2.0);
		assert(manager.active == 0);
		ConsolePanel* selected = manager.active_panel();
		assert(selected != active);
		assert(selected.visible);
		assert(selected.focus_requested);
		assert(selected.consumed);
		assert(selected.focus_capture != 0);
		assert(ui::interaction_focus_scope() == selected.focus_capture);
		assert(ui::interaction_focused() == console_input_widget());
		assert(ui::interaction_pointer_consumed());
		assert(ui::interaction_target_rect("console", &target));

		ui::interaction_begin_frame_parked(3.0);
		selected.update_mouse(&manager, manager.active_console(), metrics, 3.0);
		Rect close0;
		assert(ui::interaction_target_rect("console.tab.close.0", &close0));
		RLVector2 close_point = {
			close0.x + close0.width * 0.5f,
			close0.y + close0.height * 0.5f,
		};
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(close_point[0], close_point[1], 4.0));
		selected.update_mouse(&manager, manager.active_console(), metrics, 4.0);
		assert(manager.sessions.len() == 1);
		ConsolePanel* remaining = manager.active_panel();
		assert(remaining != selected);
		assert(remaining.focus_requested);
		assert(remaining.focus_capture != 0);
		assert(ui::interaction_focus_scope() == remaining.focus_capture);
		assert(selected.focus_capture == 0);

		ui::interaction_begin_frame_parked(5.0);
		Console* only_console = manager.active_console();
		only_console.buffer.append_stdout("first\n");
		remaining.update_mouse(&manager, only_console, metrics, 5.0);
		remaining.find_open_panel();
		remaining.find_set("fir");
		remaining.find_refresh(only_console);
		ui::interaction_begin_frame_parked(6.0);
		remaining.update_mouse(&manager, only_console, metrics, 6.0);
		Rect find_rect;
		assert(ui::interaction_target_rect("console.find", &find_rect));
		Rect expected_find = remaining.find_rect();
		assert(find_rect.x == expected_find.x && find_rect.y == expected_find.y);
		assert(remaining.find_count == 1);
		assert(ui::interaction_focused() == console_find_widget());
		RLVector2 find_point = {
			find_rect.x + find_rect.width * 0.5f,
			find_rect.y + find_rect.height * 0.5f,
		};
		ui::reset_cursor();
		ui::interaction_begin_frame(ui::interaction_input(find_point, 7.0));
		remaining.update_mouse(&manager, only_console, metrics, 7.0);
		assert(ui::interaction_is_hovered(console_find_widget()));
		assert(ui::cursor_requested() == rl::RLMouseCursor.IBEAM);
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(find_point[0], find_point[1], 8.0));
		remaining.update_mouse(&manager, only_console, metrics, 8.0);
		assert(remaining.focus_requested);
		assert(remaining.consumed);
		assert(ui::interaction_focused() == console_find_widget());

		Rect input_field = remaining.input_rect();
		RLVector2 input_pt = {
			input_field.x + 8.0f,
			input_field.y + input_field.height * 0.5f,
		};
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(input_pt[0], input_pt[1], 9.0));
		remaining.update_mouse(&manager, only_console, metrics, 9.0);
		assert(ui::interaction_focused() == console_find_widget());
		remaining.find_close();
		assert(ui::interaction_focused() == console_input_widget());
		assert(!ui::interaction_target_rect("console.find", &target));
	};
}