module yun @test;

import std::collections::object;
import std::encoding::json;
import std::math::geometry;
import yun::canvas;
import yun::config;
import yun::connections;
import yun::console;
import yun::editor;
import yun::project;
import yun::search;
import yun::settings;
import yun::settings_panel;
import yun::symbols;
import yun::test_semantics_helpers;
import yun::test_support;
import yun::topbar;
import yun::ui;

macro void semantics_surfaces_reset()
{
	test_support::reset_ui();
	test_support::reset_theme();
	test_support::reset_topbar();
	ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 1.0));
}

fn void test_semantics_search_symbols_and_list_keys()
{
	@pool()
	{
		semantics_surfaces_reset();
		defer test_support::reset_ui();
		test_support::reset_search();
		search::Search search = { };
		search.allocator = tmem;
		search.open = true;
		search.widget = ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, 11000u);
		search.groups.init(tmem);
		search.group_index.init(tmem);
		search::SearchGroup group = { .path = "src/demo.c3".copy(tmem) };
		group.matches.init(tmem);
		group.matches.push({ .line = 0, .column = 0, .preview = "hello world".copy(tmem) });
		search.groups.push(group);
		search.selected = 0;
		search.total_matches = 1;
		bool project_open = true;
		UiMode mode       = UiMode.MOVE;
		App app = {
			.search = &search,
			.project_open = &project_open,
			.ui_mode = &mode,
		};
		semantics_collect_app(&app);
		ui::SemanticNode node;
		assert(ui::semantic_find_key("search", &node));
		assert(node.role == ui::SemanticRole.DIALOG);
		assert(ui::semantic_find_key("search.list", &node));
		assert(node.role == ui::SemanticRole.LIST);
		assert(ui::semantic_find_key("search.row.0", &node));
		assert(node.role == ui::SemanticRole.LIST_ITEM);
		assert(ui::semantic_node_text(&node.name[0], node.name_len).compare_to("hello world") == 0);
		assert(ui::semantic_node_text(&node.value[0], node.value_len).compare_to("src/demo.c3") == 0);
		assert((node.states & ui::SEMANTIC_STATE_SELECTED) != 0);
		assert((node.actions & ui::SEMANTIC_ACTION_ACTIVATE) != 0);
		assert((node.actions & ui::SEMANTIC_ACTION_FOCUS) != 0);
		test_semantics_helpers::assert_unique_semantic_keys(tmem);

		symbols::Symbols symbols = { };
		symbols.allocator = tmem;
		symbols.open = true;
		symbols.widget = ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, 12000u);
		symbols.files.init(tmem);
		symbols.file_index.init(tmem);
		symbols.matches.init(tmem);
		symbols::CardSymbols card_file = { .path = "src/demo.c3".copy(tmem) };
		card_file.symbols.init(tmem);
		card_file.symbols.push(
			{ .name = "answer".copy(tmem), .kind = symbols::SymbolKind.FUNCTION, .line = 3, .column = 0 }
		);
		symbols.files.push(card_file);
		symbols.matches.push({ .file = 0, .index = 0 });
		app.search = null;
		app.symbols = &symbols;
		ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 2.0));
		semantics_collect_app(&app);
		assert(ui::semantic_find_key("symbols.list", &node));
		assert(node.role == ui::SemanticRole.LIST);
		assert(ui::semantic_find_key("symbols.field", &node));
		assert((node.states & ui::SEMANTIC_STATE_MULTILINE) == 0);
		assert(ui::semantic_find_key("symbols.row.0", &node));
		assert(node.role == ui::SemanticRole.LIST_ITEM);
		assert(ui::semantic_node_text(&node.name[0], node.name_len).compare_to("answer") == 0);
		test_semantics_helpers::assert_unique_semantic_keys(tmem);
	};
}

fn void test_semantics_connections_explorer_and_console_values()
{
	@pool()
	{
		semantics_surfaces_reset();
		defer test_support::reset_ui();
		test_support::reset_console();
		defer test_support::reset_console();
		connections::Connections conn;
		conn.init(tmem);
		defer conn.destroy();
		conn.open = true;
		conn.focused = true;
		ui::interaction_register_target(
			connections::connections_detail_widget(),
			"connections.detail",
			{ 300.0f, 80.0f, 260.0f, 240.0f }
		);
		bool project_open = true;
		UiMode mode       = UiMode.MOVE;
		App app = {
			.connections = &conn,
			.project_open = &project_open,
			.ui_mode = &mode,
		};
		semantics_collect_app(&app);
		ui::SemanticNode node;
		assert(ui::semantic_find_key("connections.list", &node));
		assert(node.id == connections::connections_list_widget());
		assert(node.role == ui::SemanticRole.LIST);
		assert(ui::semantic_find_key("connections.detail", &node));
		assert(ui::semantic_node_text(&node.value[0], node.value_len).len == 0);
		assert(node.actions == 0);
		assert(!ui::semantic_node_actionable(&node));
		test_semantics_helpers::assert_unique_semantic_keys(tmem);

		test_support::TempDir tmp = test_support::temp_dir(tmem, "semantics-explorer");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project project;
		test_support::init_project(&project, tmem, tmp.path);
		(void)test_support::project_add_file(&project, &tmp, "src/demo.c3", "module demo;\n");
		Explorer explorer;
		explorer.init(tmem);
		explorer.open = true;
		explorer.focused = true;
		app.connections = null;
		app.project = &project;
		app.explorer = &explorer;
		ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 2.0));
		semantics_collect_app(&app);
		assert(ui::semantic_find_key("explorer.list", &node));
		assert(node.id == explorer_list_widget());
		assert(node.role == ui::SemanticRole.TREE);
		test_semantics_helpers::assert_unique_semantic_keys(tmem);
		app.project = null;
		app.explorer = null;

		console::ConsoleManager manager;
		manager.init(tmem);
		defer manager.destroy();
		manager.reset(".");
		manager.open();
		app.console_manager = &manager;
		app.console = manager.active_console();
		app.console_panel = manager.active_panel();
		assert(app.console != null && app.console_panel != null);
		ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 3.0));
		semantics_collect_app(&app);
		assert(ui::semantic_find_key("console.output", &node));
		assert(ui::semantic_node_text(&node.value[0], node.value_len).len == 0);
		assert(node.actions == 0);
		assert(!ui::semantic_node_actionable(&node));
		app.console.buffer.append_stdout("\x1b[31mhello\x1b[0m\n");
		ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 4.0));
		semantics_collect_app(&app);
		assert(ui::semantic_find_key("console.output", &node));
		String value = ui::semantic_node_text(&node.value[0], node.value_len);
		assert(value.contains("hello"));
		assert(!value.contains("\x1b"));
		assert((node.actions & ui::SEMANTIC_ACTION_COPY) != 0);
		assert(ui::semantic_node_actionable(&node));
		assert(ui::semantic_find_key("console.input", &node));
		assert((node.states & ui::SEMANTIC_STATE_MULTILINE) == 0);
		test_semantics_helpers::assert_unique_semantic_keys(tmem);
	};
}

fn void test_semantics_settings_image_picker()
{
	@pool()
	{
		semantics_surfaces_reset();
		defer test_support::reset_ui();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		settings_panel::Panel panel;
		panel.init(tmem);
		defer panel.destroy();
		panel.show();
		panel.set_sources(null, &cfg);
		assert(panel.image_picker.open_at("."));
		bool project_open = true;
		UiMode mode       = UiMode.MOVE;
		App app = {
			.config = &cfg,
			.settings_panel = &panel,
			.project_open = &project_open,
			.ui_mode = &mode,
		};
		semantics_collect_app(&app);
		ui::SemanticNode node;
		assert(ui::semantic_find_key("settings", &node));
		assert((node.states & ui::SEMANTIC_STATE_INERT) == 0);
		assert((node.states & ui::SEMANTIC_STATE_MODAL) != 0);
		assert(ui::semantic_find_key("settings.field", &node));
		assert((node.states & ui::SEMANTIC_STATE_INERT) != 0);
		assert(!ui::semantic_node_actionable(&node));
		assert(ui::semantic_find_key("settings.image_picker", &node));
		assert(node.role == ui::SemanticRole.DIALOG);
		assert((node.states & ui::SEMANTIC_STATE_MODAL) != 0);
		assert((node.states & ui::SEMANTIC_STATE_INERT) == 0);
		assert(ui::semantic_find_key("settings.image_picker.row.0", &node));
		assert(node.role == ui::SemanticRole.LIST_ITEM);
		assert(ui::semantic_node_actionable(&node));
		assert((node.actions & ui::SEMANTIC_ACTION_ACTIVATE) != 0);
		test_semantics_helpers::assert_unique_semantic_keys(tmem);
		panel.image_picker.cancel();
	};
}