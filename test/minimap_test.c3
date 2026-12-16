module yun::minimap @test;

import raylib6::rl;
import std::io::path;
import std::math;
import yun::canvas;
import yun::editor;
import yun::project;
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
		assert(!over_screen_for(&p, &canvas, center, 1280, 720));
		canvas.camera.zoom = 0.1f;
		assert(over_screen_for(&p, &canvas, center, 1280, 720));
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
		assert(!visible(&p, &c));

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