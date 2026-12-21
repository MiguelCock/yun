module yun::project @test;

import raylib6::rl;
import std::collections::list;
import std::core::mem;
import std::core::mem::alloc;
import std::io::path;
import std::math;
import yun::canvas;
import yun::card;
import yun::config;
import yun::editor;
import yun::editor_test_helpers;
import yun::highlight;
import yun::input;
import yun::keymap;
import yun::context;
import yun::language;
import yun::lsp;
import yun::markdown;
import yun::menu;
import yun::notify;
import yun::settings;
import yun::skin;
import yun::test_support;
import yun::text;
import yun::ui;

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

macro bool lsp_has_doc(lsp_state_value, path)
{
	for (sz i = 0; i < lsp_state_value.docs.len(); i++)
	{
		if (lsp_state_value.docs[i].path.compare_to(path) == 0) return true;
	}
	return false;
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

fn void test_rename_card_updates_lsp_highlight_and_markdown_state()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-rename-state");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir     = tmp.path;
		Path c3_file = tmp.write_text(tmem, "a.c3", "fn int main() { return 0; }\n");
		Path md_file = tmp.write_text(tmem, "notes.md", "# Title\n\nbody\n");

		test_support::reset_lsp();
		defer test_support::reset_lsp();
		lsp::Lsp lsp_state;
		lsp_state.init(tmem, null);
		defer lsp_state.destroy();
		lsp::lsp_set_active(&lsp_state);

		Project p;
		test_support::init_project(&p, tmem, dir);
		defer p.destroy();
		int c3_index = p.add_card((String)c3_file, { 0.0f, 0.0f });
		int md_index = p.add_card((String)md_file, { 100.0f, 0.0f });
		assert(c3_index >= 0 && md_index >= 0);
		editor::ensure_buffer(&p.cards[c3_index], p.allocator);
		editor::ensure_buffer(&p.cards[md_index], p.allocator);
		assert(p.cards[c3_index].buffer != null);
		assert(p.cards[c3_index].highlight != null);
		assert(p.cards[c3_index].highlight.language == language::Language.C3);
		assert(p.cards[c3_index].view == null);
		assert(p.cards[md_index].buffer != null);
		assert(p.cards[md_index].highlight != null);
		assert(p.cards[md_index].view != null);
		assert(lsp_has_doc(lsp_state, (String)c3_file));
		assert(lsp_has_doc(lsp_state, (String)md_file));

		Path old_c3 = p.cards[c3_index].path.copy(tmem);
		assert(p.rename_card(c3_index, "a.md"));
		Path new_c3 = tmp.child(tmem, "a.md");
		assert(((String)p.cards[c3_index].path).compare_to((String)new_c3) == 0);
		assert(p.cards[c3_index].name.compare_to("a.md") == 0);
		assert(!path::exists(old_c3));
		assert(path::exists(new_c3));
		assert(!lsp_has_doc(lsp_state, (String)old_c3));
		assert(lsp_has_doc(lsp_state, (String)new_c3));
		assert(p.cards[c3_index].highlight != null);
		assert(p.cards[c3_index].highlight.language == language::Language.MARKDOWN);
		assert(p.cards[c3_index].view != null);

		Path old_md = p.cards[md_index].path.copy(tmem);
		assert(p.rename_card(md_index, "notes.txt"));
		Path new_md = tmp.child(tmem, "notes.txt");
		assert(((String)p.cards[md_index].path).compare_to((String)new_md) == 0);
		assert(p.cards[md_index].name.compare_to("notes.txt") == 0);
		assert(!path::exists(old_md));
		assert(path::exists(new_md));
		assert(!lsp_has_doc(lsp_state, (String)old_md));
		assert(!lsp_has_doc(lsp_state, (String)new_md));
		assert(p.cards[md_index].highlight == null);
		assert(p.cards[md_index].view == null);
	};
}

fn void test_move_card_to_folder_updates_lsp_and_path_state()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-move-card-state");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir     = tmp.path;
		Path sub     = tmp.make_dir(tmem, "sub");
		Path c3_file = tmp.write_text(tmem, "a.c3", "fn int main() { return 0; }\n");
		Path md_file = tmp.write_text(tmem, "notes.md", "# Title\n\nbody\n");

		test_support::reset_lsp();
		defer test_support::reset_lsp();
		lsp::Lsp lsp_state;
		lsp_state.init(tmem, null);
		defer lsp_state.destroy();
		lsp::lsp_set_active(&lsp_state);

		Project p;
		test_support::init_project(&p, tmem, dir);
		defer p.destroy();
		int folder   = p.add_folder((String)sub, ROOT_FOLDER);
		int c3_index = p.add_card((String)c3_file, { 0.0f, 0.0f });
		int md_index = p.add_card((String)md_file, { 100.0f, 0.0f });
		assert(c3_index >= 0 && md_index >= 0);
		editor::ensure_buffer(&p.cards[c3_index], p.allocator);
		editor::ensure_buffer(&p.cards[md_index], p.allocator);
		assert(lsp_has_doc(lsp_state, (String)c3_file));
		assert(lsp_has_doc(lsp_state, (String)md_file));

		Path old_c3 = p.cards[c3_index].path.copy(tmem);
		assert(p.move_card_to_folder(c3_index, folder));
		Path new_c3 = tmp.child(tmem, "sub/a.c3");
		assert(((String)p.cards[c3_index].path).compare_to((String)new_c3) == 0);
		assert(p.cards[c3_index].name.compare_to("a.c3") == 0);
		assert(p.cards[c3_index].folder == folder);
		assert(!path::exists(old_c3));
		assert(path::exists(new_c3));
		assert(!lsp_has_doc(lsp_state, (String)old_c3));
		assert(lsp_has_doc(lsp_state, (String)new_c3));
		assert(p.cards[c3_index].highlight != null);
		assert(p.cards[c3_index].highlight.language == language::Language.C3);
		assert(p.folders[folder].card_count == 1);

		Path old_md = p.cards[md_index].path.copy(tmem);
		assert(p.cards[md_index].view != null);
		p.cards[md_index].view.dirty = false;
		assert(p.move_card_to_folder(md_index, folder));
		Path new_md = tmp.child(tmem, "sub/notes.md");
		assert(((String)p.cards[md_index].path).compare_to((String)new_md) == 0);
		assert(p.cards[md_index].name.compare_to("notes.md") == 0);
		assert(p.cards[md_index].folder == folder);
		assert(!path::exists(old_md));
		assert(path::exists(new_md));
		assert(!lsp_has_doc(lsp_state, (String)old_md));
		assert(lsp_has_doc(lsp_state, (String)new_md));
		assert(p.cards[md_index].view != null);
		assert(p.cards[md_index].view.dirty);
		assert(p.folders[folder].card_count == 2);
	};
}

fn void test_open_skips_quoted_and_normalized_submodules()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-submodules-normalized");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		(void)tmp.write_text(tmem, "real.c3", "x");
		(void)tmp.make_dir(tmem, "lib/lua54.c3l");
		(void)tmp.write_text(tmem, "lib/lua54.c3l/inner.c3", "x");
		(void)tmp.make_dir(tmem, "foo");
		(void)tmp.write_text(tmem, "foo/inner.c3", "x");
		(void)tmp.make_dir(tmem, "bar/baz");
		(void)tmp.write_text(tmem, "bar/baz/inner.c3", "x");

		String modules_text = "[submodule \"lua\"]\n\tpath = \"lib/lua54.c3l\"\n\turl = x\n"
			"[submodule \"foo\"]\n\tpath = ./foo/\n\turl = y\n"
			"[submodule \"bar\"]\n\tpath = \"./bar/baz/\"\n\turl = z\n";
		(void)tmp.write_text(tmem, ".gitmodules", modules_text);

		Project p;
		p.init(tmem);
		defer p.destroy();
		assert(p.open((String)dir));
		assert(p.cards.len() == 1);
		assert(((String)p.cards[0].path).compare_to((String)tmp.child(tmem, "real.c3")) == 0);
		assert(p.folder_by_path((String)tmp.child(tmem, "lib/lua54.c3l")) == ROOT_FOLDER);
		assert(p.folder_by_path((String)tmp.child(tmem, "foo")) == ROOT_FOLDER);
		assert(p.folder_by_path((String)tmp.child(tmem, "bar/baz")) == ROOT_FOLDER);

		Project all;
		all.init(tmem);
		defer all.destroy();
		all.skip_nested_repos = false;
		assert(all.open((String)dir));
		assert(all.cards.len() == 4);
	};
}

fn void test_open_scans_directory()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-open-scan");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir    = tmp.path;
		Path src    = tmp.make_dir(tmem, "src");
		Path subdir = tmp.make_dir(tmem, "src/sub");
		(void)tmp.write_text(tmem, "README.md", "x");
		(void)tmp.write_text(tmem, "src/a.c3", "x");
		(void)tmp.write_text(tmem, "src/sub/b.c3", "x");

		Project p;
		p.init(tmem);
		assert(p.open((String)dir));
		assert(p.cards.len() == 3);
		assert(p.folders.len() == 2);
		assert(p.folder_by_path((String)src) >= 0);
		assert(p.folder_by_path((String)subdir) >= 0);

		// opened with every folder collapsed, and cached membership matches folder_for
		for (sz i = 0; i < p.folders.len(); i++)
		{
			assert(p.folders[i].collapsed);
		}
		for (sz i = 0; i < p.cards.len(); i++)
		{
			assert(p.cards[i].folder == p.folder_for((String)p.cards[i].path));
		}
	};
}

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
	assert(!is_valid_name(""));
	assert(!is_valid_name("."));
	assert(!is_valid_name(".."));
	assert(!is_valid_name("a/b"));
	assert(!is_valid_name("a\\b"));
	assert(!is_valid_name("a:b"));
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

fn void test_open_prunes_ignored_dirs()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-prune");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;

		String[] ignored_dirs = { "node_modules", "build", "out", ".git", "src" };
		foreach (String name : ignored_dirs)
		{
			String file = string::format(tmem, "%s/file.txt", name);
			(void)tmp.write_text(tmem, file, "x");
		}
		(void)tmp.write_text(tmem, "root.txt", "x");

		Project p;
		p.init(tmem);
		assert(p.open((String)dir));
		assert(p.cards.len() == 2);
		assert(p.folders.len() == 1);

		Path src = tmp.child(tmem, "src");
		assert(p.folder_by_path((String)src) >= 0);

		Path ignored = tmp.child(tmem, "node_modules");
		assert(p.folder_by_path((String)ignored) == ROOT_FOLDER);

		for (sz i = 0; i < p.cards.len(); i++)
		{
			String path = (String)p.cards[i].path;
			assert(!path.contains("node_modules"));
			assert(p.cards[i].folder == p.folder_for(path));
		}
	};
}
fn void test_double_click_detection()
{
	RLVector2 a    = { 10.0f, 10.0f };
	RLVector2 near = { 12.0f, 11.0f };
	RLVector2 far  = { 40.0f, 10.0f };

	assert(is_double_click(1.0, a, 0.9, a));
	assert(is_double_click(1.0, near, 0.9, a));
	assert(!is_double_click(1.0, far, 0.9, a));
	assert(!is_double_click(1.0, a, 0.5, a));
	assert(!is_double_click(0.8, a, 0.9, a));
}
fn void test_discard_ephemeral()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-ephemeral");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		Path f   = tmp.write_text(tmem, "tmp.c", "x");

		Project p;
		test_support::init_project(&p, tmem, dir);
		int index = p.add_card((String)f, { 0.0f, 0.0f });
		assert(index >= 0);
		assert(p.focused == index);
		assert(p.selected == index);
		p.cards[index].ephemeral = true;

		p.discard_ephemeral(p.focused);
		assert(p.cards.len() == 1);

		p.discard_ephemeral(-1);
		assert(p.cards.len() == 0);
		assert(!path::exists(f));
	};
}

fn void test_cluster_title_hit_only_top_bar()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		int f = p.add_folder("/root/a", ROOT_FOLDER);
		p.folders[f].bounds = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f };
		p.folders[f].bounds_valid = false;

		assert(p.cluster_title_hit(f, { 50.0f, 10.0f }));
		assert(!p.cluster_title_hit(f, { 50.0f, 50.0f }));
		assert(!p.cluster_title_hit(f, { 50.0f, 200.0f }));

		p.toggle_collapse(f);
		assert(p.cluster_title_hit(f, { 50.0f, 10.0f }));
		assert(!p.cluster_title_hit(f, { 50.0f, 50.0f }));
		assert(p.cluster_hit({ 50.0f, 50.0f }) == f);
		assert(p.folder_at({ 50.0f, 50.0f }) == f);
	};
}
fn void test_jump_fade()
{
	assert(jump_fade(10.0, 11.0, 1.0) == 1.0f);
	assert(jump_fade(10.5, 11.0, 1.0) == 0.5f);
	assert(jump_fade(11.0, 11.0, 1.0) == 0.0f);
	assert(jump_fade(11.5, 11.0, 1.0) == 0.0f);
	assert(jump_fade(10.0, 11.0, 0.0) == 0.0f);
}

fn void test_mark_and_clear_jump()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.cards.push({ .path = (Path)"/root/a.c3".copy(tmem), .folder = ROOT_FOLDER });
		p.mark_jump("/root/a.c3", 3, 100.0);
		assert(p.jump_path.compare_to("/root/a.c3") == 0);
		assert(p.jump_line == 3);
		p.clear_jump();
		assert(p.jump_path.len == 0);
		assert(p.jump_line == 0);
	};
}
fn void test_refresh_sleep()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		int folder = p.add_folder("/root/sub", ROOT_FOLDER);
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
				.path = (Path)"/root/b.c3".copy(tmem),
				.rect = { .x = 1000.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f },
				.folder = ROOT_FOLDER,
				.open = true,
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/sub/c.c3".copy(tmem),
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f },
				.folder = folder,
				.open = true,
			}
		);
		p.toggle_collapse(folder);

		Rect visible = { .x = 0.0f, .y = 0.0f, .width = 200.0f, .height = 200.0f };
		p.refresh_sleep(visible, 1.0f);
		assert(!p.cards[0].sleeping);
		assert(p.cards[1].sleeping);
		assert(p.cards[2].sleeping);
		assert(p.awake_count == 1);
		assert(p.asleep_count == 2);

		p.focused = 1;
		p.refresh_sleep(visible, 1.0f);
		assert(!p.cards[1].sleeping);
		assert(p.awake_count == 2);
	};
}
fn void test_next_visible_card()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		int folder = p.add_folder("/root/sub", ROOT_FOLDER);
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
				.folder = folder,
				.open = true,
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/c.c3".copy(tmem),
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f },
				.folder = ROOT_FOLDER,
				.open = true,
			}
		);
		p.toggle_collapse(folder);

		assert(p.next_visible_card(-1, 1) == 0);
		assert(p.next_visible_card(0, 1) == 2);
		assert(p.next_visible_card(2, 1) == 0);
		assert(p.next_visible_card(0, -1) == 2);
		assert(p.next_visible_card(2, -1) == 0);
	};
}
fn void test_item_in_direction()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.card_layout = CardLayout.GRID;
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
				.path = (Path)"/root/b.c3".copy(tmem),
				.rect = { .x = 500.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f },
				.folder = ROOT_FOLDER,
				.open = true,
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/c.c3".copy(tmem),
				.rect = { .x = 0.0f, .y = 500.0f, .width = 100.0f, .height = 100.0f },
				.folder = ROOT_FOLDER,
				.open = true,
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/d.c3".copy(tmem),
				.rect = { .x = 500.0f, .y = 500.0f, .width = 100.0f, .height = 100.0f },
				.folder = ROOT_FOLDER,
				.open = true,
			}
		);

		NavItem item;
		p.select_card(0);
		assert(p.item_in_direction(Dir.RIGHT, &item) && !item.folder && item.index == 1);
		assert(p.item_in_direction(Dir.DOWN, &item) && !item.folder && item.index == 2);
		assert(!p.item_in_direction(Dir.LEFT, &item));
		assert(!p.item_in_direction(Dir.UP, &item));

		p.select_card(1);
		assert(p.item_in_direction(Dir.LEFT, &item) && item.index == 0);

		p.select_card(3);
		assert(p.item_in_direction(Dir.UP, &item) && item.index == 1);
		assert(p.item_in_direction(Dir.LEFT, &item) && item.index == 2);
	};
}

fn void test_nav_scope_is_direct_children()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int sub  = p.add_folder("/root/sub", ROOT_FOLDER);
		int deep = p.add_folder("/root/sub/deep", sub);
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
		p.cards.push(
			{
				.path = (Path)"/root/sub/deep/c.c3".copy(tmem),
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f },
				.folder = deep,
				.open = true,
			}
		);

		// at root: only the root card and the top-level folder chip
		List{NavItem} items;
		items.init(tmem);
		p.current_folder = ROOT_FOLDER;
		p.nav_items(&items);
		assert(items.len() == 2);
		items.clear();

		// inside sub: only its own card and the nested folder chip
		p.current_folder = sub;
		p.nav_items(&items);
		assert(items.len() == 2);
		assert(items[0].index == 1);
		assert(items[1].folder && items[1].index == deep);
	};
}

fn void test_enter_and_leave_folder()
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
				.rect = { .x = 0.0f, .y = 200.0f, .width = 100.0f, .height = 100.0f },
				.folder = sub,
				.open = true,
			}
		);
		p.folders[sub].collapsed = true;

		p.enter_folder(sub);
		assert(p.current_folder == sub);
		assert(!p.folders[sub].collapsed);
		assert(p.selected == 1 && p.selected_cluster == -1);

		assert(p.leave_folder());
		assert(p.current_folder == ROOT_FOLDER);
		assert(p.selected_cluster == sub && p.selected == -1);

		// leaving again at root just clears the selection
		assert(p.leave_folder());
		assert(p.selected == -1 && p.selected_cluster == -1);
	};
}

fn void test_reveal_card_expands_ancestors_and_opens_card()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int a = p.add_folder("/root/a", ROOT_FOLDER);
		int b = p.add_folder("/root/a/b", a);
		p.cards.push(
			{
				.path = (Path)"/root/.gitignore".copy(tmem),
				.name = ".gitignore".copy(tmem),
				.folder = ROOT_FOLDER,
				.open = true,
				.rect = { .width = 100.0f, .height = 50.0f },
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/a/b/target.c3".copy(tmem),
				.name = "target.c3".copy(tmem),
				.folder = b,
				.open = false,
				.rect = { .width = 100.0f, .height = 50.0f },
			}
		);
		p.folders[a].collapsed = true;
		p.folders[b].collapsed = true;
		p.layout();
		p.current_folder = ROOT_FOLDER;
		p.select_card(0);
		p.reveal_card(1);
		p.focus(1);
		p.ensure_selection();
		assert(!p.folders[a].collapsed);
		assert(!p.folders[b].collapsed);
		assert(p.card_visible(1));
		assert(p.cards[1].open);
		assert(p.current_folder == b);
		assert(p.focused == 1 && p.selected == 1);
		p.destroy();
	};
}

fn void test_reveal_card_opens_card_in_expanded_folder()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int a = p.add_folder("/root/a", ROOT_FOLDER);
		for (int k = 0; k < 8; k++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/a/f%d.c3", k)
				.copy(tmem), .folder = a, .rect = { .width = 1.0f, .height = 1.0f }, });
		}
		p.cards.push(
			{
				.path = (Path)"/root/root.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.rect = { .width = 1.0f, .height = 1.0f },
			}
		);
		p.folders[a].collapsed = true;
		p.layout();
		p.reveal_card(0);
		assert(!p.folders[a].collapsed);
		assert(p.cards[0].open);
		p.destroy();
	};
}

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

fn void test_layout_compact_square()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int a = p.add_folder("/root/a", ROOT_FOLDER);
		int b = p.add_folder("/root/b", ROOT_FOLDER);
		int d = p.add_folder("/root/a/d", a);
		for (int k = 0; k < 6; k++)
		{
			String path = string::format(tmem, "/root/b/f%d.c3", k);
			p.cards.push(
				{
					.path = (Path)path.copy(tmem),
					.folder = b,
					.rect = { .width = 1.0f, .height = 1.0f },
				}
			);
		}
		for (int k = 0; k < 6; k++)
		{
			String path = string::format(tmem, "/root/a/d/g%d.c3", k);
			p.cards.push(
				{
					.path = (Path)path.copy(tmem),
					.folder = d,
					.rect = { .width = 1.0f, .height = 1.0f },
				}
			);
		}

		p.layout();

		// the nested cluster is contained in its parent
		Rect ra = p.cluster_bounds(a);
		Rect rd = p.cluster_visual_bounds(d);
		assert(rd.x >= ra.x - 0.01f && rd.y >= ra.y - 0.01f);
		assert(rd.x + rd.width <= ra.x + ra.width + 0.01f);
		assert(rd.y + rd.height <= ra.y + ra.height + 0.01f);

		// top-level siblings reserve their full expanded footprints and never overlap
		Rect rb = p.cluster_bounds(b);
		assert(!rect_intersects(ra, rb));

		// the overall footprint is roughly square
		Rect out;
		assert(p.content_bounds(&out));
		float ratio = out.width / out.height;
		assert(ratio >= 0.5f && ratio <= 2.0f);
	};
}
fn void test_cards_revision_bumps()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int r0    = p.cards_revision;
		int index = p.append_card("/root/a.c3", { 0.0f, 0.0f });
		assert(index == 0);
		assert(p.cards_revision == r0 + 1);
		p.remove_card(0);
		assert(p.cards_revision == r0 + 2);
	};
}
fn void test_project_destroy_frees_owned_memory()
{
	Project p;
	p.init(mem);
	p.append_card("/root/a.c3", { 0.0f, 0.0f });
	p.append_card("/root/b.c3", { 0.0f, 0.0f });
	(void)p.add_folder("/root/sub", ROOT_FOLDER);
	p.mark_jump("/root/a.c3", 3, 0.0);
	p.destroy();
}

fn void test_project_reset_releases_cards()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.append_card("/root/a.c3", { 0.0f, 0.0f });
		(void)p.add_folder("/root/sub", ROOT_FOLDER);
		p.reset();
		assert(p.cards.len() == 0);
		assert(p.folders.len() == 0);
		p.destroy();
	};
}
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
fn void test_open_skips_submodules()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-submodules");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		(void)tmp.write_text(tmem, "real.c3", "x");

		(void)tmp.make_dir(tmem, "nested");
		(void)tmp.write_text(tmem, "nested/.git", "x");
		(void)tmp.write_text(tmem, "nested/inner.c3", "x");

		(void)tmp.make_dir(tmem, "vendorsub");
		(void)tmp.write_text(tmem, "vendorsub/lib.c3", "x");

		String modules_text = "[submodule \"vendorsub\"]\n\tpath = vendorsub\n\turl = x\n";
		(void)tmp.write_text(tmem, ".gitmodules", modules_text);

		Project p;
		p.init(tmem);
		assert(p.open((String)dir));
		assert(p.cards.len() == 1);
		assert(p.folders.len() == 0);

		Project p2;
		p2.init(tmem);
		p2.skip_nested_repos = false;
		assert(p2.open((String)dir));
		assert(p2.cards.len() == 3);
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
fn void test_stack_card_layout_positions()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.card_layout = CardLayout.DECK;
		List{int} ids;
		ids.init(tmem);
		for (int i = 0; i < 12; i++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/%d.c3", i),
					.name = string::format(tmem, "%d.c3", i),
					.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 50.0f },
					.folder = ROOT_FOLDER,
				}
			);
			ids.push(i);
		}
		p.place_cards_block(&ids, 0.0f, 0.0f, 100.0f, 50.0f, 10.0f);
		assert(p.cards[0].rect.x == 0.0f && p.cards[0].rect.y == 0.0f);
		assert(p.cards[1].rect.x > 0.0f && p.cards[1].rect.y > 0.0f);
		assert(p.cards[10].rect.x > p.cards[0].rect.x);
		assert(p.cards[10].rect.y == 0.0f);

		p.card_layout = CardLayout.FAN;
		p.place_cards_block(&ids, 0.0f, 0.0f, 100.0f, 50.0f, 10.0f);
		assert(p.cards[1].rect.x > p.cards[0].rect.x);
		p.destroy();
		ids.free();
	};
}
fn void test_layout_is_selection_independent()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.card_layout = CardLayout.DECK;
		for (int i = 0; i < 12; i++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/%d.c3", i),
					.name = string::format(tmem, "%d.c3", i),
					.folder = ROOT_FOLDER,
					.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 50.0f },
				}
			);
		}
		p.layout();
		Rect[12] before;
		for (int i = 0; i < 12; i++) before[i] = p.cards[i].rect;
		for (int i = 0; i < 12; i++)
		{
			p.select_card(i);
			p.layout();
			for (int k = 0; k < 12; k++)
			{
				assert(p.cards[k].rect.x == before[k].x);
				assert(p.cards[k].rect.y == before[k].y);
			}
			p.focus(i);
			for (int k = 0; k < 12; k++)
			{
				assert(p.cards[k].rect.x == before[k].x);
				assert(p.cards[k].rect.y == before[k].y);
			}
		}
		p.destroy();
	};
}

fn void test_deck_direction_nav_walks_full_stack()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.card_layout = CardLayout.DECK;
		for (int i = 0; i < 10; i++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/%d.c3", i),
					.name = string::format(tmem, "%d.c3", i),
					.folder = ROOT_FOLDER,
					.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 50.0f },
				}
			);
		}
		p.layout();
		p.select_card(8);
		NavItem item;
		assert(p.item_in_direction(Dir.UP, &item));
		assert(!item.folder && item.index == 7);
		p.select_nav_item(item);
		assert(p.item_in_direction(Dir.UP, &item));
		assert(!item.folder && item.index == 6);
		p.destroy();
	};
}

fn void test_deck_hit_test_after_keyboard_selection()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.card_layout = CardLayout.DECK;
		for (int i = 0; i < 10; i++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/%d.c3", i),
					.name = string::format(tmem, "%d.c3", i),
					.folder = ROOT_FOLDER,
					.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 50.0f },
				}
			);
		}
		p.layout();
		p.selected = 5;
		p.focused = 0;
		p.editing = false;
		for (int i = 0; i < 10; i++)
		{
			RLVector2 title = { p.cards[i].rect.x + 20.0f, p.cards[i].rect.y + 10.0f };
			assert(p.hit_test(title) == i);
		}
		p.destroy();
	};
}

fn void test_layout_skips_active_interactions()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.card_layout = CardLayout.DECK;
		for (int i = 0; i < 4; i++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/%d.c3", i),
					.name = string::format(tmem, "%d.c3", i),
					.folder = ROOT_FOLDER,
					.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 50.0f },
				}
			);
		}
		p.layout();
		Rect before = p.cards[0].rect;
		p.drag_card = true;
		p.drag_index = 0;
		p.drag_origin_rect = before;
		assert(!p.layout_idle());
		assert(p.cards[0].rect.x == before.x && p.cards[0].rect.y == before.y);
		p.drag_card = false;
		p.resizing = true;
		p.resize_card = 1;
		assert(!p.layout_idle());
		p.resizing = false;
		p.selecting = true;
		assert(!p.layout_idle());
		p.selecting = false;
		assert(p.layout_idle());
		p.destroy();
	};
}
fn void test_collapsed_body_is_stable_when_hidden_content_changes()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		int f = p.add_folder("/root/a", ROOT_FOLDER);
		p.cards.push(
			{
				.path = (Path)"/root/a/x.c3".copy(tmem),
				.rect = { .x = 0.0f, .y = 0.0f, .width = 1000.0f, .height = 1000.0f },
				.folder = f,
			}
		);
		p.layout();
		p.toggle_collapse(f);
		Rect body = p.cluster_visual_bounds(f);
		p.cards[0].move_by({ 400.0f, 500.0f });
		p.invalidate_bounds_for_card(0);
		Rect moved = p.cluster_visual_bounds(f);
		assert(moved.x == body.x && moved.y == body.y);
		assert(moved.width == body.width && moved.height == body.height);
		p.destroy();
	};
}

fn void test_no_folder_clone_at_viewport_origin()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		int f = p.add_folder("/root/a", ROOT_FOLDER);
		p.folders[f].collapsed = true;
		p.folders[f].body = { .x = 1000.0f, .y = 1000.0f, .width = 240.0f, .height = 140.0f };
		assert(p.cluster_hit({ 0.0f, 0.0f }) == ROOT_FOLDER);
		assert(p.folder_at({ 0.0f, 0.0f }) == ROOT_FOLDER);
		p.destroy();
	};
}
fn void test_collapsed_bodies_group_with_cards()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int a = p.add_folder("/root/a", ROOT_FOLDER);
		int b = p.add_folder("/root/b", ROOT_FOLDER);
		p.cards.push(
			{
				.path = (Path)"/root/root.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.rect = { .width = 1.0f, .height = 1.0f },
			}
		);
		for (int i = 0; i < 4; i++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/a/%d.c3", i),
					.folder = a,
					.rect = { .width = 1.0f, .height = 1.0f },
				}
			);
		}
		for (int i = 0; i < 4; i++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/b/%d.c3", i),
					.folder = b,
					.rect = { .width = 1.0f, .height = 1.0f },
				}
			);
		}
		p.layout();
		p.folders[a].collapsed = true;
		p.folders[b].collapsed = true;
		Rect ra = p.cluster_visual_bounds(a);
		Rect rb = p.cluster_visual_bounds(b);
		Rect rc = p.cards[0].rect;
		assert(!rect_intersects(ra, rb));
		assert(!rect_intersects(ra, rc));
		assert(!rect_intersects(rb, rc));
		Rect all;
		assert(p.content_bounds(&all));
		assert(ra.x >= all.x && ra.y >= all.y && ra.x + ra.width <= all.x + all.width
			&& ra.y + ra.height <= all.y + all.height);
		p.destroy();
	};
}
fn void test_opening_folder_keeps_open_subfolder_visible()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int a      = p.add_folder("/root/a", ROOT_FOLDER);
		int b      = p.add_folder("/root/a/b", a);
		int c      = p.add_folder("/root/a/c", a);
		int card_b = (int)p.cards.len();
		p.cards.push(
			{
				.path = (Path)"/root/a/b/b.c3".copy(tmem),
				.name = "b.c3".copy(tmem),
				.folder = b,
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f },
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/a/c/c.c3".copy(tmem),
				.name = "c.c3".copy(tmem),
				.folder = c,
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f },
			}
		);
		p.folders[a].collapsed = true;
		p.folders[b].collapsed = false;
		p.folders[c].collapsed = true;
		p.layout();
		p.enter_folder(a);
		assert(!p.folders[a].collapsed);
		assert(!p.folders[b].collapsed);
		assert(p.folders[c].collapsed);
		assert(p.cluster_visible(b));
		assert(p.cluster_visible(c));
		assert(p.card_visible(card_b));
		assert(!p.card_visible(card_b + 1));
		Rect rb = p.cluster_visual_bounds(b);
		Rect rc = p.cluster_visual_bounds(c);
		assert(rb.width > 0.0f && rb.height > 0.0f);
		assert(rc.width > 0.0f && rc.height > 0.0f);
		p.destroy();
	};
}

fn void test_title_expansion_keeps_subfolders_visible()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int a      = p.add_folder("/root/a", ROOT_FOLDER);
		int b      = p.add_folder("/root/a/b", a);
		int card_b = (int)p.cards.len();
		p.cards.push(
			{
				.path = (Path)"/root/a/b/b.c3".copy(tmem),
				.name = "b.c3".copy(tmem),
				.folder = b,
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f },
			}
		);
		p.folders[a].collapsed = true;
		p.folders[b].collapsed = false;
		p.layout();
		p.toggle_collapse(a);
		assert(!p.folders[a].collapsed);
		assert(!p.folders[b].collapsed);
		assert(p.cluster_visible(b));
		assert(p.card_visible(card_b));
		Rect rb = p.cluster_visual_bounds(b);
		assert(rb.width > 0.0f && rb.height > 0.0f);
		p.destroy();
	};
}

fn void test_layout_expanded_cluster_does_not_overlap_root_cards()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int a = p.add_folder("/root/a", ROOT_FOLDER);
		for (int k = 0; k < 8; k++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/a/f%d.c3", k)
				.copy(tmem), .folder = a, .rect = { .width = 1.0f, .height = 1.0f }, });
		}
		int root_card = (int)p.cards.len();
		p.cards.push(
			{
				.path = (Path)"/root/root.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.rect = { .width = 1.0f, .height = 1.0f },
			}
		);
		p.layout();
		assert(!rect_intersects(p.cluster_bounds(a), p.cards[root_card].rect));
	};
}

fn void test_layout_expanded_child_does_not_overlap_sibling()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int a      = p.add_folder("/root/a", ROOT_FOLDER);
		int open   = p.add_folder("/root/a/open", a);
		int closed = p.add_folder("/root/a/closed", a);
		for (int k = 0; k < 8; k++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/a/open/f%d.c3", k)
				.copy(tmem), .folder = open, .rect = { .width = 1.0f, .height = 1.0f }, });
		}
		p.folders[a].collapsed = false;
		p.folders[open].collapsed = false;
		p.folders[closed].collapsed = true;
		p.layout();
		assert(!rect_intersects(p.cluster_bounds(open), p.cluster_visual_bounds(closed)));
	};
}
fn void test_enter_folder_expands_in_place()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int a = p.add_folder("/root/a", ROOT_FOLDER);
		for (int k = 0; k < 8; k++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/a/f%d.c3", k)
				.copy(tmem), .folder = a, .rect = { .width = 1.0f, .height = 1.0f }, });
		}
		int root_card = (int)p.cards.len();
		p.cards.push(
			{
				.path = (Path)"/root/root.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.rect = { .width = 1.0f, .height = 1.0f },
			}
		);
		p.folders[a].collapsed = true;
		p.layout();
		Rect root_before  = p.cards[root_card].rect;
		Rect inner_before = p.cards[0].rect;
		p.enter_folder(a);
		assert(!p.folders[a].collapsed);
		assert(p.cards[root_card].rect.x == root_before.x && p.cards[root_card].rect.y == root_before.y);
		assert(p.cards[root_card].rect.width == root_before.width);
		assert(p.cards[root_card].rect.height == root_before.height);
		assert(p.cards[0].rect.x == inner_before.x && p.cards[0].rect.y == inner_before.y);
		assert(rect_intersects(p.cluster_bounds(a), p.cards[root_card].rect));
	};
}
fn void test_title_expansion_expands_in_place_with_overlap()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int a = p.add_folder("/root/a", ROOT_FOLDER);
		for (int k = 0; k < 8; k++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/a/f%d.c3", k)
				.copy(tmem), .folder = a, .rect = { .width = 1.0f, .height = 1.0f }, });
		}
		int root_card = (int)p.cards.len();
		p.cards.push(
			{
				.path = (Path)"/root/root.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.rect = { .width = 1.0f, .height = 1.0f },
			}
		);
		p.layout();
		Rect expanded = p.cluster_bounds(a);
		p.cards[root_card].rect = {
			.x = expanded.x + expanded.width * 0.5f,
			.y = expanded.y + expanded.height * 0.5f,
			.width = 100.0f,
			.height = 100.0f,
		};
		Rect root_before  = p.cards[root_card].rect;
		Rect inner_before = p.cards[0].rect;
		p.toggle_collapse(a);
		assert(p.folders[a].collapsed);
		p.toggle_collapse(a);
		assert(!p.folders[a].collapsed);
		assert(p.cards[root_card].rect.x == root_before.x && p.cards[root_card].rect.y == root_before.y);
		assert(p.cards[root_card].rect.width == root_before.width);
		assert(p.cards[root_card].rect.height == root_before.height);
		assert(p.cards[0].rect.x == inner_before.x && p.cards[0].rect.y == inner_before.y);
		assert(rect_intersects(p.cluster_bounds(a), p.cards[root_card].rect));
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
fn void test_stacked_horizontal_nav_moves_between_stacks()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.card_layout = CardLayout.DECK;
		for (int i = 0; i < 25; i++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/%d.c3", i),
					.name = string::format(tmem, "%d.c3", i),
					.folder = ROOT_FOLDER,
					.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 50.0f },
				}
			);
		}
		p.layout();
		NavItem item;
		p.select_card(2);
		assert(p.item_in_direction(Dir.RIGHT, &item) && !item.folder && item.index == 12);
		p.select_nav_item(item);
		assert(p.item_in_direction(Dir.RIGHT, &item) && !item.folder && item.index == 22);
		p.select_nav_item(item);
		assert(!p.item_in_direction(Dir.RIGHT, &item));
		assert(p.item_in_direction(Dir.LEFT, &item) && !item.folder && item.index == 12);
		p.select_nav_item(item);
		assert(p.item_in_direction(Dir.LEFT, &item) && !item.folder && item.index == 2);
		p.select_nav_item(item);
		assert(!p.item_in_direction(Dir.LEFT, &item));
		p.destroy();
	};
}

fn void test_side_by_side_cards_are_reachable_with_arrows_in_stacked_layouts()
{
	@pool()
	{
		CardLayout[2] layouts = { CardLayout.DECK, CardLayout.FAN };
		for (usz l = 0; l < layouts.len; l++)
		{
			Project p;
			p.init(tmem);
			p.card_layout = layouts[l];
			for (int i = 0; i < 4; i++)
			{
				p.cards.push(
					{
						.path = (Path)string::format(tmem, "/root/%d.c3", i),
						.name = string::format(tmem, "%d.c3", i),
						.folder = ROOT_FOLDER,
						.open = true,
						.rect = { .x = (float)i * 180.0f, .y = 0.0f, .width = 100.0f, .height = 120.0f },
					}
				);
			}
			NavItem item;
			p.select_card(0);
			for (int expected = 1; expected < 4; expected++)
			{
				assert(p.item_in_direction(Dir.RIGHT, &item));
				assert(!item.folder && item.index == expected);
				p.select_nav_item(item);
			}
			assert(!p.item_in_direction(Dir.RIGHT, &item));
			for (int expected = 2; expected >= 0; expected--)
			{
				assert(p.item_in_direction(Dir.LEFT, &item));
				assert(!item.folder && item.index == expected);
				p.select_nav_item(item);
			}
			assert(!p.item_in_direction(Dir.LEFT, &item));
			p.destroy();
		}
	};
}

fn void test_stack_navigation_prefers_adjacent_stack_over_folder_above()
{
	@pool()
	{
		CardLayout[2] layouts = { CardLayout.DECK, CardLayout.FAN };
		for (usz l = 0; l < layouts.len; l++)
		{
			Project p;
			p.init(tmem);
			p.root = (Path)"/root".copy(tmem);
			int src = p.add_folder("/root/src", ROOT_FOLDER);
			int app = p.add_folder("/root/src/app", src);
			int ui  = p.add_folder("/root/src/ui", src);
			for (int i = 0; i < 22; i++)
			{
				p.cards.push(
					{
						.path = (Path)string::format(tmem, "/root/src/file%d.c3", i),
						.name = string::format(tmem, "file%d.c3", i),
						.folder = src,
						.open = true,
					}
				);
			}
			p.folders[app].collapsed = true;
			p.folders[ui].collapsed = true;
			p.card_layout = layouts[l];
			p.current_folder = src;
			p.layout();
			assert(p.cluster_visual_bounds(app).y + p.cluster_visual_bounds(app).height < p.cards[10].rect.y + 0.001f);
			assert(p.cluster_visual_bounds(ui).y + p.cluster_visual_bounds(ui).height < p.cards[10].rect.y + 0.001f);
			p.select_card(10);
			NavItem item;
			assert(p.item_in_direction(Dir.LEFT, &item));
			assert(!item.folder && item.index == 0);
			p.select_nav_item(item);
			p.select_card(10);
			assert(p.item_in_direction(Dir.RIGHT, &item));
			assert(!item.folder && item.index == 20);
			p.select_card(11);
			assert(p.item_in_direction(Dir.UP, &item));
			assert(!item.folder && item.index == 10);
			p.destroy();
		}
	};
}

fn void test_stacked_horizontal_nav_clamps_short_stack()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.card_layout = CardLayout.FAN;
		for (int i = 0; i < 12; i++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/%d.c3", i),
					.name = string::format(tmem, "%d.c3", i),
					.folder = ROOT_FOLDER,
					.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 50.0f },
				}
			);
		}
		p.layout();
		p.select_card(2);
		NavItem item;
		assert(p.item_in_direction(Dir.RIGHT, &item) && !item.folder && item.index == 11);
		p.select_nav_item(item);
		assert(!p.item_in_direction(Dir.RIGHT, &item));
		p.destroy();
	};
}

fn void test_nav_ray_band_prefers_direct_hit_over_nearer_angled_item()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.card_layout = CardLayout.GRID;
		p.cards.push(
			{
				.path = (Path)"/root/a.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.open = true,
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f },
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/b.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.open = true,
				.rect = { .x = 400.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f },
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/c.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.open = true,
				.rect = { .x = 120.0f, .y = 180.0f, .width = 100.0f, .height = 100.0f },
			}
		);
		NavItem item;
		p.select_card(0);
		assert(p.item_in_direction(Dir.RIGHT, &item));
		assert(!item.folder && item.index == 1);
		p.destroy();
	};
}

fn void test_nav_fallback_reaches_offset_folder_above()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int src = p.add_folder("/root/src", ROOT_FOLDER);
		p.folders[src].bounds = { .x = 300.0f, .y = -300.0f, .width = 200.0f, .height = 200.0f };
		p.folders[src].bounds_valid = true;
		p.cards.push(
			{
				.path = (Path)"/root/a.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.open = true,
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f },
			}
		);
		NavItem item;
		p.select_card(0);
		assert(p.item_in_direction(Dir.UP, &item));
		assert(item.folder && item.index == src);
		p.destroy();
	};
}

fn void test_deck_nav_does_not_group_vertically_separate_rows()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.card_layout = CardLayout.DECK;
		p.cards.push(
			{
				.path = (Path)"/root/a.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.open = true,
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 50.0f },
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/b.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.open = true,
				.rect = { .x = 0.0f, .y = 300.0f, .width = 100.0f, .height = 50.0f },
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/c.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.open = true,
				.rect = { .x = 200.0f, .y = 300.0f, .width = 100.0f, .height = 50.0f },
			}
		);
		p.select_card(0);
		NavItem item;
		assert(p.item_in_direction(Dir.RIGHT, &item));
		assert(!item.folder && item.index == 2);
		assert(p.item_in_direction(Dir.DOWN, &item));
		assert(!item.folder && item.index == 1);
		p.destroy();
	};
}

fn void test_handle_keyboard_requires_editing_mode()
{
	defer input::virtual_activate(false);
	defer test_support::reset_editor();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-edit-mode");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file = tmp.write_text(tmem, "a.c3", "one\ntwo\nthree\n");

		Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.add_card((String)file, { 0.0f, 0.0f });
		assert(index >= 0);
		editor::ensure_buffer(&p.cards[index], p.allocator);
		assert(p.cards[index].buffer != null);
		EditorMetrics metrics = editor::default_metrics();
		p.set_editor_metrics(metrics);

		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);

		p.focus(index);
		p.cards[index].cursor = 0;
		p.editing = false;

		input::InputState previous;
		previous.reset();
		input::InputState current;
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.DOWN, true));
		input::InputSnapshot move_snap = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(move_snap);
		p.handle_keyboard(&km, false, metrics, null);
		assert(p.cards[index].cursor == 0);

		previous.reset();
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.DOWN, true));
		input::InputSnapshot edit_snap = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(edit_snap);
		p.editing = true;
		p.handle_keyboard(&km, false, metrics, null);
		assert(p.cards[index].cursor > 0);
	};
}

fn void test_folder_bounds_use_closed_card_height()
{
	test_support::reset_skin(tmem);
	defer skin::shutdown();
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int f = p.add_folder("/root/a", ROOT_FOLDER);
		p.cards.push(
			{
				.path = (Path)"/root/a/x.c3".copy(tmem),
				.folder = f,
				.open = true,
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f },
			}
		);
		p.layout();
		Rect open_bounds = p.cluster_bounds(f);
		p.set_card_open(0, false);
		Rect closed_bounds = p.cluster_bounds(f);
		float closed_h     = ui::pxf(skin::closed_height());
		float pad          = ui::pxf(CLUSTER_PADDING);
		float title        = ui::pxf(CLUSTER_TITLE_HEIGHT);
		assert(open_bounds.height > closed_bounds.height);
		assert(math::is_approx(closed_bounds.height, closed_h + pad * 2.0f + title, 0.01f));
		assert(math::is_approx(closed_bounds.width, open_bounds.width, 0.01f));
		p.destroy();
	};
}

fn void test_layout_uses_effective_card_heights()
{
	test_support::reset_skin(tmem);
	defer skin::shutdown();
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		p.card_layout = CardLayout.GRID;
		int f = p.add_folder("/root/a", ROOT_FOLDER);
		for (int k = 0; k < 6; k++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/a/f%d.c3", k)
				.copy(tmem), .folder = f, .open = false, .rect = { .width = 1.0f, .height = 1.0f }, });
		}
		p.layout();
		float closed_h = ui::pxf(skin::closed_height());
		float gap      = ui::pxf((float)CARD_GAP);
		assert(math::is_approx(p.cards[3].rect.y - p.cards[0].rect.y, closed_h + gap, 0.01f));
		Rect neighbor = p.cards[3].rect;
		p.set_card_open(0, true);
		assert(p.cards[3].rect.x == neighbor.x && p.cards[3].rect.y == neighbor.y);
		assert(p.cards[3].rect.width == neighbor.width && p.cards[3].rect.height == neighbor.height);
		assert(rect_intersects(p.cards[0].effective_rect(), p.cards[3].effective_rect()));
		p.set_card_open(0, false);
		assert(p.cards[3].rect.x == neighbor.x && p.cards[3].rect.y == neighbor.y);
		p.destroy();
	};
}

fn void test_deck_folder_bounds_use_closed_card_height()
{
	test_support::reset_skin(tmem);
	defer skin::shutdown();
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		p.card_layout = CardLayout.DECK;
		int f = p.add_folder("/root/a", ROOT_FOLDER);
		for (int k = 0; k < 4; k++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/a/f%d.c3", k)
				.copy(tmem), .folder = f, .open = true, .rect = { .width = 1.0f, .height = 1.0f }, });
		}
		p.layout();
		Rect open_bounds = p.cluster_bounds(f);
		for (int k = 0; k < 4; k++) p.cards[k].open = false;
		p.layout();
		Rect closed_bounds = p.cluster_bounds(f);
		float step_y       = ui::pxf(card::CARD_TITLE_HEIGHT) + ui::pxf(STACK_GAP);
		float closed_h     = ui::pxf(skin::closed_height());
		float pad          = ui::pxf(CLUSTER_PADDING);
		float title        = ui::pxf(CLUSTER_TITLE_HEIGHT);
		float expected     = 3.0f * step_y + closed_h + pad * 2.0f + title;
		assert(open_bounds.height > closed_bounds.height);
		assert(math::is_approx(closed_bounds.height, expected, 0.01f));
		p.destroy();
	};
}

fn void test_refresh_sleep_unloads_clean_buffers_and_reloads()
{
	defer test_support::reset_editor();
	defer test_support::reset_lsp();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-sleep-unload");
		defer test_support::temp_dir_cleanup(&tmp);
		Path a = tmp.write_text(tmem, "a.c3", "one\ntwo\n");
		Path b = tmp.write_text(tmem, "b.c3", "three\nfour\n");
		Path c = tmp.write_text(tmem, "c.c3", "five\n");

		Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int ia = p.append_card((String)a, { 0.0f, 0.0f });
		int ib = p.append_card((String)b, { 1000.0f, 0.0f });
		int ic = p.append_card((String)c, { 2000.0f, 0.0f });
		p.cards[ia].rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f };
		p.cards[ib].rect = { .x = 1000.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f };
		p.cards[ic].rect = { .x = 2000.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f };
		p.cards[ia].open = true;
		p.cards[ib].open = true;
		p.cards[ic].open = true;
		editor::ensure_buffer(&p.cards[ia], p.allocator);
		editor::ensure_buffer(&p.cards[ib], p.allocator);
		editor::ensure_buffer(&p.cards[ic], p.allocator);
		p.cards[ic].dirty = true;

		Rect visible = { .x = 0.0f, .y = 0.0f, .width = 200.0f, .height = 200.0f };
		p.refresh_sleep(visible, 1.0f);
		assert(!p.cards[ia].sleeping && p.cards[ia].buffer != null);
		assert(p.cards[ib].sleeping && p.cards[ib].buffer == null && p.cards[ib].buffer_unloaded);
		assert(p.cards[ib].history == null && p.cards[ib].highlight == null);
		assert(p.cards[ic].sleeping && p.cards[ic].buffer != null);

		Rect all = { .x = -100.0f, .y = -100.0f, .width = 3000.0f, .height = 3000.0f };
		p.refresh_sleep(all, 1.0f);
		assert(!p.cards[ib].sleeping && p.cards[ib].buffer != null && !p.cards[ib].buffer_unloaded);
		assert(editor::line_text(p.cards[ib].buffer, 0, tmem).compare_to("three") == 0);
	};
}

fn void test_open_job_frees_scanned_entries()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-open-job-memory");
		defer test_support::temp_dir_cleanup(&tmp);
		(void)tmp.write_text(tmem, "root.c3", "module root;\n");
		(void)tmp.write_text(tmem, ".gitignore", "ignored/\n");
		(void)tmp.make_dir(tmem, "sub");
		(void)tmp.write_text(tmem, "sub/child.c3", "module child;\n");
		(void)tmp.write_text(tmem, "ignored/skip.c3", "module skip;\n");

		TrackingAllocator tracker;
		tracker.init(mem);
		defer tracker.free();
		Allocator alloc = &tracker;
		Project p;
		test_support::init_project(&p, alloc, tmp.path);
		OpenJob* job = open_job_create(alloc, &p, (String)tmp.path);
		while (!job.step(1))
		{
		}
		assert(job.phase == OpenPhase.DONE);
		open_job_destroy(job);
		p.destroy();
		assert(tracker.allocation_count() == 0);
	};
}

fn void test_external_card_copy_frees_source_bytes()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-external-copy-memory");
		defer test_support::temp_dir_cleanup(&tmp);
		Path source = tmp.write_text(tmem, "external.c3", "module external;\nfn void x() {}\n");
		Path root   = tmp.make_dir(tmem, "project");
		TrackingAllocator tracker;
		tracker.init(mem);
		defer tracker.free();
		Allocator alloc = &tracker;
		Project p;
		test_support::init_project(&p, alloc, root);
		int index = p.add_card((String)source, { 0.0f, 0.0f });
		assert(index >= 0);
		assert(p.find_card((String)source) == -1);
		p.destroy();
		assert(tracker.allocation_count() == 0);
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

fn void test_multi_selection_state_helpers()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		for (int i = 0; i < 5; i++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/f%d.c3", i)
				.copy(tmem), .name = string::format(tmem, "f%d.c3", i)
					.copy(
						tmem
					), .folder = ROOT_FOLDER, .open = true, .rect = {
						.x = (float)i * 100.0f,
						.y = 0.0f,
						.width = 80.0f,
						.height = 60.0f,
					}, });
		}
		p.select_card(0);
		assert(p.selected == 0 && p.selection_count() == 1 && p.is_card_selected(0));
		assert(!p.is_card_selected(1));
		p.selection_add(2);
		p.selection_add(1);
		assert(p.selection_group.len() == 2);
		assert(p.selection_group[0] == 1 && p.selection_group[1] == 2);
		assert(p.selection_count() == 3);
		assert(p.is_card_selected(1) && p.is_card_selected(2));
		p.selection_toggle(1);
		assert(!p.is_card_selected(1));
		assert(p.selected == 0 && p.selection_count() == 2);
		p.selection_toggle(3);
		assert(p.selection_count() == 3 && p.selected == 0);
		p.selection_toggle(0);
		assert(p.selected == 2);
		assert(p.selection_group.len() == 1 && p.selection_group[0] == 3);
		assert(p.selection_count() == 2);
		p.selection_toggle(2);
		assert(p.selected == 3 && p.selection_group.len() == 0 && p.selection_count() == 1);
		p.selection_toggle(3);
		assert(p.selected == -1 && p.selection_count() == 0);
		p.select_card(1);
		p.selection_add(3);
		p.select_folder(0);
		assert(p.selected == -1 && p.selected_cluster == 0 && p.selection_count() == 0);
		p.select_card(2);
		p.selection_add(4);
		p.select_card(0);
		assert(p.selection_group.len() == 0 && p.selection_count() == 1 && p.is_card_selected(0));
		p.clear_selection();
		assert(p.selected == -1 && p.selected_cluster == -1 && p.selection_count() == 0);
		p.destroy();
	};
}

fn void test_multi_selection_removal_discard_and_reset()
{
	@pool()
	{
		Project p;
		p.init(tmem);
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
		p.select_card(1);
		p.selection_add(3);
		p.selection_add(4);
		p.remove_card(1);
		assert(p.cards.len() == 4);
		assert(p.selected == 2 && p.selection_group.len() == 1 && p.selection_group[0] == 3);
		assert(p.is_card_selected(2) && p.is_card_selected(3));
		p.remove_card(0);
		assert(p.cards.len() == 3);
		assert(p.selected == 1 && p.selection_group.len() == 1 && p.selection_group[0] == 2);
		p.select_card(0);
		p.selection_add(2);
		p.remove_card(1);
		assert(p.selected == 0 && p.selection_group.len() == 1 && p.selection_group[0] == 1);
		p.remove_card(0);
		assert(p.selected == 0 && p.selection_group.len() == 0 && p.selection_count() == 1);
		p.reset();
		assert(p.selected == -1 && p.selection_group.len() == 0 && p.selection_count() == 0);
		p.destroy();
	};
	test_support::reset_skin(tmem);
	defer skin::shutdown();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-multi-discard");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		Path f0  = tmp.write_text(tmem, "ephemeral.c", "e");
		Path f1  = tmp.write_text(tmem, "a.c3", "a");
		Path f2  = tmp.write_text(tmem, "b.c3", "b");
		Path f3  = tmp.write_text(tmem, "c.c3", "c");
		Project p;
		test_support::init_project(&p, tmem, dir);
		int c0 = p.append_card((String)f0, { 0.0f, 0.0f });
		int c1 = p.append_card((String)f1, { 0.0f, 0.0f });
		int c2 = p.append_card((String)f2, { 0.0f, 0.0f });
		int c3 = p.append_card((String)f3, { 0.0f, 0.0f });
		p.select_card(c2);
		p.selection_add(c3);
		p.selection_add(c1);
		p.cards[c0].ephemeral = true;
		p.discard_ephemeral(-1);
		assert(p.cards.len() == 3);
		assert(p.selected == 1 && p.selection_group.len() == 2);
		assert(p.selection_group[0] == 0 && p.selection_group[1] == 2);
		assert(p.selection_count() == 3);
		p.remove_card(0);
		assert(p.cards.len() == 2);
		assert(p.selected == 0 && p.selection_group.len() == 1 && p.selection_group[0] == 1);
		p.destroy();
	};
}

fn void test_multi_selection_list_memory_cleanup()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-multi-memory");
		defer test_support::temp_dir_cleanup(&tmp);
		Path a = tmp.write_text(tmem, "a.c3", "x");
		Path b = tmp.write_text(tmem, "b.c3", "x");
		TrackingAllocator tracker;
		tracker.init(mem);
		defer tracker.free();
		Allocator alloc = &tracker;
		Project p;
		test_support::init_project(&p, alloc, tmp.path);
		int ia = p.append_card((String)a, { 0.0f, 0.0f });
		int ib = p.append_card((String)b, { 200.0f, 0.0f });
		p.select_card(ia);
		p.selection_add(ib);
		p.begin_card_drag(ia, { 0.0f, 0.0f });
		p.update_card_drag({ 10.0f, 10.0f }, 0.0f);
		p.finish_card_drag();
		p.begin_marquee({ -10.0f, -10.0f }, 1.0f);
		p.update_marquee({ 20.0f, 20.0f });
		(void)p.finish_marquee();
		p.destroy();
		assert(tracker.allocation_count() == 0);
	};
}

fn void test_marquee_selection_threshold_and_clearing()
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
				.name = "a.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.open = true,
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f },
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/b.c3".copy(tmem),
				.name = "b.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.open = true,
				.rect = { .x = 150.0f, .y = 20.0f, .width = 100.0f, .height = 100.0f },
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/c.c3".copy(tmem),
				.name = "c.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.open = true,
				.rect = { .x = 300.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f },
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/sub/hidden.c3".copy(tmem),
				.name = "hidden.c3".copy(tmem),
				.folder = sub,
				.open = true,
				.rect = { .x = 400.0f, .y = 200.0f, .width = 100.0f, .height = 100.0f },
			}
		);
		p.folders[sub].collapsed = true;

		p.select_card(0);
		p.selection_add(2);
		p.begin_marquee({ 130.0f, 10.0f }, 1.0f);
		p.update_marquee({ 132.0f, 11.0f });
		assert(!p.marquee_dragging);
		p.update_marquee({ 140.0f, 11.0f });
		assert(p.marquee_dragging);
		p.update_marquee({ 260.0f, 200.0f });
		Rect box = p.marquee_rect();
		assert(box.x == 130.0f && box.y == 10.0f && box.width == 130.0f && box.height == 190.0f);
		assert(p.finish_marquee());
		assert(!p.marquee_active && !p.marquee_dragging);
		assert(p.selected == 1 && p.selection_count() == 1 && p.selection_group.len() == 0);

		p.begin_marquee({ 420.0f, 250.0f }, 1.0f);
		p.update_marquee({ 50.0f, 50.0f });
		assert(p.finish_marquee());
		assert(p.selected == 0 && p.selection_count() == 3);
		assert(p.selection_group.len() == 2 && p.selection_group[0] == 1 && p.selection_group[1] == 2);
		assert(!p.is_card_selected(3));

		p.begin_marquee({ 500.0f, 500.0f }, 2.0f);
		p.update_marquee({ 510.0f, 510.0f });
		assert(p.finish_marquee());
		assert(p.selected == -1 && p.selected_cluster == -1 && p.selection_count() == 0);

		p.select_card(1);
		p.selection_add(2);
		p.begin_marquee({ 10.0f, 10.0f }, 1.0f);
		p.update_marquee({ 12.0f, 12.0f });
		assert(!p.marquee_dragging);
		assert(!p.finish_marquee());
		assert(p.selected == 1 && p.selection_count() == 2);
		p.begin_marquee({ 0.0f, 0.0f }, 1.0f);
		p.update_marquee({ 20.0f, 20.0f });
		p.cancel_marquee();
		assert(!p.marquee_active && !p.marquee_dragging && !p.marquee_holding);
		p.destroy();
	};
}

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

fn void test_multi_selection_clears_on_folder_keyboard_focus_and_ensure()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		p.card_layout = CardLayout.GRID;
		int sub = p.add_folder("/root/sub", ROOT_FOLDER);
		p.cards.push(
			{
				.path = (Path)"/root/a.c3".copy(tmem),
				.name = "a.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.open = true,
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f },
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/b.c3".copy(tmem),
				.name = "b.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.open = true,
				.rect = { .x = 200.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f },
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/sub/c.c3".copy(tmem),
				.name = "c.c3".copy(tmem),
				.folder = sub,
				.open = true,
				.rect = { .x = 0.0f, .y = 200.0f, .width = 100.0f, .height = 80.0f },
			}
		);

		p.select_card(0);
		p.selection_add(1);
		NavItem item;
		assert(p.item_in_direction(Dir.RIGHT, &item) && !item.folder && item.index == 1);
		p.select_nav_item(item);
		assert(p.selected == 1 && p.selection_count() == 1 && p.selection_group.len() == 0);

		p.select_card(0);
		p.selection_add(1);
		p.enter_folder(sub);
		assert(p.selection_group.len() == 0 && p.is_card_selected(2));
		p.select_card(2);
		assert(p.leave_folder());
		assert(p.selection_group.len() == 0 && p.selected_cluster == sub);

		p.select_card(0);
		p.selection_add(1);
		Rect out;
		assert(p.camera_target_rect(&out));
		assert(out.x == 0.0f && out.width == 100.0f);

		p.selection_group.clear();
		p.selection_group.push(0);
		p.selection_group.push(99);
		p.ensure_selection();
		assert(p.selected == 0 && p.selection_group.len() == 0);
		p.selected = -1;
		p.selection_group.clear();
		p.selection_group.push(2);
		p.ensure_selection();
		assert(p.selected == 2 && p.selection_group.len() == 0);

		p.select_card(0);
		p.selection_add(2);
		p.folders[sub].collapsed = true;
		p.ensure_selection();
		assert(p.selected == 0 && p.selection_group.len() == 0);

		p.select_card(0);
		p.selection_add(1);
		p.focus(1);
		assert(p.selected == 1 && p.focused == 1 && p.selection_count() == 1);
		p.destroy();
	};
}

fn void test_multi_selection_grab_move_and_snap()
{
	test_support::reset_canvas();
	defer test_support::reset_canvas();
	@pool()
	{
		canvas::CanvasSettings enabled = canvas::settings();
		enabled.snap_to_grid = true;
		enabled.snap_step = 64.0f;
		canvas::set_settings(enabled);
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		for (int i = 0; i < 2; i++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/f%d.c3", i)
				.copy(tmem), .name = string::format(tmem, "f%d.c3", i)
					.copy(
						tmem
					), .folder = ROOT_FOLDER, .open = true, .rect = {
						.x = 13.0f + (float)i * 100.0f,
						.y = 29.0f + (float)i * 30.0f,
						.width = 100.0f,
						.height = 80.0f,
					}, });
		}
		p.select_card(0);
		p.selection_add(1);
		p.begin_grab();
		p.grabbing = true;
		p.apply_grab_delta({ 10.0f, 20.0f }, 0.0f);
		assert(p.cards[0].rect.x == 23.0f && p.cards[0].rect.y == 49.0f);
		assert(p.cards[1].rect.x == 123.0f && p.cards[1].rect.y == 79.0f);
		p.apply_grab_delta({ 5.0f, 5.0f }, 0.0f);
		assert(p.cards[0].rect.x == 28.0f && p.cards[0].rect.y == 54.0f);
		assert(p.cards[1].rect.x == 128.0f && p.cards[1].rect.y == 84.0f);
		p.end_grab();
		assert(!p.grabbing && p.drag_group.len() == 0);
		p.move_selected({ 2.0f, 3.0f });
		assert(p.cards[0].rect.x == 30.0f && p.cards[0].rect.y == 57.0f);
		assert(p.cards[1].rect.x == 130.0f && p.cards[1].rect.y == 87.0f);
		p.cards[0].rect = { .x = 13.0f, .y = 29.0f, .width = 100.0f, .height = 80.0f };
		p.cards[1].rect = { .x = 113.0f, .y = 59.0f, .width = 100.0f, .height = 80.0f };
		p.select_card(0);
		p.selection_add(1);
		p.snap_selected_to_grid(1.0f);
		assert(p.cards[0].rect.x == 0.0f && p.cards[0].rect.y == 0.0f);
		assert(p.cards[1].rect.x == 100.0f && p.cards[1].rect.y == 30.0f);
		p.destroy();
	};
}

fn void test_persistent_empty_selection_intent()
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
				.name = "a.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.open = true,
				.rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f },
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/b.c3".copy(tmem),
				.name = "b.c3".copy(tmem),
				.folder = ROOT_FOLDER,
				.open = true,
				.rect = { .x = 200.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f },
			}
		);
		p.cards.push(
			{
				.path = (Path)"/root/sub/c.c3".copy(tmem),
				.name = "c.c3".copy(tmem),
				.folder = sub,
				.open = true,
				.rect = { .x = 0.0f, .y = 200.0f, .width = 100.0f, .height = 80.0f },
			}
		);
		p.folders[sub].collapsed = false;
		p.select_card(0);
		assert(!p.selection_cleared);
		p.selection_toggle(0);
		assert(p.selected == -1 && p.selection_count() == 0 && p.selection_cleared);
		p.ensure_selection();
		assert(p.selected == -1 && p.selection_count() == 0 && p.selection_cleared);
		p.select_card(0);
		assert(p.selected == 0 && !p.selection_cleared);
		p.ensure_selection();
		assert(p.selected == 0);

		p.clear_selection_explicit();
		p.ensure_selection();
		assert(p.selected == -1 && p.selected_cluster == -1 && p.selection_count() == 0);
		assert(!p.has_selected_item());
		Rect out;
		assert(!p.camera_target_rect(&out));
		p.select_nav_item({ .folder = false, .index = 1 });
		assert(p.selected == 1 && !p.selection_cleared);

		p.clear_selection_explicit();
		NavItem item = { .folder = false, .index = 0 };
		p.select_nav_item(item);
		assert(p.selected == 0 && !p.selection_cleared);
		p.clear_selection_explicit();
		p.enter_folder(sub);
		assert(p.selected == 2 && !p.selection_cleared);
		p.clear_selection_explicit();
		assert(p.leave_folder());
		assert(p.selected_cluster == sub && !p.selection_cleared);
		p.clear_selection_explicit();
		assert(!p.leave_folder());
		p.ensure_selection();
		assert(p.selected == -1 && p.selected_cluster == -1 && p.selection_cleared);

		p.clear_selection_explicit();
		p.editor_exit();
		assert(!p.selection_cleared);
		p.ensure_selection();
		assert(p.selected >= 0 && p.selection_count() == 1);

		p.select_card(0);
		p.selection_add(2);
		p.focus(1);
		assert(p.selected == 1 && p.selection_count() == 1 && !p.selection_cleared);

		p.clear_selection_explicit();
		assert(p.select_cards_in_rect({ .x = 9000.0f, .y = 9000.0f, .width = 10.0f, .height = 10.0f }) == 0);
		assert(p.selected == -1 && p.selection_count() == 0 && p.selection_cleared);
		p.ensure_selection();
		assert(p.selected == -1 && p.selection_count() == 0 && p.selection_cleared);
		assert(p.select_cards_in_rect({ .x = -10.0f, .y = -10.0f, .width = 150.0f, .height = 100.0f }) == 1);
		assert(p.selected == 0 && p.selection_count() == 1 && !p.selection_cleared);
		p.clear_selection_explicit();
		p.selection_add(1);
		assert(p.selected == 1 && p.selection_count() == 1 && !p.selection_cleared);
		p.clear_selection_explicit();
		p.selection_toggle(0);
		assert(p.selected == 0 && p.selection_count() == 1 && !p.selection_cleared);

		p.clear_selection_explicit();
		p.reset();
		assert(p.selected == -1 && !p.selection_cleared);
		p.destroy();
	};
}

fn void test_explicit_empty_selection_clears_stale_focus()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		for (int i = 0; i < 2; i++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/f%d.c3", i)
				.copy(tmem), .name = string::format(tmem, "f%d.c3", i)
					.copy(
						tmem
					), .folder = ROOT_FOLDER, .open = true, .rect = {
						.x = 100.0f + (float)i * 200.0f,
						.y = 50.0f,
						.width = 100.0f,
						.height = 80.0f,
					}, });
		}
		p.focus(1);
		assert(p.selected == 1 && p.focused == 1 && !p.selection_cleared);
		Rect out;
		assert(p.camera_target_rect(&out));
		p.clear_selection_explicit();
		assert(p.selected == -1 && p.selected_cluster == -1 && p.selection_count() == 0);
		assert(p.selection_cleared && p.focused == -1 && !p.has_selected_item());
		assert(!p.camera_target_rect(&out));
		assert(p.selected_item_rect().width == 0.0f && p.selected_item_rect().height == 0.0f);

		p.select_card(0);
		p.selection_toggle(0);
		assert(p.selected == -1 && p.selection_cleared && p.focused == -1);
		p.select_card(0);
		assert(p.select_cards_in_rect({ .x = 9000.0f, .y = 9000.0f, .width = 10.0f, .height = 10.0f }) == 0);
		assert(p.selected == -1 && p.selection_cleared && p.focused == -1);

		p.focused = 0;
		p.selection_cleared = true;
		p.selected = -1;
		p.selected_cluster = -1;
		p.selection_group.clear();
		assert(!p.camera_target_rect(&out));
		assert(p.focused_card() == null);
		p.ensure_selection();
		assert(p.selected == -1 && p.focused == -1 && p.selection_cleared);

		p.select_card(1);
		assert(p.selected == 1 && !p.selection_cleared);
		assert(p.camera_target_rect(&out));
		assert(out.x == 300.0f && out.y == 50.0f && out.width == 100.0f && out.height == 80.0f);
		p.destroy();
	};
}

fn void test_explicit_empty_selection_preserves_editor_state()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-empty-focus-buffer");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file = tmp.write_text(tmem, "a.txt", "alpha\nbeta\n");
		Project p;
		test_support::init_project(&p, tmem, tmp.path);
		int index = p.append_card((String)file, { 100.0f, 100.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		PieceTable* buffer = p.cards[index].buffer;
		History* history   = p.cards[index].history;
		assert(buffer != null && history != null);
		p.focus(index);
		p.editing = true;
		p.clear_selection_explicit();
		assert(p.selected == -1 && p.selection_cleared);
		assert(p.focused == index);
		assert(p.cards[index].buffer == buffer && p.cards[index].history == history);
		p.editing = false;
		p.focus(index);
		p.clear_selection_explicit();
		assert(p.selected == -1 && p.selection_cleared && p.focused == -1);
		assert(p.cards[index].buffer == buffer && p.cards[index].history == history);
		assert(p.cards[index].buffer.length() == 11);
		p.destroy();
	};
}

fn void test_selection_bounds_union_for_group()
{
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		for (int i = 0; i < 3; i++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/f%d.c3", i)
				.copy(tmem), .name = string::format(tmem, "f%d.c3", i)
					.copy(
						tmem
					), .folder = ROOT_FOLDER, .open = true, .rect = {
						.x = 10.0f + (float)i * 200.0f,
						.y = 20.0f + (float)i * 50.0f,
						.width = 100.0f,
						.height = 80.0f,
					}, });
		}
		p.select_card(0);
		p.selection_add(2);
		Rect bounds = p.selection_bounds();
		assert(bounds.x == 10.0f && bounds.y == 20.0f);
		assert(bounds.width == 500.0f && bounds.height == 180.0f);
		p.select_card(1);
		bounds = p.selection_bounds();
		assert(bounds.x == 210.0f && bounds.y == 70.0f);
		assert(bounds.width == 100.0f && bounds.height == 80.0f);
		p.clear_selection_explicit();
		bounds = p.selection_bounds();
		assert(bounds.width == 0.0f && bounds.height == 0.0f);
		p.destroy();
	};
}

fn void test_multi_selection_pointer_modifiers_and_empty_click()
{
	defer input::virtual_activate(false);
	@pool()
	{
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		for (int i = 0; i < 3; i++)
		{
			p.cards.push(
				{
					.path = (Path)string::format(tmem, "/root/f%d.c3", i)
				.copy(tmem), .name = string::format(tmem, "f%d.c3", i)
					.copy(
						tmem
					), .folder = ROOT_FOLDER, .open = true, .rect = {
						.x = (float)i * 200.0f,
						.y = 0.0f,
						.width = 100.0f,
						.height = 100.0f,
					}, });
		}
		Canvas canvas;
		canvas.init();
		canvas.camera = {
			.offset = { 0.0f, 0.0f },
			.target = { 0.0f, 0.0f },
			.rotation = 0.0f,
			.zoom = 1.0f,
		};
		canvas.target = canvas.camera;
		canvas.pointer_over_ui = true;
		EditorMetrics metrics = editor::default_metrics();

		input::InputState previous;
		previous.reset();
		input::InputState state;
		state.reset();
		assert(state.set_key(rl::RLKeyboardKey.LEFT_SHIFT, true));
		assert(state.move_mouse(50.0f, 10.0f));
		assert(state.set_mouse_button(rl::RLMouseButton.LEFT, true));
		InputSnapshot shift_snap = input::input_snapshot_from_state(&state, &previous);
		input::virtual_begin_frame(shift_snap);
		p.update(&canvas, null, false, metrics, false, null);
		assert(p.selected == 0 && p.selection_count() == 1);

		previous.reset();
		state.reset();
		assert(state.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true));
		assert(state.move_mouse(250.0f, 10.0f));
		assert(state.set_mouse_button(rl::RLMouseButton.LEFT, true));
		InputSnapshot ctrl_snap = input::input_snapshot_from_state(&state, &previous);
		input::virtual_begin_frame(ctrl_snap);
		p.update(&canvas, null, false, metrics, false, null);
		assert(p.selected == 0 && p.selection_count() == 2 && p.is_card_selected(1));

		previous.reset();
		state.reset();
		assert(state.set_key(rl::RLKeyboardKey.LEFT_SHIFT, true));
		assert(state.move_mouse(250.0f, 10.0f));
		assert(state.set_mouse_button(rl::RLMouseButton.LEFT, true));
		InputSnapshot toggle_snap = input::input_snapshot_from_state(&state, &previous);
		input::virtual_begin_frame(toggle_snap);
		p.update(&canvas, null, false, metrics, false, null);
		assert(p.selected == 0 && p.selection_count() == 1 && !p.is_card_selected(1));

		previous.reset();
		state.reset();
		assert(state.move_mouse(600.0f, 500.0f));
		assert(state.set_mouse_button(rl::RLMouseButton.LEFT, true));
		input::InputSnapshot empty_snap = input::input_snapshot_from_state(&state, &previous);
		input::virtual_begin_frame(empty_snap);
		p.update(&canvas, null, false, metrics, false, null);
		assert(p.selected == -1 && p.selection_count() == 0 && p.selection_cleared);
		p.ensure_selection();
		assert(p.selected == -1 && p.selection_count() == 0 && p.selection_cleared);

		previous.reset();
		state.reset();
		assert(state.move_mouse(50.0f, 10.0f));
		assert(state.set_mouse_button(rl::RLMouseButton.LEFT, true));
		InputSnapshot select_snap = input::input_snapshot_from_state(&state, &previous);
		input::virtual_begin_frame(select_snap);
		p.update(&canvas, null, false, metrics, false, null);
		assert(p.selected == 0 && p.selection_count() == 1 && !p.selection_cleared);
		p.destroy();
	};
}

fn void test_editor_clipboard_commands_and_routing()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-editor-clipboard");
		defer test_support::temp_dir_cleanup(&tmp);
		Project p;
		int index = editor_test_helpers::open_editor_fixture(&p, &tmp, tmem, "clip.c3", "alpha\nbeta\ngamma");
		defer p.destroy();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		FileCard* card = &p.cards[index];
		bool changed   = false;

		card.selection_anchor = 0;
		card.cursor = 5;
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+C", &changed);
		assert(!changed);
		assert(p.clipboard.compare_to("alpha") == 0);

		card.selection_anchor = 6;
		card.cursor = 10;
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+X", &changed);
		assert(changed);
		assert(p.clipboard.compare_to("beta") == 0);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("alpha\n\ngamma") == 0);
		assert(card.cursor == 6 && card.selection_anchor == 6);
		assert(card.dirty);

		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+V", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("alpha\nbeta\ngamma") == 0);
		assert(card.cursor == 10 && card.selection_anchor == 10);

		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+A", &changed);
		assert(!changed);
		assert(card.selection_anchor == 0 && card.cursor == card.buffer.length());

		card.selection_anchor = 0;
		card.cursor = 0;
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+C", &changed);
		assert(p.clipboard.compare_to("alpha\n") == 0);

		card.selection_anchor = 7;
		card.cursor = 7;
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+X", &changed);
		assert(changed);
		assert(p.clipboard.compare_to("beta\n") == 0);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("alpha\ngamma") == 0);
		assert(card.cursor == 6 && card.selection_anchor == 6);

		p.set_clipboard("x\r\ny");
		card.selection_anchor = 0;
		card.cursor = 0;
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+V", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("x\nyalpha\ngamma") == 0);
		assert(card.cursor == 3);
	};
}

fn void test_editor_transaction_commit_marks_markdown_and_highlight()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-editor-commit");
		defer test_support::temp_dir_cleanup(&tmp);
		Project p;
		int index = editor_test_helpers::open_editor_fixture(&p, &tmp, tmem, "note.md", "# Title\n");
		defer p.destroy();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		FileCard* card = &p.cards[index];
		assert(card.view != null && card.highlight != null);
		markdown::view_ensure(card.view, card.buffer, 200.0f, 8.0f, 16.0f, 16.0f);
		card.highlight.ensure_parsed();
		card.dirty = false;
		card.highlight.dirty = false;
		card.view.dirty = false;
		card.cursor = card.buffer.length();
		card.selection_anchor = card.cursor;
		bool changed = false;
		editor_test_helpers::type_editor_text(&p, &km, "x", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("# Title\nx") == 0);
		assert(card.dirty);
		assert(card.highlight.dirty);
		assert(card.view.dirty);
		assert(card.cursor == card.buffer.length());

		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Z", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("# Title\n") == 0);
		card.highlight.ensure_parsed();
		card.view.dirty = false;
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Y", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("# Title\nx") == 0);
		assert(card.highlight.dirty);
		assert(card.view.dirty);
	};
}

fn void test_editor_keymap_rebind_and_typing_routes()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-editor-keymap");
		defer test_support::temp_dir_cleanup(&tmp);
		Project p;
		int index = editor_test_helpers::open_editor_fixture(&p, &tmp, tmem, "keys.c3", "alpha beta");
		defer p.destroy();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		FileCard* card = &p.cards[index];
		bool changed   = false;

		card.selection_anchor = 0;
		card.cursor = 5;
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+C", &changed);
		assert(p.clipboard.compare_to("alpha") == 0);

		assert(cfg.apply_json("{\"keymap\":{\"copy\":\"Ctrl+Shift+C\"}}", "", settings::SettingLayer.GLOBAL));
		km.build(&cfg);
		p.set_clipboard("unchanged");
		card.selection_anchor = 0;
		card.cursor = 5;
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+C", &changed);
		assert(p.clipboard.compare_to("unchanged") == 0);
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Shift+C", &changed);
		assert(p.clipboard.compare_to("alpha") == 0);

		card.selection_anchor = 0;
		card.cursor = 0;
		editor_test_helpers::type_editor_text(&p, &km, "X", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xalpha beta") == 0);
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Z", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("alpha beta") == 0);
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Y", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xalpha beta") == 0);

		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+End", &changed);
		assert(card.cursor == card.buffer.length());
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Home", &changed);
		assert(card.cursor == 0);
	};
}

fn void test_editor_auto_pairs_and_line_ops_via_keyboard()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-editor-pairs");
		defer test_support::temp_dir_cleanup(&tmp);
		Project p;
		int index = editor_test_helpers::open_editor_fixture(&p, &tmp, tmem, "pairs.c3", "");
		defer p.destroy();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		FileCard* card = &p.cards[index];
		bool changed   = false;

		editor_test_helpers::type_editor_text(&p, &km, "(", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("()") == 0);
		assert(card.cursor == 1 && card.selection_anchor == 1);
		editor_test_helpers::press_editor_chord(&p, &km, "Backspace", &changed);
		assert(changed);
		assert(card.buffer.length() == 0 && card.cursor == 0);
		editor_test_helpers::type_editor_text(&p, &km, "(", &changed);
		editor_test_helpers::type_editor_text(&p, &km, "x", &changed);
		editor_test_helpers::type_editor_text(&p, &km, ")", &changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("(x)") == 0);
		assert(card.cursor == 3);
		editor_test_helpers::type_editor_text(&p, &km, " ", &changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("(x) ") == 0);
		editor_test_helpers::press_editor_chord(&p, &km, "Backspace", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("(x)") == 0);
		assert(card.cursor == 3);
	};
}

fn void test_editor_line_ops_through_keymap()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-editor-lines");
		defer test_support::temp_dir_cleanup(&tmp);
		Project p;
		int index = editor_test_helpers::open_editor_fixture(&p, &tmp, tmem, "lines.c3", "A\nB\n");
		defer p.destroy();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		FileCard* card = &p.cards[index];
		bool changed   = false;

		card.selection_anchor = 0;
		card.cursor = 0;
		editor_test_helpers::press_editor_chord(&p, &km, "Alt+Down", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("B\nA\n") == 0);
		assert(card.cursor == 2);
		editor_test_helpers::press_editor_chord(&p, &km, "Shift+Alt+Down", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("B\nA\nA\n") == 0);
		assert(card.cursor == 4);
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Shift+K", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("B\nA\n") == 0);
		card.selection_anchor = 2;
		card.cursor = 2;
		editor_test_helpers::press_editor_chord(&p, &km, "Alt+Up", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("A\nB\n") == 0);
	};
}

fn void test_editor_comment_and_join_shortcuts()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-editor-comment");
		defer test_support::temp_dir_cleanup(&tmp);
		Project p;
		int index = editor_test_helpers::open_editor_fixture(&p, &tmp, tmem, "comments.c3", "foo bar");
		defer p.destroy();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		FileCard* card = &p.cards[index];
		bool changed   = false;
		card.selection_anchor = 0;
		card.cursor = 0;
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+/", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("// foo bar") == 0);
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+/", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("foo bar") == 0);
	};
}

fn void test_editor_mouse_selection_clicks_and_autoscroll()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	defer input::virtual_activate(false);
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-editor-mouse");
		defer test_support::temp_dir_cleanup(&tmp);
		Project p;
		int index = editor_test_helpers::open_editor_fixture(
			&p,
			&tmp,
			tmem,
			"mouse.c3",
			"alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu nu xi omicron pi rho sigma tau upsilon phi chi psi omega\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\nline 11\nline 12"
		);
		defer p.destroy();
		FileCard* card = &p.cards[index];
		card.rect = { .x = 100.0f, .y = 100.0f, .width = 240.0f, .height = 100.0f };
		p.set_editor_metrics(editor::default_metrics());
		EditorMetrics metrics = editor::default_metrics();

		p.last_click_time = -1000.0;
		RLVector2 pos = { 10.0f, 10.0f };
		assert(p.register_click(1.0, pos) == 1);
		assert(p.register_click(1.1, pos) == 2);
		assert(p.register_click(1.2, pos) == 3);
		assert(p.register_click(1.3, pos) == 3);
		assert(p.register_click(2.0, pos) == 1);
		assert(p.register_click(2.05, { 40.0f, 40.0f }) == 1);

		p.select_editor_word(card, 2);
		assert(card.selection_anchor == 0 && card.cursor == 5);
		p.select_editor_line(card, 7);
		assert(card.selection_anchor == 0 && card.cursor == card.buffer.line_start(1) - 1);
		usz line1 = card.buffer.line_start(1);
		p.select_editor_line(card, line1 + 2);
		assert(card.selection_anchor == line1 && card.cursor == card.buffer.line_start(2) - 1);

		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		Canvas canvas;
		canvas.init();
		canvas.camera = { .offset = { 0.0f, 0.0f }, .target = { 0.0f, 0.0f }, .rotation = 0.0f, .zoom = 1.0f };
		canvas.target = canvas.camera;
		p.external_reload = false;
		p.editing = true;
		p.focused = index;
		p.selected = index;
		card.selection_anchor = 0;
		card.cursor = 0;
		Rect text     = editor::text_rect(card.rect, metrics, card.buffer.line_count());
		float click_x = text.x + 8.0f * metrics.char_width;
		float click_y = text.y + metrics.line_height * 0.5f;
		input::InputState previous;
		previous.reset();
		input::InputState current;
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.LEFT_SHIFT, true));
		assert(current.move_mouse(click_x, click_y));
		assert(current.set_mouse_button(rl::RLMouseButton.LEFT, true));
		input::InputSnapshot snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		p.update(&canvas, &km, false, metrics, false, null);
		assert(card.selection_anchor == 0 && card.cursor == 8);

		card.selection_anchor = 0;
		card.cursor = 0;
		card.scroll = 0.0f;
		card.scroll_x = 0.0f;
		Rect text_after = editor::text_rect(card.rect, metrics, card.buffer.line_count());
		p.drag_editor_selection(
			card,
			metrics,
			{ text_after.x + 20.0f, text_after.y + text_after.height + 40.0f },
			0.05f
		);
		assert(card.scroll > 0.0f);
		float scrolled = card.scroll;
		p.drag_editor_selection(card, metrics, { text_after.x + 20.0f, text_after.y - 40.0f }, 0.05f);
		assert(card.scroll < scrolled);
		card.scroll = 0.0f;
		card.scroll_x = 0.0f;
		p.drag_editor_selection(
			card,
			metrics,
			{ text_after.x + text_after.width + 80.0f, text_after.y + metrics.line_height * 0.5f },
			0.05f
		);
		assert(card.scroll_x > 0.0f);
	};
}
fn void test_editor_movement_shortcuts_and_selection()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-editor-move");
		defer test_support::temp_dir_cleanup(&tmp);
		Project p;
		int index = editor_test_helpers::open_editor_fixture(&p, &tmp, tmem, "move.c3", "    foo bar\nsecond\n");
		defer p.destroy();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		FileCard* card = &p.cards[index];
		bool changed   = false;

		card.cursor = 11;
		card.selection_anchor = 11;
		editor_test_helpers::press_editor_chord(&p, &km, "Home", &changed);
		assert(card.cursor == 4 && card.selection_anchor == 4);
		editor_test_helpers::press_editor_chord(&p, &km, "Home", &changed);
		assert(card.cursor == 0 && card.selection_anchor == 0);
		editor_test_helpers::press_editor_chord(&p, &km, "Home", &changed);
		assert(card.cursor == 4 && card.selection_anchor == 4);

		card.cursor = 4;
		card.selection_anchor = 0;
		editor_test_helpers::press_editor_chord(&p, &km, "Shift+End", &changed);
		assert(card.cursor == 11 && card.selection_anchor == 0);

		card.cursor = 5;
		card.selection_anchor = 5;
		editor_test_helpers::press_editor_chord(&p, &km, "Shift+Ctrl+End", &changed);
		assert(card.cursor == card.buffer.length() && card.selection_anchor == 5);

		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Home", &changed);
		assert(card.cursor == 0 && card.selection_anchor == 0);
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+End", &changed);
		assert(card.cursor == card.buffer.length() && card.selection_anchor == card.buffer.length());

		card.cursor = 16;
		card.selection_anchor = 16;
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Right", &changed);
		assert(card.cursor == 18);
		editor_test_helpers::press_editor_chord(&p, &km, "PageUp", &changed);
		assert(card.cursor < 18);
	};
}

fn void test_editor_redo_shift_z_alias_through_keyboard()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-editor-redo-alias");
		defer test_support::temp_dir_cleanup(&tmp);
		Project p;
		int index = editor_test_helpers::open_editor_fixture(&p, &tmp, tmem, "redo.c3", "abc");
		defer p.destroy();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		FileCard* card = &p.cards[index];
		bool changed   = false;
		card.selection_anchor = 0;
		card.cursor = 0;
		editor_test_helpers::type_editor_text(&p, &km, "X", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xabc") == 0);
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Z", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("abc") == 0);
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Shift+Z", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xabc") == 0);
		assert(card.cursor == 1);
	};
}