module yun::project @test;

import std::collections::list;
import std::io::path;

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