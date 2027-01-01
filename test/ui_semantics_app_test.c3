module yun @test;

import std::collections::object;
import std::encoding::json;
import std::math::geometry;
import yun::ai;
import yun::canvas;
import yun::card;
import yun::commands;
import yun::config;
import yun::editor;
import yun::menu;
import yun::palette;
import yun::project;
import yun::settings;
import yun::settings_panel;
import yun::test_support;
import yun::topbar;
import yun::ui;

macro void semantics_app_reset()
{
	test_support::reset_ui();
	test_support::reset_theme();
	test_support::reset_topbar();
	ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 1.0));
}

fn void test_semantics_app_canvas_cards_editor_snapshot()
{
	@pool()
	{
		semantics_app_reset();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "semantics-app");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project project;
		test_support::init_project(&project, tmem, tmp.path);
		String content = "module demo;\n\nfn int answer()\n{\n\treturn 42;\n}\n";
		int index      = test_support::project_add_file(&project, &tmp, "src/demo.c3", content);
		assert(index == 0);
		String folder_path = string::format(tmem, "%s/src", (String)tmp.path);
		int folder         = project.add_folder(folder_path, project::ROOT_FOLDER);
		project.cards[index].folder = folder;
		project.cards[index].open = true;
		project.cards[index].rect = { 100.0f, 80.0f, 420.0f, 260.0f };
		editor::ensure_buffer(&project.cards[index], project.allocator);
		project.selected = index;
		project.focused = index;
		canvas::Canvas canvas;
		canvas.init();
		bool project_open = true;
		UiMode mode       = UiMode.MOVE;
		App app = {
			.project = &project,
			.canvas = &canvas,
			.project_open = &project_open,
			.ui_mode = &mode,
			.metrics = editor::default_metrics(),
		};
		ui::interaction_focus_set(project::project_card_widget(0));
		semantics_collect_app(&app);
		ui::SemanticNode node;
		assert(ui::semantic_find_key("app.root", &node));
		assert(node.role == ui::SemanticRole.ROOT);
		assert(ui::semantic_find_key("canvas", &node));
		assert(node.role == ui::SemanticRole.CANVAS);
		assert(ui::semantic_find_key("canvas.card.0", &node));
		assert(node.role == ui::SemanticRole.CARD);
		assert(ui::semantic_node_text(&node.name[0], node.name_len).compare_to("demo.c3") == 0);
		assert((node.states & ui::SEMANTIC_STATE_SELECTED) != 0);
		assert((node.states & ui::SEMANTIC_STATE_FOCUSED) != 0);
		assert((node.actions & ui::SEMANTIC_ACTION_ACTIVATE) != 0);
		assert(ui::semantic_find(project::project_editor_widget(0), &node));
		assert(node.role == ui::SemanticRole.EDITOR);
		assert(ui::semantic_node_text(&node.value[0], node.value_len).contains("module demo;"));
		assert((node.states & ui::SEMANTIC_STATE_EDITABLE) != 0);
		assert((node.states & ui::SEMANTIC_STATE_MULTILINE) != 0);
		assert((node.actions & ui::SEMANTIC_ACTION_COPY) != 0);
		String dump     = ui::semantic_dump_json(tmem);
		Object*? parsed = json::parse(tmem, dump);
		if (catch err = parsed)
		{
			test_support::fail("app semantics dump is not valid JSON");
			return;
		}
		Object* root = parsed;
		int? count   = root.get_int("node_count");
		if (catch err = count)
		{
			test_support::fail("app semantics dump missing node_count");
			return;
		}
		assert(count >= 4);
		assert(dump.contains("\"focused\": \"canvas.card.0\""));

		project.cards[0].preview = true;
		ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 1.5));
		ui::interaction_focus_set(project::project_card_widget(0));
		semantics_collect_app(&app);
		assert(ui::semantic_find_key("canvas.preview.0", &node));
		assert(node.role == ui::SemanticRole.DOCUMENT);
		assert((node.states & ui::SEMANTIC_STATE_READ_ONLY) != 0);
		assert((node.states & ui::SEMANTIC_STATE_EDITABLE) == 0);
		assert((node.actions & ui::SEMANTIC_ACTION_COPY) != 0);
		assert((node.actions & ui::SEMANTIC_ACTION_SET_VALUE) == 0);
		project.cards[0].preview = false;

		ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 1.7));
		ui::interaction_focus_set(project::project_card_widget(0));
		semantics_collect_app(&app);
		assert(ui::semantic_find_key("canvas.folder.0", &node));
		assert(node.role == ui::SemanticRole.FOLDER);
		project.focus_card = 0;
		ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 1.8));
		semantics_collect_app(&app);
		assert(!ui::semantic_find_key("canvas.folder.0", null));
		assert(ui::semantic_find_key("canvas.card.0", &node));
		assert(ui::semantic_node_actionable(&node));
		project.focus_card = -1;

		palette::Palette palette_panel;
		palette_panel.init(tmem);
		defer palette_panel.destroy();
		palette_panel.show();
		palette_panel.filter();
		app.palette = &palette_panel;
		ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 2.0));
		ui::interaction_focus_set(palette::palette_field_widget());
		semantics_collect_app(&app);
		assert(ui::semantic_find_key("palette", &node));
		assert(node.role == ui::SemanticRole.DIALOG);
		assert((node.states & ui::SEMANTIC_STATE_MODAL) != 0);
		assert(ui::semantic_find_key("palette.field", &node));
		assert(node.role == ui::SemanticRole.TEXT_FIELD);
		assert((node.states & ui::SEMANTIC_STATE_FOCUSED) != 0);
		assert((node.states & ui::SEMANTIC_STATE_EDITABLE) != 0);
		assert((node.states & ui::SEMANTIC_STATE_MULTILINE) == 0);
		assert((node.actions & ui::SEMANTIC_ACTION_SET_VALUE) != 0);
		assert(ui::semantic_find_key("canvas.card.0", &node));
		assert((node.states & ui::SEMANTIC_STATE_INERT) != 0);
		assert(!ui::semantic_node_actionable(&node));
		assert(ui::semantic_find(palette::palette_row_widget(0), &node));
		assert(node.role == ui::SemanticRole.LIST_ITEM);
		assert(ui::semantic_node_text(&node.name[0], node.name_len).len > 0);
		assert((node.actions & ui::SEMANTIC_ACTION_ACTIVATE) != 0);
		assert((node.states & ui::SEMANTIC_STATE_SELECTED) != 0);
		String palette_dump = ui::semantic_dump_json(tmem);
		assert(palette_dump.contains("palette.field"));
		assert(palette_dump.contains("palette.row.0"));
		assert(palette_dump.contains("\"focused\": \"palette.field\""));
	};
}

fn void test_semantics_app_menu_and_settings()
{
	@pool()
	{
		semantics_app_reset();
		defer test_support::reset_ui();
		menu::Menu menu_panel;
		menu_panel.init(tmem);
		defer menu_panel.destroy();
		String[3] items = { "New file", "New folder", "Rename" };
		bool[3] enabled = { true, false, true };
		int color_blue  = (int)card::ColorTag.BLUE;
		menu_panel.open_with({ 20.0f, 30.0f }, items[..], enabled[..]);
		menu_panel.set_color_row(color_blue);
		bool project_open = true;
		UiMode mode       = UiMode.MOVE;
		App app = {
			.context_menu = &menu_panel,
			.project_open = &project_open,
			.ui_mode = &mode,
		};
		semantics_collect_app(&app);
		ui::SemanticNode node;
		assert(ui::semantic_find_key("menu", &node));
		assert(node.role == ui::SemanticRole.MENU);
		assert(ui::semantic_find(ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 1000), &node));
		assert(node.role == ui::SemanticRole.MENU_ITEM);
		assert(ui::semantic_node_text(&node.name[0], node.name_len).compare_to("New file") == 0);
		assert((node.actions & ui::SEMANTIC_ACTION_ACTIVATE) != 0);
		assert(ui::semantic_find(ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 1001), &node));
		assert((node.states & ui::SEMANTIC_STATE_DISABLED) != 0);
		assert(!ui::semantic_node_actionable(&node));
		assert(ui::semantic_find(ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 1500), &node));
		assert(node.role == ui::SemanticRole.CHECKBOX);
		assert(ui::semantic_node_text(&node.name[0], node.name_len).len > 0);
		menu_panel.close();
		app.context_menu = null;

		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		settings_panel::Panel panel;
		panel.init(tmem);
		defer panel.destroy();
		panel.show();
		app.settings_panel = &panel;
		app.config = &cfg;
		ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 2.0));
		semantics_collect_app(&app);
		assert(ui::semantic_find_key("settings", &node));
		assert(node.role == ui::SemanticRole.DIALOG);
		assert((node.states & ui::SEMANTIC_STATE_MODAL) != 0);
		assert(ui::semantic_find_key("settings.field", &node));
		assert(node.role == ui::SemanticRole.TEXT_FIELD);
		assert((node.states & ui::SEMANTIC_STATE_EDITABLE) != 0);
		assert(ui::semantic_find(panel.page_widget((int)settings::SettingPage.GENERAL), &node));
		assert((node.actions & ui::SEMANTIC_ACTION_FOCUS) != 0);
		bool found_row = false;
		for (int i = 0; i < (int)panel.rows.len() && i < 32; i++)
		{
			if (panel.rows[i].kind == settings_panel::RowKind.HEADER) continue;
			ui::WidgetId row_id = panel.row_widget(i);
			if (row_id == 0) continue;
			if (!ui::semantic_find(row_id, &node)) continue;
			if (ui::semantic_node_text(&node.name[0], node.name_len).len == 0) continue;
			if (node.role == ui::SemanticRole.LIST_ITEM)
			{
				found_row = true;
				assert((node.actions & ui::SEMANTIC_ACTION_ACTIVATE) != 0);
				assert((node.actions & ui::SEMANTIC_ACTION_FOCUS) != 0);
				break;
			}
		}
		assert(found_row);
		ui::WidgetId scope_id = panel.scope_widget(true);
		assert(ui::semantic_find(scope_id, &node));
		assert((node.states & ui::SEMANTIC_STATE_DISABLED) == 0);
		assert((node.actions & ui::SEMANTIC_ACTION_FOCUS) != 0);
		project_open = false;
		ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 3.0));
		semantics_collect_app(&app);
		assert(ui::semantic_find(scope_id, &node));
		assert((node.states & ui::SEMANTIC_STATE_DISABLED) != 0);
		project_open = true;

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
		ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 4.0));
		ui::interaction_focus_set(panel.dropdown_row_widget(0));
		semantics_collect_app(&app);
		assert(ui::semantic_find(panel.widget, &node));
		assert((node.states & ui::SEMANTIC_STATE_INERT) == 0);
		assert((node.states & ui::SEMANTIC_STATE_MODAL) != 0);
		assert(ui::semantic_find_key("settings.field", &node));
		assert((node.states & ui::SEMANTIC_STATE_INERT) != 0);
		assert(!ui::semantic_node_actionable(&node));
		assert(ui::semantic_find_key("settings.dropdown", &node));
		assert((node.states & ui::SEMANTIC_STATE_MODAL) != 0);
		assert(ui::semantic_node_actionable(&node) == false);
		String[] options = settings::setting_options(panel.dropdown_id);
		assert(options.len > 0);
		assert(ui::semantic_find(panel.dropdown_row_widget(0), &node));
		assert(node.role == ui::SemanticRole.LIST_ITEM);
		assert(ui::semantic_node_text(&node.name[0], node.name_len).len > 0);
		assert((node.states & ui::SEMANTIC_STATE_FOCUSED) != 0);
		assert((node.actions & ui::SEMANTIC_ACTION_FOCUS) != 0);
		assert(ui::semantic_node_actionable(&node));
		String dropdown_dump = ui::semantic_dump_json(tmem);
		assert(dropdown_dump.contains("\"focused\": \"settings.dropdown.row.0\""));
		panel.close_dropdown();
	};
}

fn void test_semantics_app_ai_panel_prompt_transcript_and_popups()
{
	@pool()
	{
		semantics_app_reset();
		defer test_support::reset_ui();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		ai::AiService service;
		service.init(tmem);
		defer service.destroy();
		ai::AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		panel.open();
		assert(panel.new_session(service.runtime_config(), ai::AiPanelMode.MODEL, "Chat") == 0);
		panel.prompt_set("hello prompt");
		ai::AiPanelSession* session = panel.active_session();
		assert(session != null);
		session.entries.push(
			{
				.kind = ai::AiPanelEntryKind.ASSISTANT,
				.text = "transcript hello <b>text</b>".copy(panel.allocator),
			}
		);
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
		assert(ui::semantic_find_key("ai.panel", &node));
		assert(node.role == ui::SemanticRole.PANEL);
		assert(ui::semantic_find_key("ai.close", &node));
		assert(node.role == ui::SemanticRole.BUTTON);
		assert((node.actions & ui::SEMANTIC_ACTION_ACTIVATE) != 0);
		assert(ui::semantic_find_key("ai.prompt", &node));
		assert(node.role == ui::SemanticRole.TEXT_FIELD);
		assert(ui::semantic_node_text(&node.value[0], node.value_len).compare_to("hello prompt") == 0);
		assert((node.states & ui::SEMANTIC_STATE_EDITABLE) != 0);
		assert(ui::semantic_find_key("ai.transcript", &node));
		assert(node.role == ui::SemanticRole.DOCUMENT);
		assert(ui::semantic_node_text(&node.value[0], node.value_len).contains("transcript hello"));
		assert((node.actions & ui::SEMANTIC_ACTION_COPY) != 0);
		String dump = ui::semantic_dump_json(tmem);
		assert(dump.contains("ai.prompt"));
		assert(dump.contains("ai.transcript"));

		panel.context_menu_open = true;
		panel.context_menu_target = ai::AiPanelMenuTarget.TRANSCRIPT;
		panel.context_menu_selected = 0;
		ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 2.0));
		semantics_collect_app(&app);
		assert(ui::semantic_find_key("ai.prompt", &node));
		assert((node.states & ui::SEMANTIC_STATE_INERT) != 0);
		assert(!ui::semantic_node_actionable(&node));
		assert(ui::semantic_find_key("ai.context_menu", &node));
		assert(node.role == ui::SemanticRole.MENU);
		assert((node.states & ui::SEMANTIC_STATE_INERT) == 0);
		bool found_menu_item  = false;
		bool found_actionable = false;
		for (uint i = 0; i < 9; i++)
		{
			if (!ui::semantic_find(semantic_app_widget(SEMANTIC_APP_AI_POPUP_ROW_LOCAL + i), &node)) continue;
			assert(node.role == ui::SemanticRole.MENU_ITEM);
			assert((node.states & ui::SEMANTIC_STATE_INERT) == 0);
			found_menu_item = true;
			if ((node.states & ui::SEMANTIC_STATE_DISABLED) == 0)
			{
				assert(ui::semantic_node_actionable(&node));
				found_actionable = true;
			}
		}
		assert(found_menu_item && found_actionable);
		assert(ui::semantic_find_key("ai.context_menu.row.0", null));
		panel.close_popups();
	};
}