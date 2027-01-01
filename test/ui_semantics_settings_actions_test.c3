module yun @test;

import raylib6::rl;
import std::math::geometry;
import yun::config;
import yun::keymap;
import yun::settings;
import yun::settings_panel;
import yun::skin;
import yun::test_semantics_helpers;
import yun::test_support;
import yun::ui;

macro void semantics_settings_reset()
{
	test_support::reset_ui();
	test_support::reset_theme();
	test_support::reset_topbar();
	ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 1.0));
}

macro int settings_find_row(panel, kind)
{
	Rect list = panel.list_bounds();
	for (int i = 0; i < (int)panel.rows.len(); i++)
	{
		if (panel.rows[i].kind != settings_panel::RowKind.SETTING) continue;
		if (settings::spec(panel.rows[i].setting).kind != kind) continue;
		if (panel.row_widget(i) == 0) continue;
		Rect row = panel.row_hit_rect(i);
		if (row.y + row.height < list.y || row.y > list.y + list.height) continue;
		return i;
	}
	return -1;
}

fn void test_semantics_settings_tabs_scope_filter_field_and_rows()
{
	@pool()
	{
		semantics_settings_reset();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "semantics-settings-actions");
		defer test_support::temp_dir_cleanup(&tmp);
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		settings_panel::Panel panel;
		panel.init(tmem);
		defer panel.destroy();
		panel.set_sources(&km, &cfg);
		panel.show_page(settings::SettingPage.GENERAL);
		panel.scope = settings::SettingLayer.PROJECT;
		bool project_open = true;
		UiMode mode       = UiMode.MOVE;
		App app = {
			.config = &cfg,
			.settings_panel = &panel,
			.keymap = &km,
			.project_open = &project_open,
			.ui_mode = &mode,
		};
		semantics_collect_app(&app);
		ui::SemanticNode node;
		assert(ui::semantic_find_key("settings.field", &node));
		assert((node.actions & ui::SEMANTIC_ACTION_PRESS) != 0);
		assert((node.actions & ui::SEMANTIC_ACTION_SET_VALUE) == 0);
		assert(ui::semantic_perform_action_key("settings.field", ui::SEMANTIC_ACTION_PRESS));
		ui::interaction_begin_frame_parked(2.0);
		panel.update(&km, &cfg, true, (String)tmp.path, null);
		assert(panel.consumed);
		assert(ui::interaction_focused_on(panel.field_widget()));
		assert(ui::semantic_pending_action_count() == 0);

		char[64] page_key_buf = { };
		String page_key = ui::semantic_format_index_key(
			"settings.page.",
			(int)settings::SettingPage.EDITOR,
			&page_key_buf[0],
			64
		);
		ui::interaction_begin_frame_parked(3.0);
		semantics_collect_app(&app);
		assert(ui::semantic_perform_action_key(page_key, ui::SEMANTIC_ACTION_SELECT));
		ui::interaction_begin_frame_parked(4.0);
		panel.update(&km, &cfg, true, (String)tmp.path, null);
		assert(panel.page == settings::SettingPage.EDITOR);
		assert(ui::semantic_pending_action_count() == 0);

		ui::interaction_begin_frame_parked(5.0);
		semantics_collect_app(&app);
		assert(ui::semantic_perform_action_key("settings.scope.global", ui::SEMANTIC_ACTION_SELECT));
		ui::interaction_begin_frame_parked(6.0);
		panel.update(&km, &cfg, true, (String)tmp.path, null);
		assert(panel.scope == settings::SettingLayer.GLOBAL);
		ui::interaction_begin_frame_parked(7.0);
		semantics_collect_app(&app);
		assert(ui::semantic_perform_action_key("settings.scope.project", ui::SEMANTIC_ACTION_ACTIVATE));
		ui::interaction_begin_frame_parked(8.0);
		panel.update(&km, &cfg, true, (String)tmp.path, null);
		assert(panel.scope == settings::SettingLayer.PROJECT);
		assert(ui::semantic_pending_action_count() == 0);

		panel.set_page(settings::SettingPage.KEYS);
		ui::interaction_begin_frame_parked(9.0);
		semantics_collect_app(&app);
		char[64] filter_key_buf = { };
		String filter_key = ui::semantic_format_index_key(
			"settings.filter.",
			(int)settings_panel::KeyFilter.CONFLICTS,
			&filter_key_buf[0],
			64
		);
		assert(ui::semantic_perform_action_key(filter_key, ui::SEMANTIC_ACTION_ACTIVATE));
		ui::interaction_begin_frame_parked(10.0);
		panel.update(&km, &cfg, true, (String)tmp.path, null);
		assert(panel.key_filter == settings_panel::KeyFilter.CONFLICTS);
		ui::interaction_begin_frame_parked(11.0);
		semantics_collect_app(&app);
		char[64] filter_key2_buf = { };
		String filter_key2 = ui::semantic_format_index_key(
			"settings.filter.",
			(int)settings_panel::KeyFilter.MODIFIED,
			&filter_key2_buf[0],
			64
		);
		assert(ui::semantic_perform_action_key(filter_key2, ui::SEMANTIC_ACTION_SELECT));
		ui::interaction_begin_frame_parked(12.0);
		panel.update(&km, &cfg, true, (String)tmp.path, null);
		assert(panel.key_filter == settings_panel::KeyFilter.MODIFIED);
		assert(ui::semantic_pending_action_count() == 0);

		panel.set_page(settings::SettingPage.CANVAS);
		int row = settings_find_row(&panel, settings::SettingKind.FLOAT);
		assert(row >= 0);
		settings::SettingId setting = panel.rows[row].setting;
		double before               = cfg.settings.get_float(setting);
		ui::interaction_begin_frame_parked(13.0);
		semantics_collect_app(&app);
		char[64] row_key_buf = { };
		String row_key       = ui::semantic_format_index_key("settings.row.", row, &row_key_buf[0], 64);
		assert(ui::semantic_find_key(row_key, &node));
		assert((node.actions & ui::SEMANTIC_ACTION_SET_VALUE) == 0);
		assert(ui::semantic_perform_action_key(row_key, ui::SEMANTIC_ACTION_ACTIVATE));
		ui::interaction_begin_frame_parked(14.0);
		panel.update(&km, &cfg, true, (String)tmp.path, null);
		assert(cfg.settings.get_float(setting) != before);
		assert(ui::semantic_pending_action_count() == 0);
		test_semantics_helpers::assert_unique_semantic_keys(tmem);
	};
}

fn void test_semantics_settings_dropdown_hovered_row_component_activation()
{
	@pool()
	{
		semantics_settings_reset();
		defer test_support::reset_ui();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		settings_panel::Panel panel;
		panel.init(tmem);
		defer panel.destroy();
		panel.set_sources(&km, &cfg);
		panel.show_page(settings::SettingPage.APPEARANCE);
		int enum_row = -1;
		for (int i = 0; i < (int)panel.rows.len(); i++)
		{
			if (panel.rows[i].kind == settings_panel::RowKind.SETTING && settings::spec(
				panel.rows[i].setting
			).kind == settings::SettingKind.ENUM)
			{
				enum_row = i;
				break;
			}
		}
		assert(enum_row >= 0);
		panel.open_dropdown(&cfg, enum_row);
		assert(panel.dropdown_open);
		bool project_open = true;
		UiMode mode       = UiMode.MOVE;
		App app = {
			.config = &cfg,
			.settings_panel = &panel,
			.keymap = &km,
			.project_open = &project_open,
			.ui_mode = &mode,
		};
		semantics_collect_app(&app);
		String[] options = settings::setting_options(panel.dropdown_id);
		assert(options.len >= 2);
		int row_index    = panel.dropdown_selected == 0 ? 1 : 0;
		String expected  = options[(sz)row_index];
		char[64] key_buf = { };
		String key       = ui::semantic_format_index_key("settings.dropdown.row.", row_index, &key_buf[0], 64);
		assert(ui::semantic_perform_action_key(key, ui::SEMANTIC_ACTION_ACTIVATE));
		assert(ui::semantic_pending_action_count() == 1);
		Rect popup           = panel.dropdown_popup_rect((int)options.len);
		ui::OverlayList list = panel.dropdown_overlay_list(popup, (int)options.len);
		Rect row_rect        = list.row_rect(row_index - panel.dropdown_scroll, 3.0f);
		RLVector2 pointer = {
			row_rect.x + row_rect.width * 0.5f,
			row_rect.y + row_rect.height * 0.5f,
		};
		ui::interaction_begin_frame(ui::interaction_input(pointer, 2.0));
		panel.update(&km, &cfg, true, "", null);
		assert(!panel.dropdown_open);
		assert(cfg.settings.get_string(panel.dropdown_id).compare_to(expected) == 0);
		assert(ui::semantic_pending_action_count() == 0);
	};
}

fn void test_semantics_image_picker_select_and_activate_actions()
{
	@pool()
	{
		semantics_settings_reset();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "semantics-picker-actions");
		defer test_support::temp_dir_cleanup(&tmp);
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		String image_path = (String)tmp.write_text(tmem, "card.png", "x");
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		settings_panel::Panel panel;
		panel.init(tmem);
		defer panel.destroy();
		panel.show();
		panel.set_sources(null, &cfg);
		panel.scope = settings::SettingLayer.PROJECT;
		assert(panel.image_picker.open_at((String)tmp.path));
		int image_index = -1;
		for (sz i = 0; i < panel.image_picker.entries.len(); i++)
		{
			if (panel.image_picker.entries[i].path.compare_to(image_path) == 0) image_index = (int)i;
		}
		assert(image_index >= 0 && image_index != 0);
		bool project_open = true;
		UiMode mode       = UiMode.MOVE;
		App app = {
			.config = &cfg,
			.settings_panel = &panel,
			.project_open = &project_open,
			.ui_mode = &mode,
		};
		semantics_collect_app(&app);
		char[64] select_key_buf = { };
		String select_key = ui::semantic_format_index_key("settings.image_picker.row.", 0, &select_key_buf[0], 64);
		assert(ui::semantic_perform_action_key(select_key, ui::SEMANTIC_ACTION_SELECT));
		ui::interaction_begin_frame_parked(2.0);
		panel.update(null, &cfg, true, (String)tmp.path, null);
		assert(panel.image_picker.open);
		assert(panel.image_picker.selected == 0);
		assert(ui::semantic_pending_action_count() == 0);

		ui::interaction_begin_frame_parked(3.0);
		semantics_collect_app(&app);
		char[64] activate_key_buf = { };
		String activate_key = ui::semantic_format_index_key(
			"settings.image_picker.row.",
			image_index,
			&activate_key_buf[0],
			64
		);
		assert(ui::semantic_find_key(activate_key, null));
		assert(ui::semantic_perform_action_key(activate_key, ui::SEMANTIC_ACTION_ACTIVATE));
		ui::interaction_begin_frame_parked(4.0);
		panel.update(null, &cfg, true, (String)tmp.path, null);
		assert(!panel.image_picker.open);
		assert(skin::surface(skin::SurfaceId.APP).image.compare_to(image_path) == 0);
		assert(ui::semantic_pending_action_count() == 0);
	};
}