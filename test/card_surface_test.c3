module yun::project @test;

import raylib6::rl;
import std::io::path;
import std::math;
import yun::card;
import yun::editor;
import yun::settings;
import yun::skin;
import yun::style;
import yun::test_support;
import yun::theme;
import yun::ui;

fn void test_card_lod_mode_thresholds()
{
	assert(card_lod_mode(false, false, false, 0.0f) == CardLodMode.SIMPLE);
	assert(card_lod_mode(false, false, false, CARD_LOD_MIN_PX - 0.01f) == CardLodMode.SIMPLE);
	assert(card_lod_mode(false, false, false, CARD_LOD_MIN_PX) == CardLodMode.TITLE);
	assert(card_lod_mode(false, false, false, 100.0f) == CardLodMode.TITLE);
	assert(card_lod_mode(false, false, false, CARD_DETAIL_MIN_PX - 0.01f) == CardLodMode.TITLE);
	assert(card_lod_mode(false, false, false, CARD_DETAIL_MIN_PX) == CardLodMode.DETAIL);
	assert(card_lod_mode(false, false, false, 400.0f) == CardLodMode.DETAIL);

	assert(card_lod_mode(true, false, false, 10.0f) == CardLodMode.DETAIL);
	assert(card_lod_mode(false, true, false, 100.0f) == CardLodMode.DETAIL);
	assert(card_lod_mode(false, false, true, 100.0f) == CardLodMode.DETAIL);

	assert(card_lod_mode(false, true, false, CARD_LOD_MIN_PX - 0.01f) == CardLodMode.SIMPLE);
	assert(card_lod_mode(false, false, true, CARD_LOD_MIN_PX - 0.01f) == CardLodMode.SIMPLE);
	assert(card_lod_mode(false, true, false, CARD_LOD_MIN_PX) == CardLodMode.DETAIL);
}
fn void test_folder_surface_clip_radius_far_zoom()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		Rect bounds            = { .x = 0.0f, .y = 0.0f, .width = 400.0f, .height = 260.0f };
		style::FolderLook look = { .radius = 16.0f };
		float far              = 0.1f;
		float clipped          = folder_surface_clip_radius(bounds, look, far);
		assert(math::is_approx(clipped, 13.0f, 0.001f));
		assert(math::is_approx(clipped / far, 130.0f, 0.001f));
		assert(clipped / far <= math::min(bounds.width, bounds.height) * 0.5f + 0.001f);
		FolderGeometry g = folder_geometry(bounds, look, far, false);
		assert(math::is_approx(g.radius, 160.0f, 0.001f));
		assert(clipped / far < g.radius);
		Rect header         = { .x = 0.0f, .y = 0.0f, .width = 200.0f, .height = 30.0f };
		float header_radius = folder_surface_clip_radius(header, look, far);
		assert(math::is_approx(header_radius, 1.5f, 0.001f));
		assert(header_radius > 0.0f);
		float header_top_radius = folder_surface_title_clip_radius(header, look, far);
		assert(math::is_approx(header_top_radius, 3.0f, 0.001f));
		assert(header_top_radius > header_radius);
		ui::set_corner_radius(0.0f);
		assert(folder_surface_clip_radius(bounds, look, far) == 0.0f);
		ui::set_corner_radius(16.0f);
		assert(math::is_approx(folder_surface_clip_radius(bounds, look, 1.0f), 26.0f, 0.001f));
		assert(math::is_approx(folder_surface_clip_radius(bounds, look, far), 13.0f, 0.001f));
		ui::set_corner_radius(6.0f);
	};
}

fn void test_marker_hits_follow_camera_zoom_and_lod()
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
		float[3] zooms = { 0.1f, 0.5f, 1.0f };
		CardLodMode[3] lods = {
			card_lod_mode(false, false, false, card.rect.width * zooms[0]),
			card_lod_mode(false, false, false, card.rect.width * zooms[1]),
			card_lod_mode(false, false, false, card.rect.width * zooms[2]),
		};
		assert(lods[0] == CardLodMode.SIMPLE);
		assert(lods[1] == CardLodMode.TITLE);
		assert(lods[2] == CardLodMode.DETAIL);
		for (usz i = 0; i < zooms.len; i++)
		{
			float zoom            = zooms[i];
			bool title_buttons    = lods[i] == CardLodMode.DETAIL;
			Rect preview          = card.title_button_rect(0, zoom);
			Rect maximize         = card.title_button_rect(1, zoom);
			Rect minimize         = card.title_button_rect(2, zoom);
			RLVector2 preview_at  = { preview.x + preview.width * 0.5f, preview.y + preview.height * 0.5f };
			RLVector2 maximize_at = { maximize.x + maximize.width * 0.5f, maximize.y + maximize.height * 0.5f };
			RLVector2 minimize_at = { minimize.x + minimize.width * 0.5f, minimize.y + minimize.height * 0.5f };
			assert(card.preview_marker_hit(preview_at, zoom, title_buttons) == title_buttons);
			assert(card.maximize_marker_hit(maximize_at, zoom, title_buttons) == title_buttons);
			assert(card.minimize_marker_hit(minimize_at, zoom, title_buttons) == title_buttons);
		}
		assert(card_lod_mode(true, false, false, card.rect.width * 0.1f) == CardLodMode.DETAIL);
		Rect focused_preview = card.title_button_rect(0, 0.1f);
		assert(card.preview_marker_hit(
			{ focused_preview.x + focused_preview.width * 0.5f, focused_preview.y + focused_preview.height * 0.5f },
			0.1f,
			true
		));
	};
}