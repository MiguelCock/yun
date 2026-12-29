module yun::project @test;

import std::io::path;
import std::math;
import yun::canvas;
import yun::test_support;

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