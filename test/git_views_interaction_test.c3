module yun::git @test;

import raylib6::rl;
import std::io::path;
import std::math::geometry;
import yun::canvas;
import yun::input;
import yun::test_support;
import yun::ui;

macro bool git_view_pointer_consumed_in_layer(layer, order)
{
	ui::interaction_push_layer(ui::interaction_widget_id((uint)layer, 98002), order);
	bool result = ui::interaction_pointer_consumed();
	ui::interaction_pop_layer();
	return result;
}

macro ui::InteractionInput git_view_press_at(x, y, now)
{
	ui::InteractionInput input = ui::interaction_input({ x, y }, now);
	input.set_button(rl::RLMouseButton.LEFT, true, true, false);
	return input;
}

fn void test_git_diff_view_interaction_focus_clip_and_wheel()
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
		String diff_text = "diff --git a/file.c3 b/file.c3\n"
			"--- a/file.c3\n"
			"+++ b/file.c3\n"
			"@@ -1,1 +1,41 @@\n"
			"-old\n";
		for (int i = 0; i < 40; i++) diff_text = string::format(tmem, "%s+line %02d\n", diff_text, (long)i);
		State state;
		state.init(mem);
		defer state.destroy();
		state.diff.valid = true;
		state.diff.exit_code = 0;
		state.diff.output = diff_text.copy(mem);
		state.diff_revision = 1;
		DiffView view;
		view.init(mem);
		defer view.destroy();
		canvas::Canvas canvas = { };
		ui::WidgetId prior    = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 71);
		ui::interaction_focus_set(prior);
		assert(view.sync(&state));
		assert(view.open);
		assert(view.focus_capture != 0);
		ui::interaction_begin_frame_parked(1.0);
		view.update(&state, &canvas, 1.0);
		Rect found;
		assert(ui::interaction_target_rect("git.diff", &found));
		assert(ui::interaction_target_rect("git.diff.row.0", &found));
		Rect body                  = view.body_rect(&canvas);
		RLVector2 body_point       = { body.x + body.width * 0.5f, body.y + body.height * 0.5f };
		ui::InteractionInput wheel = ui::interaction_input(body_point, 2.0);
		wheel.wheel_y = -5.0f;
		ui::interaction_begin_frame(wheel);
		view.update(&state, &canvas, 2.0);
		assert(view.scroll > 0);
		assert(!ui::interaction_target_rect("git.diff.row.0", &found));
		int scrolled = view.scroll;
		view.scroll = 0;
		ui::InteractionInput clipped_wheel = ui::interaction_input(body_point, 3.0);
		clipped_wheel.wheel_y = -5.0f;
		ui::interaction_begin_frame(clipped_wheel);
		ui::interaction_push_clip({ .x = body.x, .y = body.y, .width = 4.0f, .height = body.height });
		view.update(&state, &canvas, 3.0);
		ui::interaction_pop_clip();
		assert(view.scroll == 0);
		view.scroll = scrolled;
		ui::InteractionInput canvas_press = git_view_press_at(body_point[0], body_point[1], 3.5);
		ui::interaction_begin_frame(canvas_press);
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 98110),
			(int)ui::InteractionLayer.CANVAS
		);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		view.update(&state, &canvas, 3.5);
		assert(view.open);
		assert(ui::interaction_pointer_consumed());
		assert(git_view_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(!git_view_pointer_consumed_in_layer(ui::InteractionLayer.POPUP, (int)ui::InteractionLayer.POPUP));
		ui::InteractionInput press = git_view_press_at(body_point[0], body_point[1], 4.0);
		ui::interaction_begin_frame(press);
		view.update(&state, &canvas, 4.0);
		assert(view.open);
		assert(ui::interaction_pointer_consumed());
		assert(git_view_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(git_view_pointer_consumed_in_layer(ui::InteractionLayer.CANVAS, (int)ui::InteractionLayer.CANVAS));
		assert(!git_view_pointer_consumed_in_layer(ui::InteractionLayer.POPUP, (int)ui::InteractionLayer.POPUP));
		ui::InteractionInput blocked = git_view_press_at(0.0f, 0.0f, 5.0);
		ui::interaction_begin_frame(blocked);
		ui::interaction_push_layer(ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 77), 4);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		view.update(&state, &canvas, 5.0);
		assert(view.open);
		assert(git_view_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(!git_view_pointer_consumed_in_layer(ui::InteractionLayer.TOOLTIP, (int)ui::InteractionLayer.TOOLTIP));
		test_support::input_press_key(rl::RLKeyboardKey.ESCAPE);
		ui::InteractionInput esc_click = git_view_press_at(body_point[0], body_point[1], 6.0);
		ui::interaction_begin_frame(esc_click);
		view.update(&state, &canvas, 6.0);
		input::virtual_activate(false);
		assert(!view.open);
		assert(view.focus_capture == 0);
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);
		assert(!ui::interaction_target_rect("git.diff", &found));
		assert(ui::interaction_pointer_consumed());
		assert(git_view_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(!git_view_pointer_consumed_in_layer(ui::InteractionLayer.POPUP, (int)ui::InteractionLayer.POPUP));

		ui::interaction_focus_set(prior);
		state.diff.valid = true;
		state.diff.exit_code = 0;
		state.diff.output = diff_text.copy(mem);
		state.diff_revision++;
		assert(view.sync(&state));
		assert(view.open && view.focus_capture != 0);
		ui::InteractionScope outer_scope = ui::interaction_focus_capture_overlay();
		assert(outer_scope != 0 && ui::interaction_focus_scope() == outer_scope);
		view.close();
		assert(view.focus_capture == 0);
		assert(ui::interaction_focus_scope() == outer_scope);
		assert(ui::interaction_focused() == 0);
		assert(!ui::interaction_target_rect("git.diff", &found));
		ui::interaction_focus_release(outer_scope);
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);
	};
}

fn void test_git_conflict_view_interaction_buttons_focus_and_empty_state()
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
		test_support::TempDir tmp = test_support::temp_dir(tmem, "git-conflict-interaction");
		defer test_support::temp_dir_cleanup(&tmp);
		Path conflict_path = tmp.write_text(
			tmem,
			"conflict.txt",
			"before\n<<<<<<< HEAD\nours\n=======\ntheirs\n>>>>>>> feature\nafter\n"
		);
		Path plain_path = tmp.write_text(tmem, "plain.txt", "no conflict\n");
		State state;
		state.init(mem);
		defer state.destroy();
		canvas::Canvas canvas = { };
		ui::WidgetId prior    = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 72);
		ui::interaction_focus_set(prior);
		ConflictView view;
		view.init(mem);
		view.open_file("conflict.txt", (String)conflict_path);
		assert(view.open && view.focus_capture != 0);
		ui::interaction_begin_frame_parked(1.0);
		view.update(&state, &canvas, 1.0);
		Rect found;
		assert(ui::interaction_target_rect("git.conflict", &found));
		assert(ui::interaction_target_rect("git.conflict.current", &found));
		Rect panel   = view.panel_rect(&canvas);
		Rect current = git_conflict_button_rect(panel, 0);
		RLVector2 current_point = {
			current.x + current.width * 0.5f,
			current.y + current.height * 0.5f,
		};
		ui::InteractionInput press = git_view_press_at(current_point[0], current_point[1], 2.0);
		ui::interaction_begin_frame(press);
		ui::reset_cursor();
		view.update(&state, &canvas, 2.0);
		assert(view.choices.get(0) == ConflictChoice.CURRENT);
		assert(ui::interaction_is_hovered(git_conflict_button_widget(0)));
		assert(ui::interaction_is_pressed(git_conflict_button_widget(0)));
		assert(ui::interaction_pointer_consumed());
		assert(git_view_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(!git_view_pointer_consumed_in_layer(ui::InteractionLayer.TOOLTIP, (int)ui::InteractionLayer.TOOLTIP));
		Rect incoming = git_conflict_button_rect(panel, 1);
		RLVector2 incoming_point = {
			incoming.x + incoming.width * 0.5f,
			incoming.y + incoming.height * 0.5f,
		};
		ui::InteractionInput blocked = git_view_press_at(incoming_point[0], incoming_point[1], 3.0);
		ui::interaction_begin_frame(blocked);
		ui::interaction_push_layer(ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 88), 4);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		view.update(&state, &canvas, 3.0);
		assert(view.choices.get(0) == ConflictChoice.CURRENT);
		ui::InteractionInput incoming_press = git_view_press_at(incoming_point[0], incoming_point[1], 4.0);
		ui::interaction_begin_frame(incoming_press);
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 98120),
			(int)ui::InteractionLayer.CANVAS
		);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		view.update(&state, &canvas, 4.0);
		assert(view.choices.get(0) == ConflictChoice.INCOMING);
		assert(ui::interaction_pointer_consumed());
		assert(git_view_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(!git_view_pointer_consumed_in_layer(ui::InteractionLayer.POPUP, (int)ui::InteractionLayer.POPUP));
		RLVector2 outside = { panel.x - 8.0f, panel.y + panel.height * 0.5f };
		if (outside[0] < 0.0f) outside[0] = panel.x + panel.width + 8.0f;
		ui::InteractionInput outside_press = git_view_press_at(outside[0], outside[1], 5.0);
		ui::interaction_begin_frame(outside_press);
		view.update(&state, &canvas, 5.0);
		assert(view.open);
		assert(ui::interaction_pointer_consumed());

		test_support::input_press_key(rl::RLKeyboardKey.A);
		ui::interaction_begin_frame_parked(6.0);
		view.update(&state, &canvas, 6.0);
		assert(view.confirm_abort);
		assert(view.abort_focus_capture != 0);
		assert(ui::interaction_focus_scope() == view.abort_focus_capture);
		assert(ui::interaction_target_rect("git.conflict.abort_modal", &found));
		assert(!ui::interaction_target_rect("git.conflict", &found));
		assert(!ui::interaction_target_rect("git.conflict.current", &found));
		assert(!ui::interaction_target_rect("git.conflict.incoming", &found));
		assert(!ui::interaction_target_rect("git.conflict.both", &found));
		input::virtual_activate(false);
		test_support::input_press_key(rl::RLKeyboardKey.ESCAPE);
		ui::InteractionInput abort_esc = git_view_press_at(current_point[0], current_point[1], 7.0);
		ui::interaction_begin_frame(abort_esc);
		view.update(&state, &canvas, 7.0);
		input::virtual_activate(false);
		assert(!view.confirm_abort);
		assert(view.abort_focus_capture == 0);
		assert(ui::interaction_focus_scope() == view.focus_capture);
		assert(ui::interaction_focused() == 0);
		assert(view.open);
		assert(view.choices.get(0) == ConflictChoice.INCOMING);
		assert(ui::interaction_pointer_consumed());
		assert(git_view_pointer_consumed_in_layer(ui::InteractionLayer.POPUP, (int)ui::InteractionLayer.POPUP));
		assert(git_view_pointer_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));
		assert(!git_view_pointer_consumed_in_layer(ui::InteractionLayer.TOOLTIP, (int)ui::InteractionLayer.TOOLTIP));
		assert(ui::interaction_target_rect("git.conflict", &found));
		assert(ui::interaction_target_rect("git.conflict.current", &found));
		assert(!ui::interaction_target_rect("git.conflict.abort_modal", &found));
		test_support::input_press_key(rl::RLKeyboardKey.ESCAPE);
		ui::interaction_begin_frame_parked(8.0);
		view.update(&state, &canvas, 8.0);
		input::virtual_activate(false);
		assert(!view.open);
		assert(view.focus_capture == 0);
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);
		assert(!ui::interaction_target_rect("git.conflict", &found));
		view.destroy();

		ui::interaction_focus_set(prior);
		ConflictView nested;
		nested.init(mem);
		nested.open_file("conflict.txt", (String)conflict_path);
		ui::interaction_begin_frame_parked(9.0);
		nested.update(&state, &canvas, 9.0);
		test_support::input_press_key(rl::RLKeyboardKey.A);
		ui::interaction_begin_frame_parked(10.0);
		nested.update(&state, &canvas, 10.0);
		input::virtual_activate(false);
		assert(nested.abort_focus_capture != 0);
		assert(ui::interaction_focus_scope() == nested.abort_focus_capture);
		nested.destroy();
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);
		assert(nested.focus_capture == 0 && nested.abort_focus_capture == 0);

		ui::interaction_focus_set(prior);
		ConflictView empty_view;
		empty_view.init(mem);
		empty_view.open_file("plain.txt", (String)plain_path);
		ui::interaction_begin_frame_parked(11.0);
		empty_view.update(&state, &canvas, 11.0);
		assert(empty_view.blocks.len() == 0);
		assert(empty_view.error.len > 0);
		assert(ui::interaction_target_rect("git.conflict", &found));
		assert(!ui::interaction_target_rect("git.conflict.current", &found));
		ui::InteractionInput empty_press = git_view_press_at(outside[0], outside[1], 12.0);
		ui::interaction_begin_frame(empty_press);
		empty_view.update(&state, &canvas, 12.0);
		assert(ui::interaction_pointer_consumed());
		empty_view.destroy();
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);

		ui::interaction_focus_set(prior);
		ConflictView buried;
		buried.init(mem);
		buried.open_file("conflict.txt", (String)conflict_path);
		assert(buried.focus_capture != 0);
		ui::InteractionScope outer_scope = ui::interaction_focus_capture_overlay();
		assert(outer_scope != 0 && ui::interaction_focus_scope() == outer_scope);
		buried.destroy();
		assert(buried.focus_capture == 0 && buried.abort_focus_capture == 0);
		assert(ui::interaction_focus_scope() == outer_scope);
		assert(ui::interaction_focused() == 0);
		assert(!ui::interaction_target_rect("git.conflict", &found));
		ui::interaction_focus_release(outer_scope);
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);
	};
}