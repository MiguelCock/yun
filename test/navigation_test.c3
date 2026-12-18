module yun @test;

import std::io::path;
import std::math::geometry;
import yun::canvas;
import yun::card;
import yun::editor;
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