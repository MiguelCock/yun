module yun;

import std::math::geometry;
import std::math::vector;
import yun::accessibility;
import yun::browser;
import yun::canvas;
import yun::card;
import yun::commands;
import yun::config;
import yun::connections;
import yun::console;
import yun::context;
import yun::editor;
import yun::find;
import yun::findbar;
import yun::git;
import yun::input;
import yun::keymap;
import yun::menu;
import yun::palette;
import yun::problems;
import yun::project;
import yun::prompt;
import yun::search;
import yun::settings;
import yun::settings_panel;
import yun::symbols;
import yun::topbar;
import yun::ui;

const uint SEMANTIC_APP_LOCAL_BASE                  = 0xF0000000;
const uint SEMANTIC_APP_ROOT_LOCAL                  = SEMANTIC_APP_LOCAL_BASE;
const uint SEMANTIC_APP_CANVAS_LOCAL                = SEMANTIC_APP_LOCAL_BASE + 10;
const uint SEMANTIC_APP_PALETTE_LIST_LOCAL          = SEMANTIC_APP_LOCAL_BASE + 20;
const uint SEMANTIC_APP_SETTINGS_LIST_LOCAL         = SEMANTIC_APP_LOCAL_BASE + 30;
const uint SEMANTIC_APP_AI_PANEL_LOCAL              = SEMANTIC_APP_LOCAL_BASE + 40;
const uint SEMANTIC_APP_AI_TRANSCRIPT_LOCAL         = SEMANTIC_APP_LOCAL_BASE + 41;
const uint SEMANTIC_APP_AI_PROMPT_LOCAL             = SEMANTIC_APP_LOCAL_BASE + 42;
const uint SEMANTIC_APP_AI_CLOSE_LOCAL              = SEMANTIC_APP_LOCAL_BASE + 43;
const uint SEMANTIC_APP_AI_DIFF_LOCAL               = SEMANTIC_APP_LOCAL_BASE + 44;
const uint SEMANTIC_APP_AI_NEW_TAB_LOCAL            = SEMANTIC_APP_LOCAL_BASE + 45;
const uint SEMANTIC_APP_AI_SEND_LOCAL               = SEMANTIC_APP_LOCAL_BASE + 46;
const uint SEMANTIC_APP_AI_STOP_LOCAL               = SEMANTIC_APP_LOCAL_BASE + 47;
const uint SEMANTIC_APP_AI_RETRY_LOCAL              = SEMANTIC_APP_LOCAL_BASE + 48;
const uint SEMANTIC_APP_AI_ALLOW_ONCE_LOCAL         = SEMANTIC_APP_LOCAL_BASE + 49;
const uint SEMANTIC_APP_AI_ALLOW_SESSION_LOCAL      = SEMANTIC_APP_LOCAL_BASE + 50;
const uint SEMANTIC_APP_AI_DENY_LOCAL               = SEMANTIC_APP_LOCAL_BASE + 51;
const uint SEMANTIC_APP_AI_APPLY_LOCAL              = SEMANTIC_APP_LOCAL_BASE + 52;
const uint SEMANTIC_APP_AI_REJECT_LOCAL             = SEMANTIC_APP_LOCAL_BASE + 53;
const uint SEMANTIC_APP_AI_UNDO_LOCAL               = SEMANTIC_APP_LOCAL_BASE + 54;
const uint SEMANTIC_APP_AI_DIFF_CLOSE_LOCAL         = SEMANTIC_APP_LOCAL_BASE + 55;
const uint SEMANTIC_APP_AI_PERMISSION_LOCAL         = SEMANTIC_APP_LOCAL_BASE + 56;
const uint SEMANTIC_APP_AI_STATUS_LOCAL             = SEMANTIC_APP_LOCAL_BASE + 57;
const uint SEMANTIC_APP_AI_TAB_LOCAL                = SEMANTIC_APP_LOCAL_BASE + 100;
const uint SEMANTIC_APP_AI_CHIP_LOCAL               = SEMANTIC_APP_LOCAL_BASE + 200;
const uint SEMANTIC_APP_AI_CHIP_ADD_LOCAL           = SEMANTIC_APP_LOCAL_BASE + 250;
const uint SEMANTIC_APP_AI_SELECTOR_LOCAL           = SEMANTIC_APP_LOCAL_BASE + 260;
const uint SEMANTIC_APP_AI_POPUP_LOCAL              = SEMANTIC_APP_LOCAL_BASE + 300;
const uint SEMANTIC_APP_AI_POPUP_ROW_LOCAL          = SEMANTIC_APP_LOCAL_BASE + 400;
const uint SEMANTIC_APP_SETTINGS_DROPDOWN_LOCAL     = SEMANTIC_APP_LOCAL_BASE + 600;
const uint SEMANTIC_APP_SETTINGS_DROPDOWN_ROW_LOCAL = SEMANTIC_APP_LOCAL_BASE + 700;
const uint SEMANTIC_APP_PROMPT_LOCAL                = SEMANTIC_APP_LOCAL_BASE + 800;
const uint SEMANTIC_APP_SEARCH_LIST_LOCAL           = SEMANTIC_APP_LOCAL_BASE + 905;
const uint SEMANTIC_APP_SYMBOLS_LIST_LOCAL          = SEMANTIC_APP_LOCAL_BASE + 906;
const uint SEMANTIC_APP_GIT_LIST_LOCAL              = SEMANTIC_APP_LOCAL_BASE + 920;
const uint SEMANTIC_APP_GENERIC_BASE                = SEMANTIC_APP_LOCAL_BASE + 1000;

enum SemanticSurface : int
{
	WORKSPACE,
	BROWSER,
	PALETTE,
	SETTINGS,
	PROBLEMS,
	MENU,
	PROMPT,
	SEARCH,
	SYMBOLS,
	FINDBAR,
	AI,
}

fn ui::WidgetId semantic_app_widget(uint local)
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, local);
}

fn SemanticSurface semantics_active_surface(App* app)
{
	if (!app) return SemanticSurface.WORKSPACE;
	if (app.browser && app.browser.open) return SemanticSurface.BROWSER;
	if (app.palette && app.palette.open) return SemanticSurface.PALETTE;
	if (app.settings_panel && app.settings_panel.open) return SemanticSurface.SETTINGS;
	if (app.problems && app.problems.open) return SemanticSurface.PROBLEMS;
	if (app.definition_menu && app.definition_menu.open) return SemanticSurface.MENU;
	if (app.vim_command && app.vim_command.open) return SemanticSurface.PROMPT;
	if (app.name_prompt && app.name_prompt.open) return SemanticSurface.PROMPT;
	if (semantics_active_menu(app) != null) return SemanticSurface.MENU;
	if (app.search && app.search.open) return SemanticSurface.SEARCH;
	if (app.symbols && app.symbols.open) return SemanticSurface.SYMBOLS;
	if (app.find_bar && app.find_bar.open) return SemanticSurface.FINDBAR;
	if (app.ai_panel && app.ai_panel.visible && app.ai_panel.focused) return SemanticSurface.AI;
	return SemanticSurface.WORKSPACE;
}

fn bool semantics_surface_exclusive(SemanticSurface surface)
{
	return surface != SemanticSurface.WORKSPACE;
}

fn bool semantics_surface_prefix_allowed(SemanticSurface surface, String name)
{
	if (name.len == 0) return false;
	switch (surface)
	{
		case SemanticSurface.PALETTE:
			return name.starts_with("palette");
		case SemanticSurface.PROBLEMS:
			return name.starts_with("problems");
		case SemanticSurface.MENU:
			return name.starts_with("menu");
		case SemanticSurface.SEARCH:
			return name.starts_with("search");
		case SemanticSurface.SYMBOLS:
			return name.starts_with("symbols");
		case SemanticSurface.FINDBAR:
			return name.starts_with("findbar");
		case SemanticSurface.AI:
			return name.starts_with("ai.");
		case SemanticSurface.WORKSPACE:
			return name.starts_with(
				"console"
			) || name.starts_with(
				"git."
			) || name.starts_with(
				"connections"
			) || name.starts_with("explorer") || name.starts_with("canvas.card.") || name.starts_with("topbar");
		case SemanticSurface.SETTINGS:
		case SemanticSurface.BROWSER:
		case SemanticSurface.PROMPT:
			return false;
	}
}

fn String semantic_target_friendly_name(String name)
{
	if (name.compare_to("topbar") == 0) return "Top bar";
	if (name.starts_with("topbar.action.")) return "Top bar action";
	if (name.compare_to("topbar.zoom.out") == 0) return "Zoom out";
	if (name.compare_to("topbar.zoom.pct") == 0) return "Zoom percentage";
	if (name.compare_to("topbar.zoom.in") == 0) return "Zoom in";
	if (name.compare_to("topbar.problems") == 0) return "Problems";
	if (name.compare_to("console") == 0) return "Console";
	if (name.compare_to("console.header") == 0) return "Console header";
	if (name.compare_to("console.run") == 0) return "Run";
	if (name.compare_to("console.kill") == 0) return "Kill";
	if (name.compare_to("console.clear") == 0) return "Clear";
	if (name.compare_to("console.copy") == 0) return "Copy output";
	if (name.compare_to("console.find") == 0) return "Find output";
	if (name.compare_to("console.path") == 0) return "Working directory";
	if (name.compare_to("console.input") == 0) return "Console input";
	if (name.compare_to("console.output") == 0) return "Output";
	if (name.compare_to("console.terminal") == 0) return "Terminal";
	if (name.compare_to("console.resize") == 0) return "Resize console";
	if (name.compare_to("console.new-tab") == 0) return "New console session";
	if (name.starts_with("console.tab.close.")) return "Close session";
	if (name.starts_with("console.tab.")) return "Console session";
	if (name.starts_with("console.row.")) return "Output row";
	if (name.compare_to("git.panel") == 0) return "Source Control";
	if (name.compare_to("git.refresh") == 0) return "Refresh status";
	if (name.compare_to("git.branch") == 0) return "Branch";
	if (name.compare_to("git.branch_modal") == 0) return "Branch picker";
	if (name.compare_to("git.branch.list") == 0) return "Branches";
	if (name.compare_to("git.branch.switch") == 0) return "Switch branch";
	if (name.compare_to("git.branch.new") == 0) return "New branch";
	if (name.compare_to("git.branch.create") == 0) return "Create branch";
	if (name.compare_to("git.branch.cancel") == 0) return "Cancel";
	if (name.compare_to("git.branch.field") == 0) return "Branch name";
	if (name.starts_with("git.branch.row.")) return "Branch";
	if (name.compare_to("git.commit_message") == 0) return "Commit message";
	if (name.compare_to("git.commit") == 0) return "Commit";
	if (name.compare_to("git.amend") == 0) return "Amend commit";
	if (name.compare_to("git.stage_all") == 0) return "Stage all";
	if (name.compare_to("git.unstage_all") == 0) return "Unstage all";
	if (name.compare_to("git.commit_refresh") == 0) return "Refresh changes";
	if (name.compare_to("git.list") == 0) return "Changes";
	if (name.starts_with("git.row.")) return "Changed file";
	if (name.compare_to("git.remote.fetch") == 0) return "Fetch";
	if (name.compare_to("git.remote.pull") == 0) return "Pull";
	if (name.compare_to("git.remote.push") == 0) return "Push";
	if (name.compare_to("git.remote.sync") == 0) return "Sync";
	if (name.compare_to("git.error_modal") == 0) return "Git error";
	if (name.compare_to("git.error_banner") == 0) return "Git error";
	if (name.compare_to("git.confirm_modal") == 0) return "Discard changes";
	if (name.compare_to("git.confirm.discard") == 0) return "Discard";
	if (name.compare_to("git.confirm.cancel") == 0) return "Cancel";
	if (name.compare_to("connections") == 0) return "Connections";
	if (name.compare_to("connections.list") == 0) return "Imported modules";
	if (name.compare_to("connections.detail") == 0) return "Connection details";
	if (name.starts_with("connections.row.")) return "Module";
	if (name.starts_with("connections.detail.")) return "Dependency detail";
	if (name.compare_to("explorer") == 0) return "Explorer";
	if (name.compare_to("explorer.list") == 0) return "Project files";
	if (name.starts_with("explorer.row.")) return "Project entry";
	if (name.compare_to("palette.field") == 0) return "Command search";
	if (name.compare_to("palette.list") == 0) return "Commands";
	if (name.starts_with("palette.row.")) return "Command";
	if (name.compare_to("menu") == 0) return "Menu";
	if (name.starts_with("menu.row.")) return "Menu item";
	if (name.starts_with("menu.swatch.")) return "Color tag";
	if (name.compare_to("search") == 0) return "Search in project";
	if (name.compare_to("search.query") == 0) return "Search query";
	if (name.compare_to("search.replace") == 0) return "Replace with";
	if (name.compare_to("search.case") == 0) return "Match case";
	if (name.compare_to("search.word") == 0) return "Whole word";
	if (name.compare_to("search.list") == 0) return "Search results";
	if (name.starts_with("search.row.")) return "Search match";
	if (name.compare_to("symbols") == 0) return "Go to symbol";
	if (name.compare_to("symbols.field") == 0) return "Symbol search";
	if (name.compare_to("symbols.list") == 0) return "Symbols";
	if (name.starts_with("symbols.row.")) return "Symbol";
	if (name.compare_to("problems") == 0) return "Problems";
	if (name.compare_to("problems.list") == 0) return "Problems list";
	if (name.starts_with("problems.row.")) return "Problem";
	if (name.compare_to("findbar") == 0) return "Find in file";
	if (name.compare_to("findbar.query") == 0) return "Find";
	if (name.compare_to("findbar.replace") == 0) return "Replace";
	if (name.compare_to("findbar.case") == 0) return "Match case";
	if (name.compare_to("findbar.word") == 0) return "Whole word";
	if (name.compare_to("ai.close") == 0) return "Close AI panel";
	return name;
}

fn SemanticRole semantic_target_role(String name)
{
	if (name.compare_to("topbar") == 0) return SemanticRole.TOOLBAR;
	if (name.ends_with(
		".list"
	) || name.compare_to(
		"search.list"
	) == 0 || name.compare_to(
		"symbols.list"
	) == 0 || name.compare_to(
		"problems.list"
	) == 0 || name.compare_to(
		"git.list"
	) == 0 || name.compare_to(
		"connections.list"
	) == 0 || name.compare_to("explorer.list") == 0 || name.compare_to("git.branch.list") == 0)
	{
		return SemanticRole.LIST;
	}
	if (name.ends_with(
		".field"
	) || name.ends_with(
		".query"
	) || name.ends_with(
		".replace"
	) || name.ends_with(
		".input"
	) || name.ends_with(
		".path"
	) || name.ends_with(
		".find"
	) || name.ends_with(
		".message"
	) || name.ends_with(
		".commit_message"
	) || name.compare_to("findbar.query") == 0 || name.compare_to("findbar.replace") == 0)
	{
		return SemanticRole.TEXT_FIELD;
	}
	if (name.ends_with(
		".output"
	) || name.ends_with(".terminal") || name.ends_with(".body") || name.ends_with(".detail"))
	{
		return SemanticRole.DOCUMENT;
	}
	if (name.contains(".row.") || name.contains(".detail.") || name.contains(".tab."))
	{
		return SemanticRole.LIST_ITEM;
	}
	if (name.compare_to(
		"console"
	) == 0 || name.compare_to(
		"console.header"
	) == 0 || name.ends_with(
		".panel"
	) || name.compare_to(
		"connections"
	) == 0 || name.compare_to("explorer") == 0 || name.ends_with("_modal") || name.compare_to("menu") == 0)
	{
		return SemanticRole.PANEL;
	}
	return SemanticRole.BUTTON;
}

fn void semantics_emit_topbar_control(ui::WidgetId id, String key, String name, ui::WidgetId parent, int order)
{
	Rect bounds;
	if (!semantics_target_rect(key, &bounds)) return;
	ui::SemanticOptions options = ui::semantic_node_options(id, ui::SemanticRole.BUTTON, name, bounds);
	options.key = key;
	options.parent = parent;
	options.order = order;
	options.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS;
	(void)ui::semantic_register(options);
}

fn void semantics_collect_topbar(App* app)
{
	Rect bar;
	if (!semantics_target_rect("topbar", &bar)) return;
	ui::WidgetId panel_id     = topbar::topbar_panel_widget();
	ui::SemanticOptions panel = ui::semantic_node_options(panel_id, ui::SemanticRole.TOOLBAR, "Top bar", bar);
	panel.key = "topbar";
	panel.parent = semantic_app_widget(SEMANTIC_APP_ROOT_LOCAL);
	panel.order = 5;
	panel.hint = "Application toolbar";
	panel.actions = 0;
	(void)ui::semantic_register(panel);
	usz count = commands::bar_command_count();
	if (count > 16) count = 16;
	for (usz i = 0; i < count; i++)
	{
		ui::WidgetId id = topbar::topbar_action_widget(i);
		if (ui::semantic_find(id, null)) continue;
		Rect bounds;
		if (!semantics_indexed_target_rect("topbar.action.", (int)i, &bounds)) continue;
		commands::CommandDef def    = commands::bar_command(i);
		ui::SemanticOptions options = ui::semantic_node_options(id, ui::SemanticRole.BUTTON, def.label, bounds);
		char[64] key_buf            = { };
		options.key = ui::semantic_format_index_key("topbar.action.", (int)i, &key_buf[0], 64);
		options.parent = panel_id;
		options.order = 100 + (int)i;
		options.value = def.shortcut;
		options.hint = def.description;
		options.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_FOCUS;
		(void)ui::semantic_register(options);
	}
	semantics_emit_topbar_control(topbar::topbar_zoom_out_widget(), "topbar.zoom.out", "Zoom out", panel_id, 200);
	semantics_emit_topbar_control(
		topbar::topbar_zoom_pct_widget(),
		"topbar.zoom.pct",
		"Zoom percentage",
		panel_id,
		201
	);
	semantics_emit_topbar_control(topbar::topbar_zoom_in_widget(), "topbar.zoom.in", "Zoom in", panel_id, 202);
	semantics_emit_topbar_control(topbar::topbar_count_widget(), "topbar.problems", "Problems", panel_id, 203);
	(void)app;
}

fn void semantics_emit_generic_targets(App* app, SemanticSurface surface)
{
	int count = ui::interaction_target_count();
	for (int i = 0; i < count; i++)
	{
		ui::WidgetId id;
		String name;
		Rect bounds;
		if (!ui::interaction_target_at(i, &id, &name, &bounds)) continue;
		if (id == 0 || !semantics_surface_prefix_allowed(surface, name)) continue;
		if (ui::semantic_find(id, null)) continue;
		if (ui::semantic_key_exists(name)) continue;
		SemanticRole role = semantic_target_role(name);
		uint actions      = ui::semantic_default_actions(role);
		if (role == SemanticRole.LIST || role == SemanticRole.PANEL) actions = 0;
		if (role == SemanticRole.DOCUMENT) actions = 0;
		if (role == SemanticRole.LIST_ITEM && name.contains(".detail."))
		{
			actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_FOCUS;
		}
		ui::SemanticOptions options = ui::semantic_node_options(id, role, semantic_target_friendly_name(name), bounds);
		options.key = name;
		options.actions = actions;
		options.parent = semantic_app_widget(SEMANTIC_APP_ROOT_LOCAL);
		options.order = 4000 + i;
		if (role == SemanticRole.TEXT_FIELD) options.states = ui::SEMANTIC_STATE_EDITABLE;
		if (role == SemanticRole.DOCUMENT) options.states = ui::SEMANTIC_STATE_READ_ONLY | ui::SEMANTIC_STATE_MULTILINE;
		(void)ui::semantic_register(options);
	}
}

fn void semantics_collect_app(App* app)
{
	if (!app) return;
	SemanticSurface surface = semantics_active_surface(app);
	ui::SemanticOptions root = ui::semantic_node_options(
		semantic_app_widget(SEMANTIC_APP_ROOT_LOCAL),
		ui::SemanticRole.ROOT,
		"Yun",
		ui::screen_rect()
	);
	root.key = "app.root";
	root.order = 0;
	root.actions = 0;
	root.states = ui::SEMANTIC_STATE_ACTIVE;
	(void)ui::semantic_register(root);
	if (surface == SemanticSurface.WORKSPACE) semantics_collect_topbar(app);
	semantics_collect_canvas(app, surface);
	if (surface == SemanticSurface.PALETTE) semantics_collect_palette(app);
	if (surface == SemanticSurface.MENU) semantics_collect_menu(app);
	if (surface == SemanticSurface.SETTINGS) semantics_collect_settings(app);
	if (surface == SemanticSurface.AI || (surface == SemanticSurface.WORKSPACE && app.ai_panel && app.ai_panel.visible))
	{
		semantics_collect_ai(app, surface);
	}
	if (surface == SemanticSurface.SEARCH) semantics_collect_search(app);
	if (surface == SemanticSurface.SYMBOLS) semantics_collect_symbols(app);
	if (surface == SemanticSurface.PROBLEMS) semantics_collect_problems(app);
	if (surface == SemanticSurface.FINDBAR) semantics_collect_findbar(app);
	if (surface == SemanticSurface.PROMPT) semantics_collect_prompt(app);
	if (surface == SemanticSurface.WORKSPACE)
	{
		semantics_collect_workspace_panels(app);
	}
	semantics_emit_generic_targets(app, surface);
	ui::semantic_finalize();
	accessibility::accessibility_bridge_sync();
	accessibility::accessibility_bridge_note_focus(ui::interaction_focused());
}

fn void semantics_frame_collect(App* app)
{
	if (!app) return;
	semantics_collect_app(app);
}