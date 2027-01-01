module yun::mods_test @test;

import yun::mods;
import yun::mods_test_helpers;
import yun::mods_texture_helpers;
import yun::notify;
import yun::project;
import yun::render;
import yun::test_support;

fn void test_mod_texture_exhaustion_evicts_reports_and_retries()
{
	test_support::reset_mods();
	defer test_support::reset_mods();
	render::render_shutdown();
	defer render::render_shutdown();
	RenderError render_error;
	assert(render::render_init("null-test", true, "", false, &render_error));
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "mods-texture-exhaustion");
		defer test_support::temp_dir_cleanup(&dir);
		mods_texture_helpers::write_image_mod(&dir, "pic.bmp", "above");
		mods_texture_helpers::write_two_tone_bmp(&dir, ".yun/mods/pic.bmp", 4, 4, { 255, 0, 0 }, { 0, 0, 255 });

		project::Project project;
		test_support::init_project(&project, mem, dir.path);
		defer project.destroy();
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		bool project_open = true;
		mods::Mods registry;
		test_support::init_mods(&registry, &project, &notifier, &project_open);
		defer registry.destroy();
		registry.load_project((String)project.root);
		registry.apply_settings(true, true, false);
		assert(registry.mods.len() == 1);

		RenderTexture[render::RENDER_NULL_MAX_TEXTURES] held;
		int held_count = 0;
		for (int i = 0; i < render::RENDER_NULL_MAX_TEXTURES; i++)
		{
			RenderTexture texture = render::render_texture_create(
				{ .width = 1, .height = 1, .format = render::RenderPixelFormat.RGBA8 },
				&render_error
			);
			if (texture == 0) break;
			held[held_count++] = texture;
		}
		assert(held_count == render::RENDER_NULL_MAX_TEXTURES);

		registry.draw(mods::ModOverlay.ABOVE);
		assert(mods_test_helpers::notifier_count_text(&notifier, "draw ok") == 1);
		assert(registry.mods[0].textures.len() == 1);
		assert(registry.mods[0].textures[0].texture == 0);
		assert(registry.mods[0].textures[0].pending_pixels.ptr != null);
		assert(!registry.mods[0].textures[0].failed);

		registry.prepare_draw();
		assert(registry.mods[0].textures.len() == 1);
		assert(registry.mods[0].textures[0].texture == 0);
		assert(registry.mods[0].textures[0].pending_pixels.ptr == null);
		assert(registry.mods[0].textures[0].failed);

		registry.draw(mods::ModOverlay.ABOVE);
		assert(mods_test_helpers::notifier_count_text(&notifier, "image error") == 1);
		assert(registry.mods[0].textures.len() == 0);

		assert(render::render_texture_destroy(held[0]));
		registry.draw(mods::ModOverlay.ABOVE);
		assert(registry.mods[0].textures.len() == 1);
		assert(registry.mods[0].textures[0].texture == 0);
		assert(registry.mods[0].textures[0].pending_pixels.ptr != null);
		assert(mods_test_helpers::notifier_count_text(&notifier, "image error") == 1);

		registry.prepare_draw();
		assert(registry.mods[0].textures.len() == 1);
		assert(registry.mods[0].textures[0].texture != 0);
		assert(!registry.mods[0].textures[0].failed);
		RenderTexture loaded = registry.mods[0].textures[0].texture;
		registry.draw(mods::ModOverlay.ABOVE);
		assert(registry.mods[0].textures[0].texture == loaded);
		assert(mods_test_helpers::notifier_count_text(&notifier, "draw ok") == 3);
		assert(mods_test_helpers::notifier_count_text(&notifier, "image error") == 1);

		for (int i = 1; i < held_count; i++) assert(render::render_texture_destroy(held[i]));
	};
}

fn void test_mod_texture_upload_failure_cleanup_and_retry()
{
	test_support::reset_mods();
	defer test_support::reset_mods();
	render::render_shutdown();
	defer render::render_shutdown();
	RenderError render_error;
	assert(render::render_init("null-test", true, "", false, &render_error));
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "mods-texture-upload");
		defer test_support::temp_dir_cleanup(&dir);
		mods_texture_helpers::write_image_mod(&dir, "pic.bmp", "above");
		mods_texture_helpers::write_two_tone_bmp(&dir, ".yun/mods/pic.bmp", 4, 4, { 0, 255, 0 }, { 0, 0, 255 });

		project::Project project;
		test_support::init_project(&project, mem, dir.path);
		defer project.destroy();
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		bool project_open = true;
		mods::Mods registry;
		test_support::init_mods(&registry, &project, &notifier, &project_open);
		registry.load_project((String)project.root);
		registry.apply_settings(true, true, false);
		assert(registry.mods.len() == 1);

		registry.draw(mods::ModOverlay.ABOVE);
		assert(registry.mods[0].textures.len() == 1);
		assert(registry.mods[0].textures[0].pending_pixels.ptr != null);
		registry.test_fail_texture_upload = true;
		registry.prepare_draw();
		assert(registry.mods[0].textures[0].texture == 0);
		assert(registry.mods[0].textures[0].pending_pixels.ptr == null);
		assert(registry.mods[0].textures[0].failed);
		registry.draw(mods::ModOverlay.ABOVE);
		assert(mods_test_helpers::notifier_count_text(&notifier, "image error") == 1);
		assert(registry.mods[0].textures.len() == 0);

		registry.draw(mods::ModOverlay.ABOVE);
		assert(registry.mods[0].textures.len() == 1);
		registry.prepare_draw();
		assert(registry.mods[0].textures[0].texture != 0);
		assert(!registry.mods[0].textures[0].failed);
		registry.draw(mods::ModOverlay.ABOVE);
		assert(mods_test_helpers::notifier_count_text(&notifier, "draw ok") == 3);
		assert(mods_test_helpers::notifier_count_text(&notifier, "image error") == 1);
		registry.destroy();
	};
}