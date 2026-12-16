module yun::minimap @test;

import raylib6::rl;
import std::io::path;
import std::math;
import yun::canvas;
import yun::card;
import yun::editor;
import yun::project;
import yun::skin;
import yun::test_support;
import yun::topbar;
import yun::ui;

fn void test_minimap_scale_roundtrip()
{
	Rect content = { .x = -100.0f, .y = -50.0f, .width = 200.0f, .height = 100.0f };
	Rect panel   = { .x = 0.0f, .y = 0.0f, .width = 220.0f, .height = 160.0f };
	assert(minimap_scale(content, panel) > 0.0f);

	RLVector2 world = { 30.0f, 10.0f };
	RLVector2 point = world_to_minimap(world, content, panel);
	RLVector2 back  = minimap_to_world(point, content, panel);
	assert(math::is_approx(back[0], world[0], 0.001f));
	assert(math::is_approx(back[1], world[1], 0.001f));
}

fn void test_minimap_centers_content()
{
	Rect content     = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f };
	Rect panel       = { .x = 0.0f, .y = 0.0f, .width = 200.0f, .height = 200.0f };
	RLVector2 center = world_to_minimap({ 50.0f, 50.0f }, content, panel);
	assert(math::is_approx(center[0], 100.0f, 0.001f));
	assert(math::is_approx(center[1], 100.0f, 0.001f));
}

fn void test_panel_size_scales()
{
	test_support::reset_minimap();
	defer test_support::reset_minimap();
	MinimapSettings ms = settings();
	ms.size = 1.0f;
	set_settings(ms);
	Rect full = minimap_panel(1280, 720);
	assert(full.width == 220.0f && full.height == 160.0f);

	ms.size = 0.5f;
	set_settings(ms);
	Rect half = minimap_panel(1280, 720);
	assert(half.width == 110.0f && half.height == 80.0f);
}

fn void test_set_settings_clamps()
{
	test_support::reset_minimap();
	defer test_support::reset_minimap();
	MinimapSettings ms = settings();
	ms.size = 10.0f;
	ms.zoom_threshold = -1.0f;
	set_settings(ms);
	MinimapSettings got = settings();
	assert(got.size == 4.0f);
	assert(got.zoom_threshold == 0.0f);
}

fn void test_visible_gates()
{
	test_support::reset_minimap();
	defer test_support::reset_minimap();
	MinimapSettings ms = settings();
	assert(ms.zoom_threshold == 0.0f);
	canvas::Canvas c;
	c.camera.zoom = 0.1f;

	ms.enabled = false;
	set_settings(ms);
	assert(!visible(null, &c));

	ms.enabled = true;
	ms.zoom_threshold = 0.4f;
	set_settings(ms);
	c.camera.zoom = 1.0f;
	assert(!visible(null, &c));
}

fn void test_minimap_visible_at_all_zoom_levels_by_default()
{
	test_support::reset_minimap();
	defer test_support::reset_minimap();
	@pool()
	{
		Project p;
		p.init(tmem);
		int index = p.append_card("/root/a.c3", { 0.0f, 0.0f });
		p.cards[index].rect = { .x = 0.0f, .y = 0.0f, .width = 240.0f, .height = 160.0f };
		p.invalidate_bounds();
		canvas::Canvas c;
		float[] zooms = { 0.1f, 1.0f, 4.0f, 8.0f };
		for (usz i = 0; i < zooms.len; i++)
		{
			c.camera.zoom = zooms[i];
			assert(visible(&p, &c));
		}

		MinimapSettings ms = settings();
		ms.zoom_threshold = 4.0f;
		set_settings(ms);
		c.camera.zoom = 3.99f;
		assert(visible(&p, &c));
		c.camera.zoom = 4.0f;
		assert(!visible(&p, &c));
		c.camera.zoom = 8.0f;
		assert(!visible(&p, &c));

		ms.zoom_threshold = -1.0f;
		set_settings(ms);
		c.camera.zoom = 8.0f;
		assert(visible(&p, &c));

		ms.zoom_threshold = 0.0f;
		ms.enabled = false;
		set_settings(ms);
		assert(!visible(&p, &c));
		p.destroy();
	};
}
fn void test_file_minimap_line_mapping()
{
	Rect panel = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 200.0f };
	assert(file_minimap_line_at(panel, 0.0f, 100) == 0);
	assert(file_minimap_line_at(panel, 100.0f, 100) == 50);
	assert(file_minimap_line_at(panel, 199.9f, 100) == 99);
	assert(file_minimap_line_at(panel, -50.0f, 100) == 0);
	assert(file_minimap_line_at(panel, 500.0f, 100) == 99);
	assert(file_minimap_line_at(panel, 10.0f, 0) == 0);
}

fn void test_file_minimap_band_and_viewport()
{
	Rect panel = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f };
	Rect band  = file_minimap_band(panel, 0, 100);
	assert(band.y == 0.0f);
	assert(band.height >= 1.0f);
	Rect last = file_minimap_band(panel, 99, 100);
	assert(last.y >= 99.0f && last.y < 100.0f);

	Rect vp = file_minimap_viewport(panel, 0, 10, 100);
	assert(vp.y == 0.0f);
	assert(vp.height >= 2.0f && vp.height <= panel.height);
	Rect mid = file_minimap_viewport(panel, 50, 10, 100);
	assert(mid.y >= 49.0f && mid.y <= 51.0f);
}

fn void test_file_minimap_viewport_clamps_to_panel_bounds()
{
	Rect panel         = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 80.0f };
	float panel_bottom = panel.y + panel.height;
	Rect eof           = file_minimap_viewport(panel, 100, 10, 100);
	assert(eof.x == panel.x && eof.width == panel.width);
	assert(eof.y >= panel.y && eof.y + eof.height <= panel_bottom + 0.001f);
	assert(eof.height >= 2.0f && eof.height <= panel.height);
	assert(math::is_approx(eof.y + eof.height, panel_bottom, 0.001f));

	Rect past_end = file_minimap_viewport(panel, 120, 5, 100);
	assert(past_end.y >= panel.y && past_end.y + past_end.height <= panel_bottom + 0.001f);
	assert(past_end.height >= 2.0f);
	assert(math::is_approx(past_end.y + past_end.height, panel_bottom, 0.001f));

	Rect overflow = file_minimap_viewport(panel, 90, 50, 100);
	assert(overflow.y >= panel.y && overflow.y + overflow.height <= panel_bottom + 0.001f);
	assert(overflow.height >= 2.0f && overflow.height <= panel.height);
	assert(math::is_approx(overflow.y + overflow.height, panel_bottom, 0.001f));

	Rect oversized = file_minimap_viewport(panel, 0, 500, 100);
	assert(oversized.y == panel.y);
	assert(oversized.height == panel.height);

	Rect near_end_short = file_minimap_viewport(panel, 98, 1, 100);
	assert(near_end_short.y >= panel.y && near_end_short.y + near_end_short.height <= panel_bottom + 0.001f);
	assert(near_end_short.height >= 2.0f);

	Rect tiny     = { .x = 0.0f, .y = 0.0f, .width = 10.0f, .height = 1.0f };
	Rect tiny_eof = file_minimap_viewport(tiny, 10, 5, 10);
	assert(tiny_eof.y >= tiny.y && tiny_eof.y + tiny_eof.height <= tiny.y + tiny.height + 0.001f);
	assert(tiny_eof.height <= tiny.height && tiny_eof.height >= 0.0f);
}

fn void test_minimap_panel_contains_and_routing_hit_geometry()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	test_support::reset_minimap();
	defer test_support::reset_minimap();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	TopBarPosition[4] positions = {
		TopBarPosition.TOP,
		TopBarPosition.BOTTOM,
		TopBarPosition.LEFT,
		TopBarPosition.RIGHT,
	};
	for (usz p = 0; p < positions.len; p++)
	{
		topbar::set_position(positions[p]);
		Rect content = topbar::content_rect_for(positions[p], 1280.0f, 720.0f);
		Rect panel   = minimap_panel(1280, 720);
		assert(panel.width == 220.0f && panel.height == 160.0f);
		assert(!panel_contains(panel, { panel.x - 1.0f, panel.y }));
		assert(!panel_contains(panel, { panel.x + panel.width + 1.0f, panel.y }));
		assert(!panel_contains(panel, { panel.x, panel.y - 1.0f }));
		assert(!panel_contains(panel, { panel.x, panel.y + panel.height + 1.0f }));
		assert(panel_contains(panel, { panel.x + panel.width * 0.5f, panel.y + panel.height * 0.5f }));
		assert(panel_contains(panel, { panel.x, panel.y }));
		assert(panel_contains(panel, { panel.x + panel.width, panel.y + panel.height }));

		float card_margin = 24.0f;
		Rect focus_card = {
			.x = content.x + card_margin,
			.y = content.y + card_margin,
			.width = content.width - card_margin * 2.0f,
			.height = content.height - card_margin * 2.0f,
		};
		RLVector2 overlap = { panel.x + panel.width * 0.5f, panel.y + panel.height * 0.5f };
		assert(overlap[0] >= focus_card.x && overlap[0] <= focus_card.x + focus_card.width);
		assert(overlap[1] >= focus_card.y && overlap[1] <= focus_card.y + focus_card.height);
		assert(panel_contains(panel, overlap));
	}
	topbar::set_position(topbar::TopBarPosition.TOP);
}

fn void test_over_screen_routes_focus_minimap_independent_of_canvas_zoom()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	test_support::reset_minimap();
	defer test_support::reset_minimap();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "minimap-route");
		defer test_support::temp_dir_cleanup(&tmp);
		String file = (String)tmp.write_text(tmem, "a.c3", "fn int main() {\n\treturn 0;\n}\n");
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int index = p.append_card(file, { 0.0f, 0.0f });
		assert(index == 0);
		editor::ensure_buffer(&p.cards[0], p.allocator);
		assert(p.cards[0].buffer != null);
		Canvas canvas;
		canvas.init();
		canvas.camera.zoom = 1.0f;
		Rect panel       = minimap_panel(1280, 720);
		RLVector2 center = { panel.x + panel.width * 0.5f, panel.y + panel.height * 0.5f };
		p.focus_card = 0;
		p.focused = 0;
		assert(over_screen_for(&p, &canvas, center, 1280, 720));
		assert(!over_screen_for(&p, &canvas, { panel.x - 5.0f, center[1] }, 1280, 720));
		assert(!over_screen_for(&p, &canvas, { center[0], panel.y - 5.0f }, 1280, 720));
		p.focus_card = -1;
		p.focused = -1;
		canvas.camera.zoom = 1.0f;
		assert(over_screen_for(&p, &canvas, center, 1280, 720));
		canvas.camera.zoom = 8.0f;
		assert(over_screen_for(&p, &canvas, center, 1280, 720));
		canvas.camera.zoom = 0.1f;
		assert(over_screen_for(&p, &canvas, center, 1280, 720));
		MinimapSettings ms = settings();
		ms.zoom_threshold = 2.0f;
		set_settings(ms);
		canvas.camera.zoom = 1.0f;
		assert(over_screen_for(&p, &canvas, center, 1280, 720));
		canvas.camera.zoom = 4.0f;
		assert(!over_screen_for(&p, &canvas, center, 1280, 720));
		p.destroy();
	};
}
fn void test_panel_placement_all_topbar_positions_and_small_windows()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	test_support::reset_minimap();
	defer test_support::reset_minimap();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	TopBarPosition[4] positions = {
		topbar::TopBarPosition.TOP,
		topbar::TopBarPosition.BOTTOM,
		topbar::TopBarPosition.LEFT,
		topbar::TopBarPosition.RIGHT,
	};
	for (usz p = 0; p < positions.len; p++)
	{
		topbar::set_position(positions[p]);
		Rect content = topbar::content_rect_for(positions[p], 1280.0f, 720.0f);
		Rect panel   = minimap_panel(1280, 720);
		assert(panel.width == 220.0f && panel.height == 160.0f);
		assert(panel.x >= content.x && panel.y >= content.y);
		assert(panel.x + panel.width <= content.x + content.width + 0.001f);
		assert(panel.y + panel.height <= content.y + content.height + 0.001f);
		assert(math::is_approx(panel.x + panel.width, content.x + content.width - MINIMAP_MARGIN, 0.001f));
		assert(math::is_approx(panel.y + panel.height, content.y + content.height - MINIMAP_MARGIN, 0.001f));

		Rect small_content = topbar::content_rect_for(positions[p], 200.0f, 180.0f);
		Rect small_panel   = minimap_panel(200, 180);
		if (small_content.width > 0.0f && small_content.height > 0.0f)
		{
			assert(small_panel.width > 0.0f && small_panel.height > 0.0f);
			assert(small_panel.width <= small_content.width);
			assert(small_panel.height <= small_content.height);
			assert(small_panel.x >= small_content.x - 0.001f);
			assert(small_panel.y >= small_content.y - 0.001f);
		}
	}
	topbar::set_position(topbar::TopBarPosition.LEFT);
	Rect tiny = minimap_panel(20, 20);
	assert(tiny.width == 0.0f && tiny.height == 0.0f);
	topbar::set_position(topbar::TopBarPosition.TOP);
}

fn void test_visible_allows_large_projects()
{
	test_support::reset_minimap();
	defer test_support::reset_minimap();
	@pool()
	{
		Project p;
		p.init(tmem);
		for (int k = 0; k < MINIMAP_MAX_CARDS + 40; k++)
		{
			String path = string::format(tmem, "/root/f%d.c3", k);
			int index   = p.append_card(path, { 0.0f, 0.0f });
			p.cards[index].rect = {
				.x = (float)(k % 30) * 220.0f,
				.y = (float)(k / 30) * 180.0f,
				.width = 200.0f,
				.height = 160.0f,
			};
		}
		p.invalidate_bounds();
		assert(p.cards.len() > (sz)MINIMAP_MAX_CARDS);

		canvas::Canvas c;
		c.camera.zoom = 0.1f;
		assert(visible(&p, &c));

		c.camera.zoom = 1.0f;
		assert(visible(&p, &c));
		c.camera.zoom = 4.0f;
		assert(visible(&p, &c));
		c.camera.zoom = 8.0f;
		assert(visible(&p, &c));

		c.camera.zoom = 0.1f;
		MinimapSettings ms = settings();
		ms.enabled = false;
		set_settings(ms);
		assert(!visible(&p, &c));
		p.destroy();
	};
}

fn void test_clip_rect_to_panel()
{
	Rect panel   = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 80.0f };
	Rect clipped = clip_rect_to_panel({ .x = -20.0f, .y = 0.0f, .width = 60.0f, .height = 120.0f }, panel);
	assert(clipped.x == 10.0f && clipped.y == 20.0f);
	assert(clipped.width == 30.0f && clipped.height == 80.0f);

	Rect inside = clip_rect_to_panel({ .x = 30.0f, .y = 40.0f, .width = 20.0f, .height = 10.0f }, panel);
	assert(inside.x == 30.0f && inside.y == 40.0f && inside.width == 20.0f && inside.height == 10.0f);

	Rect outside = clip_rect_to_panel({ .x = 200.0f, .y = 200.0f, .width = 10.0f, .height = 10.0f }, panel);
	assert(outside.width == 0.0f && outside.height == 0.0f);
}

fn void test_minimap_viewport_marker_minimum_and_clamp()
{
	Rect panel  = { .x = 10.0f, .y = 20.0f, .width = 120.0f, .height = 80.0f };
	Rect tiny   = { .x = 70.0f, .y = 60.0f, .width = 0.2f, .height = 0.1f };
	Rect marker = minimap_viewport_marker(tiny, panel);
	assert(marker.width >= MINIMAP_VIEWPORT_MIN_SIZE - 0.001f);
	assert(marker.height >= MINIMAP_VIEWPORT_MIN_SIZE - 0.001f);
	assert(marker.x >= panel.x - 0.001f && marker.y >= panel.y - 0.001f);
	assert(marker.x + marker.width <= panel.x + panel.width + 0.001f);
	assert(marker.y + marker.height <= panel.y + panel.height + 0.001f);
	assert(math::is_approx(marker.x + marker.width * 0.5f, tiny.x + tiny.width * 0.5f, 0.001f));
	assert(math::is_approx(marker.y + marker.height * 0.5f, tiny.y + tiny.height * 0.5f, 0.001f));

	Rect corner = {
		.x = panel.x + panel.width - 0.1f,
		.y = panel.y + panel.height - 0.1f,
		.width = 0.1f,
		.height = 0.1f,
	};
	Rect clamped = minimap_viewport_marker(corner, panel);
	assert(clamped.width >= MINIMAP_VIEWPORT_MIN_SIZE - 0.001f);
	assert(clamped.height >= MINIMAP_VIEWPORT_MIN_SIZE - 0.001f);
	assert(clamped.x >= panel.x - 0.001f && clamped.y >= panel.y - 0.001f);
	assert(math::is_approx(clamped.x + clamped.width, panel.x + panel.width, 0.001f));
	assert(math::is_approx(clamped.y + clamped.height, panel.y + panel.height, 0.001f));

	Rect huge = {
		.x = panel.x - 100.0f,
		.y = panel.y - 100.0f,
		.width = 2000.0f,
		.height = 2000.0f,
	};
	Rect full = minimap_viewport_marker(huge, panel);
	assert(math::is_approx(full.x, panel.x, 0.001f));
	assert(math::is_approx(full.y, panel.y, 0.001f));
	assert(math::is_approx(full.width, panel.width, 0.001f));
	assert(math::is_approx(full.height, panel.height, 0.001f));

	Rect outside = {
		.x = panel.x + panel.width + 5.0f,
		.y = panel.y + 10.0f,
		.width = 4.0f,
		.height = 4.0f,
	};
	Rect edge_marker = minimap_viewport_marker(outside, panel);
	assert(edge_marker.width >= MINIMAP_VIEWPORT_MIN_SIZE - 0.001f);
	assert(edge_marker.height >= MINIMAP_VIEWPORT_MIN_SIZE - 0.001f);
	assert(edge_marker.x >= panel.x - 0.001f && edge_marker.y >= panel.y - 0.001f);
	assert(edge_marker.x + edge_marker.width <= panel.x + panel.width + 0.001f);
	assert(edge_marker.y + edge_marker.height <= panel.y + panel.height + 0.001f);
	assert(math::is_approx(edge_marker.x + edge_marker.width, panel.x + panel.width, 0.001f));
	assert(math::is_approx(edge_marker.y + edge_marker.height * 0.5f, 32.0f, 0.001f));

	Rect tiny_panel   = { .x = 5.0f, .y = 5.0f, .width = 3.0f, .height = 2.0f };
	Rect small        = { .x = 6.0f, .y = 5.5f, .width = 0.1f, .height = 0.1f };
	Rect small_marker = minimap_viewport_marker(small, tiny_panel);
	assert(small_marker.width <= tiny_panel.width + 0.001f);
	assert(small_marker.height <= tiny_panel.height + 0.001f);
	assert(small_marker.x >= tiny_panel.x - 0.001f && small_marker.y >= tiny_panel.y - 0.001f);
	assert(small_marker.x + small_marker.width <= tiny_panel.x + tiny_panel.width + 0.001f);
	assert(small_marker.y + small_marker.height <= tiny_panel.y + tiny_panel.height + 0.001f);
}

fn void test_minimap_card_block_uses_effective_rect_for_closed_cards()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		Project p;
		p.init(tmem);
		int index = p.append_card("/root/a.c3", { 0.0f, 0.0f });
		p.cards[index].rect = { .x = 0.0f, .y = 0.0f, .width = 240.0f, .height = 180.0f };
		p.cards[index].open = true;
		Rect content    = { .x = 0.0f, .y = 0.0f, .width = 480.0f, .height = 360.0f };
		Rect panel      = { .x = 0.0f, .y = 0.0f, .width = 240.0f, .height = 180.0f };
		Rect open_block = minimap_card_block(&p.cards[index], content, panel);
		assert(math::is_approx(open_block.height, 90.0f, 0.001f));

		p.cards[index].open = false;
		Rect closed_effective = p.cards[index].effective_rect();
		assert(closed_effective.height < p.cards[index].rect.height);
		Rect closed_block = minimap_card_block(&p.cards[index], content, panel);
		Rect expected     = to_minimap_rect(closed_effective, content, panel);
		assert(closed_block.height < open_block.height);
		assert(math::is_approx(closed_block.x, expected.x, 0.001f));
		assert(math::is_approx(closed_block.y, expected.y, 0.001f));
		assert(math::is_approx(closed_block.width, math::max(expected.width, 1.0f), 0.001f));
		assert(math::is_approx(closed_block.height, math::max(expected.height, 1.0f), 0.001f));

		p.cards[index].rect = { .x = 0.0f, .y = 0.0f, .width = 2.0f, .height = 2.0f };
		Rect tiny = minimap_card_block(&p.cards[index], content, panel);
		assert(tiny.width >= 1.0f && tiny.height >= 1.0f);
		p.destroy();
	};
}