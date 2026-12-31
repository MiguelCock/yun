module yun::project @test;

import raylib6::rl;
import std::io::path;
import std::math;
import yun::card;
import yun::settings;
import yun::skin;
import yun::style;
import yun::test_support;
import yun::ui;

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
fn void test_folder_outline_follows_silhouette_without_crossing_title()
{
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		skin::set_preset("classic", settings::SettingLayer.PROJECT);
		skin::FolderStyle[] styles = {
			skin::FolderStyle.CLASSIC,
			skin::FolderStyle.EXPLORER,
			skin::FolderStyle.TRAY,
			skin::FolderStyle.BOX,
		};
		float[] zooms = { 0.5f, 1.0f, 2.0f };
		for (usz si = 0; si < styles.len; si++)
		{
			skin::set_folder_style(styles[si], settings::SettingLayer.PROJECT);
			style::FolderLook look = style::folder_look();
			Rect bounds            = { .x = 20.0f, .y = 30.0f, .width = 700.0f, .height = 360.0f };
			for (usz zi = 0; zi < zooms.len; zi++)
			{
				for (int collapsed_i = 0; collapsed_i < 2; collapsed_i++)
				{
					bool collapsed    = collapsed_i == 1;
					FolderGeometry g  = folder_geometry(bounds, look, zooms[zi], collapsed);
					FolderOutline out = folder_outline(bounds, look, zooms[zi], collapsed);
					float pad         = math::min(10.0f, g.header.width * 0.2f);
					Rect title_text = {
						.x = g.header.x + pad,
						.y = g.header.y + 2.0f,
						.width = math::max(0.0f, g.header.width - pad * 2.0f),
						.height = math::max(0.0f, g.header.height - 4.0f),
					};
					if (look.tab && g.header.width < bounds.width - 0.5f)
					{
						assert(out.polygon);
						assert(out.count >= 8);
						for (int i = 0; i < out.count; i++)
						{
							RLVector2 a = out.points[i];
							RLVector2 b = out.points[(i + 1) % out.count];
							assert(a.x >= bounds.x - 0.01f && a.x <= bounds.x + bounds.width + 0.01f);
							assert(a.y >= bounds.y - 0.01f && a.y <= bounds.y + bounds.height + 0.01f);
							float seg_min_x = math::min(a.x, b.x);
							float seg_max_x = math::max(a.x, b.x);
							float seg_min_y = math::min(a.y, b.y);
							float seg_max_y = math::max(a.y, b.y);
							bool hits_title = seg_max_x >= title_text.x && seg_min_x <= title_text.x + title_text.width
								&& seg_max_y >= title_text.y
								&& seg_min_y <= title_text.y + title_text.height;
							assert(!hits_title);
						}
					}
					else
					{
						assert(!out.polygon);
						assert(out.bounds.x == bounds.x && out.bounds.y == bounds.y);
						assert(out.bounds.width == bounds.width && out.bounds.height == bounds.height);
					}
				}
			}
		}
	};
}