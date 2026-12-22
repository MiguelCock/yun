module yun @test;

import std::io::path;
import yun::canvas;
import yun::card;
import yun::editor;
import yun::project;
import yun::test_support;

fn void test_explorer_rows_collapse_navigation_and_activation()
{
	@pool()
	{
		test_support::reset_editor();
		defer test_support::reset_editor();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "explorer-tree");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir    = tmp.path;
		Path sub    = tmp.make_dir(tmem, "src");
		Path nested = tmp.make_dir(tmem, "src/nested");
		Path main   = tmp.write_text(tmem, "main.c3", "module main;\n");
		Path util   = tmp.write_text(tmem, "src/util.c3", "module src::util;\n");
		Path deep   = tmp.write_text(tmem, "src/nested/deep.c3", "module src::nested::deep;\n");

		project::Project p;
		test_support::init_project(&p, tmem, dir);
		defer p.destroy();
		int folder = p.add_folder((String)sub, project::ROOT_FOLDER);
		int inner  = p.add_folder((String)nested, folder);
		int utilc  = p.append_card((String)util, { 100.0f, 100.0f });
		int deepc  = p.append_card((String)deep, { 300.0f, 100.0f });
		int mainc  = p.append_card((String)main, { 500.0f, 100.0f });
		p.cards[utilc].folder = folder;
		p.cards[deepc].folder = inner;
		p.cards[mainc].folder = project::ROOT_FOLDER;
		p.cards[utilc].rect = { .x = 100.0f, .y = 100.0f, .width = 240.0f, .height = 160.0f };
		p.cards[deepc].rect = { .x = 300.0f, .y = 100.0f, .width = 240.0f, .height = 160.0f };
		p.cards[mainc].rect = { .x = 500.0f, .y = 100.0f, .width = 240.0f, .height = 160.0f };
		p.cards_revision++;
		p.order_revision++;

		canvas::Canvas canvas = { };
		canvas.init();
		UiMode mode = UiMode.MOVE;
		int grace   = 0;
		App app = {
			.project = &p,
			.canvas = &canvas,
			.ui_mode = &mode,
			.edit_grace_frames = &grace,
		};
		Explorer explorer;
		explorer.init(mem);
		defer explorer.destroy();

		explorer.set_open(&app, true);
		assert(explorer.open && explorer.focused);
		assert(explorer.rows.len() == 5);
		assert(explorer.rows[0].kind == ExplorerRowKind.FOLDER && explorer.rows[0].expanded);
		assert(explorer.rows[1].kind == ExplorerRowKind.FOLDER && explorer.rows[1].depth == 1);
		assert(explorer.rows[2].kind == ExplorerRowKind.FILE && explorer.rows[2].depth == 2);
		assert(explorer.rows[3].kind == ExplorerRowKind.FILE && explorer.rows[3].depth == 1);
		assert(explorer.rows[4].kind == ExplorerRowKind.FILE && explorer.rows[4].depth == 0);

		explorer.selected_row = 3;
		explorer.move_selection(&app, 0);
		assert(p.selected == utilc);
		assert(p.focused == utilc);
		assert(p.cards[utilc].open);
		assert(canvas.target.target[0] == p.cards[utilc].rect.x + p.cards[utilc].rect.width * 0.5f);

		p.select_card(mainc);
		explorer.ensure_rows(&p);
		assert(explorer.selected_row == 4);

		explorer.toggle_folder_row(&app, 0);
		assert(p.folders[folder].collapsed);
		assert(explorer.rows.len() == 2);
		assert(explorer.rows[0].kind == ExplorerRowKind.FOLDER && !explorer.rows[0].expanded);
		assert(explorer.rows[0].has_children);
		assert(explorer.rows[1].kind == ExplorerRowKind.FILE && explorer.rows[1].index == mainc);

		explorer.destroy();
		explorer.init(mem);
		explorer.set_open(&app, true);
		assert(explorer.rows.len() == 2);
		assert(!explorer.rows[0].expanded);
		explorer.toggle_folder_row(&app, 0);
		assert(!p.folders[folder].collapsed);
		assert(explorer.rows.len() == 5);

		p.toggle_collapse(folder);
		explorer.ensure_rows(&p);
		assert(explorer.rows.len() == 2 && !explorer.rows[0].expanded);
		p.toggle_collapse(folder);
		explorer.ensure_rows(&p);
		assert(explorer.rows.len() == 5 && explorer.rows[0].expanded);

		explorer.activate_file(&app, deepc, false);
		assert(mode == UiMode.MOVE);
		assert(p.cards[deepc].open);
		assert(p.selected == deepc && p.focused == deepc);
		assert(explorer.rows[2].kind == ExplorerRowKind.FILE && explorer.rows[2].index == deepc);
		assert(explorer.selected_row == 2);

		explorer.activate_file(&app, utilc, true);
		assert(mode == UiMode.EDIT);
		assert(grace == 2);
		assert(p.cards[utilc].buffer != null);

		explorer.select_folder_row(&app, 0);
		assert(p.selected == -1);
		assert(p.selected_cluster == folder);

		explorer.set_open(&app, false);
		assert(!explorer.open && !explorer.focused);
	};
}

fn void test_explorer_rows_refresh_after_folder_and_card_changes()
{
	@pool()
	{
		test_support::reset_editor();
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "explorer-refresh");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir  = tmp.path;
		Path file = tmp.write_text(tmem, "a.c3", "module a;\n");
		Path sub  = tmp.make_dir(tmem, "sub");

		project::Project p;
		test_support::init_project(&p, tmem, dir);
		defer p.destroy();
		int card              = p.append_card((String)file, { 0.0f, 0.0f });
		canvas::Canvas canvas = { };
		canvas.init();
		UiMode mode = UiMode.MOVE;
		int grace   = 0;
		App app = {
			.project = &p,
			.canvas = &canvas,
			.ui_mode = &mode,
			.edit_grace_frames = &grace,
		};
		Explorer explorer;
		explorer.init(mem);
		defer explorer.destroy();
		explorer.set_open(&app, true);
		assert(explorer.rows.len() == 1);
		int folder = p.add_folder((String)sub, project::ROOT_FOLDER);
		p.cards[card].folder = folder;
		p.cards_revision++;
		p.order_revision++;
		explorer.ensure_rows(&p);
		assert(explorer.rows.len() == 2);
		assert(explorer.rows[0].kind == ExplorerRowKind.FOLDER && explorer.rows[1].kind == ExplorerRowKind.FILE);
	};
}