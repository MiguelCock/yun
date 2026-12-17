module yun @test;

import std::io::path;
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