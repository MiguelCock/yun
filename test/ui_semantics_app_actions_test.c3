module yun @test;

import std::math::geometry;
import yun::ai;
import yun::canvas;
import yun::card;
import yun::commands;
import yun::config;
import yun::editor;
import yun::git;
import yun::keymap;
import yun::menu;
import yun::palette;
import yun::project;
import yun::settings;
import yun::settings_panel;
import yun::test_semantics_helpers;
import yun::test_support;
import yun::topbar;
import yun::ui;

macro void semantics_actions_reset()
{
	test_support::reset_ui();
	test_support::reset_theme();
	test_support::reset_topbar();
	ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 1.0));
}

fn void test_semantics_palette_and_settings_dropdown_actions()
{
	@pool()
	{
		semantics_actions_reset();
		defer test_support::reset_ui();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		palette::Palette p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.filter();
		p.selected = 0;
		bool project_open = true;
		UiMode mode       = UiMode.MOVE;
		App app = {
			.palette = &p,
			.project_open = &project_open,
			.ui_mode = &mode,
		};
		semantics_collect_app(&app);
		test_semantics_helpers::assert_unique_semantic_keys(tmem);
		int visible = (int)p.results.len();
		if (visible > palette::MAX_VISIBLE_ROWS) visible = palette::MAX_VISIBLE_ROWS;
		int target = -1;
		for (int i = 0; i < visible; i++)
		{
			int id = p.results[(sz)i];
			if (!p.enabled_of(id, true, true)) continue;
			if (i == p.selected) continue;
			target = i;
			break;
		}
		if (target < 0)
		{
			for (int i = 0; i < visible; i++)
			{
				int id = p.results[(sz)i];
				if (p.enabled_of(id, true, true))
				{
					target = i;
					break;
				}
			}
		}
		assert(target >= 0);
		int target_id     = p.results[(sz)target];
		char[64] key_buf  = { };
		String target_key = ui::semantic_format_index_key("palette.row.", target, &key_buf[0], 64);
		assert(ui::semantic_perform_action_key(target_key, ui::SEMANTIC_ACTION_ACTIVATE));
		assert(ui::semantic_pending_action_count() == 1);
		ui::interaction_begin_frame_parked(2.0);
		int chosen = p.update(&km, true, true, 2.0);
		assert(chosen == target_id);
		assert(!p.open);
		assert(ui::semantic_pending_action_count() == 0);

		settings_panel::Panel panel;
		panel.init(tmem);
		defer panel.destroy();
		panel.set_sources(&km, &cfg);
		panel.show_page(settings::SettingPage.APPEARANCE);
		int enum_index = -1;
		for (int i = 0; i < (int)panel.rows.len(); i++)
		{
			if (panel.rows[i].kind == settings_panel::RowKind.SETTING && settings::spec(
				panel.rows[i].setting
			).kind == settings::SettingKind.ENUM)
			{
				enum_index = i;
				break;
			}
		}
		assert(enum_index >= 0);
		panel.open_dropdown(&cfg, enum_index);
		assert(panel.dropdown_open);
		app.palette = null;
		app.settings_panel = &panel;
		app.config = &cfg;
		app.keymap = &km;
		ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 3.0));
		semantics_collect_app(&app);
		test_semantics_helpers::assert_unique_semantic_keys(tmem);
		String[] options = settings::setting_options(panel.dropdown_id);
		assert(options.len >= 2);
		int row_index        = panel.dropdown_selected == 0 ? 1 : 0;
		String expected      = options[(sz)row_index];
		char[64] row_key_buf = { };
		String row_key       = ui::semantic_format_index_key("settings.dropdown.row.", row_index, &row_key_buf[0], 64);
		assert(ui::semantic_find_key(row_key, null));
		assert(ui::semantic_perform_action_key(row_key, ui::SEMANTIC_ACTION_ACTIVATE));
		assert(ui::semantic_pending_action_count() == 1);
		ui::interaction_begin_frame_parked(4.0);
		panel.update(&km, &cfg, true, "", null);
		assert(!panel.dropdown_open);
		assert(panel.open);
		assert(cfg.settings.get_string(panel.dropdown_id).compare_to(expected) == 0);
		assert(ui::semantic_pending_action_count() == 0);
	};
}

fn void test_semantics_menu_row_and_swatch_actions()
{
	@pool()
	{
		semantics_actions_reset();
		defer test_support::reset_ui();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		menu::Menu menu_panel;
		menu_panel.init(tmem);
		defer menu_panel.destroy();
		String[2] items = { "First", "Second" };
		bool[2] enabled = { true, true };
		menu_panel.open_with({ 20.0f, 30.0f }, items[..], enabled[..]);
		menu_panel.set_color_row((int)card::ColorTag.BLUE);
		bool project_open = true;
		UiMode mode       = UiMode.MOVE;
		App app = {
			.context_menu = &menu_panel,
			.project_open = &project_open,
			.ui_mode = &mode,
		};
		semantics_collect_app(&app);
		test_semantics_helpers::assert_unique_semantic_keys(tmem);
		assert(ui::semantic_perform_action_key("menu.row.1", ui::SEMANTIC_ACTION_ACTIVATE));
		ui::interaction_begin_frame_parked(2.0);
		int chosen = menu_panel.update(&km);
		assert(chosen == 1);
		assert(!menu_panel.open);
		assert(ui::semantic_pending_action_count() == 0);

		menu_panel.open_with({ 20.0f, 30.0f }, items[..], enabled[..]);
		menu_panel.set_color_row((int)card::ColorTag.BLUE);
		ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 3.0));
		int swatch = (int)card::ColorTag.GREEN;
		semantics_collect_app(&app);
		char[64] key_buf  = { };
		String swatch_key = ui::semantic_format_index_key("menu.swatch.", swatch, &key_buf[0], 64);
		assert(ui::semantic_perform_action_key(swatch_key, ui::SEMANTIC_ACTION_TOGGLE));
		ui::interaction_begin_frame_parked(4.0);
		chosen = menu_panel.update(&km);
		assert(chosen == menu::MENU_COLOR_CHOICE + swatch);
		assert(!menu_panel.open);
		assert(ui::semantic_pending_action_count() == 0);

		menu_panel.open_with({ 20.0f, 30.0f }, items[..], enabled[..]);
		menu_panel.set_color_row((int)card::ColorTag.BLUE);
		ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 5.0));
		semantics_collect_app(&app);
		assert(ui::semantic_perform_action_key("menu.row.1", ui::SEMANTIC_ACTION_ACTIVATE));
		ui::interaction_begin_frame_parked(6.0);
		String[2] changed = { "First", "Changed" };
		menu_panel.open_with({ 20.0f, 30.0f }, changed[..], enabled[..]);
		chosen = menu_panel.update(&km);
		assert(chosen == -1);
		assert(menu_panel.open);
		assert(ui::semantic_pending_action_count() == 0);
		menu_panel.close();
	};
}

fn void test_semantics_settings_panel_tab_and_row_actions()
{
	@pool()
	{
		semantics_actions_reset();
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
		panel.show_page(settings::SettingPage.GENERAL);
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
		test_semantics_helpers::assert_unique_semantic_keys(tmem);
		int editor_page       = (int)settings::SettingPage.EDITOR;
		char[64] page_key_buf = { };
		String page_key       = ui::semantic_format_index_key("settings.page.", editor_page, &page_key_buf[0], 64);
		assert(ui::semantic_perform_action_key(page_key, ui::SEMANTIC_ACTION_ACTIVATE));
		ui::interaction_begin_frame_parked(2.0);
		panel.update(&km, &cfg, true, "", null);
		assert(panel.page == settings::SettingPage.EDITOR);
		assert(ui::semantic_pending_action_count() == 0);

		ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 3.0));
		semantics_collect_app(&app);
		int target_row = -1;
		for (int i = 1; i < (int)panel.rows.len(); i++)
		{
			if (panel.rows[i].kind == settings_panel::RowKind.HEADER) continue;
			if (panel.row_hit_rect(i).y > panel.list_bounds().y + panel.list_bounds().height) continue;
			if (panel.row_widget(i) == 0) continue;
			if (i != panel.selected)
			{
				target_row = i;
				break;
			}
		}
		assert(target_row >= 0);
		char[64] row_key_buf = { };
		String row_key       = ui::semantic_format_index_key("settings.row.", target_row, &row_key_buf[0], 64);
		assert(ui::semantic_perform_action_key(row_key, ui::SEMANTIC_ACTION_SELECT));
		ui::interaction_begin_frame_parked(4.0);
		panel.update(&km, &cfg, true, "", null);
		assert(panel.selected == target_row);
		assert(ui::semantic_pending_action_count() == 0);
	};
}

fn void test_semantics_ai_permission_and_status_ids()
{
	@pool()
	{
		semantics_actions_reset();
		defer test_support::reset_ui();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		settings::Settings settings_state;
		settings_state.init(tmem);
		defer settings_state.destroy();
		settings_state.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		ai::AiService service;
		service.init(tmem);
		defer service.destroy();
		service.apply_settings(&settings_state, "");
		assert(service.enabled());
		ai::AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		panel.open();
		panel.focused = true;
		assert(panel.new_session(service.runtime_config(), ai::AiPanelMode.MODEL, "Chat") == 0);
		ai::AiPanelSession* session = panel.active_session();
		assert(session != null);
		session.status = "Ready".copy(panel.allocator);
		ai::AcpPermissionRequest* request = ai::acp_permission_new(panel.allocator);
		request.title = "Write file".copy(panel.allocator);
		request.tool_name = "edit".copy(panel.allocator);
		request.command = "echo hi".copy(panel.allocator);
		panel.permissions.push({ .id = 1, .request = request, .session_id = session.id });
		panel.permission_selected = 0;
		bool project_open = true;
		UiMode mode       = UiMode.MOVE;
		App app = {
			.config = &cfg,
			.ai = &service,
			.ai_panel = &panel,
			.project_open = &project_open,
			.ui_mode = &mode,
		};
		ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 1.0));
		semantics_collect_app(&app);
		ui::SemanticNode node;
		ui::WidgetId new_tab_id    = semantic_app_widget(SEMANTIC_APP_AI_NEW_TAB_LOCAL);
		ui::WidgetId send_id       = semantic_app_widget(SEMANTIC_APP_AI_SEND_LOCAL);
		ui::WidgetId permission_id = semantic_app_widget(SEMANTIC_APP_AI_PERMISSION_LOCAL);
		ui::WidgetId status_id     = semantic_app_widget(SEMANTIC_APP_AI_STATUS_LOCAL);
		assert(new_tab_id != permission_id && new_tab_id != status_id && send_id != permission_id
			&& send_id != status_id
			&& permission_id != status_id);
		assert(ui::semantic_find_key(
			"ai.new_tab",
			&node
		) && node.id == new_tab_id && ui::semantic_node_text(&node.name[0], node.name_len)
			.compare_to("New session") == 0);
		assert(ui::semantic_find_key(
			"ai.send",
			&node
		) && node.id == send_id && ui::semantic_node_text(&node.name[0], node.name_len)
			.compare_to("Send") == 0);
		assert(ui::semantic_find_key("ai.permission", &node) && node.id == permission_id);
		assert(node.role == ui::SemanticRole.DIALOG);
		assert(ui::semantic_node_text(&node.value[0], node.value_len).compare_to("Write file") == 0);
		assert(ui::semantic_find_key("ai.status", &node) && node.id == status_id);
		assert(node.role == ui::SemanticRole.STATUS);
		assert(ui::semantic_find(new_tab_id, &node));
		assert(ui::semantic_node_text(&node.name[0], node.name_len).compare_to("New session") == 0);
		test_semantics_helpers::assert_unique_semantic_keys(tmem);
	};
}

fn void test_semantics_git_modal_inerts_workspace_background()
{
	@pool()
	{
		semantics_actions_reset();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "semantics-git-modal");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project project;
		test_support::init_project(&project, tmem, tmp.path);
		int index = test_support::project_add_file(&project, &tmp, "src/demo.c3", "module demo;\n");
		project.cards[index].open = true;
		project.cards[index].rect = { 100.0f, 80.0f, 420.0f, 260.0f };
		editor::ensure_buffer(&project.cards[index], project.allocator);
		project.focused = index;
		canvas::Canvas canvas;
		canvas.init();
		git::State git_state;
		git_state.init(tmem);
		git::Panel git_panel;
		git_panel.init(tmem);
		git_panel.visible = true;
		git_panel.branch_open = true;
		ui::interaction_register_target(
			git::git_branch_modal_widget(),
			"git.branch_modal",
			{ 20.0f, 20.0f, 240.0f, 180.0f }
		);
		bool project_open = true;
		UiMode mode       = UiMode.MOVE;
		App app = {
			.project = &project,
			.canvas = &canvas,
			.git = &git_state,
			.git_panel = &git_panel,
			.project_open = &project_open,
			.ui_mode = &mode,
			.metrics = editor::default_metrics(),
		};
		ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 1.0));
		semantics_collect_app(&app);
		ui::SemanticNode node;
		assert(ui::semantic_find_key("git.branch_modal", &node));
		assert(node.role == ui::SemanticRole.DIALOG);
		assert((node.states & ui::SEMANTIC_STATE_MODAL) != 0);
		assert(ui::semantic_find_key("canvas", &node) && (node.states & ui::SEMANTIC_STATE_INERT) != 0);
		assert(!ui::semantic_node_actionable(&node));
		assert(ui::semantic_find_key("canvas.card.0", &node));
		assert((node.states & ui::SEMANTIC_STATE_INERT) != 0);
		assert(!ui::semantic_node_actionable(&node) && node.actions == 0);
		assert(ui::semantic_find_key("canvas.editor.0", &node));
		assert((node.states & ui::SEMANTIC_STATE_INERT) != 0);
		assert(!ui::semantic_node_actionable(&node));
		assert(ui::semantic_find_key("git.panel", &node));
		assert((node.states & ui::SEMANTIC_STATE_INERT) != 0);
		git_panel.branch_open = false;
		ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 2.0));
		semantics_collect_app(&app);
		assert(ui::semantic_find_key("canvas.card.0", &node));
		assert((node.states & ui::SEMANTIC_STATE_INERT) == 0);
		assert(ui::semantic_node_actionable(&node));
		git_panel.rows.free();
		git_state.branches.free();
	};
}