module yun @test;

import raylib6::rl;
import std::collections::object;
import std::encoding::json;
import std::math::geometry;
import yun::canvas;
import yun::commands;
import yun::config;
import yun::connections;
import yun::console;
import yun::editor;
import yun::keymap;
import yun::palette;
import yun::project;
import yun::search;
import yun::settings;
import yun::settings_panel;
import yun::symbols;
import yun::test_semantics_helpers;
import yun::test_support;
import yun::topbar;
import yun::topbar_test_helpers;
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

fn void test_semantics_search_scrolled_visible_window()
{
	@pool()
	{
		semantics_surfaces_reset();
		defer test_support::reset_ui();
		test_support::reset_search();
		search::Search search = { };
		search.allocator = tmem;
		search.open = true;
		search.widget = ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, 11001u);
		search.groups.init(tmem);
		search.group_index.init(tmem);
		for (int g = 0; g < 2; g++)
		{
			search::SearchGroup group = {
				.path = string::format(tmem, "src/g%d.c3", g),
			};
			group.matches.init(tmem);
			for (int m = 0; m < 4; m++)
			{
				group.matches.push(
					{
						.line = (usz)m,
						.column = 0,
						.preview = string::format(tmem, "g%dm%d", g, m),
					}
				);
			}
			search.groups.push(group);
		}
		search.total_matches = 8;
		search.selected = 4;
		search.scroll = 4;
		bool project_open = true;
		UiMode mode       = UiMode.MOVE;
		App app = {
			.search = &search,
			.project_open = &project_open,
			.ui_mode = &mode,
		};
		semantics_collect_app(&app);
		ui::SemanticNode node;
		assert(!ui::semantic_find_key("search.row.2", null));
		assert(ui::semantic_find_key("search.row.3", &node));
		assert(ui::semantic_node_text(&node.name[0], node.name_len).compare_to("g0m3") == 0);
		assert(ui::semantic_find_key("search.row.4", &node));
		assert(ui::semantic_node_text(&node.name[0], node.name_len).compare_to("g1m0") == 0);
		assert((node.states & ui::SEMANTIC_STATE_SELECTED) != 0);
		assert(ui::semantic_find_key("search.row.7", &node));
		test_semantics_helpers::assert_unique_semantic_keys(tmem);

		ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 2.0));
		search.scroll = 6;
		semantics_collect_app(&app);
		assert(!ui::semantic_find_key("search.row.3", null));
		assert(ui::semantic_find_key("search.row.4", &node));
		assert(ui::semantic_node_text(&node.name[0], node.name_len).compare_to("g1m0") == 0);
		assert(ui::semantic_find_key("search.row.7", &node));
		assert(ui::semantic_node_text(&node.name[0], node.name_len).compare_to("g1m3") == 0);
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

fn void test_semantics_topbar_controls_and_actions()
{
	@pool()
	{
		semantics_surfaces_reset();
		defer test_support::reset_ui();
		test_support::reset_theme();
		topbar::TopBar bar;
		bar.init();
		RLGlyphInfo[128] glyphs   = { };
		RLFont font               = topbar_test_helpers::topbar_test_font(&glyphs[0]);
		topbar::TopBarFrame frame = topbar_test_helpers::topbar_test_frame(font, 1.0f, true);
		assert(bar.update_frame(1280.0f, 720.0f, frame, 1.0, false, false) == -1);
		bool project_open = true;
		UiMode mode       = UiMode.MOVE;
		App app = {
			.bar = &bar,
			.project_open = &project_open,
			.ui_mode = &mode,
		};
		semantics_collect_app(&app);
		ui::SemanticNode node;
		assert(ui::semantic_find_key("topbar", &node));
		assert(node.role == ui::SemanticRole.TOOLBAR);
		assert(node.id == topbar::topbar_panel_widget());
		assert(ui::semantic_find_key("topbar.action.0", &node));
		commands::CommandDef first_def = commands::bar_command(0);
		assert(node.role == ui::SemanticRole.BUTTON);
		assert(node.parent == topbar::topbar_panel_widget());
		assert(ui::semantic_node_text(&node.name[0], node.name_len).compare_to(first_def.label) == 0);
		assert(ui::semantic_node_text(&node.value[0], node.value_len).compare_to(first_def.shortcut) == 0);
		assert((node.actions & ui::SEMANTIC_ACTION_ACTIVATE) != 0);
		assert(ui::semantic_find_key("topbar.zoom.out", &node));
		assert(ui::semantic_node_text(&node.name[0], node.name_len).compare_to("Zoom out") == 0);
		assert((node.actions & ui::SEMANTIC_ACTION_ACTIVATE) != 0);
		assert((node.actions & ui::SEMANTIC_ACTION_FOCUS) == 0);
		assert(ui::semantic_find_key("topbar.zoom.pct", &node));
		assert(ui::semantic_find_key("topbar.zoom.in", &node));
		assert(ui::semantic_find_key("topbar.problems", &node));
		assert(ui::semantic_node_text(&node.name[0], node.name_len).compare_to("Problems") == 0);
		test_semantics_helpers::assert_unique_semantic_keys(tmem);

		int target_index         = -1;
		commands::CommandDef def =  { };
		for (usz i = 0; i < commands::bar_command_count() && i < 16; i++)
		{
			commands::CommandDef candidate = commands::bar_command(i);
			if (!commands::command_enabled(candidate.id, true, true)) continue;
			target_index = (int)i;
			def = candidate;
			break;
		}
		assert(target_index >= 0);
		char[64] key_buf  = { };
		String action_key = ui::semantic_format_index_key("topbar.action.", target_index, &key_buf[0], 64);
		assert(ui::semantic_perform_action_key(action_key, ui::SEMANTIC_ACTION_ACTIVATE));
		assert(ui::semantic_pending_action_count() == 1);
		ui::interaction_begin_frame_parked(2.0);
		int command = bar.update_frame(1280.0f, 720.0f, frame, 2.0, false, false);
		assert(command == (int)def.id);
		assert(ui::semantic_pending_action_count() == 0);

		semantics_collect_app(&app);
		assert(ui::semantic_perform_action_key("topbar.zoom.in", ui::SEMANTIC_ACTION_ACTIVATE));
		ui::interaction_begin_frame_parked(3.0);
		command = bar.update_frame(1280.0f, 720.0f, frame, 3.0, false, false);
		assert(command == (int)commands::CommandId.ZOOM_IN);
		assert(ui::semantic_pending_action_count() == 0);

		semantics_collect_app(&app);
		assert(ui::semantic_perform_action_key("topbar.problems", ui::SEMANTIC_ACTION_ACTIVATE));
		ui::interaction_begin_frame_parked(4.0);
		command = bar.update_frame(1280.0f, 720.0f, frame, 4.0, false, false);
		assert(command == (int)commands::CommandId.PROBLEMS);
		assert(ui::semantic_pending_action_count() == 0);

		ui::interaction_begin_frame_parked(5.0);
		(void)bar.update_frame(1280.0f, 720.0f, frame, 5.0, true, true);
		semantics_collect_app(&app);
		assert(ui::semantic_find_key(action_key, &node));
		assert((node.actions & ui::SEMANTIC_ACTION_FOCUS) != 0);
		ui::WidgetId target_widget = topbar::topbar_action_widget((usz)target_index);
		assert(ui::semantic_perform_action_key(action_key, ui::SEMANTIC_ACTION_FOCUS));
		assert(ui::interaction_focused() == target_widget);
		ui::interaction_begin_frame_parked(6.0);
		(void)bar.update_frame(1280.0f, 720.0f, frame, 6.0, true, true);
		assert(bar.selected == target_index);
		assert(ui::interaction_focused() == target_widget);
	};
}

fn void test_semantics_palette_hovered_row_component_activation()
{
	@pool()
	{
		semantics_surfaces_reset();
		ui::set_animations(false);
		defer test_support::reset_ui();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		palette::Palette palette_panel;
		palette_panel.init(tmem);
		defer palette_panel.destroy();
		palette_panel.show();
		palette_panel.filter();
		bool project_open = true;
		UiMode mode       = UiMode.MOVE;
		App app = {
			.palette = &palette_panel,
			.project_open = &project_open,
			.ui_mode = &mode,
		};
		semantics_collect_app(&app);
		int visible = (int)palette_panel.results.len();
		if (visible > palette::MAX_VISIBLE_ROWS) visible = palette::MAX_VISIBLE_ROWS;
		int target = -1;
		for (int i = 0; i < visible; i++)
		{
			int id = palette_panel.results[(sz)i];
			if (palette_panel.enabled_of(id, true, true))
			{
				target = i;
				break;
			}
		}
		assert(target >= 0);
		int target_id    = palette_panel.results[(sz)target];
		char[64] key_buf = { };
		String key       = ui::semantic_format_index_key("palette.row.", target, &key_buf[0], 64);
		assert(ui::semantic_perform_action_key(key, ui::SEMANTIC_ACTION_ACTIVATE));
		assert(ui::semantic_pending_action_count() == 1);
		Rect panel = palette_panel.panel_rect();
		panel.y -= palette_panel.motion_offset();
		Rect row_rect = palette_panel.row_bounds(panel, target);
		RLVector2 pointer = {
			row_rect.x + row_rect.width * 0.5f,
			row_rect.y + row_rect.height * 0.5f,
		};
		ui::interaction_begin_frame(ui::interaction_input(pointer, 2.0));
		int chosen = palette_panel.update(&km, true, true, 2.0);
		assert(chosen == target_id);
		assert(!palette_panel.open);
		assert(ui::semantic_pending_action_count() == 0);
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