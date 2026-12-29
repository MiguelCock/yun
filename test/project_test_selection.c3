module yun::project @test;

import std::io::path;
import std::math;
import yun::skin;
import yun::test_support;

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