module yun::git @test;

import raylib6::rl;
import std::math::geometry;
import std::thread;
import yun::canvas;
import yun::input;
import yun::test_support;
import yun::ui;

macro bool git_history_pointer_consumed_in_layer(layer, order)
{
	ui::interaction_push_layer(ui::interaction_widget_id((uint)layer, 98003), order);
	bool result = ui::interaction_pointer_consumed();
	ui::interaction_pop_layer();
	return result;
}

macro ui::InteractionInput git_history_press_at(x, y, now)
{
	ui::InteractionInput input = ui::interaction_input({ x, y }, now);
	input.set_button(rl::RLMouseButton.LEFT, true, true, false);
	return input;
}

macro bool git_history_wait_result(state)
{
	for (int i = 0; i < 5000 && state.in_flight_id != 0; i++)
	{
		(void)thread::sleep_ms(1);
		state.pump();
	}
	return state.in_flight_id == 0;
}

fn void test_git_history_view_interaction_scroll_clip_and_focus()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	test_support::reset_theme();
	defer test_support::reset_theme();
	defer input::virtual_activate(false);
	@pool()
	{
		State state;
		state.init(mem);
		defer state.destroy();
		for (int i = 0; i < 40; i++)
		{
			state.commits.push(
				{
					.hash = string::format(mem, "hash%02d", (long)i),
					.short_hash = string::format(mem, "h%02d", (long)i),
					.author = "Author".copy(mem),
					.date = "2026-01-01".copy(mem),
					.subject = string::format(mem, "commit %d", (long)i),
				}
			);
		}
		for (int i = 0; i < 30; i++)
		{
			state.commit_files.push(
				{
					.state = GitFileState.MODIFIED,
					.path = string::format(mem, "src/file%02d.c3", (long)i),
					.orig_path = "",
				}
			);
		}
		state.commits_revision = 1;
		state.commit_files_revision = 1;
		canvas::Canvas canvas = { };
		HistoryView view;
		view.init(mem);
		defer view.destroy();
		ui::WidgetId prior = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 73);
		ui::interaction_focus_set(prior);
		view.open_history(&state, "");
		assert(view.open && view.focus_capture != 0);
		assert(ui::interaction_focused() == 0);
		ui::interaction_begin_frame_parked(1.0);
		view.update(&state, &canvas, 1.0);
		Rect found;
		assert(ui::interaction_target_rect("git.history", &found));
		assert(ui::interaction_target_rect("git.history.commits", &found));
		assert(ui::interaction_target_rect("git.history.commit.0", &found));
		assert(ui::interaction_target_rect("git.history.files", &found));
		assert(ui::interaction_target_rect("git.history.file.0", &found));

		Rect list          = view.list_rect(&canvas);
		float commit_row_h = ui::pxf(34.0f);
		RLVector2 target_point = {
			list.x + list.width * 0.5f,
			list.y + 1.0f * commit_row_h + commit_row_h * 0.5f,
		};
		ui::InteractionInput both = git_history_press_at(target_point[0], target_point[1], 2.0);
		both.wheel_y = -1.0f;
		ui::interaction_begin_frame(both);
		ui::reset_cursor();
		view.update(&state, &canvas, 2.0);
		assert(view.scroll == 3);
		assert(view.selected == 4);
		assert(ui::interaction_is_hovered(git_history_commit_row_widget(4)));
		assert(ui::interaction_is_pressed(git_history_commit_row_widget(4)));
		assert(ui::cursor_requested() == rl::RLMouseCursor.POINTING_HAND);
		assert(ui::interaction_pointer_consumed());
		assert(git_history_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(!git_history_pointer_consumed_in_layer(ui::InteractionLayer.TOOLTIP, (int)ui::InteractionLayer.TOOLTIP));
		assert(ui::interaction_target_rect("git.history.commit.4", &found));
		assert(!ui::interaction_target_rect("git.history.commit.0", &found));

		ui::InteractionInput clipped = git_history_press_at(
			list.x + list.width * 0.5f,
			list.y + 0.5f * commit_row_h,
			3.0
		);
		ui::interaction_begin_frame(clipped);
		ui::interaction_push_clip({ .x = list.x, .y = list.y, .width = 4.0f, .height = list.height });
		view.update(&state, &canvas, 3.0);
		ui::interaction_pop_clip();
		assert(view.selected == 4);
		ui::InteractionInput clipped_wheel = ui::interaction_input({ list.x + list.width * 0.5f, list.y + 10.0f }, 4.0);
		clipped_wheel.wheel_y = -1.0f;
		ui::interaction_begin_frame(clipped_wheel);
		ui::interaction_push_clip({ .x = list.x, .y = list.y, .width = 4.0f, .height = list.height });
		view.update(&state, &canvas, 4.0);
		ui::interaction_pop_clip();
		assert(view.scroll == 3);

		Rect files       = view.files_rect(&canvas);
		float file_row_h = ui::pxf(21.0f);
		RLVector2 file_point = {
			files.x + files.width * 0.5f,
			files.y + 2.0f * file_row_h + file_row_h * 0.5f,
		};
		ui::InteractionInput file_press = git_history_press_at(file_point[0], file_point[1], 5.0);
		ui::interaction_begin_frame(file_press);
		view.update(&state, &canvas, 5.0);
		assert(view.file_selected == 2);
		assert(view.file_focus);
		assert(ui::interaction_is_hovered(git_history_file_row_widget(2)));
		assert(ui::interaction_pointer_consumed());
		assert(ui::interaction_target_rect("git.history.file.2", &found));
		ui::InteractionInput file_wheel = ui::interaction_input({ files.x + files.width * 0.5f, files.y + 10.0f }, 6.0);
		file_wheel.wheel_y = -1.0f;
		ui::interaction_begin_frame(file_wheel);
		view.update(&state, &canvas, 6.0);
		assert(view.file_scroll == 3);
		assert(ui::interaction_target_rect("git.history.file.3", &found));
		assert(!ui::interaction_target_rect("git.history.file.0", &found));

		view.scroll = 0;
		view.selected = 0;
		view.file_focus = false;
		RLVector2 blocked_point = {
			list.x + list.width * 0.5f,
			list.y + 2.0f * commit_row_h + commit_row_h * 0.5f,
		};
		ui::InteractionInput preconsumed = git_history_press_at(blocked_point[0], blocked_point[1], 6.1);
		ui::interaction_begin_frame(preconsumed);
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, 98130),
			(int)ui::InteractionLayer.OVERLAY
		);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		view.update(&state, &canvas, 6.1);
		assert(view.selected == 0);
		assert(view.scroll == 0);
		assert(!view.file_focus);
		assert(ui::interaction_pointer_consumed());
		assert(git_history_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(!git_history_pointer_consumed_in_layer(ui::InteractionLayer.POPUP, (int)ui::InteractionLayer.POPUP));

		ui::InteractionInput lower = git_history_press_at(blocked_point[0], blocked_point[1], 6.2);
		ui::interaction_begin_frame(lower);
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 98131),
			(int)ui::InteractionLayer.CANVAS
		);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		view.update(&state, &canvas, 6.2);
		assert(view.selected == 2);
		assert(ui::interaction_pointer_consumed());
		assert(git_history_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(!git_history_pointer_consumed_in_layer(ui::InteractionLayer.POPUP, (int)ui::InteractionLayer.POPUP));

		state.is_repo = true;
		state.repo_root = "/repo".copy(mem);
		state.binary = "git".copy(mem);
		files = view.files_rect(&canvas);
		RLVector2 double_point = {
			files.x + files.width * 0.5f,
			files.y + 1.0f * file_row_h + file_row_h * 0.5f,
		};
		ui::InteractionInput single_click = git_history_press_at(double_point[0], double_point[1], 6.3);
		ui::interaction_begin_frame(single_click);
		view.update(&state, &canvas, 6.3);
		assert(view.file_selected == 1);
		assert(state.in_flight_id == 0 && !state.refreshing);
		ui::InteractionInput double_click = git_history_press_at(double_point[0], double_point[1], 6.4);
		ui::interaction_begin_frame(double_click);
		view.update(&state, &canvas, 6.4);
		assert(view.file_selected == 1);
		assert(state.refreshing);
		assert(state.in_flight_id != 0);
		assert(state.in_flight_kind == GitRequestKind.DIFF);
		assert(git_history_wait_result(&state));
		assert(!state.refreshing);

		test_support::input_press_key(rl::RLKeyboardKey.ESCAPE);
		ui::InteractionInput esc_click = git_history_press_at(double_point[0], double_point[1], 7.0);
		ui::interaction_begin_frame(esc_click);
		view.update(&state, &canvas, 7.0);
		input::virtual_activate(false);
		assert(!view.open);
		assert(view.focus_capture == 0);
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);
		assert(!ui::interaction_target_rect("git.history", &found));
		assert(ui::interaction_pointer_consumed());
		assert(git_history_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(!git_history_pointer_consumed_in_layer(ui::InteractionLayer.POPUP, (int)ui::InteractionLayer.POPUP));

		ui::interaction_focus_set(prior);
		HistoryView destroyed;
		destroyed.init(mem);
		destroyed.open_history(&state, "");
		assert(destroyed.focus_capture != 0);
		assert(ui::interaction_focus_scope() == destroyed.focus_capture);
		destroyed.destroy();
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);
		assert(destroyed.focus_capture == 0);
		assert(!ui::interaction_target_rect("git.history", &found));

		ui::interaction_focus_set(prior);
		HistoryView buried;
		buried.init(mem);
		buried.open_history(&state, "");
		assert(buried.focus_capture != 0);
		ui::InteractionScope outer_scope = ui::interaction_focus_capture_overlay();
		assert(outer_scope != 0 && ui::interaction_focus_scope() == outer_scope);
		buried.close_view();
		assert(buried.focus_capture == 0);
		assert(ui::interaction_focus_scope() == outer_scope);
		assert(ui::interaction_focused() == 0);
		assert(!ui::interaction_target_rect("git.history", &found));
		ui::interaction_focus_release(outer_scope);
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);
		buried.destroy();
	};
}