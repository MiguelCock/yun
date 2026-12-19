module yun @test;

import std::io::path;
import std::math::geometry;
import yun::canvas;
import yun::card;
import yun::context;
import yun::editor;
import yun::keymap;
import yun::menu;
import yun::project;
import yun::test_support;

fn void test_navigate_to_location_reveals_collapsed_folder_and_selects_target()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "navigation-reveal");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root_file   = tmp.write_text(tmem, ".gitignore", "ignored\n");
		Path target_file = tmp.write_text(tmem, "src/target.c3", "fn void first() {}\nfn void target() {}\n");

		project::Project p;
		p.init(tmem);
		defer p.destroy();
		editor::EditorMetrics metrics = editor::default_metrics();
		p.set_editor_metrics(metrics);
		assert(p.open((String)tmp.path));
		int target = p.find_card((String)target_file);
		assert(target >= 0);
		int root_card = p.find_card((String)root_file);
		assert(root_card >= 0);
		assert(p.cards[target].folder >= 0);
		assert(p.folders[p.cards[target].folder].collapsed);
		assert(!p.card_visible(target));
		p.focus(root_card);

		canvas::Canvas canvas = { };
		canvas.init();
		navigate_to_location(&p, &canvas, metrics, (String)target_file, 1, 0);
		assert(p.focused == target && p.selected == target);
		assert(p.current_folder == p.cards[target].folder);
		assert(!p.folders[p.cards[target].folder].collapsed);
		assert(p.card_visible(target));
		assert(p.cards[target].open);
		assert(p.cards[target].buffer != null);
		assert(p.jump_path.compare_to((String)target_file) == 0);
		assert(p.jump_line == 1);
		p.ensure_selection();
		assert(p.focused == target && p.selected == target);
	};
}

fn void test_explicit_empty_selection_blocks_ghost_focus_fallbacks()
{
	defer test_support::reset_editor();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "navigation-empty-focus");
		defer test_support::temp_dir_cleanup(&tmp);
		Path a = tmp.write_text(tmem, "a.txt", "alpha\n");
		Path b = tmp.write_text(tmem, "b.txt", "beta\n");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		int ia = p.append_card((String)a, { 100.0f, 100.0f });
		int ib = p.append_card((String)b, { 300.0f, 100.0f });
		p.cards[ia].rect = { .x = 100.0f, .y = 100.0f, .width = 100.0f, .height = 80.0f };
		p.cards[ib].rect = { .x = 300.0f, .y = 100.0f, .width = 100.0f, .height = 80.0f };
		editor::ensure_buffer(&p.cards[ib], p.allocator);
		PieceTable* buffer = p.cards[ib].buffer;
		History* history   = p.cards[ib].history;
		assert(buffer != null && history != null);
		p.focus(ib);
		assert(p.selected == ib && p.focused == ib);
		assert(has_focused_buffer(&p));
		assert(target_card_index(&p) == ib);
		assert(focus_mode_target(&p, UiMode.MOVE) == ib);
		Rect out;
		assert(p.camera_target_rect(&out) && out.x == 300.0f);
		editor::EditorMetrics metrics = editor::default_metrics();
		p.set_editor_metrics(metrics);
		canvas::Canvas canvas = { };
		canvas.init();

		p.clear_selection_explicit();
		assert(p.selected == -1 && p.focused == -1 && p.selection_count() == 0);
		assert(p.selection_cleared && !p.has_selected_item());
		assert(!p.camera_target_rect(&out));
		assert(!has_focused_buffer(&p));
		assert(target_card_index(&p) == -1);
		assert(focus_mode_target(&p, UiMode.MOVE) == -1);
		assert(focus_mode_target(&p, UiMode.EDIT) == -1);
		assert(p.cards[ib].buffer == buffer && p.cards[ib].history == history);

		UiMode mode = UiMode.MOVE;
		int grace   = 0;
		enter_edit_mode(&p, &canvas, metrics, &mode, &grace);
		assert(mode == UiMode.MOVE && p.selected == -1 && p.focused == -1 && grace == 0);

		p.focused = ib;
		p.selection_cleared = true;
		p.selected = -1;
		p.selected_cluster = -1;
		p.selection_group.clear();
		assert(!has_focused_buffer(&p));
		assert(target_card_index(&p) == -1);
		assert(focus_mode_target(&p, UiMode.MOVE) == -1);
		assert(focus_mode_target(&p, UiMode.EDIT) == -1);
		assert(!p.camera_target_rect(&out));
		mode = UiMode.MOVE;
		grace = 0;
		enter_edit_mode(&p, &canvas, metrics, &mode, &grace);
		assert(mode == UiMode.MOVE && p.selected == -1 && grace == 0);
		p.ensure_selection();
		assert(p.selected == -1 && p.focused == -1 && p.selection_cleared);

		p.select_card(ib);
		assert(p.selected == ib && !p.selection_cleared);
		assert(target_card_index(&p) == ib);
		assert(focus_mode_target(&p, UiMode.MOVE) == ib);
		assert(p.camera_target_rect(&out) && out.x == 300.0f);
		mode = UiMode.MOVE;
		grace = 0;
		enter_edit_mode(&p, &canvas, metrics, &mode, &grace);
		assert(mode == UiMode.EDIT && p.focused == ib && p.selected == ib);
		p.destroy();
	};
}

fn void test_explicit_empty_selection_context_menu_targets_canvas()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "navigation-empty-context");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file = tmp.write_text(tmem, "a.txt", "alpha\n");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		int index = p.append_card((String)file, { 100.0f, 100.0f });
		p.cards[index].rect = { .x = 100.0f, .y = 100.0f, .width = 100.0f, .height = 80.0f };
		p.focus(index);
		p.clear_selection_explicit();
		assert(p.focused == -1 && p.selected == -1 && p.selection_cleared);
		canvas::Canvas canvas = { };
		canvas.init();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		menu::Menu menu;
		menu.init(tmem);
		defer menu.destroy();
		bool open = true;
		App app = {
			.project = &p,
			.canvas = &canvas,
			.keymap = &km,
			.context_menu = &menu,
			.project_open = &open,
		};
		editor::EditorMetrics metrics = editor::default_metrics();
		handle_right_click(&app, &p, metrics, { 800.0f, 800.0f });
		assert(menu.open);
		assert(app.context_card == -1 && app.context_parent == project::ROOT_FOLDER);
		assert(app.context_item_count == 3);
		assert(app.context_items[0].action == context::ContextAction.NEW_FILE);
		assert(app.context_items[1].action == context::ContextAction.NEW_FOLDER);
		assert(app.context_items[2].action == context::ContextAction.OPEN_PROJECT);
		p.destroy();
	};
}

fn void test_fit_selected_for_grab_uses_group_bounds()
{
	@pool()
	{
		project::Project p;
		p.init(tmem);
		defer p.destroy();
		p.root = (Path)"/root".copy(tmem);
		p.cards.push(
			{
				.path = (Path)"/root/a.c3".copy(tmem),
				.name = "a.c3".copy(tmem),
				.folder = project::ROOT_FOLDER,
				.open = true,
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f },
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/b.c3".copy(tmem),
				.name = "b.c3".copy(tmem),
				.folder = project::ROOT_FOLDER,
				.open = true,
				.rect = { .x = 200.0f, .y = 100.0f, .width = 100.0f, .height = 80.0f },
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/c.c3".copy(tmem),
				.name = "c.c3".copy(tmem),
				.folder = project::ROOT_FOLDER,
				.open = true,
				.rect = { .x = 1200.0f, .y = 300.0f, .width = 100.0f, .height = 80.0f },
			}
		);
		p.select_card(0);
		p.selection_add(2);
		Rect expected = p.selection_bounds();
		assert(expected.x == 0.0f && expected.y == 0.0f);
		assert(expected.width == 1300.0f && expected.height == 380.0f);
		canvas::Canvas canvas = { };
		canvas.init();
		canvas.lock_camera();
		canvas.target.zoom = 2.0f;
		canvas.camera = canvas.target;
		fit_selected_for_grab(&p, &canvas);
		assert(canvas.target.target[0] == expected.x + expected.width * 0.5f);
		assert(canvas.target.target[1] == expected.y + expected.height * 0.5f);
		assert(canvas.target.zoom < 2.0f && canvas.target.zoom > 0.0f);
	};
}