module yun::imports @test;

import std::collections::list;
import std::io::path;
import std::math;
import raylib6::rl;
import yun::card;
import yun::project;
import yun::skin;
import yun::theme;
import yun::test_support;

fn void test_point_segment_distance()
{
	RLVector2 a = { 0.0f, 0.0f };
	RLVector2 b = { 10.0f, 0.0f };
	assert(math::is_approx(point_segment_distance({ 5.0f, 3.0f }, a, b), 3.0f, 0.001f));
	assert(math::is_approx(point_segment_distance({ -4.0f, 0.0f }, a, b), 4.0f, 0.001f));
	assert(math::is_approx(point_segment_distance({ 14.0f, 0.0f }, a, b), 4.0f, 0.001f));
	assert(math::is_approx(point_segment_distance({ 3.0f, 4.0f }, a, a), 5.0f, 0.001f));
}

macro void assert_orthogonal(route)
{
	assert(route.count >= 2);
	for (int i = 1; i < route.count; i++)
	{
		RLVector2 a = route.points[(usz)i - 1];
		RLVector2 b = route.points[(usz)i];
		float dx    = math::abs(b[0] - a[0]);
		float dy    = math::abs(b[1] - a[1]);
		assert(dx < 0.01f || dy < 0.01f);
	}
}

fn void test_orthogonal_routes_make_right_angles()
{
	@pool()
	{
		project::Project p;
		p.init(mem);
		if (p.root.len) p.root.free(mem);
		p.root = (Path)"/root".copy(mem);
		int a = p.append_card("/root/a.ts", { 0.0f, 0.0f });
		int b = p.append_card("/root/b.ts", { 0.0f, 0.0f });
		p.cards[a].rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		p.cards[b].rect = { .x = 300.0f, .y = 100.0f, .width = 100.0f, .height = 80.0f };

		ImportEdge edge = { .source_card = a, .target_card = b, .count = 1 };
		EdgeRoute route;
		assert(edge_route(&p, &edge, 1.0f, &route));
		assert_orthogonal(&route);
		assert(route.points[0][0] == 100.0f);
		assert(route.points[0][1] == 40.0f);
		assert(route.points[(usz)route.count - 1][0] == 300.0f);
		assert(route.points[(usz)route.count - 1][1] == 140.0f);
		assert(route_length(&route) > 290.0f);
		RLVector2 mid = route_midpoint(&route);
		assert(route_distance(&route, mid) < 0.01f);

		p.cards[b].rect = { .x = 50.0f, .y = 300.0f, .width = 100.0f, .height = 80.0f };
		assert(edge_route(&p, &edge, 1.0f, &route));
		assert_orthogonal(&route);
		assert(route.points[0][0] == 50.0f);
		assert(route.points[0][1] == 80.0f);
		assert(route.points[(usz)route.count - 1][0] == 100.0f);
		assert(route.points[(usz)route.count - 1][1] == 300.0f);

		p.cards[b].rect = { .x = 300.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		assert(edge_route(&p, &edge, 1.0f, &route));
		assert_orthogonal(&route);

		p.cards[b].rect = { .x = 103.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		assert(edge_route(&p, &edge, 1.0f, &route));
		assert_orthogonal(&route);
		assert(route.points[0][1] == 0.0f);
		assert(route.points[(usz)route.count - 1][1] == 0.0f);

		p.cards[b].rect = { .x = 20.0f, .y = 20.0f, .width = 100.0f, .height = 80.0f };
		assert(edge_route(&p, &edge, 1.0f, &route));
		assert_orthogonal(&route);
		p.destroy();
	};
}

fn void test_import_route_cache_hits_and_tracks_moves()
{
	defer test_support::reset_imports();
	project::Project p;
	p.init(mem);
	defer p.destroy();
	if (p.root.len) p.root.free(mem);
	p.root = (Path)"/root".copy(mem);
	int a = p.append_card("/root/a.ts", { 0.0f, 0.0f });
	int b = p.append_card("/root/b.ts", { 0.0f, 0.0f });
	p.cards[a].rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
	p.cards[b].rect = { .x = 300.0f, .y = 100.0f, .width = 100.0f, .height = 80.0f };

	ImportIndex index;
	index.init(mem);
	defer index.destroy();
	index.refresh_card_paths(&p);
	List{ImportRef} refs;
	refs.init(mem);
	refs.push(
		{
			.specifier = "./b".copy(mem),
			.target_path = "/root/b.ts".copy(mem),
			.kind = "import".copy(mem),
			.resolved = true,
			.line = 0,
		}
	);
	index.store("/root/a.ts", &refs, "", false);
	index.ensure_edges(&p);
	assert(index.edges.len() == 1);
	assert(index.route_cache.len() == 1);

	usz builds = index.route_cache_builds;
	EdgeRoute* route;
	float length;
	assert(index.edge_route_cached(&p, &index.edges[0], 0, 1.0f, &route, &length));
	assert(index.route_cache_builds == builds + 1);
	assert(route.count >= 2);
	assert(length > 0.0f);
	RLVector2 first_end = route.points[(usz)route.count - 1];
	EdgeRoute fresh;
	assert(edge_route(&p, &index.edges[0], 1.0f, &fresh));
	assert(fresh.count == route.count);
	for (int i = 0; i < fresh.count; i++)
	{
		assert(fresh.points[(usz)i][0] == route.points[(usz)i][0]);
		assert(fresh.points[(usz)i][1] == route.points[(usz)i][1]);
	}

	assert(index.edge_route_cached(&p, &index.edges[0], 0, 1.0f, &route, &length));
	assert(index.route_cache_builds == builds + 1);

	p.cards[b].rect = { .x = 500.0f, .y = -40.0f, .width = 100.0f, .height = 80.0f };
	assert(index.edge_route_cached(&p, &index.edges[0], 0, 1.0f, &route, &length));
	assert(index.route_cache_builds == builds + 2);
	assert(route.count >= 2);
	RLVector2 moved_end = route.points[(usz)route.count - 1];
	assert(moved_end[0] != first_end[0] || moved_end[1] != first_end[1]);
	assert(edge_route(&p, &index.edges[0], 1.0f, &fresh));
	assert(fresh.count == route.count);
	for (int i = 0; i < fresh.count; i++)
	{
		assert(fresh.points[(usz)i][0] == route.points[(usz)i][0]);
		assert(fresh.points[(usz)i][1] == route.points[(usz)i][1]);
	}

	ImportSettings s = settings();
	s.arrowhead_size = 48.0f;
	set_settings(s);
	assert(index.edge_route_cached(&p, &index.edges[0], 0, 1.0f, &route, &length));
	assert(index.route_cache_builds == builds + 3);
	assert(edge_route(&p, &index.edges[0], 1.0f, &fresh));
	assert(fresh.count == route.count);
	for (int i = 0; i < fresh.count; i++)
	{
		assert(fresh.points[(usz)i][0] == route.points[(usz)i][0]);
		assert(fresh.points[(usz)i][1] == route.points[(usz)i][1]);
	}

	p.remove_card(b);
	index.ensure_edges(&p);
	assert(index.edges.len() == 0);
	assert(index.route_cache.len() == 0);
}


fn void test_import_route_cache_tracks_folder_moves_and_collapse()
{
	project::Project p;
	p.init(mem);
	defer p.destroy();
	if (p.root.len) p.root.free(mem);
	p.root = (Path)"/root".copy(mem);
	int folder = p.add_folder("/root/src", project::ROOT_FOLDER);
	int a      = p.append_card("/root/src/a.ts", { 0.0f, 0.0f });
	int b      = p.append_card("/root/src/b.ts", { 0.0f, 0.0f });
	p.cards[a].rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
	p.cards[b].rect = { .x = 300.0f, .y = 100.0f, .width = 100.0f, .height = 80.0f };

	ImportIndex index;
	index.init(mem);
	defer index.destroy();
	index.refresh_card_paths(&p);
	List{ImportRef} refs;
	refs.init(mem);
	refs.push(
		{
			.specifier = "./b".copy(mem),
			.target_path = "/root/src/b.ts".copy(mem),
			.kind = "import".copy(mem),
			.resolved = true,
			.line = 0,
		}
	);
	index.store("/root/src/a.ts", &refs, "", false);
	index.ensure_edges(&p);
	assert(index.edges.len() == 1);
	EdgeRoute* route;
	float length;
	assert(index.edge_route_cached(&p, &index.edges[0], 0, 1.0f, &route, &length));
	usz builds       = index.route_cache_builds;
	RLVector2 before = route.points[(usz)route.count - 1];

	p.move_cluster(folder, { 120.0f, 60.0f });
	assert(index.edge_route_cached(&p, &index.edges[0], 0, 1.0f, &route, &length));
	assert(index.route_cache_builds == builds + 1);
	RLVector2 after = route.points[(usz)route.count - 1];
	assert(math::abs(after[0] - before[0]) > 0.01f || math::abs(after[1] - before[1]) > 0.01f);
	EdgeRoute fresh;
	assert(edge_route(&p, &index.edges[0], 1.0f, &fresh));
	assert(fresh.count == route.count);
	for (int i = 0; i < fresh.count; i++)
	{
		assert(fresh.points[(usz)i][0] == route.points[(usz)i][0]);
		assert(fresh.points[(usz)i][1] == route.points[(usz)i][1]);
	}

	Rect visible = { .x = -1000.0f, .y = -1000.0f, .width = 3000.0f, .height = 3000.0f };
	assert(edge_visible(&p, &index.edges[0], visible));
	p.folders[folder].collapsed = true;
	assert(!edge_visible(&p, &index.edges[0], visible));
	assert(index.edge_route_cached(&p, &index.edges[0], 0, 1.0f, &route, &length));
	assert(index.route_cache_builds == builds + 1);
	p.folders[folder].collapsed = false;
	assert(edge_visible(&p, &index.edges[0], visible));
}

fn void test_overlapping_cards_route_uses_title_lane()
{
	@pool()
	{
		project::Project p;
		p.init(mem);
		if (p.root.len) p.root.free(mem);
		p.root = (Path)"/root".copy(mem);
		int a = p.append_card("/root/a.ts", { 0.0f, 0.0f });
		int b = p.append_card("/root/b.ts", { 0.0f, 0.0f });
		p.cards[a].rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		p.cards[b].rect = { .x = 22.0f, .y = 40.0f, .width = 100.0f, .height = 80.0f };
		assert(project::rect_intersects(p.cards[a].rect, p.cards[b].rect));
		ImportEdge edge = { .source_card = a, .target_card = b, .count = 1 };
		EdgeRoute route;
		assert(edge_route(&p, &edge, 1.0f, &route));
		assert_orthogonal(&route);
		float lane_y = math::min(p.cards[a].rect.y, p.cards[b].rect.y) - 10.0f;
		assert(route.points[0][1] == p.cards[a].rect.y);
		assert(route.points[1][1] <= p.cards[a].rect.y);
		assert(route.points[(usz)route.count - 1][1] == p.cards[b].rect.y);
		assert(route.points[1][1] < 0.0f && route.points[1][1] <= lane_y + 0.01f);
		p.destroy();
	};
}

fn void test_closed_card_arrow_route_uses_effective_rect_and_cache_invalidates()
{
	@pool()
	{
		test_support::reset_skin(mem);
		defer skin::shutdown();
		project::Project p;
		p.init(mem);
		if (p.root.len) p.root.free(mem);
		p.root = (Path)"/root".copy(mem);
		int a = p.append_card("/root/a.ts", { 0.0f, 0.0f });
		int b = p.append_card("/root/b.ts", { 0.0f, 0.0f });
		p.cards[a].rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 240.0f };
		p.cards[b].rect = { .x = 300.0f, .y = 0.0f, .width = 100.0f, .height = 240.0f };
		p.cards[a].open = false;
		p.cards[b].open = false;
		Rect source = p.cards[a].effective_rect();
		Rect target = p.cards[b].effective_rect();
		assert(source.height > 0.0f && target.height > 0.0f);
		ImportEdge edge = { .source_card = a, .target_card = b, .count = 1 };
		EdgeRoute route;
		assert(edge_route(&p, &edge, 1.0f, &route));
		assert_orthogonal(&route);
		assert(route.points[0][0] == source.x + source.width);
		assert(route.points[0][1] == source.y + source.height * 0.5f);
		assert(route.points[(usz)route.count - 1][0] == target.x);
		assert(route.points[(usz)route.count - 1][1] == target.y + target.height * 0.5f);

		p.cards[a].open = true;
		p.cards[b].open = true;
		Rect open_source = p.cards[a].effective_rect();
		assert(edge_route(&p, &edge, 1.0f, &route));
		assert(route.points[0][1] == open_source.y + open_source.height * 0.5f);
		p.destroy();
	};
}

fn void test_edge_connects_card_helper()
{
	ImportEdge edge = { .source_card = 2, .target_card = 5 };
	assert(edge_connects_card(&edge, 2, 5));
	assert(edge_connects_card(&edge, 5, 2));
	assert(!edge_connects_card(&edge, 2, 2));
	assert(!edge_connects_card(&edge, 1, 5));
	assert(!edge_connects_card(&edge, 2, 6));
	assert(!edge_connects_card(&edge, -1, 5));
}

fn void test_connected_card_ring_color()
{
	@pool()
	{
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "import-ring-color");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file = tmp.write_text(tmem, "a.c3", "module a;\n");
		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		int card         = p.append_card((String)file, { 0.0f, 0.0f });
		RLColor selected = theme::current().focus_ring;
		p.cards[card].color = card::ColorTag.RED;
		RLColor tagged = connected_card_ring_color(&p, card, selected);
		RLColor red    = card::color_tag_color(card::ColorTag.RED);
		assert(tagged[0] == red[0] && tagged[1] == red[1] && tagged[2] == red[2]);
		p.cards[card].color = card::ColorTag.NONE;
		RLColor plain = connected_card_ring_color(&p, card, selected);
		assert(color_distance_sq(plain, selected) >= 1.0f);
	};
}