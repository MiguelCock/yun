module yun;

import std::math::geometry;
import yun::find;
import yun::findbar;
import yun::problems;
import yun::prompt;
import yun::search;
import yun::symbols;
import yun::ui;

fn void semantics_collect_search(App* app)
{
	if (!app.search || !app.search.open) return;
	search::Search* search   = app.search;
	Rect panel               = search.panel_rect();
	ui::WidgetId panel_id    = search.widget;
	ui::SemanticOptions root = ui::semantic_node_options(panel_id, ui::SemanticRole.DIALOG, "Search in project", panel);
	root.key = "search";
	root.parent = semantic_app_widget(SEMANTIC_APP_ROOT_LOCAL);
	root.order = 230;
	root.states = ui::SEMANTIC_STATE_MODAL | ui::SEMANTIC_STATE_ACTIVE;
	root.actions = 0;
	(void)ui::semantic_register(root);
	semantics_emit_text_field(
		search.query_widget(),
		"search.query",
		"Search query",
		search.query_view(),
		"Text to find across the project",
		search.query_rect(),
		panel_id,
		10,
		true,
		search.field == 0,
		ui::SEMANTIC_ACTION_FOCUS | ui::SEMANTIC_ACTION_SET_VALUE | ui::SEMANTIC_ACTION_PRESS
	);
	if (search.replace_open)
	{
		semantics_emit_text_field(
			search.replace_widget(),
			"search.replace",
			"Replace with",
			search.replacement_view(),
			"Replacement text",
			search.replace_rect(),
			panel_id,
			11,
			true,
			search.field == 1,
			ui::SEMANTIC_ACTION_FOCUS | ui::SEMANTIC_ACTION_SET_VALUE | ui::SEMANTIC_ACTION_PRESS
		);
	}
	Rect case_rect;
	Rect word_rect;
	search.chip_rects(&case_rect, &word_rect);
	ui::WidgetId case_id = search.case_widget();
	ui::SemanticOptions case_option = ui::semantic_node_options(
		case_id,
		ui::SemanticRole.CHECKBOX,
		"Match case",
		case_rect
	);
	case_option.key = "search.case";
	case_option.parent = panel_id;
	case_option.order = 20;
	case_option.states = search.case_sensitive ? ui::SEMANTIC_STATE_TOGGLED | ui::SEMANTIC_STATE_SELECTED : 0;
	case_option.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_TOGGLE
		| ui::SEMANTIC_ACTION_FOCUS;
	(void)ui::semantic_register(case_option);
	ui::SemanticOptions word_option = ui::semantic_node_options(
		search.word_widget(),
		ui::SemanticRole.CHECKBOX,
		"Whole word",
		word_rect
	);
	word_option.key = "search.word";
	word_option.parent = panel_id;
	word_option.order = 21;
	word_option.states = search.whole_word ? ui::SEMANTIC_STATE_TOGGLED | ui::SEMANTIC_STATE_SELECTED : 0;
	word_option.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_TOGGLE
		| ui::SEMANTIC_ACTION_FOCUS;
	(void)ui::semantic_register(word_option);
}

fn void semantics_collect_symbols(App* app)
{
	if (!app.symbols || !app.symbols.open) return;
	symbols::Symbols* symbols = app.symbols;
	Rect panel                = symbols.panel_rect();
	ui::WidgetId panel_id     = symbols.widget;
	ui::SemanticOptions root  = ui::semantic_node_options(panel_id, ui::SemanticRole.DIALOG, "Go to symbol", panel);
	root.key = "symbols";
	root.parent = semantic_app_widget(SEMANTIC_APP_ROOT_LOCAL);
	root.order = 235;
	root.states = ui::SEMANTIC_STATE_MODAL | ui::SEMANTIC_STATE_ACTIVE;
	root.actions = 0;
	(void)ui::semantic_register(root);
	semantics_emit_text_field(
		symbols.field_widget(),
		"symbols.field",
		"Symbol search",
		symbols.query_view(),
		"Filter project symbols",
		symbols.field_rect(),
		panel_id,
		10,
		true,
		true,
		ui::SEMANTIC_ACTION_FOCUS | ui::SEMANTIC_ACTION_SET_VALUE | ui::SEMANTIC_ACTION_PRESS
	);
	ui::ScrollList list = symbols.list_scroll();
	int visible         = list.visible_rows();
	for (int slot = 0; slot < visible; slot++)
	{
		int index = symbols.scroll + slot;
		if (index < 0 || index >= (int)symbols.matches.len()) break;
		symbols::SymbolRef ref  = symbols.matches.get((sz)index);
		symbols::Symbol* symbol = symbols.symbol_of(ref);
		if (symbol == null) continue;
		ui::SemanticOptions item = ui::semantic_node_options(
			symbols.row_widget(index),
			ui::SemanticRole.LIST_ITEM,
			symbol.name,
			list.row_rect(index)
		);
		item.key = "symbols.row.";
		item.parent = panel_id;
		item.order = 20 + index;
		item.hint = "Project symbol";
		item.states = index == symbols.selected ? ui::SEMANTIC_STATE_SELECTED | ui::SEMANTIC_STATE_FOCUSED : 0;
		item.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT
			| ui::SEMANTIC_ACTION_FOCUS;
		(void)ui::semantic_register(item);
	}
}

fn void semantics_collect_problems(App* app)
{
	if (!app.problems || !app.problems.open) return;
	problems::Problems* problems = app.problems;
	Rect panel                   = problems.panel_rect();
	ui::WidgetId panel_id        = problems.widget;
	ui::SemanticOptions root     = ui::semantic_node_options(panel_id, ui::SemanticRole.DIALOG, "Problems", panel);
	root.key = "problems";
	root.parent = semantic_app_widget(SEMANTIC_APP_ROOT_LOCAL);
	root.order = 240;
	root.states = ui::SEMANTIC_STATE_MODAL | ui::SEMANTIC_STATE_ACTIVE;
	root.actions = 0;
	(void)ui::semantic_register(root);
	int visible = problems.max_visible_rows();
	for (int slot = 0; slot < visible; slot++)
	{
		int index = problems.scroll + slot;
		if (index < 0 || index >= (int)problems.rows.len()) break;
		problems::ProblemRow row = problems.rows.get((sz)index);
		if (row.header) continue;
		problems::ProblemEntry* entry = problems.entry_at(row.entry);
		if (entry == null) continue;
		Rect row_rect = problems.row_hit_rect(index);
		if (row_rect.width <= 0.0f) continue;
		ui::SemanticOptions item = ui::semantic_node_options(
			problems.row_widget(index),
			ui::SemanticRole.LIST_ITEM,
			entry.message,
			row_rect
		);
		item.parent = panel_id;
		item.order = 20 + index;
		item.value = entry.path;
		item.hint = entry.severity == 1 ? "Error" : (entry.severity == 2 ? "Warning" : "Diagnostic");
		if (entry.severity == 1) item.states |= ui::SEMANTIC_STATE_INVALID;
		if (index == problems.selected) item.states |= ui::SEMANTIC_STATE_SELECTED | ui::SEMANTIC_STATE_FOCUSED;
		item.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT
			| ui::SEMANTIC_ACTION_FOCUS;
		(void)ui::semantic_register(item);
	}
}

fn void semantics_collect_findbar(App* app)
{
	if (!app.find_bar || !app.find_bar.open) return;
	findbar::FindBar* bar = app.find_bar;
	Rect bar_rect;
	if (!semantics_target_rect("findbar", &bar_rect)) return;
	ui::WidgetId panel_id    = bar.widget;
	ui::SemanticOptions root = ui::semantic_node_options(panel_id, ui::SemanticRole.DIALOG, "Find in file", bar_rect);
	root.key = "findbar";
	root.parent = semantic_app_widget(SEMANTIC_APP_ROOT_LOCAL);
	root.order = 245;
	root.states = ui::SEMANTIC_STATE_MODAL | ui::SEMANTIC_STATE_ACTIVE;
	root.actions = 0;
	(void)ui::semantic_register(root);
	Rect rect;
	if (semantics_target_rect("findbar.query", &rect))
	{
		semantics_emit_text_field(
			bar.query_widget(),
			"findbar.query",
			"Find",
			bar.query_view(),
			"Find in focused file",
			rect,
			panel_id,
			10,
			true,
			bar.field == find::FindField.QUERY,
			ui::SEMANTIC_ACTION_FOCUS | ui::SEMANTIC_ACTION_SET_VALUE | ui::SEMANTIC_ACTION_PRESS
		);
	}
	if (semantics_target_rect("findbar.replace", &rect))
	{
		semantics_emit_text_field(
			bar.replace_widget(),
			"findbar.replace",
			"Replace",
			bar.replace_view(),
			"Replace with",
			rect,
			panel_id,
			11,
			true,
			bar.field == find::FindField.REPLACE,
			ui::SEMANTIC_ACTION_FOCUS | ui::SEMANTIC_ACTION_SET_VALUE | ui::SEMANTIC_ACTION_PRESS
		);
	}
	if (semantics_target_rect("findbar.word", &rect))
	{
		ui::SemanticOptions word = ui::semantic_node_options(
			bar.word_widget(),
			ui::SemanticRole.CHECKBOX,
			"Whole word",
			rect
		);
		word.key = "findbar.word";
		word.parent = panel_id;
		word.order = 20;
		word.states = bar.whole_word ? ui::SEMANTIC_STATE_TOGGLED | ui::SEMANTIC_STATE_SELECTED : 0;
		word.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_TOGGLE
			| ui::SEMANTIC_ACTION_FOCUS;
		(void)ui::semantic_register(word);
	}
	if (semantics_target_rect("findbar.case", &rect))
	{
		ui::SemanticOptions match_case = ui::semantic_node_options(
			bar.case_widget(),
			ui::SemanticRole.CHECKBOX,
			"Match case",
			rect
		);
		match_case.key = "findbar.case";
		match_case.parent = panel_id;
		match_case.order = 21;
		match_case.states = bar.case_sensitive ? ui::SEMANTIC_STATE_TOGGLED | ui::SEMANTIC_STATE_SELECTED : 0;
		match_case.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_TOGGLE
			| ui::SEMANTIC_ACTION_FOCUS;
		(void)ui::semantic_register(match_case);
	}
}

fn void semantics_collect_prompt(App* app)
{
	if (!app.name_prompt || !app.name_prompt.open) return;
	prompt::Prompt* prompt = app.name_prompt;
	Rect content           = ui::screen_rect();
	Rect dialog = {
		.x = content.x + (content.width - 420.0f) * 0.5f,
		.y = content.y + 120.0f,
		.width = 420.0f,
		.height = 96.0f,
	};
	ui::WidgetId panel_id    = semantic_app_widget(SEMANTIC_APP_PROMPT_LOCAL);
	ui::SemanticOptions root = ui::semantic_node_options(panel_id, ui::SemanticRole.DIALOG, prompt.title, dialog);
	root.key = "prompt";
	root.parent = semantic_app_widget(SEMANTIC_APP_ROOT_LOCAL);
	root.order = 250;
	root.states = ui::SEMANTIC_STATE_MODAL | ui::SEMANTIC_STATE_ACTIVE;
	root.actions = 0;
	(void)ui::semantic_register(root);
	Rect field_rect = {
		.x = dialog.x + 12.0f,
		.y = dialog.y + 42.0f,
		.width = dialog.width - 24.0f,
		.height = 32.0f,
	};
	semantics_emit_text_field(
		semantic_app_widget(SEMANTIC_APP_PROMPT_LOCAL + 1),
		"prompt.field",
		prompt.title,
		prompt.text_view(),
		"Enter a name",
		field_rect,
		panel_id,
		10,
		true,
		true,
		ui::SEMANTIC_ACTION_FOCUS | ui::SEMANTIC_ACTION_SET_VALUE | ui::SEMANTIC_ACTION_PRESS
	);
}