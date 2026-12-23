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

fn void test_screen_thickness_constant()
{
	// world thickness scales with 1/zoom, so the on-screen thickness stays constant
	assert(screen_thickness(2.0f, 1.0f) == 2.0f);
	assert(screen_thickness(2.0f, 2.0f) == 1.0f);
	assert(screen_thickness(2.0f, 0.5f) == 4.0f);
	// guards: non-positive zoom, and a floor for extreme zoom-in
	assert(screen_thickness(2.0f, 0.0f) == 2.0f);
	assert(screen_thickness(2.0f, 1e9f) >= 0.01f);
}
fn void test_snap_resize_rect()
{
	Rect r    = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 80.0f };
	Rect left = snap_resize_rect(r, 0, 16.0f, 10.0f, 10.0f);
	assert(left.x == 16.0f && left.y == 16.0f);
	assert(left.width == 94.0f && left.height == 84.0f);

	Rect right = snap_resize_rect(r, 4, 16.0f, 10.0f, 10.0f);
	assert(right.width == 102.0f && right.height == 76.0f);

	Rect small   = { .x = 0.0f, .y = 0.0f, .width = 10.0f, .height = 10.0f };
	Rect clamped = snap_resize_rect(small, 4, 16.0f, 20.0f, 20.0f);
	assert(clamped.width >= 20.0f && clamped.height >= 20.0f);
}
fn void test_file_roles()
{
	assert(file_role("src/main.c3") == FileRole.CODE);
	assert(file_role("README.md") == FileRole.DOCUMENT);
	assert(file_role("notes.txt") == FileRole.DOCUMENT);
	assert(file_role("photo.png") == FileRole.IMAGE);
	assert(file_role("package.json") == FileRole.CONFIG);
	assert(file_role("config.toml") == FileRole.CONFIG);
	assert(file_role(".env") == FileRole.SECRET);
	assert(file_role(".env.production") == FileRole.SECRET);
	assert(file_role(".env.example") == FileRole.CONFIG);
	assert(file_role("certs/server.pem") == FileRole.SECRET);
	assert(file_role("id_rsa") == FileRole.SECRET);
	assert(file_role("my_secret_notes.txt") == FileRole.SECRET);
	assert(file_role("archive.bin") == FileRole.GENERIC);
}

const skin::CardStyle[] CARD_TEST_STYLES = {
	skin::CardStyle.FLAT,
	skin::CardStyle.PAPER,
	skin::CardStyle.BLUEPRINT,
	skin::CardStyle.TERMINAL,
};

macro bool card_rects_overlap(a, b)
{
	float eps = 0.001f;
	return a.x + a.width > b.x + eps && b.x + b.width > a.x + eps && a.y + a.height > b.y + eps
		&& b.y + b.height > a.y + eps;
}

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
			if (shown[b]) assert(!card_rects_overlap(ra, rects[b]));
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

fn void test_card_left_bars_geometry()
{
	float[] heights     = { 40.0f, 60.0f, 96.0f, 160.0f, 300.0f };
	float[] radii       = { 0.0f, 2.0f, 16.0f, 22.0f, 320.0f };
	float[] thicknesses = { 0.0f, 0.5f, 3.0f, 20.0f };
	for (usz hi = 0; hi < heights.len; hi++)
	{
		for (usz ri = 0; ri < radii.len; ri++)
		{
			for (usz ti = 0; ti < thicknesses.len; ti++)
			{
				for (int combo = 0; combo < 4; combo++)
				{
					bool has_spine    = (combo & 1) != 0;
					bool has_git      = (combo & 2) != 0;
					Rect r            = { .x = 10.0f, .y = 20.0f, .width = 300.0f, .height = heights[hi] };
					CardLeftBars bars = card_left_bars(r, 34.0f, radii[ri], 12.0f, thicknesses[ti], has_spine, has_git);
					if (!has_spine) assert(!bars.spine_visible);
					if (!has_git) assert(!bars.git_visible);
					if (bars.spine_visible)
					{
						assert(bars.spine.width > 0.0f && bars.spine.height > 0.0f);
						assert(bars.spine.x >= r.x - 0.001f
							&& bars.spine.x + bars.spine.width <= r.x + r.width + 0.001f);
						assert(bars.spine.y >= r.y - 0.001f
							&& bars.spine.y + bars.spine.height <= r.y + r.height + 0.001f);
					}
					if (bars.git_visible)
					{
						assert(bars.git.width > 0.0f && bars.git.height > 0.0f);
						assert(bars.git.x >= r.x - 0.001f && bars.git.x + bars.git.width <= r.x + r.width + 0.001f);
						assert(bars.git.y >= r.y - 0.001f && bars.git.y + bars.git.height <= r.y + r.height + 0.001f);
					}
					if (bars.spine_visible && bars.git_visible)
					{
						assert(math::is_approx(bars.spine.x, bars.git.x, 0.001f));
						assert(math::is_approx(bars.spine.width, bars.git.width, 0.001f));
						assert(math::is_approx(bars.spine.y + bars.spine.height, bars.git.y, 0.001f));
						assert(!card_rects_overlap(bars.spine, bars.git));
					}
				}
			}
		}
	}
}

fn void test_card_surface_plan_by_state()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "card-surface-plan");
		defer test_support::temp_dir_cleanup(&tmp);
		String image = (String)tmp.write_small_png(tmem);
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();

		CardSurfacePlan closed = card_surface_plan(false, true);
		CardSurfacePlan open   = card_surface_plan(true, true);
		assert(!closed.active && !open.active);
		assert(!closed.card_base && !closed.card_title && !closed.closed_body && !closed.editor_body);
		assert(!open.card_base && !open.card_title && !open.closed_body && !open.editor_body);

		skin::set_surface_image(skin::SurfaceId.CARD, image, settings::SettingLayer.PROJECT);
		closed = card_surface_plan(false, true);
		open = card_surface_plan(true, true);
		assert(closed.active && open.active);
		assert(closed.card_base && open.card_base);
		assert(!closed.card_title && !open.card_title);
		assert(!closed.closed_body && !open.closed_body);
		assert(!closed.editor_body && !open.editor_body);
		CardSurfacePlan hidden = card_surface_plan(false, false);
		assert(!hidden.active && !hidden.card_base);
		skin::set_image_scope(skin::ImageScope.ALL, settings::SettingLayer.PROJECT);
		hidden = card_surface_plan(false, false);
		assert(hidden.active && hidden.card_base);
		skin::reset();

		skin::set_surface_image(skin::SurfaceId.CARD_EDITOR, image, settings::SettingLayer.PROJECT);
		closed = card_surface_plan(false, true);
		assert(!closed.active && !closed.card_base && !closed.card_title && !closed.closed_body && !closed.editor_body);
		open = card_surface_plan(true, true);
		assert(open.active && open.editor_body);
		assert(!open.card_base && !open.card_title && !open.closed_body);
		assert(!card_surface_plan(true, false).active);
		skin::set_image_scope(skin::ImageScope.ALL, settings::SettingLayer.PROJECT);
		assert(!card_surface_plan(false, false).active);
		assert(card_surface_plan(true, false).active && card_surface_plan(true, false).editor_body);
		skin::reset();

		skin::set_surface_image(skin::SurfaceId.CLOSED_CARD, image, settings::SettingLayer.PROJECT);
		closed = card_surface_plan(false, true);
		assert(closed.active && closed.closed_body);
		assert(!closed.card_base && !closed.card_title && !closed.editor_body);
		open = card_surface_plan(true, true);
		assert(!open.active && !open.card_base && !open.card_title && !open.closed_body && !open.editor_body);
		skin::set_image_scope(skin::ImageScope.ALL, settings::SettingLayer.PROJECT);
		assert(!card_surface_plan(true, false).active);
		skin::reset();

		skin::set_surface_image(skin::SurfaceId.CARD_TITLE, image, settings::SettingLayer.PROJECT);
		closed = card_surface_plan(false, true);
		open = card_surface_plan(true, true);
		assert(closed.active && open.active);
		assert(closed.card_title && open.card_title);
		assert(!closed.card_base && !open.card_base);
		assert(!closed.closed_body && !open.closed_body && !closed.editor_body && !open.editor_body);
		skin::reset();

		skin::set_surface_image(skin::SurfaceId.CARD, image, settings::SettingLayer.PROJECT);
		skin::set_surface_image(skin::SurfaceId.CARD_TITLE, image, settings::SettingLayer.PROJECT);
		skin::set_surface_image(skin::SurfaceId.CARD_EDITOR, image, settings::SettingLayer.PROJECT);
		skin::set_surface_image(skin::SurfaceId.CLOSED_CARD, image, settings::SettingLayer.PROJECT);
		closed = card_surface_plan(false, true);
		open = card_surface_plan(true, true);
		assert(closed.active && !closed.card_base && closed.card_title && closed.closed_body && !closed.editor_body);
		assert(open.active && !open.card_base && open.card_title && open.editor_body && !open.closed_body);
		skin::reset();

		skin::set_surface_image(skin::SurfaceId.CARD, image, settings::SettingLayer.PROJECT);
		skin::set_surface_image(skin::SurfaceId.CLOSED_CARD, image, settings::SettingLayer.PROJECT);
		closed = card_surface_plan(false, true);
		open = card_surface_plan(true, true);
		assert(!closed.card_base && closed.closed_body);
		assert(open.card_base && !open.closed_body);
		skin::reset();

		skin::set_surface_image(skin::SurfaceId.CARD, image, settings::SettingLayer.PROJECT);
		skin::set_surface_image(skin::SurfaceId.CARD_EDITOR, image, settings::SettingLayer.PROJECT);
		closed = card_surface_plan(false, true);
		open = card_surface_plan(true, true);
		assert(closed.card_base && !closed.editor_body);
		assert(!open.card_base && open.editor_body);
	};
}

fn void test_card_surface_plan_ignores_unready_images()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "card-surface-unready");
		defer test_support::temp_dir_cleanup(&tmp);
		String missing = (String)tmp.child(tmem, "missing.png");
		String corrupt = (String)tmp.write_text(tmem, "corrupt.png", "not an image");
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		skin::set_image_scope(skin::ImageScope.ALL, settings::SettingLayer.PROJECT);

		skin::set_surface_image(skin::SurfaceId.CARD, missing, settings::SettingLayer.PROJECT);
		assert(skin::has_image(skin::SurfaceId.CARD));
		assert(!skin::surface_ready(skin::SurfaceId.CARD));
		assert(!card_surface_plan(false, true).active);
		assert(!card_surface_plan(true, true).active);

		skin::set_surface_image(skin::SurfaceId.CARD, corrupt, settings::SettingLayer.PROJECT);
		assert(skin::has_image(skin::SurfaceId.CARD));
		assert(!skin::surface_ready(skin::SurfaceId.CARD));
		assert(!card_surface_plan(false, true).active);

		skin::set_surface_image(skin::SurfaceId.CARD, "", settings::SettingLayer.PROJECT);
		skin::set_surface_image(skin::SurfaceId.CARD_TITLE, missing, settings::SettingLayer.PROJECT);
		skin::set_surface_image(skin::SurfaceId.CARD_EDITOR, corrupt, settings::SettingLayer.PROJECT);
		assert(!card_surface_plan(true, true).active);
	};
}

fn void test_card_surface_regions_and_radius()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	Rect r     = { .x = 10.0f, .y = 20.0f, .width = 240.0f, .height = 160.0f };
	Rect title = card_title_rect(r);
	assert(title.x == r.x && title.y == r.y && title.width == r.width);
	assert(math::is_approx(title.height, ui::pxf(CARD_TITLE_HEIGHT), 0.001f));
	Rect body = card_closed_body_rect(r, title);
	assert(body.x == r.x && body.width == r.width);
	assert(math::is_approx(body.y, title.y + title.height, 0.001f));
	assert(math::is_approx(body.y + body.height, r.y + r.height, 0.001f));
	Rect short_rect  = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 12.0f };
	Rect short_title = card_title_rect(short_rect);
	assert(math::is_approx(short_title.height, 12.0f, 0.001f));
	Rect short_body = card_closed_body_rect(short_rect, short_title);
	assert(short_body.height >= 0.0f);
	assert(short_body.y >= short_rect.y);

	Rect region = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 40.0f };
	assert(math::is_approx(card_surface_clip_radius(region, 22.0f, 1.0f), 20.0f, 0.001f));
	assert(math::is_approx(card_surface_clip_radius(region, 22.0f, 2.0f), 22.0f, 0.001f));
	assert(math::is_approx(card_surface_clip_radius(region, 22.0f, 0.0f), 20.0f, 0.001f));
	assert(card_surface_clip_radius(region, 0.0f, 1.0f) == 0.0f);

	Rect far_dest = { .x = 0.0f, .y = 0.0f, .width = 400.0f, .height = 260.0f };
	float far     = 0.1f;
	float clipped = card_surface_clip_radius(far_dest, 22.0f, far);
	assert(math::is_approx(clipped, 13.0f, 0.001f));
	assert(math::is_approx(clipped / far, 130.0f, 0.001f));
}

fn void test_card_surface_body_and_title_image_flags()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "card-surface-flags");
		defer test_support::temp_dir_cleanup(&tmp);
		String image = (String)tmp.write_small_png(tmem);
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();

		skin::set_surface_image(skin::SurfaceId.CARD, image, settings::SettingLayer.PROJECT);
		CardSurfacePlan card_plan = card_surface_plan(true, true);
		assert(card_surface_body_image(card_plan, true) && card_surface_body_image(card_plan, false));
		assert(card_surface_title_image(card_plan));
		skin::reset();

		skin::set_surface_image(skin::SurfaceId.CARD_TITLE, image, settings::SettingLayer.PROJECT);
		CardSurfacePlan title_plan = card_surface_plan(false, true);
		assert(!card_surface_body_image(title_plan, false));
		assert(card_surface_title_image(title_plan));
		skin::reset();

		skin::set_surface_image(skin::SurfaceId.CLOSED_CARD, image, settings::SettingLayer.PROJECT);
		CardSurfacePlan closed_plan = card_surface_plan(false, true);
		assert(card_surface_body_image(closed_plan, false));
		assert(!card_surface_body_image(card_surface_plan(true, true), true));
		assert(!card_surface_title_image(closed_plan));
		skin::reset();

		skin::set_surface_image(skin::SurfaceId.CARD_EDITOR, image, settings::SettingLayer.PROJECT);
		CardSurfacePlan editor_plan = card_surface_plan(true, true);
		assert(card_surface_body_image(editor_plan, true));
		assert(!card_surface_body_image(card_surface_plan(false, true), false));
		assert(!card_surface_title_image(editor_plan));
		assert(editor_surface_active(true, true));
		assert(!editor_surface_active(false, true));
	};
}

fn void test_closed_card_fold_geometry_and_lod_consistency()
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
		for (usz si = 0; si < CARD_TEST_STYLES.len; si++)
		{
			skin::set_card_style(CARD_TEST_STYLES[si], settings::SettingLayer.PROJECT);
			style::CardLook look = style::card_look();
			FileCard card = {
				.rect = { .x = 10.0f, .y = 20.0f, .width = 260.0f, .height = 220.0f },
				.name = "a.c3",
				.open = false,
				.path = (Path)"a.c3",
			};
			Rect r     = card.effective_rect();
			Rect title = card_title_rect(r);
			assert(r.height < card.rect.height);
			CardSurfacePlan plan = card_surface_plan(false, false);
			style::CardFrame frame = card_frame_make(
				r,
				title,
				1.0f,
				false,
				false,
				false,
				false,
				(int)FileRole.CODE,
				look,
				plan
			);
			assert(!frame.open);
			style::CardFold fold = style::card_fold(&frame);
			assert(fold.active);
			assert(fold.size > 0.0f);
			assert(fold.ear.x >= r.x - 0.001f);
			assert(fold.ear.y >= title.y + title.height - 0.001f);
			assert(fold.ear.x + fold.ear.width <= r.x + r.width + 0.001f);
			assert(fold.ear.y + fold.ear.height <= r.y + r.height + 0.001f);

			style::CardFrame lod_frame = card_frame_make(
				r,
				title,
				0.5f,
				false,
				false,
				false,
				false,
				(int)FileRole.CODE,
				look,
				plan
			);
			style::CardFold lod_fold = style::card_fold(&lod_frame);
			assert(lod_fold.active && lod_fold.size > 0.0f);
			assert(lod_fold.ear.x >= r.x - 0.001f);
			assert(lod_fold.ear.y >= title.y + title.height - 0.001f);
			assert(lod_fold.ear.x + lod_fold.ear.width <= r.x + r.width + 0.001f);
			assert(lod_fold.ear.y + lod_fold.ear.height <= r.y + r.height + 0.001f);

			Rect open_rect = {
				.x = card.rect.x,
				.y = card.rect.y,
				.width = card.rect.width,
				.height = card.rect.height
			};
			style::CardFrame open_frame = card_frame_make(
				open_rect,
				card_title_rect(open_rect),
				1.0f,
				true,
				false,
				false,
				false,
				(int)FileRole.CODE,
				look,
				plan
			);
			assert(open_frame.open);
			assert(!style::card_fold(&open_frame).active);

			CardTitleLayout layout = card.title_layout((RLFont) { }, null, false, 1.0f);
			assert(layout.content.x >= title.x - 0.001f);
			assert(layout.content.y >= title.y - 0.001f);
			assert(layout.content.x + layout.content.width <= title.x + title.width + 0.001f);
			assert(layout.content.y + layout.content.height <= title.y + title.height + 0.001f);
		}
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
	};
}