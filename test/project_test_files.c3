module yun::project @test;

import std::io::path;
import std::math;
import yun::test_support;
import yun::ui;

fn void test_collapsed_cluster_is_compact()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		int f = p.add_folder("/root/a", ROOT_FOLDER);
		p.cards.push(
			{
				.path = (Path)"/root/a/x.c3".copy(tmem),
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 50.0f },
				.folder = f,
			}
		);
		Rect expanded = p.cluster_visual_bounds(f);
		assert(expanded.height > CLUSTER_TITLE_HEIGHT);

		p.toggle_collapse(f);
		Rect collapsed = p.cluster_visual_bounds(f);
		assert(collapsed.height == CLUSTER_COLLAPSED_BODY);
		assert(collapsed.width == CLUSTER_COLLAPSED_WIDTH);
		assert(collapsed.x == expanded.x);
		assert(collapsed.y == expanded.y);

		p.toggle_collapse(f);
		Rect again = p.cluster_visual_bounds(f);
		assert(again.width == expanded.width && again.height == expanded.height);
	};
}

fn void test_is_valid_name()
{
	assert(is_valid_name("notes.txt"));
	assert(is_valid_name("a b c"));
	assert(is_valid_name(".gitignore"));
	assert(is_valid_name(".env"));
	assert(is_valid_name(".env.local"));
	assert(is_valid_name(".editorconfig"));
	assert(!is_valid_name(""));
	assert(!is_valid_name("."));
	assert(!is_valid_name(".."));
	assert(!is_valid_name("a/b"));
	assert(!is_valid_name("a\\b"));
	assert(!is_valid_name("a:b"));
	assert(!is_valid_name("trailing."));
	assert(!is_valid_name(" trailing"));
	assert(!is_valid_name("CON"));
	assert(!is_valid_name("com1.txt"));
	assert(file_stem(".gitignore").compare_to(".gitignore") == 0);
	assert(file_ext(".gitignore").compare_to("") == 0);
	assert(file_stem(".env.local").compare_to(".env") == 0);
	assert(file_ext(".env.local").compare_to(".local") == 0);
	assert(file_stem("/a/b/readme.md").compare_to("readme") == 0);
	assert(file_ext("/a/b/readme.md").compare_to(".md") == 0);
}

fn void test_create_file_and_folder()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-create");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;

		Project p;
		test_support::init_project(&p, tmem, dir);

		int first = p.create_file(ROOT_FOLDER, "hello.txt", { 0.0f, 0.0f });
		assert(first == 0);
		assert(p.cards.len() == 1);
		assert(p.focused == 0);
		assert(p.selected == 0);
		assert(path::exists(p.cards[0].path));

		int second = p.create_file(ROOT_FOLDER, "hello.txt", { 0.0f, 0.0f });
		assert(second == 1);
		assert(p.cards.len() == 2);
		assert(p.focused == 1);
		assert(p.selected == 1);
		assert(p.cards[1].name.compare_to("hello (1).txt") == 0);

		int folder = p.create_folder_on_disk(ROOT_FOLDER, "sub", { 0.0f, 0.0f });
		assert(folder == 0);
		assert(p.folders.len() == 1);
		assert(path::exists(p.folders[0].path));
		assert(p.create_folder_on_disk(ROOT_FOLDER, "sub", { 0.0f, 0.0f }) == -1);

		int ignore = p.create_file(ROOT_FOLDER, ".gitignore", { 0.0f, 0.0f });
		assert(ignore >= 0);
		assert(path::exists(p.cards[(sz)ignore].path));
		assert(p.cards[(sz)ignore].name.compare_to(".gitignore") == 0);
		int ignore_dup = p.create_file(ROOT_FOLDER, ".gitignore", { 0.0f, 0.0f });
		assert(ignore_dup >= 0);
		assert(p.cards[(sz)ignore_dup].name.compare_to(".gitignore (1)") == 0);
		int env = p.create_file(ROOT_FOLDER, ".env.local", { 0.0f, 0.0f });
		assert(env >= 0);
		assert(p.cards[(sz)env].name.compare_to(".env.local") == 0);
	};
}

fn void test_folder_at_returns_cluster()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int f = p.add_folder("/root/a", ROOT_FOLDER);
		p.folders[f].bounds = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f };
		assert(p.folder_at({ 50.0f, 50.0f }) == f);
		assert(p.folder_at({ 200.0f, 200.0f }) == ROOT_FOLDER);
		assert(p.hit_test({ 50.0f, 50.0f }) == -1);
	};
}

fn void test_content_bounds()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		Rect out;
		assert(!p.content_bounds(&out));

		p.cards.push(
			{
				.path = (Path)"/root/a.c3".copy(tmem),
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 50.0f },
				.folder = ROOT_FOLDER,
				.open = true,
			}
		);
		assert(p.content_bounds(&out));
		assert(out.x == 0.0f && out.y == 0.0f);
		assert(out.width == 100.0f && out.height == 50.0f);
	};
}

fn void test_collapsing_parent_hides_child_clusters()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int a = p.add_folder("/root/a", ROOT_FOLDER);
		int b = p.add_folder("/root/a/b", a);
		assert(p.cluster_visible(a));
		assert(p.cluster_visible(b));
		p.toggle_collapse(a);
		assert(p.cluster_visible(a));
		assert(!p.cluster_visible(b));
		p.toggle_collapse(a);
		assert(p.cluster_visible(b));
	};
}

fn void test_card_file_operations()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-card-ops");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;

		Project p;
		test_support::init_project(&p, tmem, dir);

		assert(p.create_file(ROOT_FOLDER, "a.txt", { 0.0f, 0.0f }) == 0);
		Path old = p.cards[0].path.copy(tmem);
		(void)tmp.write_text(tmem, "a.txt", "hello");

		assert(p.rename_card(0, "b.txt"));
		assert(p.cards[0].name.compare_to("b.txt") == 0);
		assert(path::exists(p.cards[0].path));
		assert(!path::exists(old));
		assert(!p.rename_card(0, "b.txt"));

		int dup = p.duplicate_card(0, { 0.0f, 0.0f });
		assert(dup == 1);
		assert(p.cards.len() == 2);
		assert(p.cards[1].name.compare_to("b (1).txt") == 0);
		assert(path::exists(p.cards[1].path));
		Path dup_path = p.cards[1].path.copy(tmem);

		assert(p.delete_card_file(1));
		assert(p.cards.len() == 1);
		assert(!path::exists(dup_path));

		p.focused = 0;
		p.remove_card(0);
		assert(p.cards.len() == 0);
		assert(p.focused == -1);
	};
}

fn void test_basename_is_ignored()
{
	assert(basename_is_ignored("/home/x/proj/.git"));
	assert(basename_is_ignored("/home/x/proj/build"));
	assert(basename_is_ignored("/home/x/proj/node_modules"));
	assert(basename_is_ignored("C:\\proj\\out"));
	assert(!basename_is_ignored("/home/x/proj/src"));
	assert(!basename_is_ignored("/home/x/proj/builder"));
	assert(!basename_is_ignored("/home/x/build/src"));
}

fn void test_rect_intersects_and_expand()
{
	assert(rect_intersects(
		{ .x = 0.0f, .y = 0.0f, .width = 10.0f, .height = 10.0f },
		{ .x = 5.0f, .y = 5.0f, .width = 10.0f, .height = 10.0f }
	));
	assert(!rect_intersects(
		{ .x = 0.0f, .y = 0.0f, .width = 10.0f, .height = 10.0f },
		{ .x = 20.0f, .y = 20.0f, .width = 5.0f, .height = 5.0f }
	));
	Rect e = expand_rect({ .x = 0.0f, .y = 0.0f, .width = 10.0f, .height = 10.0f }, 5.0f);
	assert(e.x == -5.0f && e.y == -5.0f && e.width == 20.0f && e.height == 20.0f);
}

fn void test_bounds_cache_invalidated_on_move()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		int f = p.add_folder("/root/a", ROOT_FOLDER);
		p.cards.push(
			{
				.path = (Path)"/root/a/x.c3".copy(tmem),
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 50.0f },
				.folder = f,
			}
		);
		Rect before = p.cluster_bounds(f);
		p.move_cluster(f, { 1000.0f, 0.0f });
		Rect after = p.cluster_bounds(f);
		assert(after.x == before.x + 1000.0f);
		assert(after.width == before.width);
	};
}
fn void test_collapsed_large_folder_centers_chip_inside_content()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int f = p.add_folder("/root/big", ROOT_FOLDER);
		for (int k = 0; k < 24; k++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/big/f%d.c3", k)
				.copy(
					tmem
				), .folder = f, .open = true, .rect = {
					.x = (float)(k % 4) * 300.0f,
					.y = (float)(k / 4) * 240.0f,
					.width = 260.0f,
					.height = 200.0f,
				}, });
		}
		p.folders[f].collapsed = true;
		p.invalidate_bounds();
		Rect full = p.cluster_bounds(f);
		p.folders[f].body = {
			.x = full.x,
			.y = full.y,
			.width = ui::pxf(CLUSTER_COLLAPSED_WIDTH),
			.height = ui::pxf(CLUSTER_COLLAPSED_BODY)
		};
		Rect visual = p.cluster_visual_bounds(f);
		assert(full.width > visual.width * 2.0f);
		assert(visual.x > full.x && visual.y > full.y);
		assert(math::is_approx(visual.x + visual.width * 0.5f, full.x + full.width * 0.5f, 0.01f));
		assert(math::is_approx(visual.y + visual.height * 0.5f, full.y + full.height * 0.5f, 0.01f));
		p.cards[0].rect.x += 300.0f;
		p.cards[0].rect.y += 300.0f;
		p.invalidate_bounds_for_card(0);
		Rect stable = p.cluster_visual_bounds(f);
		assert(stable.x == visual.x && stable.y == visual.y);
		p.content_bounds_valid = true;
		p.grid_dirty = false;
		p.toggle_collapse(f);
		assert(p.grid_dirty);
		assert(!p.content_bounds_valid);
		assert(p.card_visible(0));
		p.content_bounds_valid = true;
		p.grid_dirty = false;
		p.toggle_collapse(f);
		assert(p.grid_dirty);
		assert(!p.content_bounds_valid);
		assert(!p.card_visible(0));
		p.refresh_sleep(p.cluster_bounds(f), 0.58f);
		assert(p.stat_hidden_cards == 24);
		assert(p.stat_visible_cards == 0);
		int child = p.add_folder("/root/big/nested", f);
		p.cards[0].folder = child;
		p.cards[0].path = (Path)"/root/big/nested/f0.c3".copy(tmem);
		p.folders[f].collapsed = false;
		p.folders[child].collapsed = true;
		p.invalidate_bounds();
		Rect child_full = p.cluster_bounds(child);
		p.folders[child].body = {
			.x = child_full.x,
			.y = child_full.y,
			.width = ui::pxf(CLUSTER_COLLAPSED_WIDTH),
			.height = ui::pxf(CLUSTER_COLLAPSED_BODY)
		};
		Rect child_visual = p.cluster_visual_bounds(child);
		assert(child_visual.x >= child_full.x
			&& child_visual.x + child_visual.width <= child_full.x + child_full.width + 0.01f);
		assert(child_visual.y >= child_full.y
			&& child_visual.y + child_visual.height <= child_full.y + child_full.height + 0.01f);
		Rect parent_full   = p.cluster_bounds(f);
		Rect parent_visual = p.cluster_visual_bounds(f);
		assert(parent_visual.x >= parent_full.x
			&& parent_visual.x + parent_visual.width <= parent_full.x + parent_full.width + 0.01f);
		assert(parent_visual.y >= parent_full.y
			&& parent_visual.y + parent_visual.height <= parent_full.y + parent_full.height + 0.01f);
	};
}