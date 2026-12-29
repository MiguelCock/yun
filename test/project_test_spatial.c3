module yun::project @test;

import raylib6::rl;
import std::collections::list;
import std::io::path;
import std::math;
import yun::test_support;

fn void test_hit_test_matches_linear_scan()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		for (int k = 0; k < 40; k++)
		{
			String path = string::format(tmem, "/root/f%d.c3", k);
			p.append_card(path, { 0.0f, 0.0f });
			p.cards[k].rect = {
				.x = (float)(k % 8) * 40.0f,
				.y = (float)(k / 8) * 40.0f,
				.width = 60.0f,
				.height = 50.0f,
			};
		}
		p.invalidate_bounds();

		for (float y = -20.0f; y < 240.0f; y += 17.0f)
		{
			for (float x = -20.0f; x < 360.0f; x += 13.0f)
			{
				RLVector2 point =  { x, y };
				int grid        =  p.hit_test(point);
				int linear      = -1;
				for (sz i = 0; i < p.cards.len(); i++)
				{
					if (p.card_visible((int)i) && p.cards[i].contains(point)) linear = (int)i;
				}
				assert(grid == linear);
			}
		}
		p.destroy();
	};
}

fn void test_content_bounds_cache_invalidates()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		p.append_card("/root/a.c3", { 0.0f, 0.0f });

		Rect first;
		assert(p.content_bounds(&first));

		p.cards[0].rect = { .x = 2000.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f };
		p.invalidate_bounds();

		Rect second;
		assert(p.content_bounds(&second));
		assert(second.x >= 2000.0f);

		p.destroy();
	};
}

fn void test_remove_card_invalidates_spatial_grid()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.cards.push(
			{
				.path = (Path)"/root/first.c3".copy(tmem),
				.name = "first.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f },
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/second.c3".copy(tmem),
				.name = "second.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.rect = { .x = 200.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f },
			}
		);
		p.ensure_grid();
		assert(p.hit_test({ 50.0f, 50.0f }) == 0);
		assert(p.hit_test({ 250.0f, 50.0f }) == 1);
		p.remove_card(1);
		assert(p.cards.len() == 1);
		assert(p.hit_test({ 50.0f, 50.0f }) == 0);
		assert(p.hit_test({ 250.0f, 50.0f }) == -1);
		p.destroy();
	};
}

fn void test_bounds_batch_defers_and_flushes_appends()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int folder = p.add_folder("/root/a", ROOT_FOLDER);
		int first  = p.append_card("/root/a/0.c3", { 0.0f, 0.0f });
		p.cards[first].rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 50.0f };
		Rect before = p.cluster_bounds(folder);
		assert(p.folders[folder].bounds_valid);
		assert(before.x <= 0.0f && before.x + before.width >= 100.0f);

		p.begin_bounds_batch();
		int second = p.append_card("/root/a/1.c3", { 0.0f, 0.0f });
		p.cards[second].rect = { .x = 500.0f, .y = 0.0f, .width = 100.0f, .height = 50.0f };
		assert(p.folders[folder].bounds_valid);
		p.begin_bounds_batch();
		int third = p.append_card("/root/a/2.c3", { 0.0f, 0.0f });
		p.cards[third].rect = { .x = 1000.0f, .y = 0.0f, .width = 100.0f, .height = 50.0f };
		p.end_bounds_batch();
		assert(p.folders[folder].bounds_valid);
		p.end_bounds_batch();
		assert(!p.folders[folder].bounds_valid);
		Rect after = p.cluster_bounds(folder);
		assert(after.x + after.width >= 1100.0f);

		p.begin_bounds_batch();
		int fourth = p.append_card("/root/a/3.c3", { 0.0f, 0.0f });
		p.cards[fourth].rect = { .x = 1500.0f, .y = 0.0f, .width = 100.0f, .height = 50.0f };
		p.end_bounds_batch();
		assert(!p.folders[folder].bounds_valid);
		Rect flushed = p.cluster_bounds(folder);
		assert(flushed.x + flushed.width >= 1600.0f);
		p.destroy();
	};
}

fn void test_bounds_invalidate_on_move_remove_rename()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-bounds-mutations");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir    = tmp.path;
		Path sub    = tmp.make_dir(tmem, "sub");
		Path a_file = tmp.write_text(tmem, "a.c3", "x");
		Path b_file = tmp.write_text(tmem, "sub/b.c3", "x");
		Path c_file = tmp.write_text(tmem, "sub/c.c3", "x");

		Project p;
		test_support::init_project(&p, tmem, dir);
		int folder = p.add_folder((String)sub, ROOT_FOLDER);
		int root_c = p.append_card((String)a_file, { 0.0f, 0.0f });
		int sub_c  = p.append_card((String)b_file, { 0.0f, 0.0f });
		int keep_c = p.append_card((String)c_file, { 0.0f, 0.0f });
		p.cards[root_c].rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 50.0f };
		p.cards[sub_c].rect = { .x = 600.0f, .y = 0.0f, .width = 100.0f, .height = 50.0f };
		p.cards[keep_c].rect = { .x = 100.0f, .y = 0.0f, .width = 100.0f, .height = 50.0f };
		p.ensure_folder_bounds();
		Rect with_sub = p.cluster_bounds(folder);
		assert(with_sub.x <= 600.0f && with_sub.x + with_sub.width >= 700.0f);

		p.remove_card(sub_c);
		assert(!p.folders[folder].bounds_valid);
		Rect after_remove = p.cluster_bounds(folder);
		assert(after_remove.x + after_remove.width < with_sub.x + with_sub.width);

		assert(p.move_card_to_folder(root_c, folder));
		assert(!p.folders[folder].bounds_valid);
		assert(p.cards[root_c].folder == folder);
		Rect after_move = p.cluster_bounds(folder);
		assert(after_move.x <= 0.0f && after_move.x + after_move.width >= 100.0f);
		assert(p.find_card((String)tmp.child(tmem, "sub/a.c3")) == root_c);

		assert(p.rename_card(root_c, "renamed.c3"));
		assert(!p.folders[folder].bounds_valid);
		assert(p.cards[root_c].name.compare_to("renamed.c3") == 0);
		assert(p.find_card((String)tmp.child(tmem, "sub/renamed.c3")) == root_c);
		assert(p.cluster_bounds(folder).x <= 0.0f);
		p.destroy();
	};
}

fn void test_incremental_geometry_keeps_grid_hit_test_equality()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int folder = p.add_folder("/root/d", ROOT_FOLDER);
		for (int k = 0; k < 40; k++)
		{
			String path = string::format(tmem, "/root/d/f%d.c3", k);
			int index   = p.append_card(path, { 0.0f, 0.0f });
			p.cards[index].rect = {
				.x = (float)(k % 8) * 40.0f,
				.y = (float)(k / 8) * 40.0f,
				.width = 60.0f,
				.height = 50.0f,
			};
			p.cards[index].folder = folder;
		}
		p.ensure_folder_bounds();
		(void)p.hit_test({ -100.0f, -100.0f });
		assert(!p.grid_dirty);

		for (int step = 0; step < 6; step++)
		{
			int index     = step % 4;
			Rect old_rect = p.cards[index].rect;
			p.cards[index].rect.x += 70.0f;
			p.cards[index].rect.y += 35.0f;
			p.cards[index].rect.width += 10.0f;
			p.invalidate_bounds_after_geometry(index, old_rect);
			assert(!p.grid_dirty);
			for (float y = -20.0f; y < 260.0f; y += 13.0f)
			{
				for (float x = -20.0f; x < 420.0f; x += 11.0f)
				{
					RLVector2 point =  { x, y };
					int grid        =  p.hit_test(point);
					int linear      = -1;
					for (sz i = 0; i < p.cards.len(); i++)
					{
						if (p.card_visible((int)i) && p.cards[i].contains(point)) linear = (int)i;
					}
					assert(grid == linear);
				}
			}
		}

		Rect old_rect = p.cards[5].rect;
		p.cards[5].rect = { .x = 900.0f, .y = 900.0f, .width = 30.0f, .height = 30.0f };
		p.invalidate_bounds_after_geometry(5, old_rect);
		assert(!p.grid_dirty);
		assert(p.hit_test({ 910.0f, 910.0f }) == 5);
		assert(p.hit_test({ old_rect.x + 1.0f, old_rect.y + 1.0f }) != 5);
		p.destroy();
	};
}

fn void test_selected_expanded_parent_keeps_children_in_draw_order()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int a = p.add_folder("/root/a", ROOT_FOLDER);
		int b = p.add_folder("/root/a/b", a);
		int c = p.add_folder("/root/a/c", a);
		p.folders[a].collapsed = false;
		p.folders[b].collapsed = false;
		p.folders[c].collapsed = true;
		List{int} order;
		order.init(tmem);
		p.visible_folders_in_draw_order(&order);
		int ia = -1;
		int ib = -1;
		int ic = -1;
		for (sz i = 0; i < order.len(); i++)
		{
			if (order[i] == a) ia = (int)i;
			if (order[i] == b) ib = (int)i;
			if (order[i] == c) ic = (int)i;
		}
		assert(ia >= 0 && ib >= 0 && ic >= 0);
		assert(ia < ib);
		assert(ia < ic);
		p.select_folder(a);
		order.clear();
		p.visible_folders_in_draw_order(&order);
		ia = -1;
		ib = -1;
		for (sz i = 0; i < order.len(); i++)
		{
			if (order[i] == a) ia = (int)i;
			if (order[i] == b) ib = (int)i;
		}
		assert(ia >= 0 && ib > ia);
		order.free();
		p.destroy();
	};
}