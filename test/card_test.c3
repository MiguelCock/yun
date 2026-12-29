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
						assert(!test_support::rects_overlap(bars.spine, bars.git));
					}
				}
			}
		}
	}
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