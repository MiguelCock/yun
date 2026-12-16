module yun::project @test;

import raylib6::rl;
import std::math;
import yun::canvas;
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