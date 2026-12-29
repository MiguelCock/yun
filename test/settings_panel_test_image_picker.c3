module yun::settings_panel @test;

import std::io::path;
import std::math;
import yun::config;
import yun::image_picker;
import yun::settings;
import yun::skin;
import yun::test_support;

fn void test_skin_browse_row_opens_picker()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "settings-skin-browse");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root  = tmp.path;
		Path yun   = tmp.make_dir(tmem, ".yun");
		Path image = tmp.write_text(tmem, "card.png", "x");

		test_support::reset_skin(tmem);
		defer skin::shutdown();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		skin::set_base(string::format(tmem, "%s/.yun", (String)root), settings::SettingLayer.PROJECT);
		skin::set_surface_image(skin::SurfaceId.APP, (String)image, settings::SettingLayer.PROJECT);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.set_page(settings::SettingPage.SKIN);
		p.scope = settings::SettingLayer.PROJECT;
		p.selected = p.skin_row(SkinItem.BROWSE);
		assert(p.selected >= 0);

		p.open_image_picker(true, (String)root);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)root) == 0);
		int image_index = -1;
		for (sz i = 0; i < p.image_picker.entries.len(); i++)
		{
			if (p.image_picker.entries[i].path.compare_to((String)image) == 0) image_index = (int)i;
		}
		assert(image_index >= 0);
		p.image_picker.selected = image_index;
		assert(p.image_picker.activate_selected() == image_picker::PickerAction.SELECTED);
		p.accept_image_picker(&cfg, true, (String)root, null);
		assert(skin::surface(skin::SurfaceId.APP).image.compare_to((String)image) == 0);

		skin::set_surface_image(skin::SurfaceId.APP, "", settings::SettingLayer.PROJECT);
		p.open_image_picker(true, (String)root);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)yun) == 0);
		p.image_picker.cancel();
	};
}

fn void test_image_picker_prefers_images_folder()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "settings-images-folder");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root   = tmp.path;
		Path yun    = tmp.make_dir(tmem, ".yun");
		Path images = tmp.make_dir(tmem, "images");
		Path image  = tmp.write_text(tmem, "card.png", "x");

		test_support::reset_skin(tmem);
		defer skin::shutdown();
		skin::set_base(string::format(tmem, "%s/.yun", (String)root), settings::SettingLayer.PROJECT);
		skin::set_surface_image(skin::SurfaceId.APP, (String)image, settings::SettingLayer.PROJECT);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.set_page(settings::SettingPage.SKIN);
		p.scope = settings::SettingLayer.PROJECT;
		p.open_image_picker(true, (String)root);
		Path images_path = tmp.child(tmem, "images");
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)images_path) == 0);
		p.image_picker.cancel();

		String trailing_root = string::format(tmem, "%s/", (String)root);
		p.open_image_picker(true, trailing_root);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)images_path) == 0);
		p.image_picker.cancel();

		Path global_base   = tmp.child(tmem, "global");
		Path global_images = tmp.make_dir(tmem, "global/images");
		skin::set_base((String)global_base, settings::SettingLayer.GLOBAL);
		p.scope = settings::SettingLayer.GLOBAL;
		p.open_image_picker(true, (String)root);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)global_images) == 0);
		p.image_picker.cancel();

		Path no_images_root = tmp.make_dir(tmem, "no-images");
		Path no_images_yun  = tmp.make_dir(tmem, "no-images/.yun");
		skin::set_base(string::format(tmem, "%s/.yun", (String)no_images_root), settings::SettingLayer.PROJECT);
		skin::set_surface_image(skin::SurfaceId.APP, "", settings::SettingLayer.PROJECT);
		p.scope = settings::SettingLayer.PROJECT;
		p.open_image_picker(true, (String)no_images_root);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)no_images_yun) == 0);
		p.image_picker.cancel();

		Path project_image = tmp.write_text(tmem, "no-images/photo.png", "x");
		skin::set_surface_image(skin::SurfaceId.APP, (String)project_image, settings::SettingLayer.PROJECT);
		p.open_image_picker(true, (String)no_images_root);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)no_images_root) == 0);
		p.image_picker.cancel();

		p.scope = settings::SettingLayer.GLOBAL;
		p.open_image_picker(true, (String)no_images_root);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)global_images) == 0);
		p.image_picker.cancel();

		skin::set_surface_image(skin::SurfaceId.APP, "", settings::SettingLayer.PROJECT);
		skin::set_surface_image(skin::SurfaceId.APP, "", settings::SettingLayer.GLOBAL);
		Path global_no_images = tmp.make_dir(tmem, "global-no-images");
		skin::set_base((String)global_no_images, settings::SettingLayer.GLOBAL);
		p.scope = settings::SettingLayer.GLOBAL;
		p.open_image_picker(true, (String)no_images_root);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)global_no_images) == 0);
		p.image_picker.cancel();

		skin::set_surface_image(skin::SurfaceId.APP, (String)image, settings::SettingLayer.GLOBAL);
		p.open_image_picker(true, (String)no_images_root);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)root) == 0);
		p.image_picker.cancel();
		skin::set_surface_image(skin::SurfaceId.APP, "", settings::SettingLayer.GLOBAL);

		Path empty_project_images = tmp.make_dir(tmem, "empty-images-project/images");
		Path empty_project_root   = tmp.child(tmem, "empty-images-project");
		skin::set_base(string::format(tmem, "%s/.yun", (String)empty_project_root), settings::SettingLayer.PROJECT);
		p.scope = settings::SettingLayer.PROJECT;
		p.open_image_picker(true, (String)empty_project_root);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)empty_project_images) == 0);
		p.image_picker.cancel();

		skin::set_base(string::format(tmem, "%s/.yun", (String)root), settings::SettingLayer.PROJECT);
		p.scope = settings::SettingLayer.PROJECT;
		p.open_image_picker(true, "");
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)images_path) == 0);
		p.image_picker.cancel();
		(void)yun;
	};
}

fn void test_image_picker_fallback_is_scope_scoped()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "settings-picker-scope");
		defer test_support::temp_dir_cleanup(&tmp);
		Path project_dir = tmp.make_dir(tmem, "project");
		Path project_yun = tmp.make_dir(tmem, "project/.yun");
		Path project_img = tmp.write_text(tmem, "project-override/app.png", "x");
		Path global_base = tmp.make_dir(tmem, "global");
		Path global_img  = tmp.write_text(tmem, "global-current/app.png", "x");

		test_support::reset_skin(tmem);
		defer skin::shutdown();
		skin::set_base((String)project_yun, settings::SettingLayer.PROJECT);
		skin::set_base((String)global_base, settings::SettingLayer.GLOBAL);
		skin::set_surface_image(skin::SurfaceId.APP, (String)project_img, settings::SettingLayer.PROJECT);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.scope = settings::SettingLayer.GLOBAL;
		p.open_image_picker(true, (String)project_dir);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)global_base) == 0);
		p.image_picker.cancel();

		skin::set_surface_image(skin::SurfaceId.APP, "", settings::SettingLayer.PROJECT);
		skin::set_surface_image(skin::SurfaceId.APP, (String)global_img, settings::SettingLayer.GLOBAL);
		p.scope = settings::SettingLayer.PROJECT;
		p.open_image_picker(true, (String)project_dir);
		assert(p.image_picker.open);
		assert(p.image_picker.dir.compare_to((String)project_yun) == 0);
		p.image_picker.cancel();
	};
}

fn void test_skin_page_reload_and_reset_actions()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "settings-skin-actions");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root           = tmp.path;
		Path expected_image = tmp.child(tmem, ".yun/reload-card.png");
		(void)tmp.write_text(
			tmem,
			".yun/config.json",
			"{\"skin\":{\"preset\":\"glass\",\"surfaces\":{\"card\":{\"image\":\"reload-card.png\",\"opacity\":0.6,\"fps\":18}}}}"
		);

		test_support::reset_skin(tmem);
		defer skin::shutdown();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.set_page(settings::SettingPage.SKIN);
		p.scope = settings::SettingLayer.PROJECT;

		p.selected = p.skin_row(SkinItem.RELOAD);
		assert(p.selected >= 0);
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(skin::preset().compare_to("classic") == 0);
		assert(skin::surface(skin::SurfaceId.CARD).image.compare_to("reload-card.png") == 0);
		assert(skin::surface(skin::SurfaceId.CARD).path.compare_to((String)expected_image) == 0);
		assert(math::abs(skin::surface(skin::SurfaceId.CARD).opacity - 0.6f) < 0.0001f);
		assert(math::abs(skin::surface(skin::SurfaceId.CARD).fps - 18.0f) < 0.0001f);
		assert(skin::surface_source(
			skin::SurfaceId.CARD,
			skin::SurfaceField.OPACITY
		) == settings::SettingLayer.PROJECT);
		assert(skin::surface_source(skin::SurfaceId.CARD, skin::SurfaceField.FPS) == settings::SettingLayer.PROJECT);

		p.selected = p.skin_row(SkinItem.RESET);
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(skin::preset_source() != settings::SettingLayer.PROJECT);
		assert(skin::surface_source(skin::SurfaceId.CARD, skin::SurfaceField.IMAGE) != settings::SettingLayer.PROJECT);
		assert(skin::surface_source(
			skin::SurfaceId.CARD,
			skin::SurfaceField.OPACITY
		) != settings::SettingLayer.PROJECT);
		assert(skin::surface_source(skin::SurfaceId.CARD, skin::SurfaceField.FPS) != settings::SettingLayer.PROJECT);
		assert(math::abs(skin::surface(skin::SurfaceId.CARD).opacity - skin::SURFACE_IMAGE_OPACITY) < 0.0001f);
		assert(math::abs(skin::surface(skin::SurfaceId.CARD).fps - skin::SURFACE_IMAGE_FPS) < 0.0001f);
		assert(!skin::has_output(settings::SettingLayer.PROJECT));
	};
}