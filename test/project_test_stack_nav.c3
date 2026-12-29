module yun::project @test;

import raylib6::rl;
import std::io::path;
import yun::config;
import yun::editor;
import yun::input;
import yun::keymap;
import yun::test_support;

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

		test_support::input_press_key(rl::RLKeyboardKey.DOWN);
		p.handle_keyboard(&km, false, metrics, null);
		assert(p.cards[index].cursor == 0);

		test_support::input_press_key(rl::RLKeyboardKey.DOWN);
		p.editing = true;
		p.handle_keyboard(&km, false, metrics, null);
		assert(p.cards[index].cursor > 0);
	};
}