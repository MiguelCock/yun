module yun::console @test;

import raylib6::rl;
import std::io::path;
import std::math;
import std::math::geometry;
import yun::console_interaction_helpers;
import yun::editor;
import yun::input;
import yun::test_support;
import yun::ui;

fn void test_console_terminal_cells_scroll_selection_and_copy()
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
		input::clipboard_mock_set(true);
		input::clipboard_clear();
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
		int cols            = terminal_cols(area, metrics);
		int rows            = terminal_rows(area, metrics);
		assert(cols > 0 && rows > 0);
		console.terminal.resize(cols, rows);
		console.terminal.feed("alpha beta\r\nsecond line\r\nthird");
		panel.pinned = false;
		panel.scroll = 0;
		float char_w = metrics.char_width;
		float row_h  = metrics.line_height;
		RLVector2 cell = {
			area.x + char_w * 4.5f,
			area.y + row_h * 1.5f,
		};
		int line = -1;
		int col  = -1;
		assert(panel.terminal_cell_at_point(console, metrics, cell, &line, &col));
		assert(line == 1 && col == 4);
		ui::interaction_begin_frame(ui::interaction_input(cell, 1.0));
		ui::interaction_push_clip({ .x = area.x, .y = area.y, .width = 4.0f, .height = 4.0f });
		assert(!panel.terminal_cell_at_point(console, metrics, cell, &line, &col));
		ui::interaction_pop_clip();
		assert(panel.terminal_cell_at_point(console, metrics, cell, &line, &col));

		RLVector2 start = {
			area.x + char_w * 1.5f,
			area.y + row_h * 0.5f,
		};
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(start[0], start[1], 2.0));
		panel.update_mouse(&manager, console, metrics, 2.0);
		assert(panel.selecting);
		assert(panel.sel_anchor_line == 0 && panel.sel_anchor_offset == 1);
		assert(ui::interaction_pointer_capture() == console_terminal_widget());
		assert(panel.consumed);
		ui::interaction_begin_frame(console_interaction_helpers::console_hold_at(cell[0], cell[1], 3.0));
		panel.update_mouse(&manager, console, metrics, 3.0);
		assert(panel.has_selection);
		assert(panel.sel_cursor_line == 1 && panel.sel_cursor_offset == 4);
		assert(ui::interaction_pointer_captured_by(console_terminal_widget()));
		assert(panel.selection_text(console, tmem).compare_to("lpha beta\nseco") == 0);
		ui::interaction_begin_frame(console_interaction_helpers::console_release_at(cell[0], cell[1], 4.0));
		panel.update_mouse(&manager, console, metrics, 4.0);
		assert(!panel.selecting);
		assert(panel.has_selection);
		assert(ui::interaction_pointer_capture() == 0);
		panel.copy_selection_or_all(console);
		assert(input::clipboard_view().compare_to("lpha beta\nseco") == 0);
		panel.clear_selection();
		input::clipboard_clear();
		panel.copy_selection_or_all(console);
		assert(input::clipboard_view().contains("alpha beta"));

		for (int i = 0; i < 15; i++)
		{
			@pool()
			{
				console.terminal.feed(string::format(tmem, "row%02d\r\n", (long)i));
			};
		}
		assert(console.terminal.history_line_count() > 0);
		panel.pinned = false;
		panel.scroll = 2;
		ui::interaction_begin_frame_parked(5.0);
		panel.update_mouse(&manager, console, metrics, 5.0);
		Rect target;
		assert(ui::interaction_target_rect("console.terminal", &target));
		assert(ui::interaction_target_rect("console.row.2", &target));
		assert(target.y == area.y);
		assert(ui::interaction_target_rect("console.row.11", &target));
		assert(target.y == area.y + row_h * 9.0f);
		assert(!ui::interaction_target_rect("console.row.1", &target));
		RLVector2 scrolled_cell = {
			area.x + char_w * 2.5f,
			area.y + row_h * 0.5f,
		};
		assert(panel.terminal_cell_at_point(console, metrics, scrolled_cell, &line, &col));
		assert(line == 2 && col == 2);
		panel.clear_selection();
		ui::interaction_begin_frame(
			console_interaction_helpers::console_press_at(scrolled_cell[0], scrolled_cell[1], 6.0)
		);
		panel.update_mouse(&manager, console, metrics, 6.0);
		assert(panel.sel_anchor_line == 2);
		panel.clear_selection();
		ui::InteractionInput wheel_up = ui::interaction_input(scrolled_cell, 7.0);
		wheel_up.wheel_y = 1.0f;
		ui::interaction_begin_frame(wheel_up);
		panel.update_mouse(&manager, console, metrics, 7.0);
		assert(panel.scroll == 0);
		assert(!panel.pinned);
		assert(panel.consumed);
		ui::InteractionInput wheel_end = ui::interaction_input(scrolled_cell, 8.0);
		wheel_end.wheel_y = -100.0f;
		ui::interaction_begin_frame(wheel_end);
		panel.update_mouse(&manager, console, metrics, 8.0);
		int max_scroll = panel.max_scroll(console, metrics);
		assert(max_scroll > 0);
		assert(panel.scroll == max_scroll);
		assert(panel.pinned);
	};
}

fn void test_console_path_error_resize_and_disabled_states()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	test_support::reset_console();
	defer test_support::reset_console();
	@pool()
	{
		defer input::virtual_activate(false);
		ui::set_ui_scale(1.0f);
		ui::set_dpi(1.0f, 1.0f);
		input::clipboard_mock_set(true);
		input::clipboard_clear();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "console-interaction-path");
		defer test_support::temp_dir_cleanup(&tmp);
		ConsoleManager manager;
		manager.init(tmem);
		defer manager.destroy();
		manager.reset((String)tmp.path);
		manager.open();
		Console* console      = manager.active_console();
		ConsolePanel* panel   = manager.active_panel();
		EditorMetrics metrics = console_interaction_helpers::console_metrics();

		Rect path = panel.path_rect();
		RLVector2 path_center = {
			path.x + path.width * 0.5f,
			path.y + path.height * 0.5f,
		};
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(path_center[0], path_center[1], 1.0));
		panel.update_mouse(&manager, console, metrics, 1.0);
		assert(panel.path_editing);
		assert(ui::interaction_focused() == console_path_widget());
		panel.path_home();
		panel.path_delete();
		panel.path_insert_string("missing-dir");
		assert(panel.path_view().compare_to("missing-dir") == 0);
		assert(!panel.commit_path(console));
		assert(panel.path_editing);
		assert(console.cwd_error.contains("Not a directory"));
		assert(ui::interaction_focused() == console_path_widget());
		test_support::input_press_key(rl::RLKeyboardKey.ESCAPE);
		assert(!panel.update_input(console, null, metrics));
		assert(!panel.path_editing);
		assert(console.cwd_error.len == 0);
		assert(ui::interaction_focused() == console_input_widget());
		input::virtual_activate(false);

		Rect copy = panel.button_rect(ConsoleButton.COPY);
		RLVector2 copy_center = {
			copy.x + copy.width * 0.5f,
			copy.y + copy.height * 0.5f,
		};
		assert(!panel.button_enabled(ConsoleButton.COPY, console));
		ui::reset_cursor();
		ui::interaction_begin_frame(ui::interaction_input(copy_center, 2.0));
		panel.update_mouse(&manager, console, metrics, 2.0);
		assert(!ui::interaction_is_hovered(console_button_widget((int)ConsoleButton.COPY)));
		input::clipboard_set("keep");
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(copy_center[0], copy_center[1], 3.0));
		panel.update_mouse(&manager, console, metrics, 3.0);
		assert(input::clipboard_view().compare_to("keep") == 0);
		assert(!ui::interaction_is_pressed(console_button_widget((int)ConsoleButton.COPY)));
		assert(panel.focus_requested);
		assert(panel.consumed);

		console.buffer.append_stdout("copy me\n");
		panel.clear_selection();
		assert(panel.button_enabled(ConsoleButton.COPY, console));
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(copy_center[0], copy_center[1], 4.0));
		panel.update_mouse(&manager, console, metrics, 4.0);
		assert(input::clipboard_view().compare_to("copy me\n") == 0);
		console.terminal_active = true;
		for (int i = 0; i < BUTTON_COUNT; i++)
		{
			assert(!panel.button_enabled((ConsoleButton)i, console));
		}
		console.terminal_active = false;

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
		assert(panel.consumed);
		assert(panel.height < before_height && panel.height >= MIN_HEIGHT);
		RLVector2 drag_point = {
			resize_center[0],
			panel.rect().y + 80.0f,
		};
		ui::interaction_begin_frame(console_interaction_helpers::console_hold_at(drag_point[0], drag_point[1], 6.0));
		panel.update_mouse(&manager, console, metrics, 6.0);
		assert(panel.resizing);
		assert(panel.consumed);
		assert(ui::interaction_pointer_consumed());
		assert(panel.height < 200.0f && panel.height >= MIN_HEIGHT);
		ui::interaction_begin_frame(console_interaction_helpers::console_release_at(drag_point[0], drag_point[1], 7.0));
		panel.update_mouse(&manager, console, metrics, 7.0);
		assert(!panel.resizing);
		assert(ui::interaction_pointer_capture() == 0);
		assert(math::is_approx(panel.height, (float)console_screen_h() - drag_point[1], 0.01f));
	};
}