module yun;

import std::math::geometry;
import yun::console;
import yun::ui;

fn void semantics_collect_console(App* app)
{
	if (!app.console_manager || !app.console_manager.visible || !app.console_panel || !app.console) return;
	console::ConsolePanel* panel = app.console_panel;
	console::Console* console    = app.console;
	ui::WidgetId panel_id        = console::console_panel_widget();
	ui::SemanticOptions root     = ui::semantic_node_options(panel_id, ui::SemanticRole.PANEL, "Console", panel.rect());
	root.key = "console";
	root.parent = semantic_app_widget(SEMANTIC_APP_ROOT_LOCAL);
	root.order = 200;
	root.states = app.ui_mode && *app.ui_mode == UiMode.CONSOLE ? ui::SEMANTIC_STATE_FOCUSED : 0;
	root.actions = 0;
	(void)ui::semantic_register(root);
	String path_value = panel.path_editing ? panel.path_view() : console.cwd;
	semantics_emit_text_field(
		console::console_path_widget(),
		"console.path",
		"Working directory",
		path_value,
		"Current console working directory",
		panel.path_rect(),
		panel_id,
		10,
		panel.path_editing,
		app.ui_mode && *app.ui_mode == UiMode.CONSOLE && panel.path_editing,
		ui::SEMANTIC_ACTION_FOCUS | ui::SEMANTIC_ACTION_SET_VALUE | ui::SEMANTIC_ACTION_PRESS
	);
	if (panel.find_open)
	{
		semantics_emit_text_field(
			console::console_find_widget(),
			"console.find",
			"Find output",
			panel.find_query_view(),
			"Search console output",
			panel.find_rect(),
			panel_id,
			15,
			true,
			app.ui_mode && *app.ui_mode == UiMode.CONSOLE,
			ui::SEMANTIC_ACTION_FOCUS | ui::SEMANTIC_ACTION_SET_VALUE | ui::SEMANTIC_ACTION_PRESS
		);
	}
	if (!console.terminal_active)
	{
		semantics_emit_text_field(
			console::console_input_widget(),
			"console.input",
			"Console input",
			console.input.text_view(),
			"Run a command",
			panel.input_rect(),
			panel_id,
			30,
			true,
			app.ui_mode && *app.ui_mode == UiMode.CONSOLE,
			ui::SEMANTIC_ACTION_FOCUS | ui::SEMANTIC_ACTION_SET_VALUE | ui::SEMANTIC_ACTION_PRESS
		);
		String output_value = "";
		@pool()
		{
			sz count = console.buffer.line_count();
			if (count > 0)
			{
				console::ConsoleLine* line = console.buffer.line_at(count - 1);
				if (line != null && line.text.len > 0) output_value = line.text.copy(tmem);
			}
		};
		ui::SemanticOptions output = ui::semantic_node_options(
			console::console_output_widget(),
			ui::SemanticRole.DOCUMENT,
			"Output",
			panel.output_rect()
		);
		output.key = "console.output";
		output.parent = panel_id;
		output.order = 20;
		output.value = output_value;
		output.hint = "Console output";
		output.states = ui::SEMANTIC_STATE_READ_ONLY | ui::SEMANTIC_STATE_MULTILINE;
		output.actions = output_value.len > 0 ? ui::SEMANTIC_ACTION_COPY : 0;
		(void)ui::semantic_register(output);
		return;
	}
	String terminal_value = "";
	@pool()
	{
		int lines = console.terminal.logical_line_count();
		if (lines > 0) terminal_value = console.terminal.line_text_copy(tmem, lines - 1);
	};
	ui::SemanticOptions terminal = ui::semantic_node_options(
		console::console_terminal_widget(),
		ui::SemanticRole.DOCUMENT,
		"Terminal",
		panel.terminal_rect()
	);
	terminal.key = "console.terminal";
	terminal.parent = panel_id;
	terminal.order = 20;
	terminal.value = terminal_value;
	terminal.hint = "Interactive terminal";
	terminal.states = ui::SEMANTIC_STATE_READ_ONLY | ui::SEMANTIC_STATE_MULTILINE;
	terminal.actions = terminal_value.len > 0 ? ui::SEMANTIC_ACTION_COPY : 0;
	(void)ui::semantic_register(terminal);
}

fn void semantics_collect_git(App* app)
{
	if (!app.git_panel || !app.git_panel.visible || !app.git || !app.canvas) return;
	git::Panel* panel = app.git_panel;
	Rect panel_rect;
	if (!semantics_target_rect("git.panel", &panel_rect))
	{
		panel_rect = panel.rect(app.canvas);
	}
	ui::WidgetId panel_id = git::git_panel_widget();
	bool modal            = panel.branch_open || panel.error_open || panel.confirm_open;
	ui::SemanticOptions root = ui::semantic_node_options(
		panel_id,
		ui::SemanticRole.PANEL,
		"Source Control",
		panel_rect
	);
	root.key = "git.panel";
	root.parent = semantic_app_widget(SEMANTIC_APP_ROOT_LOCAL);
	root.order = 210;
	root.states = app.ui_mode && *app.ui_mode == UiMode.SCM ? ui::SEMANTIC_STATE_FOCUSED : 0;
	if (modal) root.states |= ui::SEMANTIC_STATE_INERT;
	root.actions = 0;
	(void)ui::semantic_register(root);
	if (modal)
	{
		String modal_key  = "";
		String modal_name = "";
		if (panel.branch_open)
		{
			modal_key = "git.branch_modal";
			modal_name = "Branch picker";
		}
		else if (panel.error_open)
		{
			modal_key = "git.error_modal";
			modal_name = "Git error";
		}
		else
		{
			modal_key = "git.confirm_modal";
			modal_name = "Discard changes";
		}
		Rect modal_rect;
		if (semantics_target_rect(modal_key, &modal_rect))
		{
			ui::WidgetId modal_id = panel.branch_open
				? git::git_branch_modal_widget()
				: (panel.error_open ? git::git_error_modal_widget() : git::git_confirm_modal_widget());
			ui::SemanticOptions dialog = ui::semantic_node_options(
				modal_id,
				ui::SemanticRole.DIALOG,
				modal_name,
				modal_rect
			);
			dialog.key = modal_key;
			dialog.parent = semantic_app_widget(SEMANTIC_APP_ROOT_LOCAL);
			dialog.order = 220;
			dialog.states = ui::SEMANTIC_STATE_MODAL | ui::SEMANTIC_STATE_ACTIVE;
			if (panel.error_open && app.git.error.message.len > 0)
			{
				dialog.value = app.git.error.message;
				dialog.states |= ui::SEMANTIC_STATE_INVALID;
			}
			dialog.actions = 0;
			(void)ui::semantic_register(dialog);
			if (panel.branch_open && panel.branch_create)
			{
				Rect field_rect;
				if (semantics_target_rect("git.branch.field", &field_rect))
				{
					semantics_emit_text_field(
						git::git_branch_field_widget(),
						"git.branch.field",
						"Branch name",
						panel.branch_input_view(),
						"New branch name",
						field_rect,
						modal_id,
						10,
						true,
						true,
						ui::SEMANTIC_ACTION_FOCUS | ui::SEMANTIC_ACTION_SET_VALUE
					);
				}
			}
			else if (panel.branch_open)
			{
				int count = (int)app.git.branches.len();
				for (int i = panel.branch_scroll; i < count && i < 64; i++)
				{
					Rect row_rect;
					if (!semantics_indexed_target_rect("git.branch.row.", i, &row_rect)) continue;
					git::GitBranch branch = app.git.branches.get((sz)i);
					ui::SemanticOptions row = ui::semantic_node_options(
						git::git_branch_row_widget(i),
						ui::SemanticRole.LIST_ITEM,
						branch.name,
						row_rect
					);
					row.parent = modal_id;
					row.order = 20 + i;
					row.value = branch.upstream;
					row.states = branch.current ? ui::SEMANTIC_STATE_SELECTED : 0;
					if (i == panel.branch_selected) row.states |= ui::SEMANTIC_STATE_FOCUSED;
					row.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT;
					(void)ui::semantic_register(row);
				}
			}
		}
		return;
	}
	Rect branch_rect;
	if (semantics_target_rect("git.branch", &branch_rect))
	{
		ui::SemanticOptions branch = ui::semantic_node_options(
			git::git_branch_widget(),
			ui::SemanticRole.BUTTON,
			"Branch",
			branch_rect
		);
		branch.key = "git.branch";
		branch.parent = panel_id;
		branch.order = 10;
		if (app.git.has_status) branch.value = app.git.status.branch;
		branch.hint = "Switch or create a branch";
		branch.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_FOCUS;
		(void)ui::semantic_register(branch);
	}
	Rect commit_message;
	if (semantics_target_rect("git.commit_message", &commit_message))
	{
		semantics_emit_text_field(
			git::git_commit_message_widget(),
			"git.commit_message",
			"Commit message",
			panel.message_view(),
			"Describe the commit",
			commit_message,
			panel_id,
			20,
			true,
			panel.commit_focus,
			ui::SEMANTIC_ACTION_FOCUS | ui::SEMANTIC_ACTION_SET_VALUE | ui::SEMANTIC_ACTION_PRESS
		);
	}
	int row_count = (int)panel.rows.len();
	for (int i = 0; i < row_count && i < 120; i++)
	{
		git::PanelRow row = panel.rows.get((sz)i);
		if (!git::row_is_file(row.kind)) continue;
		Rect row_rect;
		if (!semantics_indexed_target_rect("git.row.", i, &row_rect)) continue;
		git::GitEntry* entry = panel.entry_for(app.git, row.entry);
		String path          = entry != null ? entry.path : "";
		ui::SemanticOptions item = ui::semantic_node_options(
			git::git_row_widget(i),
			ui::SemanticRole.LIST_ITEM,
			semantics_basename(path),
			row_rect
		);
		item.parent = panel_id;
		item.order = 40 + i;
		item.value = path;
		item.hint = entry != null && entry.conflicted ? "Conflicted file" : "Changed file";
		item.states = i == panel.selected ? ui::SEMANTIC_STATE_SELECTED | ui::SEMANTIC_STATE_FOCUSED : 0;
		if (entry != null && entry.conflicted) item.states |= ui::SEMANTIC_STATE_INVALID;
		item.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT
			| ui::SEMANTIC_ACTION_FOCUS;
		(void)ui::semantic_register(item);
	}
}