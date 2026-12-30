module yun::commands @test;

fn void test_command_defs()
{
	assert(command_count() == 158);

	CommandDef new_file = command_def(CommandId.NEW_FILE);
	assert(new_file.label.compare_to("New") == 0);
	assert(new_file.shortcut.compare_to("Ctrl+N") == 0);
	assert(new_file.in_top_bar);

	CommandDef new_folder = command_def(CommandId.NEW_FOLDER);
	assert(new_folder.label.compare_to("New Folder") == 0);
	assert(new_folder.shortcut.len == 0);
	assert(!new_folder.in_top_bar);

	CommandDef open = command_def(CommandId.OPEN);
	assert(open.label.compare_to("Open") == 0);
	assert(open.shortcut.compare_to("Ctrl+O") == 0);

	CommandDef format = command_def(CommandId.FORMAT_DOCUMENT);
	assert(format.label.compare_to("Format Document") == 0);
	assert(format.shortcut.compare_to("Ctrl+Alt+F") == 0);

	CommandDef references = command_def(CommandId.REFERENCES);
	assert(references.label.compare_to("Find References") == 0);
	assert(references.shortcut.compare_to("Shift+F12") == 0);

	CommandDef rename = command_def(CommandId.RENAME_SYMBOL);
	assert(rename.label.compare_to("Rename Symbol") == 0);
	assert(rename.shortcut.compare_to("F2") == 0);

	CommandDef code_actions = command_def(CommandId.CODE_ACTIONS);
	assert(code_actions.label.compare_to("Code Actions") == 0);
	assert(code_actions.shortcut.compare_to("Ctrl+.") == 0);

	CommandDef save = command_def(CommandId.SAVE);
	assert(save.label.compare_to("Save") == 0);
	assert(save.shortcut.compare_to("Ctrl+S") == 0);

	CommandDef palette = command_def(CommandId.SHOW_PALETTE);
	assert(palette.label.compare_to("Command Palette") == 0);
	assert(palette.shortcut.compare_to("Ctrl+Shift+P") == 0);
	assert(!palette.in_top_bar);

	CommandDef find = command_def(CommandId.FIND);
	assert(find.shortcut.compare_to("Ctrl+F") == 0);
	CommandDef replace = command_def(CommandId.REPLACE);
	assert(replace.shortcut.compare_to("Ctrl+H") == 0);

	CommandDef copy = command_def(CommandId.COPY);
	assert(copy.label.compare_to("Copy") == 0);
	assert(copy.shortcut.compare_to("Ctrl+C") == 0);
	assert(!copy.in_top_bar);
	assert(command_def(CommandId.CUT).shortcut.compare_to("Ctrl+X") == 0);
	assert(command_def(CommandId.PASTE).shortcut.compare_to("Ctrl+V") == 0);
	assert(command_def(CommandId.SELECT_ALL).shortcut.compare_to("Ctrl+A") == 0);
	assert(command_def(CommandId.PROBLEMS).shortcut.compare_to("Ctrl+Shift+M") == 0);
	assert(command_def(CommandId.GO_TO_DEFINITION).shortcut.compare_to("F12") == 0);
	assert(command_def(CommandId.COMPLETE).shortcut.compare_to("Ctrl+Space") == 0);
	assert(command_def(CommandId.SELECT_THEME).shortcut.compare_to("Ctrl+Shift+T") == 0);
	assert(!command_def(CommandId.SELECT_THEME).in_top_bar);
	assert(command_def(CommandId.SEARCH_PROJECT).shortcut.compare_to("Ctrl+Shift+F") == 0);
	assert(!command_def(CommandId.SEARCH_PROJECT).in_top_bar);
	assert(command_def(CommandId.SYMBOLS_PROJECT).shortcut.compare_to("Ctrl+Shift+O") == 0);
	assert(!command_def(CommandId.SYMBOLS_PROJECT).in_top_bar);

	CommandDef settings = command_def(CommandId.TOGGLE_SETTINGS);
	assert(settings.label.compare_to("Settings") == 0);
	assert(settings.shortcut.compare_to("Ctrl+,") == 0);
	assert(settings.in_top_bar);

	CommandDef quit = command_def(CommandId.QUIT);
	assert(quit.label.compare_to("Quit Yun") == 0);
	assert(quit.shortcut.compare_to("Ctrl+Q") == 0);
	assert(!quit.in_top_bar);
}

fn void test_mode_focus_command_defs()
{
	CommandDef focus = command_def(CommandId.FOCUS_TOP_BAR);
	assert(focus.label.compare_to("Focus Top Bar") == 0);
	assert(focus.description.contains("keyboard"));
	assert(focus.shortcut.compare_to("F6") == 0);
	assert(focus.contexts == CTX_MOVE);
	assert(!focus.in_top_bar);
	assert(command_name(CommandId.FOCUS_TOP_BAR).compare_to("focus_top_bar") == 0);

	CommandDef cycle = command_def(CommandId.CYCLE_FOCUS);
	assert(cycle.label.compare_to("Grab / Release") == 0);
	assert(cycle.description.contains("grab"));
	assert(cycle.description.contains("release"));
	assert(cycle.shortcut.compare_to("Tab") == 0);
	assert(cycle.contexts == CTX_MOVE);
	assert(!cycle.in_top_bar);
	assert(command_name(CommandId.CYCLE_FOCUS).compare_to("cycle_focus") == 0);
}

fn void test_contexts()
{
	assert(command_def(CommandId.SAVE).contexts == CTX_GLOBAL);
	assert(command_def(CommandId.COPY).contexts == CTX_EDIT);
	assert(command_def(CommandId.TOGGLE_SETTINGS).contexts == CTX_GLOBAL);
	assert(command_def(CommandId.UNDO).contexts == CTX_EDIT);
	assert(command_def(CommandId.CURSOR_UP).contexts == CTX_EDIT);
	assert(command_def(CommandId.OUTDENT).contexts == CTX_EDIT);
	assert(command_def(CommandId.COMPLETION_ACCEPT).contexts == CTX_COMPLETION);
	assert(command_def(CommandId.COMPLETION_NEXT).contexts == CTX_COMPLETION);
	assert(command_def(CommandId.PAN_LEFT).contexts == CTX_MOVE);
	assert(command_def(CommandId.SELECT_UP).contexts == CTX_MOVE);
	assert(command_def(CommandId.ZOOM_IN).contexts == CTX_MOVE);
	assert(command_def(CommandId.FOCUS_EDITOR).contexts == CTX_MOVE);
	assert(command_def(CommandId.TOPBAR_LEFT).contexts == CTX_TOP_BAR);
	assert(command_def(CommandId.FOCUS_CANVAS).contexts == CTX_TOP_BAR);
	assert(command_def(CommandId.OVERLAY_CLOSE).contexts == CTX_OVERLAY_CLOSE);
	assert(command_def(CommandId.LIST_ACCEPT).contexts == CTX_OVERLAY_ACCEPT);
	assert(command_def(CommandId.FIND_REPLACE).contexts == CTX_FIND);
	assert(command_def(CommandId.SEARCH_TOGGLE_CASE).contexts == CTX_SEARCH);
	assert(command_def(CommandId.SETTINGS_RESET).contexts == CTX_SETTINGS);
	assert(command_def(CommandId.BROWSER_PARENT).contexts == CTX_BROWSER);
	assert((command_def(CommandId.LIST_UP).contexts & CTX_FIND) == 0);
	assert(command_def(CommandId.CLOSE_CARD).contexts == CTX_MOVE);
	assert(command_def(CommandId.TOGGLE_CARD).contexts == CTX_MOVE);
	assert(command_def(CommandId.RENAME_CARD).contexts == CTX_MOVE);
	assert(command_def(CommandId.DUPLICATE_CARD).contexts == CTX_MOVE);
	assert(command_def(CommandId.COPY_PATH).contexts == CTX_MOVE);
	assert(command_def(CommandId.DELETE_CARD).contexts == CTX_MOVE);
	assert(command_def(CommandId.OPEN_CONTEXT_MENU).contexts == CTX_MOVE);
	assert(command_def(CommandId.MINIMAP_FOCUS).contexts == CTX_MOVE);
	assert(command_def(CommandId.ZOOM_RESET).contexts == CTX_MOVE);
	assert(command_def(CommandId.ZOOM_FIT).contexts == CTX_MOVE);
	assert(command_def(CommandId.TOGGLE_PREVIEW).contexts == (CTX_MOVE | CTX_EDIT));
	assert(command_def(CommandId.TOGGLE_PREVIEW).shortcut.compare_to("Ctrl+Shift+V") == 0);
}

fn void test_repeat_flags()
{
	assert(command_def(CommandId.PAN_LEFT).repeat);
	assert(command_def(CommandId.TOPBAR_RIGHT).repeat);
	assert(command_def(CommandId.LIST_UP).repeat);
	assert(command_def(CommandId.SETTINGS_VALUE_INC).repeat);
	assert(command_def(CommandId.ZOOM_IN).repeat);
	assert(command_def(CommandId.ZOOM_OUT).repeat);
	assert(!command_def(CommandId.SELECT_LEFT).repeat);
	assert(!command_def(CommandId.ZOOM_RESET).repeat);
	assert(!command_def(CommandId.ZOOM_FIT).repeat);
	assert(!command_def(CommandId.UNDO).repeat);
	assert(!command_def(CommandId.FIND_NEXT).repeat);
}

fn void test_command_from_name()
{
	assert(command_from_name("new_file") == (int)CommandId.NEW_FILE);
	assert(command_from_name("new_folder") == (int)CommandId.NEW_FOLDER);
	assert(command_from_name("open") == (int)CommandId.OPEN);
	assert(command_from_name("save") == (int)CommandId.SAVE);
	assert(command_from_name("show_palette") == (int)CommandId.SHOW_PALETTE);
	assert(command_from_name("copy") == (int)CommandId.COPY);
	assert(command_from_name("cut") == (int)CommandId.CUT);
	assert(command_from_name("paste") == (int)CommandId.PASTE);
	assert(command_from_name("select_all") == (int)CommandId.SELECT_ALL);
	assert(command_from_name("problems") == (int)CommandId.PROBLEMS);
	assert(command_from_name("go_to_definition") == (int)CommandId.GO_TO_DEFINITION);
	assert(command_from_name("complete") == (int)CommandId.COMPLETE);
	assert(command_from_name("select_theme") == (int)CommandId.SELECT_THEME);
	assert(command_from_name("search_project") == (int)CommandId.SEARCH_PROJECT);
	assert(command_from_name("symbols_project") == (int)CommandId.SYMBOLS_PROJECT);
	assert(command_from_name("references") == (int)CommandId.REFERENCES);
	assert(command_from_name("rename_symbol") == (int)CommandId.RENAME_SYMBOL);
	assert(command_from_name("code_actions") == (int)CommandId.CODE_ACTIONS);
	assert(command_from_name("toggle_settings") == (int)CommandId.TOGGLE_SETTINGS);
	assert(command_from_name("toggle_preview") == (int)CommandId.TOGGLE_PREVIEW);
	assert(command_from_name("toggle_explorer") == (int)CommandId.TOGGLE_EXPLORER);
	assert(command_from_name("toggle_fold") == (int)CommandId.TOGGLE_FOLD);
	assert(command_from_name("fold_all") == (int)CommandId.FOLD_ALL);
	assert(command_from_name("unfold_all") == (int)CommandId.UNFOLD_ALL);
	assert(command_from_name("quit") == (int)CommandId.QUIT);
	assert(command_from_name("check_for_updates") == (int)CommandId.CHECK_FOR_UPDATES);
	assert(command_def(CommandId.CHECK_FOR_UPDATES).label.compare_to("Check for Updates") == 0);
	assert(command_enabled(CommandId.CHECK_FOR_UPDATES, false, false));
	assert(command_from_name("nope") == -1);
}

fn void test_bar_commands()
{
	assert(bar_command_count() == 11);
	assert(bar_command(0).id == CommandId.NEW_FILE);
	assert(bar_command(1).id == CommandId.OPEN);
	assert(bar_command(2).id == CommandId.SAVE);
	assert(bar_command(3).id == CommandId.SEARCH_REPLACE_PROJECT);
	assert(bar_command(4).id == CommandId.TOGGLE_SCM);
	assert(bar_command(5).id == CommandId.TOGGLE_CONSOLE);
	assert(bar_command(6).id == CommandId.TOGGLE_CONNECTIONS);
	assert(bar_command(7).id == CommandId.TOGGLE_EXPLORER);
	assert(bar_command(8).id == CommandId.TOGGLE_ARROWS_OVERLAY);
	assert(bar_command(9).id == CommandId.TOGGLE_SETTINGS);
	assert(bar_command(10).id == CommandId.AI_TOGGLE_PANEL);
	assert(bar_command(10).bar_label.compare_to("Agents") == 0);
	assert(bar_command(10).shortcut.compare_to("Ctrl+Alt+A") == 0);
	assert(!bar_command(10).icon_only);
	assert(command_def(CommandId.TOGGLE_CONNECTIONS).in_top_bar);
	assert(command_def(CommandId.TOGGLE_EXPLORER).in_top_bar);
	assert(command_def(CommandId.TOGGLE_EXPLORER).shortcut.compare_to("Ctrl+Shift+E") == 0);
	assert(command_enabled(CommandId.TOGGLE_EXPLORER, true, false));
	assert(!command_enabled(CommandId.TOGGLE_EXPLORER, false, false));
	assert(command_enabled(CommandId.TOGGLE_CONNECTIONS, true, false));
	assert(!command_enabled(CommandId.TOGGLE_CONNECTIONS, false, false));
	assert(command_def(CommandId.AI_TOGGLE_PANEL).in_top_bar);
	assert(command_enabled(CommandId.AI_TOGGLE_PANEL, false, false));
	assert(command_enabled(CommandId.AI_TOGGLE_PANEL, true, true));
}

fn void test_command_enabled()
{
	assert(command_enabled(CommandId.NEW_FILE, true, false));
	assert(!command_enabled(CommandId.NEW_FILE, false, false));
	assert(command_enabled(CommandId.NEW_FOLDER, true, false));
	assert(!command_enabled(CommandId.NEW_FOLDER, false, false));

	assert(command_enabled(CommandId.OPEN, false, false));
	assert(command_enabled(CommandId.OPEN, true, true));

	assert(command_enabled(CommandId.SAVE, true, true));
	assert(!command_enabled(CommandId.SAVE, true, false));
	assert(command_enabled(CommandId.SAVE, false, true));
	assert(command_enabled(CommandId.SHOW_PALETTE, false, false));
	assert(command_enabled(CommandId.COPY, true, true));
	assert(!command_enabled(CommandId.COPY, true, false));
	assert(command_enabled(CommandId.SELECT_ALL, true, true));
	assert(command_enabled(CommandId.PROBLEMS, false, false));
	assert(command_enabled(CommandId.QUIT, false, false));
	assert(command_enabled(CommandId.GO_TO_DEFINITION, true, true));
	assert(!command_enabled(CommandId.GO_TO_DEFINITION, true, false));
	assert(command_enabled(CommandId.COMPLETE, true, true));
	assert(command_enabled(CommandId.SELECT_THEME, false, false));
	assert(command_enabled(CommandId.SEARCH_PROJECT, true, false));
	assert(!command_enabled(CommandId.SEARCH_PROJECT, false, false));
	assert(command_enabled(CommandId.SYMBOLS_PROJECT, true, false));
	assert(!command_enabled(CommandId.SYMBOLS_PROJECT, false, false));
	assert(command_enabled(CommandId.TOGGLE_SETTINGS, false, false));
	assert(command_enabled(CommandId.TOGGLE_SETTINGS, true, true));
	assert(command_enabled(CommandId.CLOSE_CARD, true, false));
	assert(!command_enabled(CommandId.DELETE_CARD, false, false));
	assert(command_enabled(CommandId.TOGGLE_PREVIEW, true, true));
	assert(!command_enabled(CommandId.TOGGLE_PREVIEW, true, false));
}

fn void test_fuzzy_exact_and_case()
{
	usz[8] positions;
	int exact = fuzzy_match("Open", "open", positions[0:8]);
	assert(exact > 0);
	assert(positions[0] == 0 && positions[1] == 1);

	int upper = fuzzy_match("Save", "SA", positions[0:8]);
	assert(upper > 0);
	assert(positions[0] == 0 && positions[1] == 1);
}

fn void test_fuzzy_contiguous_beats_gapped()
{
	usz[8] positions;
	int contiguous = fuzzy_match("Open", "op", positions[0:8]);
	int gapped     = fuzzy_match("Open", "oe", positions[0:8]);
	assert(contiguous > gapped);
}

fn void test_fuzzy_boundary_bonus()
{
	usz[8] positions;
	int boundary = fuzzy_match("New Folder", "nf", positions[0:8]);
	int inner    = fuzzy_match("New Folder", "ol", positions[0:8]);
	assert(boundary > inner);
}

fn void test_fuzzy_no_match()
{
	usz[8] positions;
	assert(fuzzy_match("Save", "xyz", positions[0:8]) == -1);
	assert(fuzzy_match("Save", "es", positions[0:8]) == -1);
}

fn void test_fuzzy_capacity_guard()
{
	usz[1] positions;
	assert(fuzzy_match("Open", "op", positions[0:1]) == -1);
}
fn void test_console_commands()
{
	CommandDef run = command_def(CommandId.CONSOLE_RUN);
	assert(run.label.compare_to("Run Command") == 0);
	assert(run.shortcut.compare_to("Enter") == 0);
	assert(run.contexts == CTX_CONSOLE);

	CommandDef kill = command_def(CommandId.CONSOLE_KILL);
	assert(kill.shortcut.compare_to("Ctrl+C") == 0);
	assert(kill.contexts == CTX_CONSOLE);

	CommandDef copy = command_def(CommandId.CONSOLE_COPY);
	assert(copy.shortcut.compare_to("Ctrl+Shift+C") == 0);
	assert(command_name(CommandId.CONSOLE_COPY).compare_to("console_copy") == 0);

	CommandDef console_word_left = command_def(CommandId.CONSOLE_WORD_LEFT);
	assert(console_word_left.shortcut.compare_to("Ctrl+Left") == 0);
	assert(command_name(CommandId.CONSOLE_WORD_LEFT).compare_to("console_word_left") == 0);
	assert(command_def(CommandId.CONSOLE_DELETE_WORD_BACK).shortcut.compare_to("Ctrl+Backspace") == 0);

	CommandDef word_left = command_def(CommandId.CURSOR_WORD_LEFT);
	assert(word_left.shortcut.compare_to("Ctrl+Left") == 0);
	assert(command_name(CommandId.CURSOR_WORD_LEFT).compare_to("cursor_word_left") == 0);
	assert(command_def(CommandId.CURSOR_WORD_RIGHT).shortcut.compare_to("Ctrl+Right") == 0);
	assert(command_def(CommandId.DELETE_WORD_BACK).shortcut.compare_to("Ctrl+Backspace") == 0);
	assert(command_def(CommandId.DELETE_WORD_FORWARD).shortcut.compare_to("Ctrl+Delete") == 0);

	CommandDef run_profile = command_def(CommandId.CONSOLE_RUN_PROFILE);
	assert(run_profile.shortcut.compare_to("F5") == 0);
	assert(command_name(CommandId.CONSOLE_RUN_PROFILE).compare_to("console_run_profile") == 0);

	CommandDef new_session = command_def(CommandId.CONSOLE_NEW_SESSION);
	assert(new_session.shortcut.compare_to("Ctrl+T") == 0);
	assert(command_name(CommandId.CONSOLE_NEW_SESSION).compare_to("console_new_session") == 0);
	assert(command_def(CommandId.CONSOLE_CLOSE_SESSION).shortcut.compare_to("Ctrl+W") == 0);
	assert(command_def(CommandId.CONSOLE_NEXT_SESSION).shortcut.compare_to("Ctrl+Tab") == 0);

	CommandDef find = command_def(CommandId.CONSOLE_FIND);
	assert(find.shortcut.compare_to("Ctrl+F") == 0);
	assert(command_name(CommandId.CONSOLE_FIND).compare_to("console_find") == 0);
	assert(command_enabled(CommandId.CONSOLE_RUN, true, true));
	CommandDef focus_path = command_def(CommandId.CONSOLE_FOCUS_PATH);
	assert(focus_path.shortcut.compare_to("Ctrl+Shift+L") == 0);
	assert(focus_path.contexts == CTX_CONSOLE);
	assert(command_name(CommandId.CONSOLE_FOCUS_PATH).compare_to("console_focus_path") == 0);
	assert(command_enabled(CommandId.CONSOLE_FOCUS_PATH, true, true));
}

fn void test_editor_parity_command_defs()
{
	assert(command_def(CommandId.SELECT_ALL).contexts == CTX_EDIT);

	assert(command_def(CommandId.REDO).shortcut.compare_to("Ctrl+Y") == 0);
	assert(command_def(CommandId.REDO).alias_shortcut.compare_to("Ctrl+Shift+Z") == 0);

	CommandDef doc_start = command_def(CommandId.DOCUMENT_START);
	assert(doc_start.label.compare_to("Document Start") == 0);
	assert(doc_start.shortcut.compare_to("Ctrl+Home") == 0);
	assert(doc_start.contexts == CTX_EDIT);
	assert(!doc_start.repeat);

	CommandDef doc_end = command_def(CommandId.DOCUMENT_END);
	assert(doc_end.shortcut.compare_to("Ctrl+End") == 0);
	assert(doc_end.contexts == CTX_EDIT);

	CommandDef move_up = command_def(CommandId.MOVE_LINE_UP);
	assert(move_up.label.compare_to("Move Line Up") == 0);
	assert(move_up.shortcut.compare_to("Alt+Up") == 0);
	assert(move_up.contexts == CTX_EDIT && move_up.repeat);

	CommandDef move_down = command_def(CommandId.MOVE_LINE_DOWN);
	assert(move_down.label.compare_to("Move Line Down") == 0);
	assert(move_down.shortcut.compare_to("Alt+Down") == 0);
	assert(move_down.repeat);

	CommandDef duplicate = command_def(CommandId.DUPLICATE_LINE);
	assert(duplicate.label.compare_to("Duplicate Line") == 0);
	assert(duplicate.shortcut.compare_to("Shift+Alt+Down") == 0);
	assert(duplicate.contexts == CTX_EDIT && !duplicate.repeat);

	CommandDef delete_line = command_def(CommandId.DELETE_LINE);
	assert(delete_line.label.compare_to("Delete Line") == 0);
	assert(delete_line.shortcut.compare_to("Ctrl+Shift+K") == 0);

	CommandDef comment = command_def(CommandId.TOGGLE_COMMENT);
	assert(comment.label.compare_to("Toggle Line Comment") == 0);
	assert(comment.shortcut.compare_to("Ctrl+/") == 0);

	CommandDef block_comment = command_def(CommandId.TOGGLE_BLOCK_COMMENT);
	assert(block_comment.label.compare_to("Toggle Block Comment") == 0);
	assert(block_comment.shortcut.compare_to("Shift+Alt+A") == 0);

	CommandDef join = command_def(CommandId.JOIN_LINES);
	assert(join.label.compare_to("Join Lines") == 0);
	assert(join.shortcut.compare_to("Alt+J") == 0);

	assert(command_from_name("document_start") == (int)CommandId.DOCUMENT_START);
	assert(command_from_name("document_end") == (int)CommandId.DOCUMENT_END);
	assert(command_from_name("move_line_up") == (int)CommandId.MOVE_LINE_UP);
	assert(command_from_name("move_line_down") == (int)CommandId.MOVE_LINE_DOWN);
	assert(command_from_name("duplicate_line") == (int)CommandId.DUPLICATE_LINE);
	assert(command_from_name("delete_line") == (int)CommandId.DELETE_LINE);
	assert(command_from_name("toggle_comment") == (int)CommandId.TOGGLE_COMMENT);
	assert(command_from_name("toggle_block_comment") == (int)CommandId.TOGGLE_BLOCK_COMMENT);
	assert(command_from_name("join_lines") == (int)CommandId.JOIN_LINES);

	CommandId[] ids = {
		CommandId.DOCUMENT_START,
		CommandId.DOCUMENT_END,
		CommandId.MOVE_LINE_UP,
		CommandId.MOVE_LINE_DOWN,
		CommandId.DUPLICATE_LINE,
		CommandId.DELETE_LINE,
		CommandId.TOGGLE_COMMENT,
		CommandId.TOGGLE_BLOCK_COMMENT,
		CommandId.JOIN_LINES,
	};
	foreach (CommandId id : ids)
	{
		assert(command_enabled(id, true, true));
		assert(!command_enabled(id, true, false));
		assert(command_group(id).compare_to("Editor") == 0);
	}

	assert(command_def(CommandId.NEWLINE).repeat);
	assert(command_def(CommandId.INDENT).repeat);
	assert(command_def(CommandId.OUTDENT).repeat);
	assert(command_def(CommandId.DELETE_BACK).repeat);
	assert(command_def(CommandId.DELETE_FORWARD).repeat);
	assert(command_def(CommandId.CURSOR_LEFT).repeat);
	assert(command_def(CommandId.CURSOR_RIGHT).repeat);
	assert(command_def(CommandId.CURSOR_UP).repeat);
	assert(command_def(CommandId.CURSOR_DOWN).repeat);
	assert(command_def(CommandId.PAGE_UP).repeat);
	assert(command_def(CommandId.PAGE_DOWN).repeat);
}
fn void test_ai_commands()
{
	CommandId[] ids = {
		CommandId.AI_INLINE_TRIGGER,
		CommandId.AI_INLINE_ACCEPT,
		CommandId.AI_INLINE_ACCEPT_WORD,
		CommandId.AI_INLINE_REJECT,
		CommandId.AI_TOGGLE_PANEL,
		CommandId.AI_STOP,
		CommandId.AI_NEW_SESSION,
		CommandId.AI_RESUME_SESSION,
		CommandId.AI_CYCLE_MODE,
		CommandId.AI_QUICK_EXPLAIN,
		CommandId.AI_QUICK_FIX,
		CommandId.AI_QUICK_REFACTOR,
		CommandId.AI_QUICK_ADD_TESTS,
		CommandId.AI_QUICK_DOCUMENT,
	};
	foreach (CommandId id : ids)
	{
		CommandDef def = command_def(id);
		assert(def.label.len > 0);
		assert(def.description.len > 0);
		assert(def.alias_shortcut.len == 0);
		assert(def.contexts != 0);
		assert(command_group(id).compare_to("AI") == 0);
		assert(command_name(id).starts_with("ai_"));
		assert(command_from_name(command_name(id)) == (int)id);
		if (id == CommandId.AI_TOGGLE_PANEL)
		{
			assert(def.shortcut.compare_to("Ctrl+Alt+A") == 0);
			assert(def.in_top_bar);
			assert(def.bar_label.compare_to("Agents") == 0);
			assert(!def.icon_only);
		}
		else if (id == CommandId.AI_CYCLE_MODE)
		{
			assert(def.shortcut.compare_to("Ctrl+Shift+B") == 0);
			assert(!def.in_top_bar);
		}
		else
		{
			assert(def.shortcut.len == 0);
			assert(!def.in_top_bar);
		}
	}
	assert(command_def(CommandId.AI_INLINE_TRIGGER).contexts == CTX_EDIT);
	assert(command_def(CommandId.AI_INLINE_ACCEPT).contexts == CTX_EDIT);
	assert(command_def(CommandId.AI_INLINE_ACCEPT_WORD).contexts == CTX_EDIT);
	assert(command_def(CommandId.AI_INLINE_ACCEPT_WORD).label.compare_to("Accept AI Inline Completion Word") == 0);
	assert(command_def(CommandId.AI_INLINE_REJECT).contexts == CTX_EDIT);
	assert(command_def(CommandId.AI_QUICK_EXPLAIN).contexts == CTX_EDIT);
	assert(command_def(CommandId.AI_QUICK_FIX).contexts == CTX_EDIT);
	assert(command_def(CommandId.AI_QUICK_REFACTOR).contexts == CTX_EDIT);
	assert(command_def(CommandId.AI_QUICK_ADD_TESTS).contexts == CTX_EDIT);
	assert(command_def(CommandId.AI_QUICK_DOCUMENT).contexts == CTX_EDIT);
	assert(command_def(CommandId.AI_TOGGLE_PANEL).contexts == CTX_GLOBAL);
	assert(command_def(CommandId.AI_STOP).contexts == CTX_GLOBAL);
	assert(command_def(CommandId.AI_NEW_SESSION).contexts == CTX_GLOBAL);
	assert(command_def(CommandId.AI_RESUME_SESSION).contexts == CTX_GLOBAL);
	assert(command_def(CommandId.AI_CYCLE_MODE).contexts == CTX_GLOBAL);
	assert(command_enabled(CommandId.AI_INLINE_TRIGGER, true, true));
	assert(!command_enabled(CommandId.AI_INLINE_TRIGGER, true, false));
	assert(command_enabled(CommandId.AI_INLINE_ACCEPT_WORD, true, true));
	assert(!command_enabled(CommandId.AI_INLINE_ACCEPT_WORD, true, false));
	assert(command_enabled(CommandId.AI_QUICK_FIX, true, true));
	assert(!command_enabled(CommandId.AI_QUICK_FIX, true, false));
	assert(command_enabled(CommandId.AI_TOGGLE_PANEL, false, false));
	assert(command_enabled(CommandId.AI_STOP, false, false));
	assert(command_enabled(CommandId.AI_NEW_SESSION, false, false));
	assert(command_enabled(CommandId.AI_RESUME_SESSION, false, false));
	assert(command_enabled(CommandId.AI_CYCLE_MODE, false, false));
}