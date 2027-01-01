module yun::project @test;

import raylib6::rl;
import std::io::path;
import std::math;
import yun::canvas;
import yun::editor;
import yun::input;
import yun::test_support;
import yun::text;
import yun::ui;

fn void test_explicit_empty_selection_clears_stale_focus()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		for (int i = 0; i < 2; i++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/f%d.c3", i)
				.copy(tmem), .name = string::format(tmem, "f%d.c3", i)
					.copy(
						tmem
					), .folder = ROOT_FOLDER, .open = true, .rect = {
						.x = 100.0f + (float)i * 200.0f,
						.y = 50.0f,
						.width = 100.0f,
						.height = 80.0f,
					}, });
		}
		p.focus(1);
		assert(p.selected == 1 && p.focused == 1 && !p.selection_cleared);
		Rect out;
		assert(p.camera_target_rect(&out));
		p.clear_selection_explicit();
		assert(p.selected == -1 && p.selected_cluster == -1 && p.selection_count() == 0);
		assert(p.selection_cleared && p.focused == -1 && !p.has_selected_item());
		assert(!p.camera_target_rect(&out));
		assert(p.selected_item_rect().width == 0.0f && p.selected_item_rect().height == 0.0f);

		p.select_card(0);
		p.selection_toggle(0);
		assert(p.selected == -1 && p.selection_cleared && p.focused == -1);
		p.select_card(0);
		assert(p.select_cards_in_rect({ .x = 9000.0f, .y = 9000.0f, .width = 10.0f, .height = 10.0f }) == 0);
		assert(p.selected == -1 && p.selection_cleared && p.focused == -1);

		p.focused = 0;
		p.selection_cleared = true;
		p.selected = -1;
		p.selected_cluster = -1;
		p.selection_group.clear();
		assert(!p.camera_target_rect(&out));
		assert(p.focused_card() == null);
		p.ensure_selection();
		assert(p.selected == -1 && p.focused == -1 && p.selection_cleared);

		p.select_card(1);
		assert(p.selected == 1 && !p.selection_cleared);
		assert(p.camera_target_rect(&out));
		assert(out.x == 300.0f && out.y == 50.0f && out.width == 100.0f && out.height == 80.0f);
		p.destroy();
	};
}

fn void test_explicit_empty_selection_preserves_editor_state()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-empty-focus-buffer");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file = tmp.write_text(tmem, "a.txt", "alpha\nbeta\n");
		Project p;
		test_support::init_project(&p, tmem, tmp.path);
		int index = p.append_card((String)file, { 100.0f, 100.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		PieceTable* buffer = p.cards[index].buffer;
		History* history   = p.cards[index].history;
		assert(buffer != null && history != null);
		p.focus(index);
		p.editing = true;
		p.clear_selection_explicit();
		assert(p.selected == -1 && p.selection_cleared);
		assert(p.focused == index);
		assert(p.cards[index].buffer == buffer && p.cards[index].history == history);
		p.editing = false;
		p.focus(index);
		p.clear_selection_explicit();
		assert(p.selected == -1 && p.selection_cleared && p.focused == -1);
		assert(p.cards[index].buffer == buffer && p.cards[index].history == history);
		assert(p.cards[index].buffer.length() == 11);
		p.destroy();
	};
}

fn void test_selection_bounds_union_for_group()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		for (int i = 0; i < 3; i++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/f%d.c3", i)
				.copy(tmem), .name = string::format(tmem, "f%d.c3", i)
					.copy(
						tmem
					), .folder = ROOT_FOLDER, .open = true, .rect = {
						.x = 10.0f + (float)i * 200.0f,
						.y = 20.0f + (float)i * 50.0f,
						.width = 100.0f,
						.height = 80.0f,
					}, });
		}
		p.select_card(0);
		p.selection_add(2);
		Rect bounds = p.selection_bounds();
		assert(bounds.x == 10.0f && bounds.y == 20.0f);
		assert(bounds.width == 500.0f && bounds.height == 180.0f);
		p.select_card(1);
		bounds = p.selection_bounds();
		assert(bounds.x == 210.0f && bounds.y == 70.0f);
		assert(bounds.width == 100.0f && bounds.height == 80.0f);
		p.clear_selection_explicit();
		bounds = p.selection_bounds();
		assert(bounds.width == 0.0f && bounds.height == 0.0f);
		p.destroy();
	};
}

fn void test_multi_selection_pointer_modifiers_and_empty_click()
{
	defer input::virtual_activate(false);
	defer ui::interaction_reset();
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		for (int i = 0; i < 3; i++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/f%d.c3", i)
				.copy(tmem), .name = string::format(tmem, "f%d.c3", i)
					.copy(
						tmem
					), .folder = ROOT_FOLDER, .open = true, .rect = {
						.x = (float)i * 200.0f,
						.y = 0.0f,
						.width = 100.0f,
						.height = 100.0f,
					}, });
		}
		Canvas canvas;
		canvas.init();
		canvas.camera = {
			.offset = { 0.0f, 0.0f },
			.target = { 0.0f, 0.0f },
			.rotation = 0.0f,
			.zoom = 1.0f,
		};
		canvas.target = canvas.camera;
		canvas.pointer_over_ui = true;
		EditorMetrics metrics = editor::default_metrics();

		input::InputState previous;
		previous.reset();
		input::InputState state;
		state.reset();
		assert(state.set_key(rl::RLKeyboardKey.LEFT_SHIFT, true));
		assert(state.move_mouse(50.0f, 10.0f));
		assert(state.set_mouse_button(rl::RLMouseButton.LEFT, true));
		InputSnapshot shift_snap = input::input_snapshot_from_state(&state, &previous);
		input::virtual_begin_frame(shift_snap);
		ui::interaction_begin_frame_from_input(0.0);
		p.update(&canvas, null, false, metrics, false, null);
		assert(p.selected == 0 && p.selection_count() == 1);

		previous.reset();
		state.reset();
		assert(state.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true));
		assert(state.move_mouse(250.0f, 10.0f));
		assert(state.set_mouse_button(rl::RLMouseButton.LEFT, true));
		InputSnapshot ctrl_snap = input::input_snapshot_from_state(&state, &previous);
		input::virtual_begin_frame(ctrl_snap);
		ui::interaction_begin_frame_from_input(0.0);
		p.update(&canvas, null, false, metrics, false, null);
		assert(p.selected == 0 && p.selection_count() == 2 && p.is_card_selected(1));

		previous.reset();
		state.reset();
		assert(state.set_key(rl::RLKeyboardKey.LEFT_SHIFT, true));
		assert(state.move_mouse(250.0f, 10.0f));
		assert(state.set_mouse_button(rl::RLMouseButton.LEFT, true));
		InputSnapshot toggle_snap = input::input_snapshot_from_state(&state, &previous);
		input::virtual_begin_frame(toggle_snap);
		ui::interaction_begin_frame_from_input(0.0);
		p.update(&canvas, null, false, metrics, false, null);
		assert(p.selected == 0 && p.selection_count() == 1 && !p.is_card_selected(1));

		previous.reset();
		state.reset();
		assert(state.move_mouse(600.0f, 500.0f));
		assert(state.set_mouse_button(rl::RLMouseButton.LEFT, true));
		input::InputSnapshot empty_snap = input::input_snapshot_from_state(&state, &previous);
		input::virtual_begin_frame(empty_snap);
		ui::interaction_begin_frame_from_input(0.0);
		p.update(&canvas, null, false, metrics, false, null);
		assert(p.selected == -1 && p.selection_count() == 0 && p.selection_cleared);
		p.ensure_selection();
		assert(p.selected == -1 && p.selection_count() == 0 && p.selection_cleared);

		previous.reset();
		state.reset();
		assert(state.move_mouse(50.0f, 10.0f));
		assert(state.set_mouse_button(rl::RLMouseButton.LEFT, true));
		InputSnapshot select_snap = input::input_snapshot_from_state(&state, &previous);
		input::virtual_begin_frame(select_snap);
		ui::interaction_begin_frame_from_input(0.0);
		p.update(&canvas, null, false, metrics, false, null);
		assert(p.selected == 0 && p.selection_count() == 1 && !p.selection_cleared);
		p.destroy();
	};
}
fn void test_project_pointer_uses_interaction_context_and_capture()
{
	defer ui::interaction_reset();
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		p.cards.push(
			{
				.path = (Path)"/root/a.c3".copy(tmem),
				.name = "a.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.open = true,
				.rect = { .x = 100.0f, .y = 100.0f, .width = 200.0f, .height = 150.0f },
			}
		);
		p.ensure_grid();
		p.content_bounds_valid = true;
		Canvas canvas;
		canvas.init();
		canvas.camera = {
			.offset = { 0.0f, 0.0f },
			.target = { 0.0f, 0.0f },
			.rotation = 0.0f,
			.zoom = 1.0f,
		};
		canvas.target = canvas.camera;
		EditorMetrics metrics = editor::default_metrics();

		ui::InteractionInput blocked_in = ui::interaction_input({ 150.0f, 110.0f }, 1.0);
		blocked_in.set_button(rl::RLMouseButton.LEFT, true, true, false);
		ui::interaction_begin_frame(blocked_in);
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 9),
			(int)ui::InteractionLayer.POPUP
		);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		p.update(&canvas, null, false, metrics, false, null);
		assert(p.selected == -1 && !p.drag_card && p.hover_card == -1);
		assert(ui::interaction_pointer_capture() == 0);

		ui::InteractionInput press_in = ui::interaction_input({ 150.0f, 110.0f }, 2.0);
		press_in.set_button(rl::RLMouseButton.LEFT, true, true, false);
		ui::interaction_begin_frame(press_in);
		p.update(&canvas, null, false, metrics, false, null);
		assert(p.selected == 0 && p.drag_card);
		assert(ui::interaction_pointer_captured_by(project_card_widget(0)));
		assert(ui::interaction_press_origin() == project_card_widget(0));
		assert(ui::interaction_focused() == project_card_widget(0));
		assert(ui::interaction_hovered() == project_card_widget(0));
		assert(ui::interaction_pointer_consumed());
		assert(ui::interaction_widget_name(project_card_widget(0)).compare_to("canvas.card.0") == 0);

		ui::InteractionInput move_in = ui::interaction_input({ 170.0f, 140.0f }, 3.0);
		move_in.delta = { 20.0f, 30.0f };
		move_in.set_button(rl::RLMouseButton.LEFT, true, false, false);
		ui::interaction_begin_frame(move_in);
		p.update(&canvas, null, false, metrics, false, null);
		assert(p.drag_card && ui::interaction_drag_active(project_card_widget(0)));

		ui::InteractionInput up_in = ui::interaction_input({ 170.0f, 140.0f }, 4.0);
		up_in.set_button(rl::RLMouseButton.LEFT, false, false, true);
		ui::interaction_begin_frame(up_in);
		p.update(&canvas, null, false, metrics, false, null);
		assert(!p.drag_card && ui::interaction_pointer_capture() == 0);
		p.destroy();
	};
}