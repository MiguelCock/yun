module yun::console @test;

import raylib6::rl;
import std::math::geometry;
import yun::console_interaction_helpers;
import yun::editor;
import yun::input;
import yun::test_support;
import yun::ui;

fn void test_console_output_scroll_wheel_clip_and_targets()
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
		Rect output         = panel.output_rect();
		float pad           = ui::pxf(PADDING);
		float char_w        = metrics.char_width;
		float row_h         = metrics.line_height;
		float text_x        = output.x + pad;
		RLVector2 row0      = { text_x + char_w * 2.0f, output.y + row_h * 0.5f };
		ui::ScrollList list = panel.output_scroll_list(console, metrics);
		assert(list.scroll == 4);
		assert(list.row_count == 24);
		assert(list.visible_rows() == 8);
		assert(panel.output_row_at_point(console, metrics, row0) == 4);
		assert(panel.output_row_at_point(console, metrics, { row0[0], output.y + 8.0f * row_h + 1.0f }) == -1);
		assert(panel.output_row_at_point(console, metrics, { output.x - 4.0f, row0[1] }) == -1);

		ui::interaction_begin_frame(ui::interaction_input(row0, 1.0));
		ui::interaction_push_clip({ .x = output.x, .y = output.y, .width = 4.0f, .height = 4.0f });
		assert(panel.output_row_at_point(console, metrics, row0) == -1);
		ui::interaction_pop_clip();
		assert(panel.output_row_at_point(console, metrics, row0) == 4);

		ui::interaction_begin_frame_parked(1.5);
		panel.update_mouse(&manager, console, metrics, 1.5);
		Rect target;
		assert(ui::interaction_target_rect("console.row.4", &target));
		assert(target.y == output.y);
		assert(ui::interaction_target_rect("console.row.11", &target));
		assert(target.y == output.y + 7.0f * row_h);
		assert(!ui::interaction_target_rect("console.row.3", &target));
		assert(!ui::interaction_target_rect("console.row.12", &target));

		ui::InteractionInput wheel_up = ui::interaction_input(row0, 2.0);
		wheel_up.wheel_y = 1.0f;
		ui::interaction_begin_frame(wheel_up);
		panel.update_mouse(&manager, console, metrics, 2.0);
		assert(panel.scroll == 1);
		assert(!panel.pinned);
		assert(panel.consumed);
		assert(ui::interaction_pointer_consumed());
		assert(ui::interaction_is_hovered(console_row_widget(1)));
		assert(ui::interaction_widget_name(ui::interaction_hovered()).compare_to("console.row.1") == 0);
		assert(console_interaction_helpers::console_consumed_in_layer(
			(uint)ui::InteractionLayer.PANEL,
			(int)ui::InteractionLayer.PANEL
		));
		assert(!console_interaction_helpers::console_consumed_in_layer(
			(uint)ui::InteractionLayer.OVERLAY,
			(int)ui::InteractionLayer.OVERLAY
		));
		assert(ui::interaction_target_rect("console.row.1", &target));

		ui::InteractionInput wheel_end = ui::interaction_input(row0, 3.0);
		wheel_end.wheel_y = -100.0f;
		ui::interaction_begin_frame(wheel_end);
		panel.update_mouse(&manager, console, metrics, 3.0);
		assert(panel.scroll == 16);
		assert(panel.pinned);
		assert(panel.consumed);

		Rect header                    = panel.header_rect();
		RLVector2 header_point         = { header.x + header.width * 0.5f, header.y + 10.0f };
		ui::InteractionInput wheel_out = ui::interaction_input(header_point, 4.0);
		wheel_out.wheel_y = -1.0f;
		ui::interaction_begin_frame(wheel_out);
		panel.update_mouse(&manager, console, metrics, 4.0);
		assert(panel.scroll == 16);
		assert(!panel.consumed);
		assert(!ui::interaction_pointer_consumed());

		panel.pinned = false;
		panel.scroll = 4;
		ui::InteractionInput clipped_wheel = ui::interaction_input(row0, 5.0);
		clipped_wheel.wheel_y = 1.0f;
		ui::interaction_begin_frame(clipped_wheel);
		ui::interaction_push_clip({ .x = output.x, .y = output.y, .width = 4.0f, .height = 4.0f });
		panel.update_mouse(&manager, console, metrics, 5.0);
		assert(panel.scroll == 4);
		assert(!panel.consumed);
		assert(!ui::interaction_is_hovered(console_row_widget(4)));
		ui::interaction_pop_clip();

		@pool()
		{
			console.buffer.append_stdout(
				"012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789\n"
			);
		};
		input::InputSnapshot snap = { };
		snap.keys_down[(int)rl::RLKeyboardKey.LEFT_SHIFT] = true;
		input::virtual_begin_frame(snap);
		panel.scroll = 4;
		panel.pinned = false;
		panel.output_scroll_x = 0.0f;
		float view     = output.width - pad * 2.0f;
		float content  = panel.output_width(console, metrics);
		float expected = console_clamp_hscroll(64.0f, content, view);
		assert(expected > 0.0f);
		ui::InteractionInput hwheel = ui::interaction_input(row0, 6.0);
		hwheel.wheel_y = -1.0f;
		ui::interaction_begin_frame(hwheel);
		panel.update_mouse(&manager, console, metrics, 6.0);
		assert(panel.output_scroll_x == expected);
		assert(panel.consumed);
		ui::InteractionInput hwheel_end = ui::interaction_input(row0, 7.0);
		hwheel_end.wheel_y = -1000.0f;
		ui::interaction_begin_frame(hwheel_end);
		panel.update_mouse(&manager, console, metrics, 7.0);
		assert(panel.output_scroll_x == content - view);
		assert(panel.consumed);
	};
}

fn void test_console_output_selection_drag_copy_and_double_click()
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
		for (int i = 0; i < 10; i++)
		{
			@pool()
			{
				console.buffer.append_stdout(string::format(tmem, "line%02d\n", (long)i));
			};
		}
		manager.open();
		ConsolePanel* panel = manager.active_panel();
		panel.pinned = false;
		panel.scroll = 0;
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

		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(start[0], start[1], 1.0));
		panel.update_mouse(&manager, console, metrics, 1.0);
		assert(panel.selecting);
		assert(!panel.has_selection);
		assert(panel.sel_anchor_line == 0 && panel.sel_anchor_offset == 2);
		assert(panel.focus_requested);
		assert(panel.consumed);
		assert(ui::interaction_pointer_consumed());
		assert(ui::interaction_pointer_capture() == console_output_widget());
		assert(ui::interaction_drag_active(console_output_widget()));

		ui::interaction_begin_frame(console_interaction_helpers::console_hold_at(finish[0], finish[1], 2.0));
		panel.update_mouse(&manager, console, metrics, 2.0);
		assert(panel.selecting);
		assert(panel.has_selection);
		assert(panel.sel_cursor_line == 1 && panel.sel_cursor_offset == 4);
		assert(ui::interaction_pointer_capture() == console_output_widget());
		assert(ui::interaction_pointer_consumed());
		assert(panel.selection_text(console, tmem).compare_to("ne00\nline") == 0);

		ui::interaction_begin_frame(console_interaction_helpers::console_release_at(finish[0], finish[1], 3.0));
		panel.update_mouse(&manager, console, metrics, 3.0);
		assert(!panel.selecting);
		assert(panel.has_selection);
		assert(ui::interaction_pointer_capture() == 0);
		assert(panel.selection_text(console, tmem).compare_to("ne00\nline") == 0);

		Rect copy = panel.button_rect(ConsoleButton.COPY);
		RLVector2 copy_point = {
			copy.x + copy.width * 0.5f,
			copy.y + copy.height * 0.5f,
		};
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(copy_point[0], copy_point[1], 4.0));
		panel.update_mouse(&manager, console, metrics, 4.0);
		assert(panel.consumed);
		assert(ui::interaction_is_pressed(console_button_widget((int)ConsoleButton.COPY)));
		assert(input::clipboard_view().compare_to("ne00\nline") == 0);

		panel.clear_selection();
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(copy_point[0], copy_point[1], 5.0));
		panel.update_mouse(&manager, console, metrics, 5.0);
		assert(input::clipboard_view().starts_with("line00\nline01\n"));
		assert(input::clipboard_view().len > 16);

		panel.clear_selection();
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(start[0], start[1], 10.0));
		panel.update_mouse(&manager, console, metrics, 10.0);
		assert(panel.selecting);
		ui::interaction_begin_frame(console_interaction_helpers::console_release_at(start[0], start[1], 10.05));
		panel.update_mouse(&manager, console, metrics, 10.05);
		assert(!panel.selecting);
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(start[0], start[1], 10.1));
		panel.update_mouse(&manager, console, metrics, 10.1);
		assert(!panel.selecting);
		assert(panel.has_selection);
		assert(panel.selection_text(console, tmem).compare_to("line00") == 0);
		assert(!ui::interaction_pointer_captured_by(console_output_widget()));

		panel.clear_selection();
		panel.scroll = 0;
		RLVector2 row_start = { text_x, output.y + row_h * 0.5f };
		RLVector2 far_point = {
			text_x + char_w * 20.0f,
			output.y + output.height + 20.0f,
		};
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(row_start[0], row_start[1], 20.0));
		panel.update_mouse(&manager, console, metrics, 20.0);
		assert(panel.selecting);
		ui::interaction_begin_frame(console_interaction_helpers::console_hold_at(far_point[0], far_point[1], 21.0));
		panel.update_mouse(&manager, console, metrics, 21.0);
		assert(panel.has_selection);
		assert(panel.sel_cursor_line == 7);
		assert(panel.sel_cursor_offset == 6);
		ui::interaction_begin_frame(console_interaction_helpers::console_release_at(far_point[0], far_point[1], 22.0));
		panel.update_mouse(&manager, console, metrics, 22.0);
		assert(!panel.selecting);

		panel.clear_selection();
		ui::interaction_begin_frame(console_interaction_helpers::console_press_at(start[0], start[1], 30.0));
		ui::interaction_push_clip({ .x = output.x, .y = output.y, .width = 4.0f, .height = 4.0f });
		panel.update_mouse(&manager, console, metrics, 30.0);
		ui::interaction_pop_clip();
		assert(!panel.selecting);
		assert(!panel.has_selection);
		assert(!ui::interaction_pointer_captured_by(console_output_widget()));
		assert(panel.consumed);

		console.buffer.clear();
		panel.clear_selection();
		panel.scroll = 0;
		ui::interaction_begin_frame_parked(31.0);
		panel.update_mouse(&manager, console, metrics, 31.0);
		Rect target;
		assert(ui::interaction_target_rect("console.output", &target));
		assert(!ui::interaction_target_rect("console.row.0", &target));
		RLVector2 empty_point = {
			output.x + output.width * 0.5f,
			output.y + output.height * 0.5f,
		};
		ui::interaction_begin_frame(
			console_interaction_helpers::console_press_at(empty_point[0], empty_point[1], 32.0)
		);
		panel.update_mouse(&manager, console, metrics, 32.0);
		assert(!panel.selecting);
		assert(!panel.has_selection);
		assert(ui::interaction_pointer_capture() == 0);
		assert(panel.focus_requested);
		assert(panel.consumed);
	};
}