module yun::git @test;

import raylib6::rl;
import std::math::geometry;
import yun::canvas;
import yun::git_test_helpers;
import yun::test_support;
import yun::ui;

macro bool git_modal_pointer_consumed_in_layer(layer, order)
{
	ui::interaction_push_layer(ui::interaction_widget_id((uint)layer, 98001), order);
	bool result = ui::interaction_pointer_consumed();
	ui::interaction_pop_layer();
	return result;
}

macro ui::InteractionInput git_modal_press_at(x, y, now)
{
	ui::InteractionInput input = ui::interaction_input({ x, y }, now);
	input.set_button(rl::RLMouseButton.LEFT, true, true, false);
	return input;
}

fn void test_git_panel_scrolled_clip_wheel_and_disabled_error_states()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	test_support::reset_theme();
	defer test_support::reset_theme();
	@pool()
	{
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
		canvas.top_inset = 200.0f;
		panel.bottom_inset = 258.0f;
		panel.open();
		ui::interaction_begin_frame_parked(1.0);
		(void)panel.update(&state, &canvas, 1.0, false, false);
		Rect list_rect = panel.list_rect(&canvas);
		assert(list_rect.height > 0.0f && list_rect.height < 100.0f);
		ui::ScrollList expected =  git_scroll_list(list_rect, (int)panel.rows.len(), 3);
		int target              = -1;
		Rect target_rect        =  { };
		for (int i = expected.scroll; i < expected.scroll + expected.visible_rows() && i < (int)panel.rows.len(); i++)
		{
			if (!row_is_file(panel.rows[i].kind)) continue;
			target = i;
			target_rect = expected.row_rect(i);
			break;
		}
		assert(target >= 0);
		assert(target_rect.y + target_rect.height <= list_rect.y + list_rect.height + 0.01f);
		RLVector2 point = {
			target_rect.x + target_rect.width * 0.5f,
			target_rect.y + target_rect.height * 0.5f,
		};
		panel.scroll = 0;
		ui::InteractionInput both = git_modal_press_at(point[0], point[1], 2.0);
		both.wheel_y = -1.0f;
		ui::interaction_begin_frame(both);
		ui::reset_cursor();
		(void)panel.update(&state, &canvas, 2.0, false, false);
		assert(panel.scroll == 3);
		assert(panel.selected == target);
		assert(ui::interaction_is_hovered(git_row_widget(target)));
		assert(ui::cursor_requested() == rl::RLMouseCursor.POINTING_HAND);
		assert(ui::interaction_pointer_consumed());
		assert(git_modal_pointer_consumed_in_layer(ui::InteractionLayer.DOCK, (int)ui::InteractionLayer.DOCK));
		assert(!git_modal_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		Rect found;
		assert(ui::interaction_target_rect(string::format(tmem, "git.row.%d", (long)target), &found));
		assert(!ui::interaction_target_rect("git.row.1", &found));

		panel.scroll = 0;
		ui::interaction_begin_frame_parked(3.0);
		(void)panel.update(&state, &canvas, 3.0, false, false);
		int selected_before          = panel.selected;
		ui::InteractionInput clipped = git_modal_press_at(point[0], point[1], 4.0);
		ui::interaction_begin_frame(clipped);
		ui::interaction_push_clip(
			{
				.x = list_rect.x,
				.y = list_rect.y,
				.width = 4.0f,
				.height = list_rect.height,
			}
		);
		(void)panel.update(&state, &canvas, 4.0, false, false);
		ui::interaction_pop_clip();
		assert(panel.selected == selected_before);

		panel.scroll = 0;
		ui::InteractionInput clipped_wheel = ui::interaction_input(point, 5.0);
		clipped_wheel.wheel_y = -1.0f;
		ui::interaction_begin_frame(clipped_wheel);
		ui::interaction_push_clip(
			{
				.x = list_rect.x,
				.y = list_rect.y,
				.width = 4.0f,
				.height = list_rect.height,
			}
		);
		(void)panel.update(&state, &canvas, 5.0, false, false);
		ui::interaction_pop_clip();
		assert(panel.scroll == 0);

		ui::InteractionInput big_wheel = ui::interaction_input(point, 6.0);
		big_wheel.wheel_y = -100.0f;
		ui::interaction_begin_frame(big_wheel);
		(void)panel.update(&state, &canvas, 6.0, false, false);
		int visible_rows = (int)(list_rect.height / ui::pxf(ROW_H));
		int max_scroll   = (int)panel.rows.len() - visible_rows;
		if (max_scroll < 0) max_scroll = 0;
		assert(panel.scroll > 0);
		assert(panel.scroll <= max_scroll);

		canvas.top_inset = 0.0f;
		panel.bottom_inset = 0.0f;
		panel.scroll = 0;
		state.has_status = false;
		state.status_revision++;
		ui::interaction_begin_frame_parked(7.0);
		(void)panel.update(&state, &canvas, 7.0, false, false);
		assert(panel.rows.len() == 0);
		assert(!ui::interaction_target_rect("git.row.1", &found));
		assert(ui::interaction_target_rect("git.panel", &found));
		Rect commit_button = git_commit_button_rect(panel.commit_rect(&canvas));
		RLVector2 commit_point = {
			commit_button.x + commit_button.width * 0.5f,
			commit_button.y + commit_button.height * 0.5f,
		};
		ulong action_revision         = state.action_revision;
		ui::InteractionInput disabled = git_modal_press_at(commit_point[0], commit_point[1], 8.0);
		ui::interaction_begin_frame(disabled);
		(void)panel.update(&state, &canvas, 8.0, false, false);
		assert(state.action_revision == action_revision);
		assert(ui::interaction_pointer_consumed());

		state.has_status = true;
		state.status_revision++;
		state.set_error(GitErrorKind.COMMAND_FAILED, "boom", "detail");
		ui::interaction_begin_frame_parked(9.0);
		(void)panel.update(&state, &canvas, 9.0, false, false);
		assert(ui::interaction_target_rect("git.error_banner", &found));
		Rect banner = git_error_banner_rect(panel.list_rect(&canvas));
		RLVector2 banner_point = {
			banner.x + banner.width * 0.5f,
			banner.y + banner.height * 0.5f,
		};
		ui::InteractionInput open_error = git_modal_press_at(banner_point[0], banner_point[1], 10.0);
		ui::interaction_begin_frame(open_error);
		(void)panel.update(&state, &canvas, 10.0, false, false);
		assert(panel.error_open);
		assert(panel.error_focus_capture != 0);
		assert(ui::interaction_target_rect("git.error_modal", &found));
		Rect error_modal  = git_error_modal_rect(panel.rect(&canvas));
		RLVector2 outside = { error_modal.x - 6.0f, error_modal.y + error_modal.height * 0.5f };
		if (outside[0] < 0.0f) outside[0] = error_modal.x + error_modal.width + 6.0f;
		ui::InteractionInput close_error = git_modal_press_at(outside[0], outside[1], 11.0);
		ui::interaction_begin_frame(close_error);
		(void)panel.update(&state, &canvas, 11.0, false, false);
		assert(!panel.error_open);
		assert(panel.error_focus_capture == 0);
		assert(ui::interaction_pointer_consumed());
		assert(git_modal_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(!git_modal_pointer_consumed_in_layer(ui::InteractionLayer.TOOLTIP, (int)ui::InteractionLayer.TOOLTIP));
	};
}