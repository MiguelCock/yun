module yun::card @test;

import raylib6::rl;
import std::io::path;
import std::math;
import std::math::geometry;
import yun::settings;
import yun::skin;
import yun::style;
import yun::test_support;
import yun::theme;
import yun::ui;

macro void card_assert_layout_inside(l)
{
	Rect[7] rects = { l.preview, l.maximize, l.minimize, l.dirty, l.badge, l.icon, l.label };
	bool[7] shown = {
		l.preview_visible,
		l.maximize_visible,
		l.minimize_visible,
		l.dirty_visible,
		l.badge_visible,
		l.icon_visible,
		l.label_visible,
	};
	float eps = 0.002f;
	for (int a = 0; a < 7; a++)
	{
		if (!shown[a]) continue;
		Rect ra = rects[a];
		assert(ra.width >= 0.0f && ra.height >= 0.0f);
		assert(ra.x >= l.content.x - eps && ra.y >= l.content.y - eps);
		assert(ra.x + ra.width <= l.content.x + l.content.width + eps);
		assert(ra.y + ra.height <= l.content.y + l.content.height + eps);
		for (int b = a + 1; b < 7; b++)
		{
			if (shown[b]) assert(!test_support::rects_overlap(ra, rects[b]));
		}
	}
}

fn void test_card_title_content_rect_clamps()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	Rect r        = { .x = 0.0f, .y = 0.0f, .width = 240.0f, .height = 160.0f };
	float title_h = ui::pxf(CARD_TITLE_HEIGHT);
	Rect classic  = card_title_content_rect(r, 2.0f, 1.0f);
	assert(math::is_approx(classic.x, 0.0f, 0.001f));
	assert(math::is_approx(classic.y, 0.0f, 0.001f));
	assert(math::is_approx(classic.width, 240.0f, 0.001f));
	assert(math::is_approx(classic.height, title_h, 0.001f));
	Rect rounded = card_title_content_rect(r, 16.0f, 1.0f);
	assert(math::is_approx(rounded.x, 8.0f, 0.001f));
	assert(math::is_approx(rounded.width, 224.0f, 0.001f));

	float[] zooms  = { 0.05f, 0.34f, 0.45f, 0.65f, 1.0f, 2.0f };
	float[] widths = { 0.0f, 12.0f, 60.0f, 100.0f, 240.0f, 800.0f };
	float[] radii  = { 0.0f, 2.0f, 3.0f, 16.0f, 22.0f };
	for (usz zi = 0; zi < zooms.len; zi++)
	{
		for (usz wi = 0; wi < widths.len; wi++)
		{
			for (usz ri = 0; ri < radii.len; ri++)
			{
				Rect rc = { .x = 5.0f, .y = 7.0f, .width = widths[wi], .height = 160.0f };
				Rect c  = card_title_content_rect(rc, radii[ri], zooms[zi]);
				assert(c.width >= 0.0f && c.height >= 0.0f);
				assert(c.x >= rc.x - 0.001f && c.y >= rc.y - 0.001f);
				assert(c.x + c.width <= rc.x + rc.width + 0.001f);
				assert(c.y + c.height <= rc.y + title_h + 0.001f);
			}
		}
	}
}

fn void test_card_title_layout_slots_disjoint()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	float[] widths  = { 0.0f, 24.0f, 60.0f, 84.0f, 100.0f, 140.0f, 180.0f, 240.0f, 420.0f };
	float[] heights = { 0.0f, 8.0f, 18.0f, 24.0f, 34.0f };
	float[] zooms   = { 0.05f, 0.34f, 0.45f, 0.65f, 1.0f };
	for (usz wi = 0; wi < widths.len; wi++)
	{
		for (usz hi = 0; hi < heights.len; hi++)
		{
			for (usz zi = 0; zi < zooms.len; zi++)
			{
				for (int flags = 0; flags < 16; flags++)
				{
					Rect content    = { .x = 10.0f, .y = 20.0f, .width = widths[wi], .height = heights[hi] };
					bool dirty      = (flags & 1) != 0;
					bool markdown   = (flags & 2) != 0;
					bool focus      = (flags & 4) != 0;
					bool badge      = (flags & 8) != 0;
					char badge_char = badge ? 'M' : ' ';
					CardTitleLayout l = card_title_layout_in_rect(
						content,
						dirty,
						markdown,
						focus,
						badge_char,
						badge ? 14.0f : 0.0f,
						badge ? 12.0f : 0.0f,
						zooms[zi]
					);
					card_assert_layout_inside(l);
					if (!markdown) assert(!l.preview_visible);
					if (focus) assert(!l.minimize_visible);
					if (!dirty) assert(!l.dirty_visible);
					if (!badge) assert(!l.badge_visible);
					if (l.preview_visible) assert(l.preview.x < l.maximize.x && l.maximize_visible);
					if (l.maximize_visible && l.minimize_visible) assert(l.maximize.x < l.minimize.x);
					if (l.dirty_visible && l.badge_visible) assert(l.badge.x + l.badge.width <= l.dirty.x + 0.001f);
					if (l.label_visible && l.dirty_visible) assert(l.label.x + l.label.width <= l.dirty.x + 0.001f);
					if (l.label_visible && l.badge_visible)
					{
						assert(l.label.x + l.label.width <= l.badge.x + 0.001f);
					}
					if (widths[wi] >= 84.0f && heights[hi] >= 24.0f)
					{
						assert(l.maximize_visible && l.minimize_visible == !focus);
						if (markdown) assert(l.preview_visible);
					}
					if (widths[wi] >= 240.0f && heights[hi] >= 34.0f && markdown && dirty && badge)
					{
						assert(l.label_visible && l.dirty_visible && l.badge_visible);
					}
				}
			}
		}
	}
}

fn void test_card_title_layout_across_styles_and_zooms()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		skin::set_preset("classic", settings::SettingLayer.PROJECT);
		float[] zooms  = { 0.1f, 0.2f, 0.34f, 0.45f, 0.65f, 1.0f };
		float[] widths = { 80.0f, 120.0f, 240.0f, 520.0f };
		for (usz si = 0; si < CARD_TEST_STYLES.len; si++)
		{
			skin::set_card_style(CARD_TEST_STYLES[si], settings::SettingLayer.PROJECT);
			style::CardLook look = style::card_look();
			for (usz zi = 0; zi < zooms.len; zi++)
			{
				float zoom = zooms[zi];
				for (usz wi = 0; wi < widths.len; wi++)
				{
					FileCard card = {
						.rect = { .x = 5.0f, .y = 7.0f, .width = widths[wi], .height = 160.0f },
						.name = "an_extremely_long_unbroken_filename_without_spaces.c3",
						.open = true,
						.dirty = true,
						.path = (Path)"note.md",
					};
					CardTitleLayout l = card.title_layout((RLFont) { }, null, false, zoom);
					Rect r            = card.effective_rect();
					Rect title = {
						.x = r.x,
						.y = r.y,
						.width = r.width,
						.height = math::min(r.height, ui::pxf(CARD_TITLE_HEIGHT))
					};
					assert(l.content.x >= title.x - 0.001f && l.content.y >= title.y - 0.001f);
					assert(l.content.x + l.content.width <= title.x + title.width + 0.001f);
					assert(l.content.y + l.content.height <= title.y + title.height + 0.001f);
					card_assert_layout_inside(l);
					assert(l.content.height > 0.0f);
					if (widths[wi] >= 520.0f)
					{
						assert(l.icon_visible && l.label_visible);
						assert(l.maximize_visible && l.minimize_visible);
						if (card.path.compare_to((String)"note.md") == 0) assert(l.preview_visible);
					}
					FileCard plain = card;
					plain.path = (Path)"main.c3";
					CardTitleLayout p = plain.title_layout((RLFont) { }, null, false, zoom);
					assert(!p.preview_visible);
					Rect rect       = card.effective_rect();
					float radius    = ui::style_card_radius() / zoom;
					float bar_x     = l.content.width > 0.0f ? l.content.x : rect.x;
					float thickness = math::min(ui::pxf(3.0f), math::max(0.0f, rect.width * 0.1f));
					CardLeftBars bars = card_left_bars(
						rect,
						ui::pxf(CARD_TITLE_HEIGHT),
						radius,
						bar_x,
						thickness,
						look.has_spine,
						true
					);
					assert(bars.spine_visible || bars.git_visible);
					if (bars.spine_visible)
					{
						assert(bars.spine.width > 0.0f && bars.spine.height > 0.0f);
						assert(bars.spine.x >= rect.x - 0.001f);
						assert(bars.spine.y >= rect.y - 0.001f);
						assert(bars.spine.y + bars.spine.height <= rect.y + rect.height + 0.001f);
					}
					if (bars.git_visible)
					{
						assert(bars.git.width > 0.0f && bars.git.height > 0.0f);
						assert(bars.git.y + bars.git.height <= rect.y + rect.height + 0.001f);
					}
					if (bars.spine_visible && bars.git_visible)
					{
						assert(math::is_approx(bars.spine.x, bars.git.x, 0.001f));
						assert(math::is_approx(bars.spine.width, bars.git.width, 0.001f));
						assert(math::is_approx(bars.spine.y + bars.spine.height, bars.git.y, 0.001f));
					}
					if (l.icon_visible && bars.spine_visible)
					{
						assert(bars.spine.x + bars.spine.width <= l.icon.x + 0.001f);
					}
					if (l.label_visible && bars.spine_visible)
					{
						assert(l.label.x >= bars.spine.x + bars.spine.width);
					}
				}
			}
		}
	};
}

fn void test_card_title_marker_hits_respect_visibility()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		skin::set_preset("classic", settings::SettingLayer.PROJECT);
		FileCard card = {
			.rect = { .x = 0.0f, .y = 0.0f, .width = 240.0f, .height = 160.0f },
			.open = true,
			.path = (Path)"note.md",
		};
		Rect preview  = card.title_button_rect(0, 1.0f);
		Rect maximize = card.title_button_rect(1, 1.0f);
		Rect minimize = card.title_button_rect(2, 1.0f);
		assert(card.preview_marker_hit(
			{ preview.x + preview.width * 0.5f, preview.y + preview.height * 0.5f },
			1.0f,
			true
		));
		assert(card.maximize_marker_hit(
			{ maximize.x + maximize.width * 0.5f, maximize.y + maximize.height * 0.5f },
			1.0f,
			true
		));
		assert(card.minimize_marker_hit(
			{ minimize.x + minimize.width * 0.5f, minimize.y + minimize.height * 0.5f },
			1.0f,
			true
		));
		assert(!card.preview_marker_hit(
			{ preview.x + preview.width * 0.5f, preview.y + preview.height * 0.5f },
			1.0f,
			false
		));
		assert(!card.maximize_marker_hit(
			{ maximize.x + maximize.width * 0.5f, maximize.y + maximize.height * 0.5f },
			1.0f,
			false
		));
		assert(!card.minimize_marker_hit(
			{ minimize.x + minimize.width * 0.5f, minimize.y + minimize.height * 0.5f },
			1.0f,
			false
		));
		card.path = (Path)"main.c3";
		assert(!card.preview_marker_hit(
			{ preview.x + preview.width * 0.5f, preview.y + preview.height * 0.5f },
			1.0f,
			true
		));
		card.rect.width = 80.0f;
		assert(!card.preview_marker_hit({ 0.0f, 10.0f }, 1.0f, true));
		Rect narrow_min = card.title_button_rect(2, 1.0f);
		Rect narrow_max = card.title_button_rect(1, 1.0f);
		assert(card.minimize_marker_hit(
			{ narrow_min.x + narrow_min.width * 0.5f, narrow_min.y + narrow_min.height * 0.5f },
			1.0f,
			true
		));
		assert(card.maximize_marker_hit(
			{ narrow_max.x + narrow_max.width * 0.5f, narrow_max.y + narrow_max.height * 0.5f },
			1.0f,
			true
		));
		card.rect.width = 20.0f;
		assert(!card.maximize_marker_hit({ 5.0f, 10.0f }, 1.0f, true));
		assert(!card.minimize_marker_hit({ 5.0f, 10.0f }, 1.0f, true));
		card.rect.width = 240.0f;
		card.path = (Path)"note.md";
		skin::set_card_style(skin::CardStyle.TERMINAL, settings::SettingLayer.PROJECT);
		float terminal_zoom = 0.34f;
		Rect terminal_max   = card.title_button_rect(1, terminal_zoom);
		Rect terminal_min   = card.title_button_rect(2, terminal_zoom);
		Rect terminal_prev  = card.title_button_rect(0, terminal_zoom);
		assert(card.preview_marker_hit(
			{ terminal_prev.x + terminal_prev.width * 0.5f, terminal_prev.y + terminal_prev.height * 0.5f },
			terminal_zoom,
			true
		));
		assert(card.maximize_marker_hit(
			{ terminal_max.x + terminal_max.width * 0.5f, terminal_max.y + terminal_max.height * 0.5f },
			terminal_zoom,
			true
		));
		assert(card.minimize_marker_hit(
			{ terminal_min.x + terminal_min.width * 0.5f, terminal_min.y + terminal_min.height * 0.5f },
			terminal_zoom,
			true
		));
		Rect terminal_far_max = card.title_button_rect(1, 0.1f);
		Rect terminal_far_min = card.title_button_rect(2, 0.1f);
		assert(card.maximize_marker_hit(
			{
				terminal_far_max.x + terminal_far_max.width * 0.5f,
				terminal_far_max.y + terminal_far_max.height * 0.5f
			},
			0.1f,
			true
		));
		assert(card.minimize_marker_hit(
			{
				terminal_far_min.x + terminal_far_min.width * 0.5f,
				terminal_far_min.y + terminal_far_min.height * 0.5f
			},
			0.1f,
			true
		));
	};
}

fn void test_card_title_hides_label_and_centers_icon_in_body_at_far_zoom()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		Rect content           = { .x = 10.0f, .y = 20.0f, .width = 320.0f, .height = 34.0f };
		CardTitleLayout layout = card_title_layout_in_rect(content, false, false, false, ' ', 0.0f, 0.0f, 1.0f);
		assert(layout.label_visible && layout.label.width > 0.0f);
		assert(card_title_show_label(layout, 1.0f));
		assert(!card_title_show_label(layout, 0.25f));

		Rect card  = { .x = 10.0f, .y = 20.0f, .width = 320.0f, .height = 220.0f };
		Rect title = card_title_rect(card);
		Rect area  = card_body_icon_area(card, title);
		assert(area.x == card.x && area.width == card.width);
		assert(area.y == title.y + title.height);
		assert(area.height == card.height - title.height);

		float side = math::min(area.width, area.height) * 0.70f;
		Rect box   = card_compact_icon_box(area);
		assert(math::is_approx(box.width, side, 0.001f));
		assert(math::is_approx(box.height, side, 0.001f));
		assert(math::is_approx(box.x + box.width * 0.5f, area.x + area.width * 0.5f, 0.001f));
		assert(math::is_approx(box.y + box.height * 0.5f, area.y + area.height * 0.5f, 0.001f));

		Rect narrow           = { .x = 0.0f, .y = 0.0f, .width = 42.0f, .height = 34.0f };
		CardTitleLayout tight = card_title_layout_in_rect(narrow, false, false, false, ' ', 0.0f, 0.0f, 1.0f);
		assert(!card_title_show_label(tight, 0.25f));
		Rect tight_area = card_body_icon_area(narrow, card_title_rect(narrow));
		assert(tight_area.width == narrow.width && tight_area.height == 0.0f);
		assert(tight_area.x >= narrow.x - 0.001f);
		assert(tight_area.x + tight_area.width <= narrow.x + narrow.width + 0.001f);
		assert(card_compact_icon_box(tight_area).width == 0.0f);
		assert(!card_detail_show_body_icon(true, false));
		assert(!card_detail_show_body_icon(true, true));
		assert(card_detail_show_body_icon(false, false));
		assert(!card_detail_show_body_icon(false, true));
	};
}