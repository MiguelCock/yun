module yun::project @test;

import raylib6::rl;
import std::io::path;
import std::math;
import yun::canvas;
import yun::card;
import yun::editor;
import yun::skin;
import yun::test_support;
import yun::text;
import yun::ui;

fn void test_grab_discrete_grid_steps()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.cards.push(
			{
				.path = (Path)"/root/a.c3".copy(tmem),
				.name = "a.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f },
			}
		);
		p.selected = 0;
		p.begin_grab();
		p.apply_grab_delta({ 64.0f, 0.0f }, 64.0f);
		assert(p.cards[0].rect.x == 64.0f);
		p.apply_grab_delta({ 64.0f, 0.0f }, 64.0f);
		assert(p.cards[0].rect.x == 128.0f);
		p.apply_grab_delta({ 0.0f, -64.0f }, 64.0f);
		assert(p.cards[0].rect.y == -64.0f);
	};
}

fn void test_grab_move_selected()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int sub = p.add_folder("/root/sub", ROOT_FOLDER);
		p.cards.push(
			{
				.path = (Path)"/root/a.c3".copy(tmem),
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f },
				.folder = ROOT_FOLDER,
				.open = true,
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/sub/b.c3".copy(tmem),
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f },
				.folder = sub,
				.open = true,
			}
		);

		// moving a card keeps its folder membership
		p.select_card(0);
		float x0 = p.cards[0].rect.x;
		float y0 = p.cards[0].rect.y;
		p.move_selected({ 200.0f, 0.0f });
		assert(p.cards[0].rect.x == x0 + 200.0f);
		assert(p.cards[0].rect.y == y0);
		assert(p.cards[0].folder == ROOT_FOLDER);

		// moving a folder moves its contents
		p.select_folder(sub);
		float bx = p.cards[1].rect.x;
		p.move_selected({ 0.0f, 120.0f });
		assert(p.cards[1].rect.x == bx);
		assert(p.cards[1].rect.y == 120.0f);
	};
}

fn void test_minimize_selected_card()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		p.cards.push(
			{
				.path = (Path)"/root/a.c3".copy(tmem),
				.rect = { .x = 10.0f, .y = 20.0f, .width = 900.0f, .height = 800.0f },
				.folder = ROOT_FOLDER,
				.open = true,
			}
		);
		EditorMetrics metrics = {
			.char_width = 8.0f,
			.line_height = 16.0f,
			.padding_x = 8.0f,
			.padding_y = 8.0f,
			.font_size = 16.0f,
		};

		p.select_card(0);
		p.minimize_selected(metrics);
		assert(p.cards[0].rect.x == 10.0f && p.cards[0].rect.y == 20.0f);
		assert(p.cards[0].rect.width == editor::min_card_width(metrics));
		assert(p.cards[0].rect.height == editor::min_card_height(metrics));
	};
}

fn void test_new_card_uses_resize_minimum()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		EditorMetrics metrics = {
			.char_width = 8.0f,
			.line_height = 16.0f,
			.padding_x = 8.0f,
			.padding_y = 8.0f,
			.font_size = 16.0f,
		};
		p.set_editor_metrics(metrics);

		RLVector2 center = { 100.0f, 200.0f };
		int index        = p.append_card("/root/new.c3", center);
		float width      = editor::min_card_width(metrics);
		float height     = editor::min_card_height(metrics);
		assert(p.cards[index].rect.x == center[0] - width / 2.0f);
		assert(p.cards[index].rect.y == center[1] - height / 2.0f);
		assert(p.cards[index].rect.width == width);
		assert(p.cards[index].rect.height == height);

		p.cards[index].resize_from(3, { 0.0f, 0.0f }, width, height);
		assert(p.cards[index].rect.width == width);
		p.cards[index].resize_from(3, { -500.0f, 0.0f }, width, height);
		assert(p.cards[index].rect.width == width);
		p.cards[index].resize_from(5, { 0.0f, -500.0f }, width, height);
		assert(p.cards[index].rect.height == height);
	};
}

fn void test_focus_mode_restores_rect_and_camera()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-focus");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		(void)tmp.write_text(tmem, "a.c3", "fn int main() { return 0; }\n");
		(void)tmp.write_text(tmem, "b.c3", "fn int main() { return 0; }\n");

		Project p;
		p.init(tmem);
		assert(p.open((String)dir));
		assert(p.cards.len() == 2);

		Canvas canvas;
		canvas.init();
		canvas.camera.zoom = 2.0f;
		canvas.camera.target = { 40.0f, 30.0f };
		canvas.target = canvas.camera;

		Rect saved  = p.cards[0].rect;
		Rect saved2 = p.cards[1].rect;
		assert(p.focused == -1);
		assert(p.begin_focus(0, &canvas));
		assert(p.focus_card == 0);
		assert(p.focused == 0);
		assert(p.cards[0].buffer != null);
		assert(p.cards[0].rect.width != saved.width);

		assert(p.refocus(1, &canvas));
		assert(p.focus_card == 1);
		assert(p.focused == 1);
		assert(p.selected == 1);
		assert(p.cards[0].rect.x == saved.x && p.cards[0].rect.y == saved.y);
		assert(p.cards[0].rect.width == saved.width && p.cards[0].rect.height == saved.height);

		p.end_focus(&canvas);
		assert(p.focus_card == -1);
		assert(p.focused == -1);
		assert(p.cards[1].rect.x == saved2.x && p.cards[1].rect.y == saved2.y);
		assert(p.cards[1].rect.width == saved2.width && p.cards[1].rect.height == saved2.height);
		assert(canvas.camera.zoom == 2.0f);
		assert(canvas.camera.target[0] == 40.0f && canvas.camera.target[1] == 30.0f);

		p.focused = 0;
		p.selected = 0;
		assert(p.begin_focus(0, &canvas));
		assert(p.refocus(1, &canvas));
		p.end_focus(&canvas);
		assert(p.focused == 1);
		assert(p.selected == 1);
		assert(p.cards[1].rect.x == saved2.x && p.cards[1].rect.y == saved2.y);
	};
}

fn void test_focus_syncs_selection()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.cards.push({ .path = (Path)"/root/a.c3".copy(tmem), .name = "a.c3".copy(tmem), .folder = ROOT_FOLDER });
		p.cards.push({ .path = (Path)"/root/b.c3".copy(tmem), .name = "b.c3".copy(tmem), .folder = ROOT_FOLDER });
		p.focused = 1;
		p.selected = 0;
		p.selected_cluster = 0;

		int index = p.focus(0);
		assert(index == 0);
		assert(p.focused == 0);
		assert(p.selected == 0);
		assert(p.selected_cluster == -1);
		assert(p.cards[0].name.compare_to("a.c3") == 0);
	};
}

fn void test_focus_same_card_syncs_selection()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.cards.push({ .path = (Path)"/root/a.c3".copy(tmem), .name = "a.c3".copy(tmem), .folder = ROOT_FOLDER });
		p.cards.push({ .path = (Path)"/root/b.c3".copy(tmem), .name = "b.c3".copy(tmem), .folder = ROOT_FOLDER });
		p.focused = 0;
		p.selected = 1;
		p.selected_cluster = 0;

		assert(p.focus(0) == 0);
		assert(p.focused == 0);
		assert(p.selected == 0);
		assert(p.selected_cluster == -1);
	};
}

fn void test_nav_selection_keeps_focused_card()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.cards.push({ .path = (Path)"/root/a.c3".copy(tmem), .name = "a.c3".copy(tmem), .folder = ROOT_FOLDER });
		p.cards.push({ .path = (Path)"/root/b.c3".copy(tmem), .name = "b.c3".copy(tmem), .folder = ROOT_FOLDER });
		p.focused = 1;

		p.select_card(0);
		assert(p.selected == 0);
		assert(p.focused == 1);
	};
}

fn void test_snap_selected_to_grid()
{
	@pool()
	{
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		canvas::CanvasSettings enabled = canvas::settings();
		enabled.snap_to_grid = true;
		enabled.snap_step = 64.0f;
		canvas::set_settings(enabled);

		Project p;
		p.init(tmem);
		p.cards.push(
			{
				.path = (Path)"/root/a.c3".copy(tmem),
				.name = "a.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.rect = { .x = 13.0f, .y = 29.0f, .width = 100.0f, .height = 80.0f },
			}
		);
		p.selected = 0;
		p.snap_selected_to_grid(1.0f);
		assert(p.cards[0].rect.x == 0.0f);
		assert(p.cards[0].rect.y == 0.0f);
	};
}

fn void test_shift_line_selection()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		PieceTable* table = alloc::new(tmem, PieceTable);
		(void)table.init_from_buffer(tmem, "abc\ndef\nghi");
		History* history = alloc::new(tmem, History);
		history.init(tmem);
		p.cards.push(
			{
				.path = (Path)"/root/shift_select.c3".copy(tmem),
				.name = "shift_select.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.open = true,
				.rect = { .x = 0.0f, .y = 0.0f, .width = 400.0f, .height = 300.0f },
				.buffer = table,
				.history = history,
			}
		);
		p.focused = 0;
		FileCard* card = &p.cards[0];
		card.cursor = 1;
		card.selection_anchor = 1;
		card.preferred_column = 1;

		EditorMetrics metrics = {
			.char_width = 8.0f,
			.line_height = 16.0f,
			.padding_x = 4.0f,
			.padding_y = 4.0f,
			.font_size = 16.0f,
		};

		p.editor_move_select(EditorMove.DOWN, metrics, true);
		assert(card.cursor == 5 && card.selection_anchor == 1);
		p.editor_move_select(EditorMove.DOWN, metrics, true);
		assert(card.cursor == 9 && card.selection_anchor == 1);
		p.editor_move_select(EditorMove.UP, metrics, true);
		assert(card.cursor == 5 && card.selection_anchor == 1);
		p.editor_move_select(EditorMove.UP, metrics, true);
		assert(card.cursor == 1 && card.selection_anchor == 1);
		assert(!editor::has_selection(card.selection_anchor, card.cursor));

		p.editor_move_select(EditorMove.LINE_END, metrics, true);
		assert(card.cursor == 3 && card.selection_anchor == 1);
	};
}

fn void test_keyboard_grab_snapping()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.cards.push(
			{
				.path = (Path)"/root/a.c3".copy(tmem),
				.name = "a.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.rect = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 80.0f },
			}
		);
		p.selected = 0;
		p.begin_grab();
		assert(p.grab_accum[0] == 10.0f && p.grab_accum[1] == 20.0f);
		assert(!p.grab_moved);
		assert(p.cards[0].rect.x == 10.0f && p.cards[0].rect.y == 20.0f);

		p.apply_grab_delta({ 10.0f, 10.0f }, 64.0f);
		assert(p.cards[0].rect.x == 0.0f && p.cards[0].rect.y == 0.0f);
		assert(p.grab_accum[0] == 10.0f && p.grab_accum[1] == 10.0f);
		assert(p.grab_moved);

		p.apply_grab_delta({ 40.0f, 40.0f }, 64.0f);
		assert(p.cards[0].rect.x == 64.0f && p.cards[0].rect.y == 64.0f);
		assert(p.grab_accum[0] == 50.0f && p.grab_accum[1] == 50.0f);

		p.apply_grab_delta({ 1.0f, 1.0f }, 0.0f);
		assert(p.cards[0].rect.x == 51.0f && p.cards[0].rect.y == 51.0f);
	};
}

fn void test_discard_ephemeral_keeps_bounds_when_empty()
{
	@pool()
	{
		project::Project p;
		p.init(mem);
		if (p.root.len) p.root.free(mem);
		p.root = (Path)"/root".copy(mem);
		int folder = p.add_folder("/root/src", project::ROOT_FOLDER);
		(void)p.append_card("/root/src/a.c3", { 0.0f, 0.0f });
		p.grid_dirty = false;
		p.folders[folder].bounds_valid = true;

		p.discard_ephemeral(-1);
		assert(!p.grid_dirty);
		assert(p.folders[folder].bounds_valid);

		p.destroy();
	};
}

fn void test_camera_target_and_crosshair_resolution()
{
	test_support::reset_skin(tmem);
	defer skin::shutdown();
	@pool()
	{
		Project p;
		p.init(tmem);
		defer p.destroy();
		p.root = (Path)"/root".copy(tmem);
		int a = p.append_card("/root/a.c3", { 100.0f, 100.0f });
		int b = p.append_card("/root/b.c3", { 600.0f, 100.0f });
		p.cards[a].rect = { .x = 100.0f, .y = 100.0f, .width = 200.0f, .height = 160.0f };
		p.cards[b].rect = { .x = 600.0f, .y = 100.0f, .width = 200.0f, .height = 160.0f };
		p.selected = a;
		p.selected_cluster = -1;
		Rect out;
		assert(p.camera_target_rect(&out));
		assert(out.x == 100.0f && out.y == 100.0f && out.height == 160.0f);

		p.cards[a].open = false;
		assert(p.camera_target_rect(&out));
		assert(out.height == ui::pxf(skin::closed_height()));
		p.cards[a].open = true;

		p.editing = true;
		p.focused = b;
		assert(p.camera_target_rect(&out));
		assert(out.x == 600.0f);
		p.editing = false;

		int folder = p.add_folder("/root/sub", ROOT_FOLDER);
		p.folders[folder].collapsed = true;
		p.folders[folder].body = { .x = 900.0f, .y = 300.0f, .width = 220.0f, .height = 140.0f };
		p.selected_cluster = folder;
		p.selected = -1;
		assert(p.camera_target_rect(&out));
		assert(out.x == 900.0f && out.y == 300.0f && out.width == 220.0f && out.height == 140.0f);

		p.focus_card = a;
		assert(!p.camera_target_rect(&out));
		p.focus_card = -1;
		p.selected_cluster = -1;
		p.selected = -1;
		p.focused = -1;

		p.invalidate_bounds();
		p.ensure_folder_bounds();
		p.ensure_grid();
		bool is_folder =  true;
		int index      = -1;
		assert(p.camera_crosshair_target({ 200.0f, 180.0f }, &is_folder, &index));
		assert(!is_folder && index == a);
		assert(p.camera_crosshair_target({ 1000.0f, 360.0f }, &is_folder, &index));
		assert(is_folder && index == folder);
		assert(!p.camera_crosshair_target({ 300.0f, 360.0f }, &is_folder, &index));
	};
}