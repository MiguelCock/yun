module yun::project @test;

import std::io::path;
import std::math;
import yun::test_support;

fn void test_group_card_drag_geometry_snap_and_press_collapse()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int sub = p.add_folder("/root/sub", ROOT_FOLDER);
		p.cards.push(
			{
				.path = (Path)"/root/sub/a.c3".copy(tmem),
				.name = "a.c3".copy(tmem),
				.folder = sub,
				.open = true,
				.rect = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 80.0f },
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/sub/b.c3".copy(tmem),
				.name = "b.c3".copy(tmem),
				.folder = sub,
				.open = true,
				.rect = { .x = 130.0f, .y = 50.0f, .width = 100.0f, .height = 80.0f },
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/c.c3".copy(tmem),
				.name = "c.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.open = true,
				.rect = { .x = 400.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f },
			}
		);
		p.select_card(0);
		p.selection_add(1);
		p.folders[sub].bounds_valid = true;
		p.folders[sub].bounds = { .x = 0.0f, .y = 0.0f, .width = 300.0f, .height = 200.0f };
		p.ensure_grid();
		p.content_bounds_valid = true;
		p.begin_card_drag(0, { 10.0f, 20.0f });
		assert(p.drag_group.len() == 2);
		p.update_card_drag({ 15.0f, 27.0f }, 0.0f);
		assert(p.cards[0].rect.x == 15.0f && p.cards[0].rect.y == 27.0f);
		assert(p.cards[1].rect.x == 135.0f && p.cards[1].rect.y == 57.0f);
		assert(p.cards[2].rect.x == 400.0f && p.cards[2].rect.y == 0.0f);
		assert(p.cards[1].rect.x - p.cards[0].rect.x == 120.0f);
		assert(p.cards[1].rect.y - p.cards[0].rect.y == 30.0f);
		assert(p.drag_card_moved);
		assert(!p.content_bounds_valid && !p.folders[sub].bounds_valid);
		assert(p.hit_test({ 20.0f, 30.0f }) == 0);
		assert(p.hit_test({ 140.0f, 60.0f }) == 1);

		p.drag_card = false;
		p.drag_group.clear();
		p.cards[0].rect = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 80.0f };
		p.cards[1].rect = { .x = 130.0f, .y = 50.0f, .width = 100.0f, .height = 80.0f };
		p.begin_card_drag(0, { 10.0f, 20.0f });
		p.update_card_drag({ 15.0f, 27.0f }, 16.0f);
		assert(p.cards[0].rect.x == 16.0f && p.cards[0].rect.y == 32.0f);
		assert(p.cards[1].rect.x == 136.0f && p.cards[1].rect.y == 62.0f);
		assert(p.cards[1].rect.x - p.cards[0].rect.x == 120.0f);
		assert(p.cards[1].rect.y - p.cards[0].rect.y == 30.0f);
		p.drag_card = false;
		p.drag_group.clear();

		p.cards[0].rect = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 80.0f };
		p.cards[1].rect = { .x = 130.0f, .y = 50.0f, .width = 100.0f, .height = 80.0f };
		p.select_card(0);
		p.selection_add(1);
		p.begin_card_drag(1, { 150.0f, 60.0f });
		p.drag_collapse_on_release = true;
		p.finish_card_drag();
		assert(p.selected == 1 && p.selection_count() == 1 && p.selection_group.len() == 0);
		assert(!p.drag_card);
		assert(p.cards[0].rect.x == 10.0f && p.cards[1].rect.x == 130.0f);
		p.destroy();
	};
}

fn void test_group_drop_into_folder_preserves_offsets_and_selection()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-group-drop");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		Path sub = tmp.make_dir(tmem, "sub");
		Path fa  = tmp.write_text(tmem, "a.c3", "a");
		Path fb  = tmp.write_text(tmem, "b.c3", "b");
		Project p;
		test_support::init_project(&p, tmem, dir);
		int folder = p.add_folder((String)sub, ROOT_FOLDER);
		p.folders[folder].bounds = { .x = 500.0f, .y = 500.0f, .width = 200.0f, .height = 200.0f };
		p.folders[folder].bounds_valid = true;
		p.folders[folder].collapsed = false;
		int ia = p.append_card((String)fa, { 0.0f, 0.0f });
		int ib = p.append_card((String)fb, { 0.0f, 0.0f });
		p.cards[ia].rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		p.cards[ib].rect = { .x = 120.0f, .y = 40.0f, .width = 100.0f, .height = 80.0f };
		p.select_card(ia);
		p.selection_add(ib);
		p.begin_card_drag(ia, { 0.0f, 0.0f });
		p.update_card_drag({ 560.0f, 560.0f }, 0.0f);
		assert(p.cards[ia].rect.x == 560.0f && p.cards[ia].rect.y == 560.0f);
		assert(p.cards[ib].rect.x == 680.0f && p.cards[ib].rect.y == 600.0f);
		p.drag_collapse_on_release = true;
		p.finish_card_drag();
		assert(p.cards[ia].folder == folder && p.cards[ib].folder == folder);
		assert(p.folders[folder].card_count == 2);
		assert(((String)p.cards[ia].path).contains("/sub/"));
		assert(((String)p.cards[ib].path).contains("/sub/"));
		assert(path::exists(p.cards[ia].path) && path::exists(p.cards[ib].path));
		assert(p.cards[ia].rect.x == 560.0f && p.cards[ib].rect.x == 680.0f);
		assert(p.cards[ib].rect.x - p.cards[ia].rect.x == 120.0f);
		assert(p.cards[ib].rect.y - p.cards[ia].rect.y == 40.0f);
		assert(p.selected == ia && p.selection_count() == 2 && p.is_card_selected(ib));
		p.destroy();
	};
}

fn void test_card_occlusion_tile_helpers()
{
	@pool()
	{
		Rect card = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f };
		assert(point_inside_rounded_rect(card, 10.0f, 50.0f, 50.0f));
		assert(!point_inside_rounded_rect(card, 10.0f, 0.0f, 0.0f));
		assert(point_inside_rounded_rect(card, 10.0f, 10.0f, 0.0f));
		assert(point_inside_rounded_rect(card, 0.0f, 0.0f, 0.0f));
		assert(tile_inside_rounded_rect(card, 10.0f, 20.0f, 20.0f, 28.0f, 28.0f));
		assert(tile_inside_rounded_rect(card, 10.0f, 10.0f, 0.0f, 18.0f, 8.0f));
		assert(!tile_inside_rounded_rect(card, 10.0f, 8.0f, 0.0f, 16.0f, 8.0f));
		assert(!tile_inside_rounded_rect(card, 10.0f, 0.0f, 0.0f, 8.0f, 8.0f));
		assert(!tile_inside_rounded_rect(card, 10.0f, 92.0f, 92.0f, 100.0f, 100.0f));
		assert(!tile_inside_rounded_rect(card, 10.0f, 92.0f, 0.0f, 100.0f, 8.0f));
		assert(!tile_inside_rounded_rect(card, 10.0f, -1.0f, 0.0f, 7.0f, 8.0f));
		assert(tile_inside_rounded_rect(card, 0.0f, 0.0f, 0.0f, 8.0f, 8.0f));

		bool[] covered = alloc::new_array(tmem, bool, 25);
		mark_occlusion_rect({ .x = 0.0f, .y = 0.0f, .width = 24.0f, .height = 24.0f }, 0.0f, 5, 5, covered);
		assert(rect_fully_covered(
			{ .x = 0.0f, .y = 0.0f, .width = 24.0f, .height = 24.0f },
			0.0f,
			40,
			40,
			5,
			5,
			covered
		));
		assert(!rect_fully_covered(
			{ .x = 0.0f, .y = 0.0f, .width = 32.0f, .height = 24.0f },
			0.0f,
			40,
			40,
			5,
			5,
			covered
		));
		assert(!rect_fully_covered(
			{ .x = 0.0f, .y = 0.0f, .width = 16.0f, .height = 16.0f },
			10.0f,
			40,
			40,
			5,
			5,
			covered
		));
		assert(rect_fully_covered(
			{ .x = 0.0f, .y = 0.0f, .width = 16.0f, .height = 16.0f },
			4.0f,
			40,
			40,
			5,
			5,
			covered
		));
		assert(rect_fully_covered(
			{ .x = 100.0f, .y = 100.0f, .width = 10.0f, .height = 10.0f },
			0.0f,
			40,
			40,
			5,
			5,
			covered
		));

		bool[] rounded = alloc::new_array(tmem, bool, 25);
		mark_occlusion_rect({ .x = 0.0f, .y = 0.0f, .width = 40.0f, .height = 40.0f }, 8.0f, 5, 5, rounded);
		assert(!rounded[0]);
		assert(rounded[1]);
		assert(rounded[6]);
		assert(!rounded[24]);
	};
}

fn void test_drag_pointer_targets_empty_folder_and_moves_out_to_root()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-drag-empty-folder");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir    = tmp.path;
		Path empty  = tmp.make_dir(tmem, "empty");
		Path sub    = tmp.make_dir(tmem, "sub");
		Path a_file = tmp.write_text(tmem, "a.c3", "a");
		Path b_file = tmp.write_text(tmem, "sub/b.c3", "b");
		Project p;
		test_support::init_project(&p, tmem, dir);
		int empty_folder = p.add_folder((String)empty, ROOT_FOLDER);
		int sub_folder   = p.add_folder((String)sub, ROOT_FOLDER);
		p.folders[empty_folder].bounds = { .x = 40.0f, .y = 40.0f, .width = 60.0f, .height = 60.0f };
		p.folders[empty_folder].bounds_valid = true;
		p.folders[empty_folder].collapsed = false;
		p.folders[sub_folder].bounds = { .x = 500.0f, .y = 500.0f, .width = 80.0f, .height = 80.0f };
		p.folders[sub_folder].bounds_valid = true;
		p.folders[sub_folder].collapsed = false;
		int ia = p.append_card((String)a_file, { 0.0f, 0.0f });
		int ib = p.append_card((String)b_file, { 0.0f, 0.0f });
		p.cards[ia].rect = { .x = 0.0f, .y = 0.0f, .width = 200.0f, .height = 100.0f };
		p.cards[ib].rect = { .x = 520.0f, .y = 520.0f, .width = 200.0f, .height = 100.0f };
		p.select_card(ia);
		p.begin_card_drag(ia, { 0.0f, 0.0f });
		p.update_card_drag({ 60.0f, 60.0f }, 0.0f);
		assert(p.drag_drop_target == empty_folder);
		p.finish_card_drag();
		assert(p.cards[ia].folder == empty_folder);
		assert(((String)p.cards[ia].path).compare_to((String)tmp.child(tmem, "empty/a.c3")) == 0);
		assert(path::exists(tmp.child(tmem, "empty/a.c3")) && !path::exists(a_file));
		assert(p.folders[empty_folder].card_count == 1);
		assert(p.drag_drop_bounds.len() == 0 && p.drag_drop_target == ROOT_FOLDER);

		p.select_card(ib);
		p.begin_card_drag(ib, { 520.0f, 520.0f });
		p.update_card_drag({ 300.0f, 300.0f }, 0.0f);
		assert(p.drag_drop_target == ROOT_FOLDER);
		p.finish_card_drag();
		assert(p.cards[ib].folder == ROOT_FOLDER);
		assert(((String)p.cards[ib].path).compare_to((String)tmp.child(tmem, "b.c3")) == 0);
		assert(path::exists(tmp.child(tmem, "b.c3")) && !path::exists(b_file));
		assert(p.folders[sub_folder].card_count == 0);
		p.destroy();
	};
}