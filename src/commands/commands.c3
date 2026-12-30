module yun::commands;

fn usz command_count()
{
	return COMMAND_DEFS.len;
}

fn String command_description(CommandId id)
{
	return COMMAND_DEFS[(int)id].description;
}

fn String command_group(CommandId id)
{
	switch (id)
	{
		case CommandId.FOCUS_TOP_BAR:
			return "Top bar";
		case CommandId.TOGGLE_SETTINGS:
			return "Settings";
		case CommandId.TOGGLE_CONSOLE:
		case CommandId.CONSOLE_RUN_PROFILE:
			return "Console";
		case CommandId.AI_INLINE_TRIGGER:
		case CommandId.AI_INLINE_ACCEPT:
		case CommandId.AI_INLINE_ACCEPT_WORD:
		case CommandId.AI_INLINE_REJECT:
		case CommandId.AI_TOGGLE_PANEL:
		case CommandId.AI_STOP:
		case CommandId.AI_NEW_SESSION:
		case CommandId.AI_RESUME_SESSION:
		case CommandId.AI_CYCLE_MODE:
		case CommandId.AI_QUICK_EXPLAIN:
		case CommandId.AI_QUICK_FIX:
		case CommandId.AI_QUICK_REFACTOR:
		case CommandId.AI_QUICK_ADD_TESTS:
		case CommandId.AI_QUICK_DOCUMENT:
			return "AI";
		default:
			break;
	}

	ulong contexts = COMMAND_DEFS[(int)id].contexts;
	if ((contexts & (CTX_CONSOLE)) != 0) return "Console";
	if ((contexts & (CTX_EDIT | CTX_COMPLETION)) != 0) return "Editor";
	if ((contexts & CTX_MOVE) != 0) return "Canvas";
	if ((contexts & CTX_TOP_BAR) != 0) return "Top bar";
	ulong overlay = CTX_PALETTE | CTX_FIND | CTX_SEARCH | CTX_SYMBOLS | CTX_PROBLEMS | CTX_PROMPT | CTX_BROWSER
		| CTX_MENU;
	if ((contexts & overlay) != 0) return "Overlays";
	if ((contexts & (CTX_SETTINGS)) != 0) return "Settings";
	return "General";
}

fn CommandDef command_def(CommandId id)
{
	return COMMAND_DEFS[(int)id];
}

fn usz bar_command_count()
{
	return TOP_BAR_COMMANDS.len;
}

fn CommandDef bar_command(usz slot)
{
	if (slot >= TOP_BAR_COMMANDS.len) return COMMAND_DEFS[0];
	return command_def(TOP_BAR_COMMANDS[slot]);
}

fn bool command_enabled(CommandId id, bool has_project, bool has_buffer)
{
	switch (id)
	{
		case CommandId.NEW_FILE:
			return has_project;
		case CommandId.NEW_FOLDER:
			return has_project;
		case CommandId.OPEN:
			return true;
		case CommandId.SAVE:
			return has_buffer;
		case CommandId.SHOW_PALETTE:
			return true;
		case CommandId.FIND:
			return has_buffer;
		case CommandId.REPLACE:
			return has_buffer;
		case CommandId.FORMAT_DOCUMENT:
			return has_buffer;
		case CommandId.COPY:
			return has_buffer;
		case CommandId.CUT:
			return has_buffer;
		case CommandId.PASTE:
			return has_buffer;
		case CommandId.SELECT_ALL:
			return has_buffer;
		case CommandId.PROBLEMS:
		case CommandId.TOGGLE_CONSOLE:
		case CommandId.TOGGLE_SCM:
		case CommandId.CONSOLE_RUN:
		case CommandId.CONSOLE_HISTORY_PREV:
		case CommandId.CONSOLE_HISTORY_NEXT:
		case CommandId.CONSOLE_CLEAR:
		case CommandId.CONSOLE_KILL:
		case CommandId.CONSOLE_COPY:
		case CommandId.CONSOLE_FIND:
		case CommandId.CONSOLE_PASTE:
		case CommandId.CONSOLE_SCROLL_UP:
		case CommandId.CONSOLE_SCROLL_DOWN:
		case CommandId.CONSOLE_LEAVE_FOCUS:
		case CommandId.CONSOLE_NEW_SESSION:
		case CommandId.CONSOLE_CLOSE_SESSION:
		case CommandId.CONSOLE_NEXT_SESSION:
		case CommandId.CONSOLE_PREV_SESSION:
		case CommandId.CONSOLE_RUN_PROFILE:
		case CommandId.CONSOLE_WORD_LEFT:
		case CommandId.CONSOLE_WORD_RIGHT:
		case CommandId.CONSOLE_DELETE_WORD_BACK:
		case CommandId.CONSOLE_DELETE_WORD_FORWARD:
		case CommandId.CONSOLE_FOCUS_PATH:
		case CommandId.QUIT:
			return true;
		case CommandId.GO_TO_DEFINITION:
			return has_buffer;
		case CommandId.COMPLETE:
			return has_buffer;
		case CommandId.REFERENCES:
		case CommandId.RENAME_SYMBOL:
		case CommandId.CODE_ACTIONS:
			return has_buffer;
		case CommandId.SELECT_THEME:
			return true;
		case CommandId.SEARCH_PROJECT:
		case CommandId.SEARCH_REPLACE_PROJECT:
		case CommandId.SEARCH_REPLACE:
		case CommandId.SEARCH_REPLACE_ALL:
			return has_project;
		case CommandId.SYMBOLS_PROJECT:
			return has_project;
		case CommandId.TOGGLE_SETTINGS:
			return true;
		case CommandId.UNDO:
		case CommandId.REDO:
		case CommandId.INDENT:
		case CommandId.OUTDENT:
		case CommandId.NEWLINE:
		case CommandId.DELETE_BACK:
		case CommandId.DELETE_FORWARD:
		case CommandId.CURSOR_LEFT:
		case CommandId.CURSOR_RIGHT:
		case CommandId.CURSOR_UP:
		case CommandId.CURSOR_DOWN:
		case CommandId.CURSOR_WORD_LEFT:
		case CommandId.CURSOR_WORD_RIGHT:
		case CommandId.DELETE_WORD_BACK:
		case CommandId.DELETE_WORD_FORWARD:
		case CommandId.LINE_START:
		case CommandId.LINE_END:
		case CommandId.PAGE_UP:
		case CommandId.PAGE_DOWN:
		case CommandId.DOCUMENT_START:
		case CommandId.DOCUMENT_END:
		case CommandId.MOVE_LINE_UP:
		case CommandId.MOVE_LINE_DOWN:
		case CommandId.DUPLICATE_LINE:
		case CommandId.DELETE_LINE:
		case CommandId.TOGGLE_COMMENT:
		case CommandId.TOGGLE_BLOCK_COMMENT:
		case CommandId.TOGGLE_FOLD:
		case CommandId.FOLD_ALL:
		case CommandId.UNFOLD_ALL:
		case CommandId.JOIN_LINES:
		case CommandId.EXIT_EDITOR:
		case CommandId.COMPLETION_NEXT:
		case CommandId.COMPLETION_PREV:
		case CommandId.COMPLETION_ACCEPT:
		case CommandId.COMPLETION_CLOSE:
			return has_buffer;
		case CommandId.PAN_LEFT:
		case CommandId.PAN_RIGHT:
		case CommandId.PAN_UP:
		case CommandId.PAN_DOWN:
		case CommandId.SELECT_LEFT:
		case CommandId.SELECT_RIGHT:
		case CommandId.SELECT_UP:
		case CommandId.SELECT_DOWN:
		case CommandId.CYCLE_NEXT:
		case CommandId.CYCLE_PREV:
		case CommandId.ZOOM_IN:
		case CommandId.ZOOM_OUT:
		case CommandId.RELAYOUT:
		case CommandId.FOCUS_EDITOR:
		case CommandId.LEAVE_FOLDER:
		case CommandId.CYCLE_FOCUS:
		case CommandId.MINIMIZE_CARD:
		case CommandId.TOGGLE_FOCUS_MODE:
		case CommandId.TOGGLE_CONNECTIONS:
		case CommandId.TOGGLE_EXPLORER:
		case CommandId.PROJECT_DATA:
			return has_project;
		case CommandId.FOCUS_TOP_BAR:
		case CommandId.TOPBAR_LEFT:
		case CommandId.TOPBAR_RIGHT:
		case CommandId.TOPBAR_UP:
		case CommandId.TOPBAR_DOWN:
		case CommandId.TOPBAR_ACTIVATE:
		case CommandId.FOCUS_CANVAS:
		case CommandId.OVERLAY_CLOSE:
		case CommandId.LIST_UP:
		case CommandId.LIST_DOWN:
		case CommandId.LIST_PAGE_UP:
		case CommandId.LIST_PAGE_DOWN:
		case CommandId.LIST_ACCEPT:
		case CommandId.FIND_NEXT:
		case CommandId.FIND_PREV:
		case CommandId.FIND_REPLACE:
		case CommandId.FIND_REPLACE_ALL:
		case CommandId.FIND_CYCLE_FIELD:
		case CommandId.SEARCH_TOGGLE_CASE:
		case CommandId.SEARCH_TOGGLE_WORD:
		case CommandId.TOGGLE_ARROWS_OVERLAY:
		case CommandId.SETTINGS_SCOPE_TOGGLE:
		case CommandId.SETTINGS_RESET:
		case CommandId.SETTINGS_VALUE_DEC:
		case CommandId.SETTINGS_VALUE_INC:
		case CommandId.BROWSER_PARENT:
		case CommandId.ZOOM_RESET:
			return true;
		case CommandId.CLOSE_CARD:
		case CommandId.TOGGLE_CARD:
		case CommandId.RENAME_CARD:
		case CommandId.DUPLICATE_CARD:
		case CommandId.COPY_PATH:
		case CommandId.DELETE_CARD:
		case CommandId.OPEN_CONTEXT_MENU:
		case CommandId.MINIMAP_FOCUS:
		case CommandId.ZOOM_FIT:
			return has_project;
		case CommandId.TOGGLE_PREVIEW:
			return has_buffer;
		case CommandId.AI_INLINE_TRIGGER:
		case CommandId.AI_INLINE_ACCEPT:
		case CommandId.AI_INLINE_ACCEPT_WORD:
		case CommandId.AI_INLINE_REJECT:
		case CommandId.AI_QUICK_EXPLAIN:
		case CommandId.AI_QUICK_FIX:
		case CommandId.AI_QUICK_REFACTOR:
		case CommandId.AI_QUICK_ADD_TESTS:
		case CommandId.AI_QUICK_DOCUMENT:
			return has_buffer;
		case CommandId.AI_TOGGLE_PANEL:
		case CommandId.AI_STOP:
		case CommandId.AI_NEW_SESSION:
		case CommandId.AI_RESUME_SESSION:
		case CommandId.AI_CYCLE_MODE:
			return true;
		case CommandId.CHECK_FOR_UPDATES:
			return true;
	}
}