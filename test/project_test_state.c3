module yun::project @test;

import raylib6::rl;
import std::io::path;
import std::math;
import yun::editor;
import yun::test_support;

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