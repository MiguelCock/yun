module yun @test;

import raylib6::rl;
import std::math::geometry;
import yun::ai;
import yun::browser;
import yun::canvas;
import yun::commands;
import yun::config;
import yun::context;
import yun::editor;
import yun::editor_test_helpers;
import yun::find;
import yun::findbar;
import yun::git;
import yun::input;
import yun::keymap;
import yun::markdown;
import yun::markdown_selection_helpers;
import yun::menu;
import yun::notify;
import yun::palette;
import yun::problems;
import yun::project;
import yun::prompt;
import yun::search;
import yun::settings_panel;
import yun::symbols;
import yun::test_support;
import yun::ui;
import yun::vim_command;

fn void test_markdown_preview_readonly_commands_context_and_clipboard()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	defer test_support::reset_ui();
	defer test_support::reset_topbar();
	defer input::virtual_activate(false);
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "markdown-preview-readonly");
		defer test_support::temp_dir_cleanup(&tmp);
		Project p;
		int index = editor_test_helpers::open_editor_fixture(&p, &tmp, tmem, "doc.md", "# Title\n\nHello world\n");
		defer p.destroy();
		FileCard* card = &p.cards[index];
		card.history.break_coalescing();
		(void)card.history.replace(card.buffer, 0, 0, "X", 0.0);
		card.history.break_coalescing();
		card.dirty = true;
		card.rect = { .x = 100.0f, .y = 100.0f, .width = 360.0f, .height = 260.0f };
		EditorMetrics metrics = editor::default_metrics();
		p.set_editor_metrics(metrics);
		p.toggle_preview(index);
		assert(card.preview && card.view != null);
		Rect area = editor::inner_rect(card.rect, metrics);
		(void)markdown::view_content_height(
			card.view,
			card.buffer,
			area.width,
			metrics.char_width,
			metrics.font_size,
			metrics.line_height
		);
		markdown::MdRun* world = markdown_selection_helpers::find_run(card.view, "world");
		assert(world != null);
		float wx          = area.x + world.x + 4.0f;
		float wy          = area.y + world.y + world.size * 0.5f;
		usz source_anchor = 2;
		usz source_cursor = 6;
		card.selection_anchor = source_anchor;
		card.cursor = source_cursor;
		assert(markdown::view_selection_pointer_begin(
			card.view,
			world.x + 4.0f,
			world.y + world.size * 0.5f,
			2,
			false
		));
		assert(markdown::view_selection_text(card.view, tmem).compare_to("world") == 0);

		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		menu::Menu menu;
		menu.init(tmem);
		defer menu.destroy();
		canvas::Canvas canvas;
		canvas.init();
		canvas.camera = {
			.offset = { 0.0f, 0.0f },
			.target = { 0.0f, 0.0f },
			.rotation = 0.0f,
			.zoom = 1.0f,
		};
		canvas.target = canvas.camera;
		git::State git_state;
		git_state.init(tmem);
		defer git_state.destroy();
		browser::Browser browser             = { };
		palette::Palette palette             = { };
		settings_panel::Panel settings_panel = { };
		problems::Problems problems          = { };
		prompt::Prompt name_prompt           = { };
		vim_command::CommandLine vim_cmd     = { };
		search::Search search;
		search.init(tmem);
		defer search.destroy();
		symbols::Symbols symbols;
		symbols.init(tmem);
		defer symbols.destroy();
		findbar::FindBar find_bar;
		find_bar.init(tmem);
		defer find_bar.destroy();
		UiMode mode          = UiMode.EDIT;
		int edit_grace       = 0;
		bool project_open    = true;
		bool content_changed = false;
		App app = {
			.project = &p,
			.canvas = &canvas,
			.browser = &browser,
			.notifier = &notifier,
			.name_prompt = &name_prompt,
			.vim_command = &vim_cmd,
			.palette = &palette,
			.settings_panel = &settings_panel,
			.find_bar = &find_bar,
			.problems = &problems,
			.theme_menu = &menu,
			.profile_menu = &menu,
			.context_menu = &menu,
			.close_menu = &menu,
			.delete_menu = &menu,
			.reload_menu = &menu,
			.recovery_menu = &menu,
			.definition_menu = &menu,
			.search = &search,
			.symbols = &symbols,
			.git = &git_state,
			.project_open = &project_open,
			.content_changed = &content_changed,
			.ui_mode = &mode,
			.edit_grace_frames = &edit_grace,
			.keymap = &km,
		};
		p.ensure_grid();
		p.content_bounds_valid = true;
		p.editing = true;
		p.focused = index;
		p.selected = index;
		handle_right_click(&app, &p, metrics, { wx, wy });
		assert(menu.open);
		assert(app.context_target == context::ContextTarget.CARD);
		assert(app.context_offset == -1);
		assert(card.cursor == source_cursor && card.selection_anchor == source_anchor);
		assert(markdown::view_selection_text(card.view, tmem).compare_to("world") == 0);
		bool saw_copy         = false;
		bool saw_undo         = false;
		bool saw_redo         = false;
		bool saw_cut          = false;
		bool saw_paste        = false;
		bool saw_select_all   = false;
		bool saw_find         = false;
		bool saw_replace      = false;
		bool saw_save         = false;
		bool saw_goto         = false;
		bool saw_references   = false;
		bool saw_code_actions = false;
		for (usz i = 0; i < app.context_item_count; i++)
		{
			context::ContextItem item = app.context_items[i];
			switch (item.action)
			{
				case context::ContextAction.COPY:
					saw_copy = true;
					assert(item.enabled);
				case context::ContextAction.UNDO:
					saw_undo = true;
					assert(!item.enabled);
				case context::ContextAction.REDO:
					saw_redo = true;
					assert(!item.enabled);
				case context::ContextAction.CUT:
					saw_cut = true;
					assert(!item.enabled);
				case context::ContextAction.PASTE:
					saw_paste = true;
					assert(!item.enabled);
				case context::ContextAction.SELECT_ALL:
					saw_select_all = true;
					assert(item.enabled);
				case context::ContextAction.FIND:
					saw_find = true;
					assert(item.enabled);
				case context::ContextAction.REPLACE:
					saw_replace = true;
					assert(item.enabled);
				case context::ContextAction.SAVE:
					saw_save = true;
					assert(item.enabled);
				case context::ContextAction.GO_TO_DEFINITION:
					saw_goto = true;
					assert(!item.enabled);
				case context::ContextAction.REFERENCES:
					saw_references = true;
					assert(!item.enabled);
				case context::ContextAction.CODE_ACTIONS:
					saw_code_actions = true;
					assert(!item.enabled);
				default:
					break;
			}
		}
		assert(saw_copy && saw_undo && saw_redo && saw_cut && saw_paste && saw_select_all);
		assert(saw_find && saw_replace && saw_save && saw_goto && saw_references && saw_code_actions);

		String before = card.buffer.slice(0, card.buffer.length(), tmem);
		test_support::input_press_key(rl::RLKeyboardKey.X, true, false);
		p.handle_keyboard(&km, false, metrics, &content_changed);
		test_support::input_press_key(rl::RLKeyboardKey.V, true, false);
		p.handle_keyboard(&km, false, metrics, &content_changed);
		test_support::input_press_key(rl::RLKeyboardKey.Z, true, false);
		p.handle_keyboard(&km, false, metrics, &content_changed);
		test_support::input_press_key(rl::RLKeyboardKey.Y, true, false);
		p.handle_keyboard(&km, false, metrics, &content_changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to(before) == 0);
		assert(card.cursor == source_cursor && card.selection_anchor == source_anchor);
		assert(!content_changed);
		assert(ui::clipboard_copy_text("PASTE"));
		run_context_action(&app, context::ContextAction.CUT, 0);
		run_context_action(&app, context::ContextAction.PASTE, 0);
		run_context_action(&app, context::ContextAction.UNDO, 0);
		run_context_action(&app, context::ContextAction.REDO, 0);
		run_command(commands::CommandId.CUT, &app);
		run_command(commands::CommandId.PASTE, &app);
		run_command(commands::CommandId.UNDO, &app);
		run_command(commands::CommandId.REDO, &app);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to(before) == 0);
		assert(card.cursor == source_cursor && card.selection_anchor == source_anchor);
		assert(ui::clipboard_read_text(tmem).compare_to("PASTE") == 0);
		assert(!content_changed);
		assert(!p.cut_selection(0) && !p.paste_text("ZZ", 0));
		assert(!p.editor_undo() && !p.editor_redo());
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to(before) == 0);
		assert(card.cursor == source_cursor && card.selection_anchor == source_anchor);

		run_command(commands::CommandId.COPY, &app);
		assert(notifier.items.len() > 0 && notifier.items[notifier.items.len() - 1].text.compare_to("Copied") == 0);
		assert(card.cursor == source_cursor && card.selection_anchor == source_anchor);
		assert(markdown::view_selection_text(card.view, tmem).compare_to("world") == 0);
		assert(p.clipboard.compare_to("world") == 0);
		assert(ui::clipboard_read_text(tmem).compare_to("world") == 0);
		@pool()
		{
			assert(p.read_clipboard(tmem).compare_to("world") == 0);
			ai::AiPanel panel;
			panel.init(tmem);
			defer panel.destroy();
			ai_panel_clipboard_store(&panel, "from-ai");
			assert(panel.clipboard.compare_to("from-ai") == 0);
			assert(p.read_clipboard(tmem).compare_to("from-ai") == 0);
			run_command(commands::CommandId.COPY, &app);
			assert(ui::clipboard_read_text(tmem).compare_to("world") == 0);
			assert(ai_panel_clipboard_read(tmem, &panel).compare_to("world") == 0);
		};

		run_command(commands::CommandId.SELECT_ALL, &app);
		assert(card.cursor == source_cursor && card.selection_anchor == source_anchor);
		assert(markdown::view_selection_text(card.view, tmem).contains("Title"));
		assert(markdown::view_selection_text(card.view, tmem).contains("world"));
		markdown::view_selection_clear(card.view);
		assert(markdown::view_selection_pointer_begin(
			card.view,
			world.x + 4.0f,
			world.y + world.size * 0.5f,
			2,
			false
		));
		assert(markdown::view_selection_text(card.view, tmem).compare_to("world") == 0);

		card.dirty = true;
		run_command(commands::CommandId.SAVE, &app);
		assert(!card.dirty);
		assert(notifier.items[notifier.items.len() - 1].text.compare_to("Saved") == 0);
		assert(card.cursor == source_cursor && card.selection_anchor == source_anchor);
		assert(card.preview && markdown::view_selection_text(card.view, tmem).compare_to("world") == 0);

		run_command(commands::CommandId.FORMAT_DOCUMENT, &app);
		run_command(commands::CommandId.RENAME_SYMBOL, &app);
		run_command(commands::CommandId.CODE_ACTIONS, &app);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to(before) == 0);
		assert(card.cursor == source_cursor && card.selection_anchor == source_anchor);
		assert(card.preview && markdown::view_selection_text(card.view, tmem).compare_to("world") == 0);

		run_command(commands::CommandId.FIND, &app);
		assert(find_bar.open && find_bar.field == find::FindField.QUERY);
		run_command(commands::CommandId.REPLACE, &app);
		assert(find_bar.open && find_bar.field == find::FindField.REPLACE);

		find_bar.close();
		find_bar.open_for(find::FindField.QUERY);
		assert(find_bar.append_codepoint('w'));
		assert(find_bar.append_codepoint('o'));
		assert(find_bar.append_codepoint('r'));
		assert(find_bar.append_codepoint('l'));
		assert(find_bar.append_codepoint('d'));
		find_bar.research(card.buffer);
		assert(find_bar.total >= 1);
		find_bar.cycle_field();
		assert(find_bar.paste_text("WORLD"));
		test_support::input_press_key(rl::RLKeyboardKey.H, true, false);
		usz reveal    = 0;
		bool replaced = false;
		bool jumped   = false;
		int find_result = find_bar.update(
			&km,
			card.buffer,
			card.history,
			false,
			&reveal,
			&replaced,
			&jumped,
			&card.cursor,
			&card.selection_anchor,
			&p.vim_state,
			false
		);
		assert(find_result >= 0 && !replaced);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to(before) == 0);
		assert(card.cursor == source_cursor && card.selection_anchor == source_anchor);

		test_support::input_press_key(rl::RLKeyboardKey.F, true, false);
		p.handle_keyboard(&km, false, metrics, &content_changed);
		assert(!content_changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to(before) == 0);
		assert(card.cursor == source_cursor && card.selection_anchor == source_anchor);
		assert(card.preview && markdown::view_selection_text(card.view, tmem).compare_to("world") == 0);
	};
}