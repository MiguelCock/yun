module yun::project @test;

import std::io::path;
import std::math;
import yun::canvas;
import yun::context;
import yun::keymap;
import yun::menu;
import yun::notify;
import yun::skin;
import yun::test_support;

fn void test_context_actions_move_cards_to_parent_and_root()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-context-moves");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir    = tmp.path;
		Path nested = tmp.make_dir(tmem, "nested");
		Path deep   = tmp.make_dir(tmem, "nested/deep");
		Path file   = tmp.write_text(tmem, "nested/deep/a.c3", "a");
		Project p;
		test_support::init_project(&p, tmem, dir);
		int nested_folder = p.add_folder((String)nested, ROOT_FOLDER);
		int deep_folder   = p.add_folder((String)deep, nested_folder);
		assert(nested_folder >= 0 && deep_folder >= 0);
		int card = p.append_card((String)file, { 0.0f, 0.0f });
		assert(card >= 0 && p.cards[card].folder == deep_folder);
		p.select_card(card);

		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		menu::Menu menu;
		menu.init(tmem);
		defer menu.destroy();
		keymap::Keymap keymap = { };
		bool project_open     = true;
		canvas::Canvas canvas = { };
		canvas.camera = { .offset = { 0.0f, 0.0f }, .zoom = 1.0f };
		App app = {
			.project = &p,
			.canvas = &canvas,
			.notifier = &notifier,
			.context_menu = &menu,
			.project_open = &project_open,
			.keymap = &keymap,
		};
		yun::open_context_menu(&app, context::ContextTarget.CARD, card, -1, { 100.0f, 100.0f }, -1);
		assert(menu.open);
		bool root_item   = false;
		bool parent_item = false;
		for (usz i = 0; i < app.context_item_count; i++)
		{
			if (app.context_items[i].action == context::ContextAction.MOVE_TO_ROOT
				&& app.context_items[i].label.compare_to(
				"Move to Root"
			) == 0) root_item = true;
			if (app.context_items[i].action == context::ContextAction.MOVE_TO_PARENT_FOLDER
				&& app.context_items[i].label.compare_to(
				"Move to Parent Folder"
			) == 0) parent_item = true;
		}
		assert(root_item && parent_item);
		assert(menu.rows() == (int)app.context_item_count);

		yun::run_context_action(&app, context::ContextAction.MOVE_TO_PARENT_FOLDER, 0);
		assert(p.cards[card].folder == nested_folder);
		assert(((String)p.cards[card].path).compare_to((String)tmp.child(tmem, "nested/a.c3")) == 0);
		assert(path::exists(tmp.child(tmem, "nested/a.c3")) && !path::exists(file));

		yun::run_context_action(&app, context::ContextAction.MOVE_TO_ROOT, 0);
		assert(p.cards[card].folder == ROOT_FOLDER);
		assert(((String)p.cards[card].path).compare_to((String)tmp.child(tmem, "a.c3")) == 0);
		assert(path::exists(tmp.child(tmem, "a.c3")));

		yun::open_context_menu(&app, context::ContextTarget.CARD, card, -1, { 100.0f, 100.0f }, -1);
		for (usz i = 0; i < app.context_item_count; i++)
		{
			assert(app.context_items[i].action != context::ContextAction.MOVE_TO_ROOT);
			assert(app.context_items[i].action != context::ContextAction.MOVE_TO_PARENT_FOLDER);
		}
		p.destroy();
	};
}

fn void test_group_drop_collision_and_failure_are_safe()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-group-drop-collisions");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir  = tmp.path;
		Path dest = tmp.make_dir(tmem, "dest");
		Path sub  = tmp.make_dir(tmem, "sub");
		(void)tmp.write_text(tmem, "same.c3", "root");
		(void)tmp.write_text(tmem, "sub/same.c3", "sub");
		Path other = tmp.write_text(tmem, "other.c3", "other");
		Project p;
		test_support::init_project(&p, tmem, dir);
		int dest_folder = p.add_folder((String)dest, ROOT_FOLDER);
		int sub_folder  = p.add_folder((String)sub, ROOT_FOLDER);
		int i0          = p.append_card((String)tmp.child(tmem, "same.c3"), { 0.0f, 0.0f });
		int i1          = p.append_card((String)tmp.child(tmem, "sub/same.c3"), { 200.0f, 100.0f });
		int i2          = p.append_card((String)other, { 0.0f, 200.0f });
		assert(p.cards[i0].folder == ROOT_FOLDER);
		assert(p.cards[i1].folder == sub_folder);
		p.cards[i0].rect = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 80.0f };
		p.cards[i1].rect = { .x = 220.0f, .y = 140.0f, .width = 100.0f, .height = 80.0f };
		p.select_card(i0);
		p.selection_add(i1);
		assert(p.move_selection_to_folder(dest_folder));
		assert(p.cards[i0].folder == dest_folder && p.cards[i1].folder == dest_folder);
		assert(p.cards[i0].name.compare_to("same.c3") == 0);
		assert(p.cards[i1].name.compare_to("same (1).c3") == 0);
		assert(((String)p.cards[i0].path).compare_to((String)p.cards[i1].path) != 0);
		assert(path::exists(p.cards[i0].path) && path::exists(p.cards[i1].path));
		assert(p.cards[i0].rect.x == 10.0f && p.cards[i1].rect.x == 220.0f);
		assert(p.selected == i0 && p.selection_count() == 2 && p.is_card_selected(i1));
		assert(p.folders[dest_folder].card_count == 2);
		assert(p.folders[sub_folder].card_count == 0);

		if (catch err = path::delete((Path)p.cards[i2].path))
		{
			test_support::fail("could not delete source file for failure test");
			p.destroy();
			return;
		}
		Path i0_path  = p.cards[i0].path.copy(tmem);
		int i0_folder = p.cards[i0].folder;
		int i2_folder = p.cards[i2].folder;
		p.select_card(i0);
		p.selection_add(i2);
		assert(!p.move_selection_to_folder(sub_folder));
		assert(p.cards[i0].folder == i0_folder);
		assert(p.cards[i2].folder == i2_folder);
		assert(((String)p.cards[i0].path).compare_to((String)i0_path) == 0);
		assert(p.selected == i0 && p.selection_count() == 2 && p.is_card_selected(i2));
		p.destroy();
	};
}

fn void test_group_drop_into_collapsed_folder_expands_in_place()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-group-drop-collapsed");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		Path sub = tmp.make_dir(tmem, "sub");
		Path fa  = tmp.write_text(tmem, "a.c3", "a");
		Path fb  = tmp.write_text(tmem, "b.c3", "b");
		Project p;
		test_support::init_project(&p, tmem, dir);
		int folder = p.add_folder((String)sub, ROOT_FOLDER);
		p.folders[folder].collapsed = true;
		p.folders[folder].body = { .x = 500.0f, .y = 500.0f, .width = 200.0f, .height = 200.0f };
		int ia = p.append_card((String)fa, { 0.0f, 0.0f });
		int ib = p.append_card((String)fb, { 0.0f, 0.0f });
		p.cards[ia].rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		p.cards[ib].rect = { .x = 120.0f, .y = 40.0f, .width = 100.0f, .height = 80.0f };
		p.select_card(ia);
		p.selection_add(ib);
		Rect before_a = p.cards[ia].rect;
		Rect before_b = p.cards[ib].rect;
		p.begin_card_drag(ia, { 0.0f, 0.0f });
		p.update_card_drag({ 560.0f, 560.0f }, 0.0f);
		p.finish_card_drag();
		assert(!p.folders[folder].collapsed);
		assert(p.cards[ia].folder == folder && p.cards[ib].folder == folder);
		assert(p.card_visible(ia) && p.card_visible(ib));
		assert(path::exists(p.cards[ia].path) && path::exists(p.cards[ib].path));
		assert(p.cards[ia].rect.x - before_a.x == 560.0f);
		assert(p.cards[ib].rect.x - before_b.x == 560.0f);
		assert(p.cards[ib].rect.x - p.cards[ia].rect.x == before_b.x - before_a.x);
		assert(p.cards[ib].rect.y - p.cards[ia].rect.y == before_b.y - before_a.y);
		p.ensure_selection();
		assert(p.selected == ia && p.selection_count() == 2 && p.is_card_selected(ib));
		assert(p.selection_group.len() == 1 && p.selection_group[0] == ib);
		assert(!p.take_drop_failure());
		p.destroy();
	};
}

fn void test_move_card_fallback_cleanup_and_group_rollback()
{
	$if env::WIN32:
		test_support::skip("permission-based move failure test requires POSIX permissions");
		return;
	$endif
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-move-failure");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir    = tmp.path;
		Path dest   = tmp.make_dir(tmem, "dest");
		Path locked = tmp.make_dir(tmem, "locked");
		Path root_a = tmp.write_text(tmem, "a.c3", "a");
		Path lock_b = tmp.write_text(tmem, "locked/b.c3", "b");
		Project p;
		test_support::init_project(&p, tmem, dir);
		int dest_folder   = p.add_folder((String)dest, ROOT_FOLDER);
		int locked_folder = p.add_folder((String)locked, ROOT_FOLDER);
		int ia            = p.append_card((String)root_a, { 0.0f, 0.0f });
		int ib            = p.append_card((String)lock_b, { 0.0f, 0.0f });
		assert(p.cards[ia].folder == ROOT_FOLDER);
		assert(p.cards[ib].folder == locked_folder);
		assert(test_support::chmod_path((String)locked, 0o555) == 0);
		defer (void)test_support::chmod_path((String)locked, 0o755);

		assert(!p.move_card_to_folder(ib, dest_folder));
		assert(p.cards[ib].folder == locked_folder);
		assert(((String)p.cards[ib].path).compare_to((String)lock_b) == 0);
		assert(path::exists(lock_b));
		assert(!path::exists((Path)tmp.child(tmem, "dest/b.c3")));

		p.select_card(ia);
		p.selection_add(ib);
		assert(!p.move_selection_to_folder(dest_folder));
		assert(p.cards[ia].folder == ROOT_FOLDER);
		assert(p.cards[ib].folder == locked_folder);
		assert(((String)p.cards[ia].path).compare_to((String)root_a) == 0);
		assert(((String)p.cards[ib].path).compare_to((String)lock_b) == 0);
		assert(p.cards[ia].name.compare_to("a.c3") == 0);
		assert(p.cards[ib].name.compare_to("b.c3") == 0);
		assert(path::exists(root_a) && path::exists(lock_b));
		assert(!path::exists((Path)tmp.child(tmem, "dest/a.c3")));
		assert(!path::exists((Path)tmp.child(tmem, "dest/b.c3")));
		assert(p.selected == ia && p.selection_count() == 2 && p.is_card_selected(ib));
		assert(p.folders[dest_folder].card_count == 0);
		assert(p.folders[locked_folder].card_count == 1);
		p.destroy();
	};
}

fn void test_group_drop_failure_notification_flag()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-drop-failure-flag");
		defer test_support::temp_dir_cleanup(&tmp);
		Path sub = tmp.make_dir(tmem, "sub");
		Project p;
		test_support::init_project(&p, tmem, tmp.path);
		int folder = p.add_folder((String)sub, ROOT_FOLDER);
		p.folders[folder].collapsed = true;
		p.folders[folder].body = { .x = 500.0f, .y = 500.0f, .width = 200.0f, .height = 200.0f };
		p.cards.push(
			{
				.path = (Path)tmp.child(tmem, "missing.c3")
			.copy(
				tmem
			), .name = "missing.c3".copy(
				tmem
			), .folder = ROOT_FOLDER, .open = true, .rect = {
				.x = 0.0f,
				.y = 0.0f,
				.width = 100.0f,
				.height = 80.0f
			}, });
		p.select_card(0);
		p.begin_card_drag(0, { 0.0f, 0.0f });
		p.update_card_drag({ 560.0f, 560.0f }, 0.0f);
		p.finish_card_drag();
		assert(p.take_drop_failure());
		assert(!p.take_drop_failure());
		p.destroy();
	};
}

fn void test_card_removal_remaps_transient_indices()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		for (int i = 0; i < 5; i++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/f%d.c3", i)
				.copy(tmem), .name = string::format(tmem, "f%d.c3", i)
					.copy(
						tmem
					), .folder = ROOT_FOLDER, .open = true, .rect = {
						.x = 0.0f,
						.y = 0.0f,
						.width = 80.0f,
						.height = 60.0f,
					}, });
		}
		p.select_card(0);
		p.selection_add(2);
		p.selection_add(4);
		p.begin_card_drag(2, { 0.0f, 0.0f });
		p.hover_card = 4;
		p.resizing = true;
		p.resize_card = 4;
		p.resize_handle = 2;
		p.pending_reload = 4;
		p.pending_close = 2;
		p.remove_card(1);
		assert(p.cards.len() == 4);
		assert(p.selected == 0 && p.selection_group.len() == 2);
		assert(p.selection_group[0] == 1 && p.selection_group[1] == 3);
		assert(p.drag_index == 1);
		assert(p.drag_group.len() == 3);
		assert(p.drag_group[0].index == 0 && p.drag_group[1].index == 1 && p.drag_group[2].index == 3);
		assert(p.hover_card == 3);
		assert(p.resizing && p.resize_card == 3 && p.resize_handle == 2);
		assert(p.pending_reload == 3 && p.pending_close == 1);
		for (sz i = 0; i < p.drag_group.len(); i++)
		{
			assert(p.drag_group[i].index >= 0 && p.drag_group[i].index < (int)p.cards.len());
		}

		p.resize_card = 1;
		p.hover_card = 1;
		p.pending_reload = 1;
		p.pending_close = 1;
		p.remove_card(1);
		assert(p.cards.len() == 3);
		assert(!p.drag_card && p.drag_index == -1 && p.drag_group.len() == 0);
		assert(!p.drag_card_moved && !p.drag_collapse_on_release);
		assert(!p.resizing && p.resize_card == -1 && p.resize_handle == -1);
		assert(p.pending_reload == -1 && p.pending_close == -1);
		assert(p.hover_card == -1);
		p.destroy();
	};
	test_support::reset_skin(tmem);
	defer skin::shutdown();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-transient-ephemeral");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		Path f0  = tmp.write_text(tmem, "e.c", "e");
		Path f1  = tmp.write_text(tmem, "a.c3", "a");
		Path f2  = tmp.write_text(tmem, "b.c3", "b");
		Path f3  = tmp.write_text(tmem, "c.c3", "c");
		Project p;
		test_support::init_project(&p, tmem, dir);
		int c0 = p.append_card((String)f0, { 0.0f, 0.0f });
		(void)p.append_card((String)f1, { 0.0f, 0.0f });
		int c2 = p.append_card((String)f2, { 0.0f, 0.0f });
		int c3 = p.append_card((String)f3, { 0.0f, 0.0f });
		p.select_card(c2);
		p.selection_add(c3);
		p.begin_card_drag(c2, { 0.0f, 0.0f });
		p.cards[c0].ephemeral = true;
		p.discard_ephemeral(-1);
		assert(p.cards.len() == 3);
		assert(p.selected == 1 && p.selection_group.len() == 1 && p.selection_group[0] == 2);
		assert(p.drag_index == 1 && p.drag_group.len() == 2);
		assert(p.drag_group[0].index == 1 && p.drag_group[1].index == 2);
		assert(p.cards[p.drag_group[1].index].path.compare_to((String)f3) == 0);
		p.destroy();
	};
}