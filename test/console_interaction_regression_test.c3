module yun::console @test;

import raylib6::rl;
import std::math::geometry;
import yun::console_interaction_helpers;
import yun::editor;
import yun::input;
import yun::test_support;
import yun::ui;

fn void test_console_unfocused_drag_selection_and_resize()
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
		EditorMetrics metrics = console_interaction_helpers::console_metrics();
		console.buffer.append_stdout("line00\nline01\n");
		manager.open();
		ConsolePanel* panel = manager.active_panel();
		panel.pinned = false;
		panel.scroll = 0;
		Rect bounds       = panel.rect();
		RLVector2 outside = { bounds.x + 40.0f, bounds.y - 20.0f };
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(outside[0], outside[1], 1.0));
		panel.update_mouse(&manager, console, metrics, 1.0);
		assert(panel.leave_requested);
		assert(!panel.focused);
		assert(panel.focus_capture == 0);

		Rect output  = panel.output_rect();
		float pad    = ui::pxf(PADDING);
		float char_w = metrics.char_width;
		float row_h  = metrics.line_height;
		float text_x = output.x + pad;
		RLVector2 start = {
			text_x + char_w * 2.0f,
			output.y + row_h * 0.5f,
		};
		RLVector2 finish = {
			text_x + char_w * 4.0f,
			output.y + row_h * 1.5f,
		};
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(start[0], start[1], 2.0));
		panel.update_mouse(&manager, console, metrics, 2.0);
		assert(panel.focus_requested);
		assert(panel.focus_capture != 0);
		assert(ui::interaction_focus_scope() == panel.focus_capture);
		assert(panel.selecting);
		assert(ui::interaction_pointer_capture() == console_output_widget());
		assert(ui::interaction_drag_active(console_output_widget()));
		ui::interaction_begin_frame(console_interaction_helpers::console_hold_at(finish[0], finish[1], 3.0));
		panel.update_mouse(&manager, console, metrics, 3.0);
		assert(panel.has_selection);
		assert(panel.sel_cursor_line == 1 && panel.sel_cursor_offset == 4);
		assert(panel.selection_text(console, tmem).compare_to("ne00\nline") == 0);
		ui::interaction_begin_frame(console_interaction_helpers::console_release_at(finish[0], finish[1], 4.0));
		panel.update_mouse(&manager, console, metrics, 4.0);
		assert(!panel.selecting);
		assert(panel.has_selection);
		assert(ui::interaction_pointer_capture() == 0);

		panel.release_focus();
		panel.focused = false;
		assert(panel.focus_capture == 0);
		Rect resize = panel.resize_rect();
		RLVector2 resize_center = {
			resize.x + resize.width * 0.5f,
			resize.y + resize.height * 0.5f,
		};
		float before_height = panel.height;
		ui::interaction_begin_frame(
			console_interaction_helpers::console_press_at(resize_center[0], resize_center[1], 5.0)
		);
		panel.update_mouse(&manager, console, metrics, 5.0);
		assert(panel.resizing);
		assert(ui::interaction_pointer_capture() == console_resize_widget());
		assert(panel.height < before_height && panel.height >= MIN_HEIGHT);
		RLVector2 drag_point = {
			resize_center[0],
			panel.rect().y + 80.0f,
		};
		ui::interaction_begin_frame(console_interaction_helpers::console_hold_at(drag_point[0], drag_point[1], 6.0));
		panel.update_mouse(&manager, console, metrics, 6.0);
		assert(panel.resizing);
		assert(ui::interaction_pointer_capture() == console_resize_widget());
		assert(panel.height < 200.0f && panel.height >= MIN_HEIGHT);
		ui::interaction_begin_frame(console_interaction_helpers::console_release_at(drag_point[0], drag_point[1], 7.0));
		panel.update_mouse(&manager, console, metrics, 7.0);
		assert(!panel.resizing);
		assert(ui::interaction_pointer_capture() == 0);
	};
}

fn void test_console_session_switch_resets_double_click()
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
		EditorMetrics metrics = console_interaction_helpers::console_metrics();
		Console* first        = manager.active_console();
		first.buffer.append_stdout("alpha beta\n");
		(void)manager.add_session_named("Two");
		Console* second = manager.active_console();
		second.buffer.append_stdout("alpha beta\n");
		manager.select(0);
		manager.open();
		ConsolePanel* panel = manager.active_panel();
		panel.pinned = false;
		panel.scroll = 0;
		Rect output  = panel.output_rect();
		float pad    = ui::pxf(PADDING);
		float char_w = metrics.char_width;
		float row_h  = metrics.line_height;
		RLVector2 word_point = {
			output.x + pad + char_w * 2.0f,
			output.y + row_h * 0.5f,
		};
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(word_point[0], word_point[1], 10.0));
		panel.update_mouse(&manager, first, metrics, 10.0);
		assert(panel.selecting);
		ui::interaction_begin_frame(
			console_interaction_helpers::console_release_at(word_point[0], word_point[1], 10.05)
		);
		panel.update_mouse(&manager, first, metrics, 10.05);
		assert(!panel.selecting);
		manager.select(1);
		panel = manager.active_panel();
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(word_point[0], word_point[1], 10.1));
		panel.update_mouse(&manager, second, metrics, 10.1);
		assert(panel.selecting);
		assert(!panel.has_selection);
		assert(ui::interaction_pointer_capture() == console_output_widget());
	};
}

fn void test_console_new_tab_click_and_many_session_targets()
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
		manager.open();
		(void)manager.add_session_named("Two");
		manager.open();
		Console* console      = manager.active_console();
		EditorMetrics metrics = console_interaction_helpers::console_metrics();
		ConsolePanel* active  = manager.active_panel();
		ui::interaction_begin_frame_parked(1.0);
		active.update_mouse(&manager, console, metrics, 1.0);
		Rect new_tab;
		assert(ui::interaction_target_rect("console.new-tab", &new_tab));
		RLVector2 new_point = {
			new_tab.x + new_tab.width * 0.5f,
			new_tab.y + new_tab.height * 0.5f,
		};
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(new_point[0], new_point[1], 2.0));
		active.update_mouse(&manager, console, metrics, 2.0);
		assert(manager.sessions.len() == 3);
		assert(manager.active == 2);
		active = manager.active_panel();
		assert(active.visible);
		assert(active.focus_requested);
		assert(active.focus_capture != 0);
		assert(ui::interaction_pointer_consumed());

		for (int i = 0; i < 70; i++)
		{
			(void)manager.add_session_named("Many");
		}
		manager.open();
		active = manager.active_panel();
		console = manager.active_console();
		ui::interaction_begin_frame_parked(3.0);
		active.update_mouse(&manager, console, metrics, 3.0);
		Rect target;
		assert(ui::interaction_target_rect("console", &target));
		assert(ui::interaction_target_rect("console.header", &target));
		assert(ui::interaction_target_rect("console.path", &target));
		assert(ui::interaction_target_rect("console.input", &target));
		assert(ui::interaction_target_rect("console.output", &target));
		assert(ui::interaction_target_rect("console.resize", &target));
		assert(ui::interaction_target_rect("console.run", &target));
		assert(ui::interaction_target_rect("console.kill", &target));
		assert(ui::interaction_target_rect("console.clear", &target));
		assert(ui::interaction_target_rect("console.copy", &target));
		assert(!ui::interaction_target_rect("console.tab.20", &target));
		assert(ui::interaction_target_count() <= ui::INTERACTION_MAX_TARGETS);
	};
}

fn void test_console_terminal_hidden_targets_double_click_and_unfocused_drag()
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
		EditorMetrics metrics = console_interaction_helpers::console_metrics();
		console.terminal_active = true;
		manager.open();
		ConsolePanel* panel = manager.active_panel();
		Rect area           = panel.terminal_rect();
		console.terminal.resize(terminal_cols(area, metrics), terminal_rows(area, metrics));
		console.terminal.feed("alpha beta\r\nsecond line\r\nthird");
		panel.pinned = false;
		panel.scroll = 0;
		ui::interaction_begin_frame_parked(1.0);
		panel.update_mouse(&manager, console, metrics, 1.0);
		assert(ui::interaction_focused() == console_terminal_widget());
		assert(ui::interaction_widget_name(ui::interaction_focused()).compare_to("console.terminal") == 0);
		Rect target;
		assert(ui::interaction_target_rect("console", &target));
		assert(ui::interaction_target_rect("console.header", &target));
		assert(ui::interaction_target_rect("console.path", &target));
		assert(ui::interaction_target_rect("console.resize", &target));
		assert(ui::interaction_target_rect("console.terminal", &target));
		assert(!ui::interaction_target_rect("console.input", &target));
		assert(!ui::interaction_target_rect("console.output", &target));
		assert(!ui::interaction_target_rect("console.run", &target));
		assert(!ui::interaction_target_rect("console.copy", &target));
		RLVector2 bottom_point = {
			area.x + area.width * 0.5f,
			area.y + area.height - 4.0f,
		};
		ui::interaction_begin_frame(ui::interaction_input(bottom_point, 1.5));
		panel.update_mouse(&manager, console, metrics, 1.5);
		assert(ui::interaction_hovered() != console_input_widget());
		assert(ui::interaction_widget_name(ui::interaction_hovered()).len > 0);

		float char_w = metrics.char_width;
		float row_h  = metrics.line_height;
		RLVector2 word_point = {
			area.x + char_w * 2.5f,
			area.y + row_h * 0.5f,
		};
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(word_point[0], word_point[1], 2.0));
		panel.update_mouse(&manager, console, metrics, 2.0);
		assert(panel.selecting);
		ui::interaction_begin_frame(
			console_interaction_helpers::console_release_at(word_point[0], word_point[1], 2.05)
		);
		panel.update_mouse(&manager, console, metrics, 2.05);
		assert(!panel.selecting);
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(word_point[0], word_point[1], 2.1));
		panel.update_mouse(&manager, console, metrics, 2.1);
		assert(!panel.selecting);
		assert(panel.has_selection);
		assert(panel.selection_text(console, tmem).compare_to("alpha") == 0);
		assert(!ui::interaction_pointer_captured_by(console_terminal_widget()));

		panel.clear_selection();
		Rect bounds       = panel.rect();
		RLVector2 outside = { bounds.x + 40.0f, bounds.y - 20.0f };
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(outside[0], outside[1], 3.0));
		panel.update_mouse(&manager, console, metrics, 3.0);
		assert(panel.leave_requested);
		assert(panel.focus_capture == 0);
		RLVector2 start = {
			area.x + char_w * 1.5f,
			area.y + row_h * 0.5f,
		};
		RLVector2 finish = {
			area.x + char_w * 4.5f,
			area.y + row_h * 1.5f,
		};
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(start[0], start[1], 4.0));
		panel.update_mouse(&manager, console, metrics, 4.0);
		assert(panel.selecting);
		assert(panel.focus_capture != 0);
		assert(ui::interaction_pointer_capture() == console_terminal_widget());
		ui::interaction_begin_frame(console_interaction_helpers::console_hold_at(finish[0], finish[1], 5.0));
		panel.update_mouse(&manager, console, metrics, 5.0);
		assert(panel.has_selection);
		assert(panel.selection_text(console, tmem).compare_to("lpha beta\nseco") == 0);
		ui::interaction_begin_frame(console_interaction_helpers::console_release_at(finish[0], finish[1], 6.0));
		panel.update_mouse(&manager, console, metrics, 6.0);
		assert(!panel.selecting);
		assert(ui::interaction_pointer_capture() == 0);
	};
}

fn void test_console_wheel_click_same_frame()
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
		EditorMetrics metrics = console_interaction_helpers::console_metrics();
		for (int i = 0; i < 24; i++)
		{
			@pool()
			{
				console.buffer.append_stdout(string::format(tmem, "line%02d\n", (long)i));
			};
		}
		manager.open();
		ConsolePanel* panel = manager.active_panel();
		panel.pinned = false;
		panel.scroll = 4;
		Rect output  = panel.output_rect();
		float pad    = ui::pxf(PADDING);
		float char_w = metrics.char_width;
		float row_h  = metrics.line_height;
		RLVector2 point = {
			output.x + pad + char_w * 2.0f,
			output.y + row_h * 0.5f,
		};
		ui::InteractionInput wheel_press = console_interaction_helpers::console_press_at(point[0], point[1], 1.0);
		wheel_press.wheel_y = 1.0f;
		ui::interaction_begin_frame(wheel_press);
		panel.update_mouse(&manager, console, metrics, 1.0);
		assert(panel.scroll == 1);
		assert(panel.selecting);
		assert(panel.sel_anchor_line == 1);
		assert(panel.has_selection == false);
		assert(ui::interaction_pointer_capture() == console_output_widget());
		assert(panel.consumed);
		assert(ui::interaction_pointer_consumed());
	};
}