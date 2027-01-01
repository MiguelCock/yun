module yun::git @test;

import raylib6::rl;
import std::math::geometry;
import std::thread;
import yun::canvas;
import yun::git_test_helpers;
import yun::input;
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

macro RLVector2 git_modal_target_center(name)
{
	RLVector2 point;
	assert(ui::interaction_target_center(name, &point));
	return point;
}

macro bool git_modal_wait_result(state)
{
	for (int i = 0; i < 5000 && state.in_flight_id != 0; i++)
	{
		(void)thread::sleep_ms(1);
		state.pump();
	}
	return state.in_flight_id == 0;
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

fn void test_git_panel_modal_surface_targets_buttons_and_layer_routing()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	test_support::reset_theme();
	defer test_support::reset_theme();
	git_test_helpers::init_fast_git_state();
	defer test_support::reset_git();
	@pool()
	{
		String data = "1 .M N... 100644 100644 100644 a a changed.c3\0"
			"1 M. N... 100644 100644 100644 a a staged.c3\0"
			"? untracked.c3\0";
		State state;
		Panel panel;
		git_test_helpers::init_panel_fixture(&state, &panel, data);
		defer state.destroy();
		defer panel.destroy();
		state.binary = "yun-test-missing-git".copy(mem);
		state.repo_root = "/repo".copy(mem);
		git_test_helpers::add_panel_branches(&state, 2);
		canvas::Canvas canvas = { };
		Rect found;
		panel.open();
		ui::interaction_begin_frame_parked(1.0);
		(void)panel.update(&state, &canvas, 1.0, false, false);
		assert(ui::interaction_target_rect("git.panel", &found));
		assert(ui::interaction_target_rect("git.remote.fetch", &found));
		assert(panel.focus_capture != 0);
		panel.open_branch_picker(&state);
		ui::interaction_begin_frame_parked(2.0);
		(void)panel.update(&state, &canvas, 2.0, false, false);
		assert(ui::interaction_target_rect("git.branch_modal", &found));
		assert(ui::interaction_target_rect("git.branch.list", &found));
		assert(ui::interaction_target_rect("git.branch.switch", &found));
		assert(ui::interaction_target_rect("git.branch.new", &found));
		assert(ui::interaction_target_rect("git.branch.row.0", &found));
		assert(ui::interaction_target_rect("git.branch.row.1", &found));
		assert(!ui::interaction_target_rect("git.panel", &found));
		assert(!ui::interaction_target_rect("git.branch", &found));
		assert(!ui::interaction_target_rect("git.refresh", &found));
		assert(!ui::interaction_target_rect("git.remote.fetch", &found));
		assert(!ui::interaction_target_rect("git.commit", &found));
		assert(!ui::interaction_target_rect("git.list", &found));
		assert(!ui::interaction_target_rect("git.row.0", &found));

		Rect modal        = panel.branch_modal_rect(&canvas);
		RLVector2 outside = { modal.x - 4.0f, modal.y + modal.height * 0.5f };
		if (outside[0] < 0.0f) outside[0] = modal.x + modal.width + 4.0f;
		ui::InteractionInput blocked = git_modal_press_at(outside[0], outside[1], 3.0);
		ui::interaction_begin_frame(blocked);
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, 98100),
			(int)ui::InteractionLayer.OVERLAY
		);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		(void)panel.update(&state, &canvas, 3.0, false, false);
		assert(panel.branch_open);
		assert(panel.branch_focus_capture != 0);
		assert(git_modal_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(!git_modal_pointer_consumed_in_layer(ui::InteractionLayer.POPUP, (int)ui::InteractionLayer.POPUP));

		ui::InteractionInput lower_dismiss = git_modal_press_at(outside[0], outside[1], 4.0);
		ui::interaction_begin_frame(lower_dismiss);
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, 98101),
			(int)ui::InteractionLayer.DOCK
		);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		(void)panel.update(&state, &canvas, 4.0, false, false);
		assert(!panel.branch_open);
		assert(panel.branch_focus_capture == 0);
		assert(ui::interaction_focus_scope() == panel.focus_capture);
		assert(ui::interaction_pointer_consumed());
		assert(git_modal_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(!git_modal_pointer_consumed_in_layer(ui::InteractionLayer.POPUP, (int)ui::InteractionLayer.POPUP));
		assert(ui::interaction_target_rect("git.panel", &found));
		assert(ui::interaction_target_rect("git.branch", &found));
		assert(!ui::interaction_target_rect("git.branch_modal", &found));

		panel.open_branch_picker(&state);
		ui::interaction_begin_frame_parked(4.5);
		(void)panel.update(&state, &canvas, 4.5, false, false);
		RLVector2 row1_point           = git_modal_target_center("git.branch.row.1");
		ui::InteractionInput row_click = git_modal_press_at(row1_point[0], row1_point[1], 5.0);
		ui::interaction_begin_frame(row_click);
		(void)panel.update(&state, &canvas, 5.0, false, false);
		assert(panel.branch_selected == 1);
		assert(ui::interaction_pointer_consumed());
		assert(git_modal_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));

		RLVector2 new_point            = git_modal_target_center("git.branch.new");
		ui::InteractionInput new_click = git_modal_press_at(new_point[0], new_point[1], 5.5);
		ui::interaction_begin_frame(new_click);
		(void)panel.update(&state, &canvas, 5.5, false, false);
		assert(panel.branch_create);
		assert(ui::interaction_target_rect("git.branch.create", &found));
		assert(ui::interaction_target_rect("git.branch.cancel", &found));
		assert(ui::interaction_target_rect("git.branch.field", &found));
		assert(!ui::interaction_target_rect("git.branch.list", &found));
		assert(!ui::interaction_target_rect("git.branch.switch", &found));
		assert(!ui::interaction_target_rect("git.branch.new", &found));
		assert(!ui::interaction_target_rect("git.branch.row.0", &found));
		assert(!ui::interaction_target_rect("git.panel", &found));

		RLVector2 cancel_point            = git_modal_target_center("git.branch.cancel");
		ui::InteractionInput cancel_click = git_modal_press_at(cancel_point[0], cancel_point[1], 6.0);
		ui::interaction_begin_frame(cancel_click);
		(void)panel.update(&state, &canvas, 6.0, false, false);
		assert(!panel.branch_create && panel.branch_open);
		assert(ui::interaction_target_rect("git.branch.new", &found));
		assert(ui::interaction_target_rect("git.branch.row.1", &found));
		assert(!ui::interaction_target_rect("git.branch.create", &found));
		assert(!ui::interaction_target_rect("git.branch.field", &found));
		assert(!ui::interaction_target_rect("git.panel", &found));

		RLVector2 new_again_point      = git_modal_target_center("git.branch.new");
		ui::InteractionInput new_again = git_modal_press_at(new_again_point[0], new_again_point[1], 6.5);
		ui::interaction_begin_frame(new_again);
		(void)panel.update(&state, &canvas, 6.5, false, false);
		assert(panel.branch_create);
		panel.branch_input_append('t');
		panel.branch_input_append('o');
		panel.branch_input_append('p');
		panel.branch_input_append('i');
		panel.branch_input_append('c');
		RLVector2 create_point            = git_modal_target_center("git.branch.create");
		ui::InteractionInput create_click = git_modal_press_at(create_point[0], create_point[1], 7.0);
		ui::interaction_begin_frame(create_click);
		(void)panel.update(&state, &canvas, 7.0, false, false);
		assert(state.busy);
		assert(state.in_flight_kind == GitRequestKind.BRANCH_CREATE);
		assert(panel.branch_input_view().compare_to("topic") == 0);
		assert(panel.branch_open);
		assert(ui::interaction_pointer_consumed());
		assert(git_modal_wait_result(&state));
		assert(!state.busy);
		panel.close_branch_modal();
		assert(panel.branch_focus_capture == 0);
		assert(ui::interaction_focus_scope() == panel.focus_capture);

		panel.open_branch_picker(&state);
		ui::interaction_begin_frame_parked(8.0);
		(void)panel.update(&state, &canvas, 8.0, false, false);
		RLVector2 switch_row_point            = git_modal_target_center("git.branch.row.1");
		ui::InteractionInput switch_row_click = git_modal_press_at(switch_row_point[0], switch_row_point[1], 8.2);
		ui::interaction_begin_frame(switch_row_click);
		(void)panel.update(&state, &canvas, 8.2, false, false);
		assert(panel.branch_selected == 1);
		RLVector2 switch_point            = git_modal_target_center("git.branch.switch");
		ui::InteractionInput switch_click = git_modal_press_at(switch_point[0], switch_point[1], 8.4);
		ui::interaction_begin_frame(switch_click);
		(void)panel.update(&state, &canvas, 8.4, false, false);
		assert(state.busy);
		assert(state.in_flight_kind == GitRequestKind.BRANCH_SWITCH);
		assert(ui::interaction_pointer_consumed());
		assert(git_modal_wait_result(&state));
		assert(!state.busy);
		panel.close_branch_modal();

		int unstaged = -1;
		for (int i = 0; i < (int)panel.rows.len(); i++)
		{
			if (panel.rows[i].kind == PanelRowKind.FILE_UNSTAGED)
			{
				unstaged = i;
				break;
			}
		}
		assert(unstaged >= 0);
		panel.selected = unstaged;
		panel.begin_discard(&state, 9.0);
		assert(panel.confirm_open && panel.confirm_row == unstaged && panel.confirm_focus_capture != 0);
		ui::interaction_begin_frame_parked(9.0);
		(void)panel.update(&state, &canvas, 9.0, false, false);
		assert(ui::interaction_target_rect("git.confirm_modal", &found));
		assert(ui::interaction_target_rect("git.confirm.discard", &found));
		assert(ui::interaction_target_rect("git.confirm.cancel", &found));
		assert(!ui::interaction_target_rect("git.panel", &found));
		assert(!ui::interaction_target_rect("git.branch", &found));
		assert(!ui::interaction_target_rect("git.row.0", &found));
		assert(!ui::interaction_target_rect("git.commit", &found));

		ulong action_revision                = state.action_revision;
		RLVector2 discard_point              = git_modal_target_center("git.confirm.discard");
		ui::InteractionInput blocked_discard = git_modal_press_at(discard_point[0], discard_point[1], 9.2);
		ui::interaction_begin_frame(blocked_discard);
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, 98102),
			(int)ui::InteractionLayer.OVERLAY
		);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		(void)panel.update(&state, &canvas, 9.2, false, false);
		assert(panel.confirm_open && panel.confirm_row == unstaged);
		assert(state.action_revision == action_revision && state.in_flight_id == 0);

		RLVector2 cancel_confirm_point = git_modal_target_center("git.confirm.cancel");
		ui::InteractionInput cancel_confirm_click = git_modal_press_at(
			cancel_confirm_point[0],
			cancel_confirm_point[1],
			9.4
		);
		ui::interaction_begin_frame(cancel_confirm_click);
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 98106),
			(int)ui::InteractionLayer.CANVAS
		);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		(void)panel.update(&state, &canvas, 9.4, false, false);
		assert(!panel.confirm_open && panel.confirm_row == -1);
		assert(panel.confirm_focus_capture == 0);
		assert(ui::interaction_focus_scope() == panel.focus_capture);
		assert(state.in_flight_id == 0);
		assert(ui::interaction_pointer_consumed());
		assert(git_modal_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(!git_modal_pointer_consumed_in_layer(ui::InteractionLayer.POPUP, (int)ui::InteractionLayer.POPUP));
		assert(ui::interaction_target_rect("git.panel", &found));
		assert(ui::interaction_target_rect("git.branch", &found));
		assert(!ui::interaction_target_rect("git.confirm_modal", &found));

		panel.begin_discard(&state, 10.0);
		ui::interaction_begin_frame_parked(10.0);
		(void)panel.update(&state, &canvas, 10.0, false, false);
		RLVector2 discard_again            = git_modal_target_center("git.confirm.discard");
		ui::InteractionInput discard_click = git_modal_press_at(discard_again[0], discard_again[1], 10.2);
		ui::interaction_begin_frame(discard_click);
		(void)panel.update(&state, &canvas, 10.2, false, false);
		assert(!panel.confirm_open && panel.confirm_row == -1);
		assert(state.busy && state.in_flight_kind == GitRequestKind.DISCARD);
		assert(ui::interaction_pointer_consumed());
		assert(ui::interaction_target_rect("git.panel", &found));
		assert(!ui::interaction_target_rect("git.confirm_modal", &found));
		assert(git_modal_wait_result(&state));
		assert(!state.busy);
	};
}