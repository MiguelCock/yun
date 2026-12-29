module yun::settings_panel @test;

import std::io::path;
import std::math;
import yun::config;
import yun::settings;
import yun::skin;
import yun::test_support;

fn void test_skin_page_registered()
{
	assert(settings::page_label(settings::SettingPage.SKIN).compare_to("Skin") == 0);
	@pool()
	{
		Panel p;
		p.init(tmem);
		p.show();
		p.set_page(settings::SettingPage.SKIN);
		assert(p.skin_row(SkinItem.PRESET) >= 0);
		assert(p.skin_row(SkinItem.CARD_STYLE) >= 0);
		assert(p.skin_row(SkinItem.FOLDER_STYLE) >= 0);
		assert(p.skin_row(SkinItem.CLOSED_HEIGHT) >= 0);
		assert(p.skin_row(SkinItem.LANGUAGE_COLORS) >= 0);
		assert(p.skin_row(SkinItem.IMAGE_SCOPE) >= 0);
		assert(p.skin_row(SkinItem.CARD_LAYOUT) >= 0);
		assert(p.skin_row(SkinItem.SURFACE) >= 0);
		assert(p.skin_row(SkinItem.IMAGE) >= 0);
		assert(p.skin_row(SkinItem.BROWSE) >= 0);
		assert(p.skin_row(SkinItem.FIT) >= 0);
		assert(p.skin_row(SkinItem.OPACITY) >= 0);
		assert(p.skin_row(SkinItem.TINT) >= 0);
		assert(p.skin_row(SkinItem.SCRIM) >= 0);
		assert(p.skin_row(SkinItem.SPEED) >= 0);
		assert(p.skin_row(SkinItem.FPS) >= 0);
		assert(p.skin_row(SkinItem.RELOAD) >= 0);
		assert(p.skin_row(SkinItem.RESET) >= 0);
		assert(skin_item_label(SkinItem.FIT).compare_to("Fit") == 0);
		assert(skin_item_key(SkinItem.FIT).compare_to("skin_surface_fit") == 0);
		assert(skin_item_label(SkinItem.OPACITY).compare_to("Opacity") == 0);
		assert(skin_item_label(SkinItem.FPS).compare_to("FPS") == 0);
		assert(skin_item_key(SkinItem.OPACITY).compare_to("skin_surface_opacity") == 0);
		assert(skin_item_key(SkinItem.FPS).compare_to("skin_surface_fps") == 0);
		assert(!skin_item_description(SkinItem.OPACITY).contains("fixed"));
		assert(!skin_item_description(SkinItem.FPS).contains("fixed"));
		assert(p.rows[p.skin_row(SkinItem.OPACITY)].section.compare_to("Surface") == 0);
		assert(p.rows[p.skin_row(SkinItem.FPS)].section.compare_to("Surface") == 0);
		bool found_style   = false;
		bool found_surface = false;
		bool found_actions = false;
		for (sz i = 0; i < p.rows.len(); i++)
		{
			if (p.rows[i].kind != RowKind.HEADER) continue;
			if (p.rows[i].section.compare_to("Style") == 0) found_style = true;
			if (p.rows[i].section.compare_to("Surface") == 0) found_surface = true;
			if (p.rows[i].section.compare_to("Actions") == 0) found_actions = true;
		}
		assert(found_style && found_surface && found_actions);
		p.destroy();
	};
}

fn void test_skin_page_steps_and_persists()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "settings-skin-steps");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root = tmp.path;

		test_support::reset_skin(tmem);
		defer skin::shutdown();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		skin::set_base(string::format(tmem, "%s/.yun", (String)root), settings::SettingLayer.PROJECT);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.set_page(settings::SettingPage.SKIN);
		p.scope = settings::SettingLayer.PROJECT;

		p.selected = p.skin_row(SkinItem.PRESET);
		assert(p.selected >= 0);
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(skin::preset().compare_to("paper") == 0);

		Path cfg_path = tmp.child(tmem, ".yun/config.json");
		assert(path::exists(cfg_path));
		String raw = (String)test_support::read_file(tmem, cfg_path);
		assert(raw.contains("\"skin\""));
		assert(raw.contains("\"preset\":\"paper\""));

		p.selected = p.skin_row(SkinItem.OPACITY);
		float opacity_before = skin::surface(skin::SurfaceId.APP).opacity;
		assert(math::abs(opacity_before - skin::SURFACE_IMAGE_OPACITY) < 0.0001f);
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(math::abs(skin::surface(skin::SurfaceId.APP).opacity - (opacity_before + 0.05f)) < 0.0001f);
		assert(skin::surface_source(skin::SurfaceId.APP, skin::SurfaceField.OPACITY) == settings::SettingLayer.PROJECT);

		p.selected = p.skin_row(SkinItem.FPS);
		float fps_before = skin::surface(skin::SurfaceId.APP).fps;
		assert(math::abs(fps_before - skin::SURFACE_IMAGE_FPS) < 0.0001f);
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(math::abs(skin::surface(skin::SurfaceId.APP).fps - (fps_before + 1.0f)) < 0.0001f);
		assert(skin::surface_source(skin::SurfaceId.APP, skin::SurfaceField.FPS) == settings::SettingLayer.PROJECT);

		p.selected = p.skin_row(SkinItem.SPEED);
		float before = skin::surface(skin::SurfaceId.APP).speed;
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(skin::surface(skin::SurfaceId.APP).speed > before);

		raw = (String)test_support::read_file(tmem, cfg_path);
		assert(raw.contains("\"opacity\":0.300"));
		assert(raw.contains("\"fps\":25.000"));

		p.selected = p.skin_row(SkinItem.FIT);
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(skin::surface(skin::SurfaceId.APP).fit == skin::SurfaceFit.CONTAIN);

		p.selected = p.skin_row(SkinItem.SURFACE);
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(p.skin_surface == skin::SurfaceId.CARD);

		p.selected = p.skin_row(SkinItem.CLOSED_HEIGHT);
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(skin::closed_height() > 96.0f);

		p.selected = p.skin_row(SkinItem.IMAGE_SCOPE);
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(skin::image_scope() == skin::ImageScope.ALL);
	};
}

fn void test_skin_page_opacity_fps_rows_edit_reset_persist()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "settings-skin-rows");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root = tmp.path;

		test_support::reset_skin(tmem);
		defer skin::shutdown();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		skin::set_base(string::format(tmem, "%s/.yun", (String)root), settings::SettingLayer.PROJECT);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.set_page(settings::SettingPage.SKIN);
		p.scope = settings::SettingLayer.PROJECT;

		int opacity_row = p.skin_row(SkinItem.OPACITY);
		int fps_row     = p.skin_row(SkinItem.FPS);
		assert(opacity_row >= 0);
		assert(fps_row >= 0);
		assert(p.rows[opacity_row].section.compare_to("Surface") == 0);
		assert(p.rows[fps_row].section.compare_to("Surface") == 0);
		assert(p.skin_source(SkinItem.OPACITY, &cfg) == settings::SettingLayer.DEFAULT);
		assert(p.skin_source(SkinItem.FPS, &cfg) == settings::SettingLayer.DEFAULT);

		DString text;
		text.init(tmem, 32);
		p.skin_value_text(&text, SkinItem.OPACITY, &cfg);
		assert(text.str_view().compare_to("0.25") == 0);
		text.clear();
		p.skin_value_text(&text, SkinItem.FPS, &cfg);
		assert(text.str_view().compare_to("24") == 0);

		p.selected = opacity_row;
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(math::abs(skin::surface(skin::SurfaceId.APP).opacity - 0.30f) < 0.0001f);
		assert(skin::surface_source(skin::SurfaceId.APP, skin::SurfaceField.OPACITY) == settings::SettingLayer.PROJECT);
		text.clear();
		p.skin_value_text(&text, SkinItem.OPACITY, &cfg);
		assert(text.str_view().compare_to("0.30") == 0);
		assert(p.skin_source(SkinItem.OPACITY, &cfg) == settings::SettingLayer.PROJECT);
		Path cfg_path = tmp.child(tmem, ".yun/config.json");
		String raw    = (String)test_support::read_file(tmem, cfg_path);
		assert(raw.contains("\"opacity\":0.300"));

		p.selected = fps_row;
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(math::abs(skin::surface(skin::SurfaceId.APP).fps - 25.0f) < 0.0001f);
		assert(skin::surface_source(skin::SurfaceId.APP, skin::SurfaceField.FPS) == settings::SettingLayer.PROJECT);
		text.clear();
		p.skin_value_text(&text, SkinItem.FPS, &cfg);
		assert(text.str_view().compare_to("25") == 0);
		assert(p.skin_source(SkinItem.FPS, &cfg) == settings::SettingLayer.PROJECT);
		raw = (String)test_support::read_file(tmem, cfg_path);
		assert(raw.contains("\"fps\":25.000"));

		skin::set_surface_opacity(skin::SurfaceId.APP, 1.0f, settings::SettingLayer.PROJECT);
		p.selected = opacity_row;
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(skin::surface(skin::SurfaceId.APP).opacity == skin::SURFACE_OPACITY_MAX);
		skin::set_surface_opacity(skin::SurfaceId.APP, 0.0f, settings::SettingLayer.PROJECT);
		p.change_skin(&cfg, -1, true, (String)root, null);
		assert(skin::surface(skin::SurfaceId.APP).opacity == skin::SURFACE_OPACITY_MIN);

		skin::set_surface_fps(skin::SurfaceId.APP, skin::SURFACE_FPS_MAX, settings::SettingLayer.PROJECT);
		p.selected = fps_row;
		p.change_skin(&cfg, 1, true, (String)root, null);
		assert(skin::surface(skin::SurfaceId.APP).fps == skin::SURFACE_FPS_MAX);
		skin::set_surface_fps(skin::SurfaceId.APP, skin::SURFACE_FPS_MIN, settings::SettingLayer.PROJECT);
		p.change_skin(&cfg, -1, true, (String)root, null);
		assert(skin::surface(skin::SurfaceId.APP).fps == skin::SURFACE_FPS_MIN);

		p.selected = opacity_row;
		p.reset_skin_selected(&cfg, true, (String)root, null);
		assert(math::abs(skin::surface(skin::SurfaceId.APP).opacity - skin::SURFACE_IMAGE_OPACITY) < 0.0001f);
		assert(skin::surface_source(skin::SurfaceId.APP, skin::SurfaceField.OPACITY) == settings::SettingLayer.DEFAULT);
		p.selected = fps_row;
		p.reset_skin_selected(&cfg, true, (String)root, null);
		assert(math::abs(skin::surface(skin::SurfaceId.APP).fps - skin::SURFACE_IMAGE_FPS) < 0.0001f);
		assert(skin::surface_source(skin::SurfaceId.APP, skin::SurfaceField.FPS) == settings::SettingLayer.DEFAULT);
		assert(p.skin_source(SkinItem.OPACITY, &cfg) == settings::SettingLayer.DEFAULT);
		assert(p.skin_source(SkinItem.FPS, &cfg) == settings::SettingLayer.DEFAULT);
		assert(!skin::has_output(settings::SettingLayer.PROJECT));
		if (path::exists(cfg_path))
		{
			String saved = (String)test_support::read_file(tmem, cfg_path);
			assert(!saved.contains("\"opacity\""));
			assert(!saved.contains("\"fps\""));
		}
		text.free();
	};
}

fn void test_skin_page_text_edit_validation()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "settings-skin-edit");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root = tmp.path;

		test_support::reset_skin(tmem);
		defer skin::shutdown();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		skin::set_base(string::format(tmem, "%s/.yun", (String)root), settings::SettingLayer.PROJECT);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.set_page(settings::SettingPage.SKIN);
		p.scope = settings::SettingLayer.PROJECT;

		p.selected = p.skin_row(SkinItem.TINT);
		p.start_skin_edit(&cfg);
		assert(p.skin_editing);
		String invalid = "#zzzzzz";
		p.skin_edit_len = (int)invalid.len;
		for (usz i = 0; i < invalid.len; i++) p.skin_edit_buf[i] = invalid[i];
		p.skin_edit_buf[p.skin_edit_len] = 0;
		assert(!p.commit_skin_edit(&cfg, true, (String)root, null));
		assert(p.skin_editing);

		String valid = "#11223344";
		p.skin_edit_len = (int)valid.len;
		for (usz i = 0; i < valid.len; i++) p.skin_edit_buf[i] = valid[i];
		p.skin_edit_buf[p.skin_edit_len] = 0;
		assert(p.commit_skin_edit(&cfg, true, (String)root, null));
		assert(!p.skin_editing);
		assert(skin::surface(skin::SurfaceId.APP).tint[0] == 0x11);
		assert(skin::surface(skin::SurfaceId.APP).tint[1] == 0x22);
		assert(skin::surface(skin::SurfaceId.APP).tint[2] == 0x33);
		assert(skin::surface(skin::SurfaceId.APP).tint[3] == 0x44);

		p.selected = p.skin_row(SkinItem.IMAGE);
		p.start_skin_edit(&cfg);
		String unsupported = "notes.txt";
		p.skin_edit_len = (int)unsupported.len;
		for (usz i = 0; i < unsupported.len; i++) p.skin_edit_buf[i] = unsupported[i];
		p.skin_edit_buf[p.skin_edit_len] = 0;
		assert(!p.commit_skin_edit(&cfg, true, (String)root, null));
		assert(p.skin_editing);

		String image = "pics/card.png";
		p.skin_edit_len = (int)image.len;
		for (usz i = 0; i < image.len; i++) p.skin_edit_buf[i] = image[i];
		p.skin_edit_buf[p.skin_edit_len] = 0;
		assert(p.commit_skin_edit(&cfg, true, (String)root, null));
		assert(skin::surface(skin::SurfaceId.APP).image.compare_to("pics/card.png") == 0);
		String expected = string::format(tmem, "%s/.yun/pics/card.png", (String)root);
		assert(skin::surface(skin::SurfaceId.APP).path.compare_to(expected) == 0);
	};
}

fn void test_skin_image_filter_and_paste()
{
	assert(image_path_supported("card.png"));
	assert(image_path_supported("card.PNG"));
	assert(!image_path_supported("card.txt"));
	assert(!image_path_supported("card"));

	char[SKIN_EDIT_MAX + 1] buf;
	buf[0] = 0;
	int len = skin_paste_text(&buf[0], 0, "  #112233\n");
	assert(len == 7);
	assert(((String)buf[0:len]).compare_to("#112233") == 0);
	assert(buf[len] == 0);

	len = skin_paste_text(&buf[0], len, " #445566\n");
	assert(((String)buf[0:len]).compare_to("#112233#445566") == 0);
	assert(buf[len] == 0);

	char[SKIN_EDIT_MAX + 1] control;
	control[0] = 0;
	int control_len = skin_paste_text(&control[0], 0, "a\tb\nc");
	assert(control_len == 3);
	assert(((String)control[0:control_len]).compare_to("abc") == 0);

	char[600] long_text;
	for (usz i = 0; i < 600; i++) long_text[i] = 'x';
	char[SKIN_EDIT_MAX + 1] limited;
	limited[0] = 0;
	int limited_len = skin_paste_text(&limited[0], 0, (String)long_text[0:600]);
	assert(limited_len == SKIN_EDIT_MAX);
	assert(limited[SKIN_EDIT_MAX] == 0);
}