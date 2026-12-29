module yun::card @test;

import std::math;
import yun::settings;
import yun::skin;
import yun::test_support;
import yun::theme;
import yun::ui;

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