module yun::project @test;

import std::io::path;
import std::math;
import yun::card;
import yun::test_support;

fn void test_path_is_inside()
{
	String root = "/home/user/proj";
	assert(path_is_inside(root, "/home/user/proj/src/a.c3"));
	assert(path_is_inside(root, root));
	assert(!path_is_inside(root, "/home/user/proj2/a.c3"));
	assert(!path_is_inside(root, "/home/user/other.c3"));
}

fn void test_path_is_inside_trailing_and_windows_separators()
{
	assert(path_is_inside("/home/user/proj/", "/home/user/proj/src/a.c3"));
	assert(path_is_inside("/home/user/proj/", "/home/user/proj"));
	assert(path_is_inside("/home/user/proj/", "/home/user/proj/"));
	assert(path_is_inside("/home/user/proj", "/home/user/proj/"));
	assert(!path_is_inside("/home/user/proj/", "/home/user/proj2/a.c3"));
	assert(path_is_inside("/", "/home/user/proj"));

	assert(path_is_inside("C:\\proj", "C:\\proj\\src\\a.c3"));
	assert(path_is_inside("C:\\proj\\", "C:\\proj\\src\\a.c3"));
	assert(path_is_inside("C:\\proj\\", "C:\\proj"));
	assert(path_is_inside("C:\\proj", "C:\\proj\\"));
	assert(!path_is_inside("C:\\proj\\", "C:\\proj2\\a.c3"));
	assert(path_is_inside("C:\\", "C:\\proj\\a.c3"));
}

fn void test_collision_name()
{
	@pool()
	{
		String a = collision_name(tmem, "notes", ".txt", 0);
		assert(a.compare_to("notes.txt") == 0);
		String b = collision_name(tmem, "notes", ".txt", 2);
		assert(b.compare_to("notes (2).txt") == 0);
	};
}

fn void test_find_card_dedup()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.cards.push({ .path = (Path)"/root/a.c3".copy(tmem), .name = "a.c3".copy(tmem), .folder = ROOT_FOLDER });
		p.cards.push({ .path = (Path)"/root/b.c3".copy(tmem), .name = "b.c3".copy(tmem), .folder = ROOT_FOLDER });
		assert(p.find_card("/root/a.c3") == 0);
		assert(p.find_card("/root/b.c3") == 1);
		assert(p.find_card("/root/c.c3") == -1);
	};
}

fn void test_hit_test_topmost()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.cards.push(
			{
				.path = (Path)"/root/a".copy(tmem),
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f },
				.folder = ROOT_FOLDER,
				.open = true,
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/b".copy(tmem),
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f },
				.folder = ROOT_FOLDER,
				.open = true,
			}
		);
		assert(p.hit_test({ 50.0f, 50.0f }) == 1);
		assert(p.hit_test({ 200.0f, 200.0f }) == -1);
	};
}

fn void test_card_move_by()
{
	FileCard c = { .rect = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 50.0f } };
	c.move_by({ 5.0f, -3.0f });
	assert(c.rect.x == 15.0f && c.rect.y == 17.0f);
}

fn void test_folder_for_deepest()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		int a = p.add_folder("/root/a", ROOT_FOLDER);
		int b = p.add_folder("/root/a/b", a);
		assert(p.folder_for("/root/a/x.c3") == a);
		assert(p.folder_for("/root/a/b/y.c3") == b);
		assert(p.folder_for("/root/other.c3") == ROOT_FOLDER);
	};
}

fn void test_cluster_bounds_union()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		int f = p.add_folder("/root/a", ROOT_FOLDER);
		p.cards.push(
			{
				.path = (Path)"/root/a/x.c3".copy(tmem),
				.rect = { .x = 100.0f, .y = 100.0f, .width = 200.0f, .height = 100.0f },
				.folder = f,
			}
		);
		Rect b = p.cluster_bounds(f);
		assert(b.x <= 100.0f && b.y <= 100.0f);
		assert(b.x + b.width >= 300.0f);
		assert(b.y + b.height >= 200.0f);
	};
}

fn void test_move_cluster_moves_children()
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
		p.cards.push(
			{
				.path = (Path)"/root/other.c3".copy(tmem),
				.rect = { .x = 500.0f, .y = 0.0f, .width = 100.0f, .height = 50.0f },
				.folder = ROOT_FOLDER,
			}
		);
		p.move_cluster(f, { 10.0f, 5.0f });
		assert(p.cards[0].rect.x == 10.0f && p.cards[0].rect.y == 5.0f);
		assert(p.cards[1].rect.x == 500.0f);
	};
}

fn void test_collapsed_cluster_hides_cards()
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
		assert(p.card_visible(0));
		assert(p.hit_test({ 50.0f, 25.0f }) == 0);
		p.toggle_collapse(f);
		assert(!p.card_visible(0));
		assert(p.hit_test({ 50.0f, 25.0f }) == -1);
	};
}

fn void test_ensure_folder_chain()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int b = p.ensure_folder("/root/a/b");
		int a = p.folder_by_path("/root/a");
		assert(a >= 0);
		assert(p.folders[b].parent == a);
		assert(p.folders[a].parent == ROOT_FOLDER);
		assert(p.ensure_folder("/root") == ROOT_FOLDER);
		assert(p.folder_by_path("/root/a/b") == b);
	};
}

fn void test_layout_packs_clusters()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int a = p.add_folder("/root/a", ROOT_FOLDER);
		int b = p.add_folder("/root/b", ROOT_FOLDER);
		for (int k = 0; k < 4; k++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/a/f%d.c3", k)
				.copy(tmem), .folder = a, .rect = { .width = 1.0f, .height = 1.0f }, });
		}
		for (int k = 0; k < 4; k++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/b/f%d.c3", k)
				.copy(tmem), .folder = b, .rect = { .width = 1.0f, .height = 1.0f }, });
		}

		p.layout();

		// expanded folders reserve their content bounds, so sibling boxes never overlap
		assert(!rect_intersects(p.cluster_bounds(a), p.cluster_bounds(b)));

		// collapsed chips are packed tightly and never overlap
		p.folders[a].collapsed = true;
		p.folders[b].collapsed = true;
		assert(p.cluster_visual_bounds(a).height == CLUSTER_COLLAPSED_BODY);
		assert(p.cluster_visual_bounds(b).height == CLUSTER_COLLAPSED_BODY);
		assert(!rect_intersects(p.cluster_visual_bounds(a), p.cluster_visual_bounds(b)));
	};
}

fn void test_layout_nests_child_clusters()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int a = p.add_folder("/root/a", ROOT_FOLDER);
		int d = p.add_folder("/root/a/d", a);
		p.cards.push(
			{ .path = (Path)"/root/a/x.c3".copy(tmem), .folder = a, .rect = { .width = 1.0f, .height = 1.0f } }
		);
		p.cards.push(
			{ .path = (Path)"/root/a/d/y.c3".copy(tmem), .folder = d, .rect = { .width = 1.0f, .height = 1.0f } }
		);

		p.layout();

		// the nested folder's box is contained in its parent
		Rect ra = p.cluster_bounds(a);
		Rect rd = p.cluster_visual_bounds(d);
		assert(rd.x >= ra.x - 0.01f && rd.y >= ra.y - 0.01f);
		assert(rd.x + rd.width <= ra.x + ra.width + 0.01f);
		assert(rd.y + rd.height <= ra.y + ra.height + 0.01f);
	};
}

fn void test_open_job_completes_and_cancels()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-open-job");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		(void)tmp.make_dir(tmem, "src");
		(void)tmp.write_text(tmem, "README.md", "x");
		(void)tmp.write_text(tmem, "src/main.c3", "x");
		(void)tmp.make_dir(tmem, "env");
		(void)tmp.write_text(tmem, "env/site.py", "x");
		(void)tmp.write_text(tmem, ".gitignore", "env/\n");

		Project p;
		p.init(tmem);
		OpenJob* job = open_job_create(tmem, &p, (String)dir);
		while (!job.step(1))
		{
		}
		assert(job.phase == OpenPhase.DONE);
		assert(p.cards.len() == 3);
		assert(p.folders.len() == 1);
		assert(job.scanned_dirs >= 2);
		for (sz i = 0; i < p.folders.len(); i++)
		{
			assert(!((String)p.folders[i].path).contains("env"));
		}
		open_job_destroy(job);

		Project cancelled;
		cancelled.init(tmem);
		OpenJob* cancel_job = open_job_create(tmem, &cancelled, (String)dir);
		cancel_job.cancel();
		assert(cancel_job.cancelled);
		assert(cancel_job.phase == OpenPhase.FAILED);
		assert(cancel_job.step(1));
		open_job_destroy(cancel_job);
	};
}

fn void test_resolve_path_absolute()
{
	@pool()
	{
		String? resolved_opt = resolve_path(tmem, "/root/foo");
		if (catch err = resolved_opt)
		{
			test_support::fail("resolve_path failed for absolute path");
			return;
		}
		String resolved = resolved_opt;
		assert(resolved.compare_to("/root/foo") == 0);
	};
}

fn void test_resolve_path_relative()
{
	@pool()
	{
		Path? cwd_opt = path::cwd(tmem);
		if (catch err = cwd_opt)
		{
			test_support::fail("could not read working directory");
			return;
		}
		Path cwd             = cwd_opt;
		String? resolved_opt = resolve_path(tmem, "sub/dir");
		if (catch err = resolved_opt)
		{
			test_support::fail("resolve_path failed for relative path");
			return;
		}
		String resolved = resolved_opt;
		assert(path_is_inside((String)cwd, resolved));
	};
}

fn void test_open_with_trailing_root_separator()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-open-trailing-root");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir          = tmp.path;
		Path src          = tmp.make_dir(tmem, "src");
		Path file         = tmp.write_text(tmem, "src/a.c3", "x");
		String root_slash = string::format(tmem, "%s/", (String)dir);

		Project p;
		p.init(tmem);
		defer p.destroy();
		assert(p.open(root_slash));
		assert(((String)p.root).compare_to((String)dir) == 0);
		assert(p.cards.len() == 1);
		assert(((String)p.cards[0].path).compare_to((String)file) == 0);
		assert(p.folders.len() == 1);
		int folder = p.folder_by_path((String)src);
		assert(folder >= 0);
		assert(p.cards[0].folder == folder);
		assert(p.folder_for((String)file) == folder);

		Rect before = p.cards[0].rect;
		p.move_cluster(folder, { 10.0f, 5.0f });
		assert(p.cards[0].rect.x == before.x + 10.0f);
		assert(p.cards[0].rect.y == before.y + 5.0f);
	};
}

fn void test_folder_drop_with_trailing_root_separator()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-folder-drop-trailing-root");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir             = tmp.path;
		Path sub             = tmp.make_dir(tmem, "sub");
		Path file            = tmp.write_text(tmem, "sub/a.c3", "x");
		Path sub_trailing    = (Path)string::format(tmem, "%s/", (String)sub);
		String root_trailing = string::format(tmem, "%s/", (String)dir);

		Project p;
		test_support::init_project(&p, tmem, (Path)root_trailing);
		defer p.destroy();
		int folder = p.add_folder_from_disk((String)sub_trailing, { 10.0f, 20.0f });
		assert(folder >= 0);
		assert(((String)p.folders[folder].path).compare_to((String)sub) == 0);
		assert(p.cards.len() == 1);
		assert(p.find_card((String)file) == 0);
		assert(p.cards[0].folder == folder);
	};
}

fn void test_move_cluster_with_trailing_folder_separator()
{
	@pool()
	{
		Project p;
		test_support::init_project(&p, tmem, (Path)"/root");
		defer p.destroy();
		int folder = p.add_folder("/root/a/", ROOT_FOLDER);
		p.cards.push(
			{
				.path = (Path)"/root/a/x.c3".copy(tmem),
				.name = "x.c3".copy(tmem),
				.folder = folder,
				.rect = { .x = 0.0f, .y = 0.0f, .width = 10.0f, .height = 10.0f },
			}
		);
		p.move_cluster(folder, { 5.0f, 7.0f });
		assert(p.cards[0].rect.x == 5.0f && p.cards[0].rect.y == 7.0f);
	};
}