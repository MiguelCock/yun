module yun::project @test;

import raylib6::rl;
import std::io::path;
import std::math;
import yun::canvas;
import yun::card;
import yun::test_support;
import yun::topbar;
import yun::ui;

fn void test_focus_rect_reserves_margin_across_topbar_positions()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	topbar::TopBarPosition[4] positions = {
		topbar::TopBarPosition.TOP,
		topbar::TopBarPosition.BOTTOM,
		topbar::TopBarPosition.LEFT,
		topbar::TopBarPosition.RIGHT,
	};
	float[2] scales = { 1.0f, 1.5f };
	for (usz s = 0; s < scales.len; s++)
	{
		ui::set_ui_scale(scales[s]);
		ui::set_dpi(1.0f, 1.0f);
		for (usz p = 0; p < positions.len; p++)
		{
			Rect usable    = topbar::content_rect_for(positions[p], 1280.0f, 720.0f);
			float margin   = focus_margin_for(usable);
			RLVector2 size = focus_card_size_for(usable);
			assert(math::is_approx(margin, ui::pxf(FOCUS_SCREEN_MARGIN), 0.001f));
			assert(margin >= 12.0f);
			assert(math::is_approx(usable.width - size[0], margin * 2.0f, 0.001f));
			assert(math::is_approx(usable.height - size[1], margin * 2.0f, 0.001f));
			assert(size[0] > 0.0f && size[1] > 0.0f);
			assert(size[0] < usable.width && size[1] < usable.height);

			RLVector2 center = { 420.0f, 260.0f };
			Rect rect        = focus_rect_for(usable, center);
			assert(rect.width == size[0] && rect.height == size[1]);
			assert(math::is_approx(rect.x + rect.width * 0.5f, center[0], 0.001f));
			assert(math::is_approx(rect.y + rect.height * 0.5f, center[1], 0.001f));
		}
	}
	topbar::set_position(topbar::TopBarPosition.TOP);
}

fn void test_focus_rect_small_usable_keeps_positive_size()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	Rect[5] usable = {
		{ .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 0.0f },
		{ .x = 0.0f, .y = 0.0f, .width = 1.0f, .height = 1.0f },
		{ .x = 0.0f, .y = 0.0f, .width = 10.0f, .height = 8.0f },
		{ .x = 0.0f, .y = 0.0f, .width = 40.0f, .height = 30.0f },
		{ .x = 0.0f, .y = 0.0f, .width = 60.0f, .height = 50.0f },
	};
	for (usz i = 0; i < usable.len; i++)
	{
		Rect r         = usable[i];
		RLVector2 size = focus_card_size_for(r);
		float margin   = focus_margin_for(r);
		assert(size[0] >= 1.0f && size[1] >= 1.0f);
		if (r.width > 0.0f && r.height > 0.0f)
		{
			assert(size[0] <= r.width && size[1] <= r.height);
			assert(math::is_approx(r.width - size[0], margin * 2.0f, 0.001f));
			assert(math::is_approx(r.height - size[1], margin * 2.0f, 0.001f));
		}
	}
}

fn void test_apply_focus_rect_centers_and_tracks_applied_size()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	@pool()
	{
		Project p;
		p.init(tmem);
		int index = p.append_card("/root/a.c3", { 0.0f, 0.0f });
		assert(index == 0);
		p.focus_card = 0;
		Canvas canvas;
		canvas.init();
		canvas.target.target = { 123.0f, 456.0f };
		RLVector2 expected = focus_card_size_for(canvas.usable_rect());
		p.apply_focus_rect(&canvas);
		Rect rect = p.cards[0].rect;
		assert(rect.width == expected[0] && rect.height == expected[1]);
		assert(math::is_approx(rect.x + rect.width * 0.5f, 123.0f, 0.001f));
		assert(math::is_approx(rect.y + rect.height * 0.5f, 456.0f, 0.001f));
		assert(p.focus_screen_w == rect.width && p.focus_screen_h == rect.height);

		Rect before = p.cards[0].rect;
		p.update_focus_rect(&canvas);
		assert(p.cards[0].rect.x == before.x && p.cards[0].rect.y == before.y);
		assert(p.cards[0].rect.width == before.width && p.cards[0].rect.height == before.height);
		p.end_focus(&canvas);
		p.destroy();
	};
}

fn void test_focus_enter_and_refocus_clear_motion_and_block_canvas()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "focus-motion");
		defer test_support::temp_dir_cleanup(&tmp);
		String a = (String)tmp.write_text(tmem, "a.c3", "fn int a() { return 1; }\n");
		String b = (String)tmp.write_text(tmem, "b.c3", "fn int b() { return 2; }\n");
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		int ia = p.append_card(a, { 10.0f, 20.0f });
		int ib = p.append_card(b, { 400.0f, 300.0f });
		assert(ia == 0 && ib == 1);
		Canvas canvas;
		canvas.init();
		canvas.target.target = { 100.0f, 200.0f };
		canvas.target.zoom = 2.0f;
		canvas.camera = canvas.target;
		canvas.velocity = { 500.0f, -200.0f };
		canvas.drag_pending = true;
		canvas.dragging = true;
		canvas.block_pan = false;
		canvas.block_zoom = false;
		p.grabbing = true;
		p.drag_card = true;
		p.drag_index = 0;
		p.drag_cluster = true;
		p.drag_cluster_index = 0;
		p.resizing = true;
		p.resize_card = 0;
		p.selecting = true;
		assert(p.begin_focus(0, &canvas));
		assert(!p.grabbing && !p.drag_card && p.drag_index == -1 && !p.drag_cluster && p.drag_cluster_index == -1);
		assert(!p.resizing && p.resize_card == -1 && !p.selecting);
		RLVector2 center = p.cards[0].center();
		assert(canvas.velocity[0] == 0.0f && canvas.velocity[1] == 0.0f);
		assert(!canvas.drag_pending && !canvas.dragging);
		assert(canvas.block_pan && canvas.block_zoom);
		assert(canvas.target.zoom == 1.0f && canvas.camera.zoom == 1.0f);
		assert(canvas.target.target[0] == center[0] && canvas.target.target[1] == center[1]);
		assert(canvas.camera.target[0] == center[0] && canvas.camera.target[1] == center[1]);

		RLVector2 expected_size = focus_card_size_for(canvas.usable_rect());
		p.cards[0].rect = {
			.x = center[0] - 1.0f,
			.y = center[1] - 1.0f,
			.width = 2.0f,
			.height = 2.0f,
		};
		canvas.target.target = { 999.0f, -999.0f };
		canvas.target.zoom = 0.5f;
		canvas.camera.target = { 999.0f, -999.0f };
		canvas.camera.zoom = 0.75f;
		canvas.velocity = { 120.0f, 40.0f };
		canvas.drag_pending = true;
		canvas.dragging = true;
		canvas.block_pan = false;
		canvas.block_zoom = false;
		p.update_focus_rect(&canvas);
		assert(canvas.target.target[0] == center[0] && canvas.target.target[1] == center[1]);
		assert(canvas.target.zoom == 1.0f);
		assert(canvas.camera.target[0] == center[0] && canvas.camera.target[1] == center[1]);
		assert(canvas.camera.zoom == 1.0f);
		assert(canvas.velocity[0] == 0.0f && canvas.velocity[1] == 0.0f);
		assert(!canvas.drag_pending && !canvas.dragging);
		assert(canvas.block_pan && canvas.block_zoom);
		assert(p.cards[0].rect.width == expected_size[0] && p.cards[0].rect.height == expected_size[1]);
		assert(math::is_approx(p.cards[0].rect.x + p.cards[0].rect.width * 0.5f, center[0], 0.001f));
		assert(math::is_approx(p.cards[0].rect.y + p.cards[0].rect.height * 0.5f, center[1], 0.001f));
		assert(p.focus_screen_w == expected_size[0] && p.focus_screen_h == expected_size[1]);

		canvas.velocity = { -80.0f, 60.0f };
		canvas.drag_pending = true;
		canvas.dragging = true;
		canvas.target.zoom = 3.0f;
		canvas.camera.zoom = 3.0f;
		assert(p.refocus(1, &canvas));
		RLVector2 center_b = p.cards[1].center();
		assert(canvas.velocity[0] == 0.0f && canvas.velocity[1] == 0.0f);
		assert(!canvas.drag_pending && !canvas.dragging);
		assert(canvas.target.zoom == 1.0f && canvas.camera.zoom == 1.0f);
		assert(canvas.target.target[0] == center_b[0] && canvas.target.target[1] == center_b[1]);
		assert(canvas.block_pan && canvas.block_zoom);

		canvas.velocity = { 40.0f, 20.0f };
		canvas.dragging = true;
		canvas.target.zoom = 2.0f;
		canvas.camera.zoom = 2.0f;
		assert(p.refocus(1, &canvas));
		assert(canvas.velocity[0] == 0.0f && canvas.velocity[1] == 0.0f);
		assert(!canvas.dragging && !canvas.drag_pending);
		assert(canvas.target.zoom == 1.0f && canvas.camera.zoom == 1.0f);
		p.end_focus(&canvas);
		assert(!canvas.block_pan && !canvas.block_zoom);
		p.destroy();
	};
}

fn void test_delete_focused_card_cancels_focus_without_corrupting_other_cards()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "focus-delete");
		defer test_support::temp_dir_cleanup(&tmp);
		String a = (String)tmp.write_text(tmem, "a.c3", "a\n");
		String b = (String)tmp.write_text(tmem, "b.c3", "b\n");
		String c = (String)tmp.write_text(tmem, "c.c3", "c\n");
		Project p;
		p.init(tmem);
		p.root = (Path)"/root".copy(tmem);
		assert(p.append_card(a, { 10.0f, 20.0f }) == 0);
		assert(p.append_card(b, { 300.0f, 120.0f }) == 1);
		assert(p.append_card(c, { 600.0f, 240.0f }) == 2);
		Rect rect_a = p.cards[0].rect;
		Rect rect_c = p.cards[2].rect;
		Canvas canvas;
		canvas.init();
		assert(p.begin_focus(1, &canvas));
		Rect focused_rect = p.cards[1].rect;
		p.remove_card(1);
		assert(p.cards.len() == 2);
		assert(p.focus_card == -1);
		assert(p.focused == -1);
		assert(p.selected == -1);
		assert(p.cards[0].rect.x == rect_a.x && p.cards[0].rect.y == rect_a.y);
		assert(p.cards[0].rect.width == rect_a.width && p.cards[0].rect.height == rect_a.height);
		assert(p.cards[1].rect.x == rect_c.x && p.cards[1].rect.y == rect_c.y);
		assert(p.cards[1].rect.width == rect_c.width && p.cards[1].rect.height == rect_c.height);
		p.end_focus(&canvas);
		assert(p.cards[0].rect.x == rect_a.x && p.cards[0].rect.y == rect_a.y);
		assert(p.cards[1].rect.x == rect_c.x && p.cards[1].rect.y == rect_c.y);
		assert(focused_rect.width > 0.0f);

		assert(p.append_card(b, { 300.0f, 120.0f }) == 2);
		assert(p.begin_focus(2, &canvas));
		Rect rect_b = p.cards[1].rect;
		p.remove_card(2);
		assert(p.cards.len() == 2);
		assert(p.focus_card == -1);
		p.end_focus(&canvas);
		assert(p.cards.len() == 2);
		assert(p.cards[1].rect.x == rect_b.x && p.cards[1].rect.y == rect_b.y);
		assert(p.cards[1].rect.width == rect_b.width && p.cards[1].rect.height == rect_b.height);

		assert(p.begin_focus(1, &canvas));
		Rect focused_last_original = p.cards[1].rect;
		p.remove_card(1);
		assert(p.cards.len() == 1);
		assert(p.focus_card == -1);
		p.end_focus(&canvas);
		assert(p.cards.len() == 1);
		assert(p.cards[0].rect.x == rect_a.x && p.cards[0].rect.y == rect_a.y);
		assert(focused_last_original.width > 0.0f);

		assert(p.begin_focus(0, &canvas));
		p.remove_card(0);
		assert(p.cards.len() == 0);
		assert(p.focus_card == -1);
		p.end_focus(&canvas);
		assert(p.cards.len() == 0);
		p.destroy();
	};
}
fn void test_focus_screen_rect_centers_between_side_panels_and_shrinks_with_space()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	@pool()
	{
		Rect base       = { .x = 0.0f, .y = 0.0f, .width = 1000.0f, .height = 600.0f };
		float natural_w = 952.0f;
		float natural_h = 552.0f;
		float margin    = focus_margin_for(base);

		Rect left = focus_layout_rect(base, natural_w, natural_h, 286.0f, 0.0f);
		assert(math::is_approx(left.x, 286.0f + margin, 0.001f));
		assert(math::is_approx(left.y, 24.0f, 0.001f));
		assert(math::is_approx(left.width, 1000.0f - 286.0f - margin * 2.0f, 0.001f));
		assert(math::is_approx(left.height, natural_h, 0.001f));
		assert(math::is_approx(left.x + left.width * 0.5f, (286.0f + 1000.0f) * 0.5f, 0.001f));

		Rect right = focus_layout_rect(base, natural_w, natural_h, 0.0f, 620.0f);
		assert(math::is_approx(right.x, margin, 0.001f));
		assert(math::is_approx(right.width, 620.0f - margin * 2.0f, 0.001f));
		assert(math::is_approx(right.y, 24.0f, 0.001f));
		assert(math::is_approx(right.height, natural_h, 0.001f));
		assert(math::is_approx(right.x + right.width * 0.5f, 620.0f * 0.5f, 0.001f));

		Rect both = focus_layout_rect(base, natural_w, natural_h, 286.0f, 900.0f);
		assert(math::is_approx(both.x, 286.0f + margin, 0.001f));
		assert(math::is_approx(both.width, 900.0f - 286.0f - margin * 2.0f, 0.001f));
		assert(math::is_approx(both.x + both.width * 0.5f, (286.0f + 900.0f) * 0.5f, 0.001f));

		Rect fitted = focus_layout_rect(base, 400.0f, natural_h, 286.0f, 0.0f);
		assert(math::is_approx(fitted.width, 400.0f, 0.001f));
		assert(math::is_approx(fitted.x + fitted.width * 0.5f, (286.0f + 1000.0f) * 0.5f, 0.001f));

		Rect centered = focus_layout_rect(base, natural_w, natural_h, 0.0f, 0.0f);
		assert(math::is_approx(centered.x, (base.width - natural_w) * 0.5f, 0.001f));
		assert(math::is_approx(centered.y, (base.height - natural_h) * 0.5f, 0.001f));
		assert(centered.width == natural_w && centered.height == natural_h);

		Rect narrow_base = { .x = 0.0f, .y = 0.0f, .width = 360.0f, .height = 600.0f };
		Rect narrowed    = focus_layout_rect(narrow_base, natural_w, natural_h, 286.0f, 0.0f);
		assert(narrowed.width > 0.0f && narrowed.width < natural_w);
		assert(math::is_approx(narrowed.width, 360.0f - 286.0f - margin * 2.0f, 0.001f));
		assert(math::is_approx(narrowed.x + narrowed.width * 0.5f, (286.0f + 360.0f) * 0.5f, 0.001f));

		Project p;
		p.init(tmem);
		defer p.destroy();
		Canvas canvas;
		canvas.init();
		assert(p.append_card("/root/a.c3", { 0.0f, 0.0f }) == 0);
		p.focus_card = 0;
		canvas.target.target = { 40.0f, 50.0f };
		p.apply_focus_rect(&canvas);
		Rect expected = p.focus_screen_rect(&canvas);
		assert(canvas.offset_override);
		assert(math::is_approx(canvas.camera.offset[0], expected.x + expected.width * 0.5f, 0.001f));
		assert(math::is_approx(canvas.camera.offset[1], expected.y + expected.height * 0.5f, 0.001f));
		assert(math::is_approx(p.cards[0].center()[0], 40.0f, 0.001f));
		assert(math::is_approx(p.cards[0].center()[1], 50.0f, 0.001f));
		canvas.clear_offset_override();
		assert(!canvas.offset_override);
	};
}

fn void test_focus_rect_reserves_right_minimap_gutter_without_intersecting_panel()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	Rect usable      = { .x = 0.0f, .y = 48.0f, .width = 1280.0f, .height = 672.0f };
	float minimap_w  = 220.0f;
	float margin     = focus_margin_for(usable);
	float needed     = minimap_w + 16.0f + ui::pxf(8.0f);
	float reserve    = 2.0f * math::max(0.0f, needed - margin);
	RLVector2 center = { 640.0f, 384.0f };
	Rect rect        = focus_rect_for_reserved(usable, center, reserve);
	Rect minimap = {
		.x = usable.x + usable.width - 16.0f - minimap_w,
		.y = usable.y + usable.height - 16.0f - 160.0f,
		.width = minimap_w,
		.height = 160.0f
	};
	assert(rect.x + rect.width <= minimap.x - ui::pxf(8.0f) + 0.001f);
	assert(math::is_approx(usable.width - rect.width, margin * 2.0f + reserve, 0.001f));
	assert(math::is_approx(usable.height - rect.height, margin * 2.0f, 0.001f));
	assert(rect.width > 0.0f && rect.height > 0.0f);

	Rect tiny           = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
	RLVector2 tiny_size = focus_card_size_for_reserved(tiny, 500.0f);
	assert(tiny_size[0] >= 1.0f && tiny_size[1] >= 1.0f);
	assert(tiny_size[0] <= tiny.width && tiny_size[1] <= tiny.height);
}