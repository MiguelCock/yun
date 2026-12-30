module yun::commands;

fn String command_name(CommandId id)
{
	switch (id)
	{
		case CommandId.NEW_FILE:
			return "new_file";
		case CommandId.NEW_FOLDER:
			return "new_folder";
		case CommandId.OPEN:
			return "open";
		case CommandId.SAVE:
			return "save";
		case CommandId.SHOW_PALETTE:
			return "show_palette";
		case CommandId.FIND:
			return "find";
		case CommandId.REPLACE:
			return "replace";
		case CommandId.COPY:
			return "copy";
		case CommandId.CUT:
			return "cut";
		case CommandId.PASTE:
			return "paste";
		case CommandId.SELECT_ALL:
			return "select_all";
		case CommandId.PROBLEMS:
			return "problems";
		case CommandId.GO_TO_DEFINITION:
			return "go_to_definition";
		case CommandId.COMPLETE:
			return "complete";
		case CommandId.FORMAT_DOCUMENT:
			return "format_document";
		case CommandId.REFERENCES:
			return "references";
		case CommandId.RENAME_SYMBOL:
			return "rename_symbol";
		case CommandId.CODE_ACTIONS:
			return "code_actions";
		case CommandId.SELECT_THEME:
			return "select_theme";
		case CommandId.SEARCH_PROJECT:
			return "search_project";
		case CommandId.SEARCH_REPLACE_PROJECT:
			return "search_replace_project";
		case CommandId.SYMBOLS_PROJECT:
			return "symbols_project";
		case CommandId.TOGGLE_SETTINGS:
			return "toggle_settings";
		case CommandId.UNDO:
			return "undo";
		case CommandId.REDO:
			return "redo";
		case CommandId.INDENT:
			return "indent";
		case CommandId.OUTDENT:
			return "outdent";
		case CommandId.NEWLINE:
			return "newline";
		case CommandId.DELETE_BACK:
			return "delete_back";
		case CommandId.DELETE_FORWARD:
			return "delete_forward";
		case CommandId.CURSOR_LEFT:
			return "cursor_left";
		case CommandId.CURSOR_RIGHT:
			return "cursor_right";
		case CommandId.CURSOR_UP:
			return "cursor_up";
		case CommandId.CURSOR_DOWN:
			return "cursor_down";
		case CommandId.CURSOR_WORD_LEFT:
			return "cursor_word_left";
		case CommandId.CURSOR_WORD_RIGHT:
			return "cursor_word_right";
		case CommandId.DELETE_WORD_BACK:
			return "delete_word_back";
		case CommandId.DELETE_WORD_FORWARD:
			return "delete_word_forward";
		case CommandId.LINE_START:
			return "line_start";
		case CommandId.LINE_END:
			return "line_end";
		case CommandId.PAGE_UP:
			return "page_up";
		case CommandId.PAGE_DOWN:
			return "page_down";
		case CommandId.DOCUMENT_START:
			return "document_start";
		case CommandId.DOCUMENT_END:
			return "document_end";
		case CommandId.MOVE_LINE_UP:
			return "move_line_up";
		case CommandId.MOVE_LINE_DOWN:
			return "move_line_down";
		case CommandId.DUPLICATE_LINE:
			return "duplicate_line";
		case CommandId.DELETE_LINE:
			return "delete_line";
		case CommandId.TOGGLE_COMMENT:
			return "toggle_comment";
		case CommandId.TOGGLE_BLOCK_COMMENT:
			return "toggle_block_comment";
		case CommandId.TOGGLE_FOLD:
			return "toggle_fold";
		case CommandId.FOLD_ALL:
			return "fold_all";
		case CommandId.UNFOLD_ALL:
			return "unfold_all";
		case CommandId.JOIN_LINES:
			return "join_lines";
		case CommandId.EXIT_EDITOR:
			return "exit_editor";
		case CommandId.COMPLETION_NEXT:
			return "completion_next";
		case CommandId.COMPLETION_PREV:
			return "completion_prev";
		case CommandId.COMPLETION_ACCEPT:
			return "completion_accept";
		case CommandId.COMPLETION_CLOSE:
			return "completion_close";
		case CommandId.PAN_LEFT:
			return "pan_left";
		case CommandId.PAN_RIGHT:
			return "pan_right";
		case CommandId.PAN_UP:
			return "pan_up";
		case CommandId.PAN_DOWN:
			return "pan_down";
		case CommandId.SELECT_LEFT:
			return "select_left";
		case CommandId.SELECT_RIGHT:
			return "select_right";
		case CommandId.SELECT_UP:
			return "select_up";
		case CommandId.SELECT_DOWN:
			return "select_down";
		case CommandId.CYCLE_NEXT:
			return "cycle_next";
		case CommandId.CYCLE_PREV:
			return "cycle_prev";
		case CommandId.ZOOM_IN:
			return "zoom_in";
		case CommandId.ZOOM_OUT:
			return "zoom_out";
		case CommandId.FOCUS_TOP_BAR:
			return "focus_top_bar";
		case CommandId.FOCUS_EDITOR:
			return "focus_editor";
		case CommandId.TOPBAR_LEFT:
			return "topbar_left";
		case CommandId.TOPBAR_RIGHT:
			return "topbar_right";
		case CommandId.TOPBAR_UP:
			return "topbar_up";
		case CommandId.TOPBAR_DOWN:
			return "topbar_down";
		case CommandId.TOPBAR_ACTIVATE:
			return "topbar_activate";
		case CommandId.FOCUS_CANVAS:
			return "focus_canvas";
		case CommandId.OVERLAY_CLOSE:
			return "overlay_close";
		case CommandId.LIST_UP:
			return "list_up";
		case CommandId.LIST_DOWN:
			return "list_down";
		case CommandId.LIST_PAGE_UP:
			return "list_page_up";
		case CommandId.LIST_PAGE_DOWN:
			return "list_page_down";
		case CommandId.LIST_ACCEPT:
			return "list_accept";
		case CommandId.FIND_NEXT:
			return "find_next";
		case CommandId.FIND_PREV:
			return "find_prev";
		case CommandId.FIND_REPLACE:
			return "find_replace";
		case CommandId.FIND_REPLACE_ALL:
			return "find_replace_all";
		case CommandId.FIND_CYCLE_FIELD:
			return "find_cycle_field";
		case CommandId.SEARCH_TOGGLE_CASE:
			return "search_toggle_case";
		case CommandId.SEARCH_TOGGLE_WORD:
			return "search_toggle_word";
		case CommandId.SEARCH_REPLACE:
			return "search_replace";
		case CommandId.SEARCH_REPLACE_ALL:
			return "search_replace_all";
		case CommandId.SETTINGS_SCOPE_TOGGLE:
			return "settings_scope_toggle";
		case CommandId.SETTINGS_RESET:
			return "settings_reset";
		case CommandId.SETTINGS_VALUE_DEC:
			return "settings_value_dec";
		case CommandId.SETTINGS_VALUE_INC:
			return "settings_value_inc";
		case CommandId.BROWSER_PARENT:
			return "browser_parent";
		case CommandId.CLOSE_CARD:
			return "close_card";
		case CommandId.TOGGLE_CARD:
			return "toggle_card";
		case CommandId.RENAME_CARD:
			return "rename_card";
		case CommandId.DUPLICATE_CARD:
			return "duplicate_card";
		case CommandId.COPY_PATH:
			return "copy_path";
		case CommandId.DELETE_CARD:
			return "delete_card";
		case CommandId.OPEN_CONTEXT_MENU:
			return "open_context_menu";
		case CommandId.MINIMAP_FOCUS:
			return "minimap_focus";
		case CommandId.ZOOM_RESET:
			return "zoom_reset";
		case CommandId.ZOOM_FIT:
			return "zoom_fit";
		case CommandId.RELAYOUT:
			return "relayout";
		case CommandId.TOGGLE_PREVIEW:
			return "toggle_preview";
		case CommandId.LEAVE_FOLDER:
			return "leave_folder";
		case CommandId.CYCLE_FOCUS:
			return "cycle_focus";
		case CommandId.MINIMIZE_CARD:
			return "minimize_card";
		case CommandId.TOGGLE_FOCUS_MODE:
			return "toggle_focus_mode";
		case CommandId.TOGGLE_CONSOLE:
			return "toggle_console";
		case CommandId.TOGGLE_SCM:
			return "toggle_scm";
		case CommandId.CONSOLE_RUN:
			return "console_run";
		case CommandId.CONSOLE_HISTORY_PREV:
			return "console_history_prev";
		case CommandId.CONSOLE_HISTORY_NEXT:
			return "console_history_next";
		case CommandId.CONSOLE_CLEAR:
			return "console_clear";
		case CommandId.CONSOLE_KILL:
			return "console_kill";
		case CommandId.CONSOLE_COPY:
			return "console_copy";
		case CommandId.CONSOLE_FIND:
			return "console_find";
		case CommandId.CONSOLE_PASTE:
			return "console_paste";
		case CommandId.CONSOLE_SCROLL_UP:
			return "console_scroll_up";
		case CommandId.CONSOLE_SCROLL_DOWN:
			return "console_scroll_down";
		case CommandId.CONSOLE_LEAVE_FOCUS:
			return "console_leave_focus";
		case CommandId.CONSOLE_NEW_SESSION:
			return "console_new_session";
		case CommandId.CONSOLE_CLOSE_SESSION:
			return "console_close_session";
		case CommandId.CONSOLE_NEXT_SESSION:
			return "console_next_session";
		case CommandId.CONSOLE_PREV_SESSION:
			return "console_prev_session";
		case CommandId.CONSOLE_RUN_PROFILE:
			return "console_run_profile";
		case CommandId.CONSOLE_WORD_LEFT:
			return "console_word_left";
		case CommandId.CONSOLE_WORD_RIGHT:
			return "console_word_right";
		case CommandId.CONSOLE_DELETE_WORD_BACK:
			return "console_delete_word_back";
		case CommandId.CONSOLE_DELETE_WORD_FORWARD:
			return "console_delete_word_forward";
		case CommandId.CONSOLE_FOCUS_PATH:
			return "console_focus_path";
		case CommandId.TOGGLE_CONNECTIONS:
			return "toggle_connections";
		case CommandId.TOGGLE_EXPLORER:
			return "toggle_explorer";
		case CommandId.TOGGLE_ARROWS_OVERLAY:
			return "toggle_arrows_overlay";
		case CommandId.PROJECT_DATA:
			return "project_data";
		case CommandId.QUIT:
			return "quit";
		case CommandId.AI_INLINE_TRIGGER:
			return "ai_inline_trigger";
		case CommandId.AI_INLINE_ACCEPT:
			return "ai_inline_accept";
		case CommandId.AI_INLINE_ACCEPT_WORD:
			return "ai_inline_accept_word";
		case CommandId.AI_INLINE_REJECT:
			return "ai_inline_reject";
		case CommandId.AI_TOGGLE_PANEL:
			return "ai_toggle_panel";
		case CommandId.AI_STOP:
			return "ai_stop";
		case CommandId.AI_NEW_SESSION:
			return "ai_new_session";
		case CommandId.AI_RESUME_SESSION:
			return "ai_resume_session";
		case CommandId.AI_CYCLE_MODE:
			return "ai_cycle_mode";
		case CommandId.AI_QUICK_EXPLAIN:
			return "ai_quick_explain";
		case CommandId.AI_QUICK_FIX:
			return "ai_quick_fix";
		case CommandId.AI_QUICK_REFACTOR:
			return "ai_quick_refactor";
		case CommandId.AI_QUICK_ADD_TESTS:
			return "ai_quick_add_tests";
		case CommandId.AI_QUICK_DOCUMENT:
			return "ai_quick_document";
		case CommandId.CHECK_FOR_UPDATES:
			return "check_for_updates";
	}
}

fn int command_from_name(String name)
{
	for (usz i = 0; i < command_count(); i++)
	{
		if (command_name((CommandId)i).compare_to(name) == 0) return (int)i;
	}
	return -1;
}

fn char lower_ascii(char c)
{
	if (c >= 'A' && c <= 'Z') return (char)(c + 32);
	return c;
}

fn int fuzzy_match(String haystack, String needle, usz[] positions)
{
	if (needle.len == 0) return 0;
	if (needle.len > positions.len) return -1;

	usz at    =  0;
	int score =  0;
	sz prev   = -1;
	for (usz n = 0; n < needle.len; n++)
	{
		char want  = lower_ascii(needle[n]);
		bool found = false;
		while (at < haystack.len)
		{
			char c = lower_ascii(haystack[at]);
			if (c == want)
			{
				positions[n] = at;
				score += 1;
				if (prev >= 0 && (usz)(prev + 1) == at)
				{
					score += 8;
				}
				else if (at == 0 || haystack[at - 1] == ' ' || haystack[at - 1] == '_' || haystack[at - 1] == '-'
					|| haystack[at - 1] == '/')
				{
					score += 12;
				}
				prev = (sz)at;
				at++;
				found = true;
				break;
			}
			at++;
		}
		if (!found) return -1;
	}
	return score;
}