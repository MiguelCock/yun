module yun::settings_panel @test;

import std::io::path;
import yun::commands;
import yun::config;
import yun::keymap;
import yun::settings;
import yun::test_support;

fn void test_update_closed_keeps_state()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	@pool()
	{
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.close();
		p.consumed = true;
		p.update(&km, &cfg, true, "", null);
		assert(!p.open);
		assert(p.consumed);
		assert(p.keymap == null);
		assert(p.config == null);
	};
}

fn void test_update_binds_sources_and_clamps_scope()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	@pool()
	{
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.scope = settings::SettingLayer.PROJECT;
		p.consumed = true;
		p.update(&km, &cfg, false, "", null);
		assert(p.open);
		assert(!p.consumed);
		assert(p.scope == settings::SettingLayer.GLOBAL);
		assert(p.keymap == &km);
		assert(p.config == &cfg);
	};
}

fn void test_update_dispatches_open_image_picker()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "settings-panel-update-picker");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root = tmp.path;
		(void)tmp.write_text(tmem, "photo.png", "x");

		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		assert(p.image_picker.open_at((String)root));
		p.update(&km, &cfg, true, (String)root, null);
		assert(p.consumed);
		assert(p.image_picker.open);
		assert(p.open);

		p.close();
		assert(!p.image_picker.open);
	};
}

fn void test_update_capture_consumes_input()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	@pool()
	{
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);

		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.set_page(settings::SettingPage.KEYS);
		p.start_capture(commands::CommandId.SAVE);
		p.update(&km, &cfg, true, "", null);
		assert(p.capturing);
		assert(p.consumed);
		assert(p.open);
		p.close();
		assert(!p.capturing);
	};
}

fn void test_page_switch_resets_focus_and_filters()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	@pool()
	{
		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.set_page(settings::SettingPage.KEYS);
		p.append_query('s');
		p.rebuild();
		p.set_key_filter(KeyFilter.CONFLICTS);
		p.selected = 5;
		p.scroll_px = 40.0f;

		p.set_page(settings::SettingPage.EDITOR);
		assert(p.query_len == 0);
		assert(p.query_view().len == 0);
		assert(p.key_filter == KeyFilter.ALL);
		assert(p.scroll_px == 0.0f);
		assert(p.selected_row() >= 0);
		int row = p.selected_row();
		assert(p.rows[row].kind != RowKind.HEADER);

		p.set_page(settings::SettingPage.APPEARANCE);
		for (int i = 0; i < 40; i++)
		{
			p.move_selection(1);
			int current = p.selected_row();
			assert(current >= 0);
			assert(p.rows[current].kind != RowKind.HEADER);
		}
		p.move_selection(-1000);
		int first = p.selected_row();
		assert(first >= 0);
		assert(p.rows[first].kind != RowKind.HEADER);
		p.selected = (int)p.rows.len() - 1;
		p.clamp_selection();
		int last = p.selected_row();
		assert(last >= 0);
		assert(p.rows[last].kind != RowKind.HEADER);
	};
}

fn void test_scope_toggle_requires_project()
{
	@pool()
	{
		Panel p;
		p.init(tmem);
		defer p.destroy();
		assert(p.scope_label().compare_to("Global") == 0);
		p.toggle_scope(false);
		assert(p.scope == settings::SettingLayer.GLOBAL);
		p.toggle_scope(true);
		assert(p.scope == settings::SettingLayer.PROJECT);
		assert(p.scope_label().compare_to("Project") == 0);
		p.toggle_scope(true);
		assert(p.scope == settings::SettingLayer.GLOBAL);
	};
}