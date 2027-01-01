module yun::ui;

import std::math::geometry;

const int SEMANTIC_MAX_NODES   = 384;
const int SEMANTIC_MAX_PENDING = 32;
const int SEMANTIC_KEY_MAX     = 64;
const int SEMANTIC_NAME_MAX    = 128;
const int SEMANTIC_VALUE_MAX   = 192;
const int SEMANTIC_HINT_MAX    = 128;

enum SemanticRole : int
{
	NONE,
	ROOT,
	PANEL,
	DIALOG,
	LIST,
	LIST_ITEM,
	BUTTON,
	CHECKBOX,
	TOGGLE,
	SLIDER,
	TAB,
	TAB_LIST,
	MENU,
	MENU_ITEM,
	TEXT_FIELD,
	TEXT,
	DOCUMENT,
	CARD,
	FOLDER,
	EDITOR,
	CANVAS,
	TOOLBAR,
	STATUS,
	TREE,
	TREE_ITEM,
	SCROLL_AREA,
	SEPARATOR,
	COUNT,
}

const uint SEMANTIC_STATE_FOCUSED   = 1 << 0;
const uint SEMANTIC_STATE_HOVERED   = 1 << 1;
const uint SEMANTIC_STATE_PRESSED   = 1 << 2;
const uint SEMANTIC_STATE_SELECTED  = 1 << 3;
const uint SEMANTIC_STATE_TOGGLED   = 1 << 4;
const uint SEMANTIC_STATE_DISABLED  = 1 << 5;
const uint SEMANTIC_STATE_EXPANDED  = 1 << 6;
const uint SEMANTIC_STATE_EDITABLE  = 1 << 7;
const uint SEMANTIC_STATE_MULTILINE = 1 << 8;
const uint SEMANTIC_STATE_REQUIRED  = 1 << 9;
const uint SEMANTIC_STATE_INVALID   = 1 << 10;
const uint SEMANTIC_STATE_LOADING   = 1 << 11;
const uint SEMANTIC_STATE_READ_ONLY = 1 << 12;
const uint SEMANTIC_STATE_MODAL     = 1 << 13;
const uint SEMANTIC_STATE_INERT     = 1 << 14;
const uint SEMANTIC_STATE_HIDDEN    = 1 << 15;
const uint SEMANTIC_STATE_ACTIVE    = 1 << 16;
const uint SEMANTIC_STATE_DRAGGING  = 1 << 17;

const uint SEMANTIC_ACTION_ACTIVATE  = 1 << 0;
const uint SEMANTIC_ACTION_PRESS     = 1 << 1;
const uint SEMANTIC_ACTION_TOGGLE    = 1 << 2;
const uint SEMANTIC_ACTION_FOCUS     = 1 << 3;
const uint SEMANTIC_ACTION_COPY      = 1 << 4;
const uint SEMANTIC_ACTION_SELECT    = 1 << 5;
const uint SEMANTIC_ACTION_EXPAND    = 1 << 6;
const uint SEMANTIC_ACTION_COLLAPSE  = 1 << 7;
const uint SEMANTIC_ACTION_SET_VALUE = 1 << 8;
const uint SEMANTIC_ACTION_DISMISS   = 1 << 9;

const uint SEMANTIC_ACTIONS_ALL = SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_PRESS | SEMANTIC_ACTION_TOGGLE
	| SEMANTIC_ACTION_FOCUS
	| SEMANTIC_ACTION_COPY
	| SEMANTIC_ACTION_SELECT
	| SEMANTIC_ACTION_EXPAND
	| SEMANTIC_ACTION_COLLAPSE
	| SEMANTIC_ACTION_SET_VALUE
	| SEMANTIC_ACTION_DISMISS;

struct SemanticOptions
{
	WidgetId id;
	WidgetId parent;
	WidgetId label_for;
	WidgetId controls;
	int order;
	SemanticRole role;
	uint states;
	uint actions;
	bool default_actions;
	Rect bounds;
	bool world_space;
	String key;
	String name;
	String value;
	String hint;
}

struct SemanticNode
{
	bool active;
	WidgetId id;
	WidgetId scope;
	WidgetId parent;
	WidgetId label_for;
	WidgetId controls;
	int order;
	SemanticRole role;
	uint states;
	uint actions;
	bool derived_inert;
	Rect bounds;
	bool world_space;
	char[SEMANTIC_KEY_MAX] key;
	int key_len;
	char[SEMANTIC_NAME_MAX] name;
	int name_len;
	char[SEMANTIC_VALUE_MAX] value;
	int value_len;
	char[SEMANTIC_HINT_MAX] hint;
	int hint_len;
}

struct SemanticPendingAction
{
	WidgetId id;
	uint action;
	ulong revision;
	ulong frame;
	char[SEMANTIC_KEY_MAX] key;
	int key_len;
}

SemanticNode[SEMANTIC_MAX_NODES] g_semantic_nodes;
int g_semantic_count;
SemanticPendingAction[SEMANTIC_MAX_PENDING] g_semantic_pending;
int g_semantic_pending_count;
ulong g_semantic_frame;

fn SemanticOptions semantic_node_options(WidgetId id, SemanticRole role, String name, Rect bounds)
{
	return {
		.id = id,
		.role = role,
		.name = name,
		.bounds = bounds,
	};
}

fn String semantic_role_name(SemanticRole role)
{
	switch (role)
	{
		case SemanticRole.NONE:
			return "none";
		case SemanticRole.ROOT:
			return "root";
		case SemanticRole.PANEL:
			return "panel";
		case SemanticRole.DIALOG:
			return "dialog";
		case SemanticRole.LIST:
			return "list";
		case SemanticRole.LIST_ITEM:
			return "list_item";
		case SemanticRole.BUTTON:
			return "button";
		case SemanticRole.CHECKBOX:
			return "checkbox";
		case SemanticRole.TOGGLE:
			return "toggle";
		case SemanticRole.SLIDER:
			return "slider";
		case SemanticRole.TAB:
			return "tab";
		case SemanticRole.TAB_LIST:
			return "tab_list";
		case SemanticRole.MENU:
			return "menu";
		case SemanticRole.MENU_ITEM:
			return "menu_item";
		case SemanticRole.TEXT_FIELD:
			return "text_field";
		case SemanticRole.TEXT:
			return "text";
		case SemanticRole.DOCUMENT:
			return "document";
		case SemanticRole.CARD:
			return "card";
		case SemanticRole.FOLDER:
			return "folder";
		case SemanticRole.EDITOR:
			return "editor";
		case SemanticRole.CANVAS:
			return "canvas";
		case SemanticRole.TOOLBAR:
			return "toolbar";
		case SemanticRole.STATUS:
			return "status";
		case SemanticRole.TREE:
			return "tree";
		case SemanticRole.TREE_ITEM:
			return "tree_item";
		case SemanticRole.SCROLL_AREA:
			return "scroll_area";
		case SemanticRole.SEPARATOR:
			return "separator";
		case SemanticRole.COUNT:
			return "none";
	}
}

fn SemanticRole semantic_role_from_name(String name)
{
	for (int i = 1; i < (int)SemanticRole.COUNT; i++)
	{
		if (semantic_role_name((SemanticRole)i).compare_to(name) == 0) return (SemanticRole)i;
	}
	return SemanticRole.NONE;
}

fn String semantic_action_name(uint action)
{
	if (action == SEMANTIC_ACTION_ACTIVATE) return "activate";
	if (action == SEMANTIC_ACTION_PRESS) return "press";
	if (action == SEMANTIC_ACTION_TOGGLE) return "toggle";
	if (action == SEMANTIC_ACTION_FOCUS) return "focus";
	if (action == SEMANTIC_ACTION_COPY) return "copy";
	if (action == SEMANTIC_ACTION_SELECT) return "select";
	if (action == SEMANTIC_ACTION_EXPAND) return "expand";
	if (action == SEMANTIC_ACTION_COLLAPSE) return "collapse";
	if (action == SEMANTIC_ACTION_SET_VALUE) return "set_value";
	if (action == SEMANTIC_ACTION_DISMISS) return "dismiss";
	return "";
}

fn uint semantic_action_from_name(String name)
{
	if (name.compare_to("activate") == 0) return SEMANTIC_ACTION_ACTIVATE;
	if (name.compare_to("press") == 0) return SEMANTIC_ACTION_PRESS;
	if (name.compare_to("toggle") == 0) return SEMANTIC_ACTION_TOGGLE;
	if (name.compare_to("focus") == 0) return SEMANTIC_ACTION_FOCUS;
	if (name.compare_to("copy") == 0) return SEMANTIC_ACTION_COPY;
	if (name.compare_to("select") == 0) return SEMANTIC_ACTION_SELECT;
	if (name.compare_to("expand") == 0) return SEMANTIC_ACTION_EXPAND;
	if (name.compare_to("collapse") == 0) return SEMANTIC_ACTION_COLLAPSE;
	if (name.compare_to("set_value") == 0) return SEMANTIC_ACTION_SET_VALUE;
	if (name.compare_to("dismiss") == 0) return SEMANTIC_ACTION_DISMISS;
	return 0;
}

fn uint semantic_default_actions(SemanticRole role)
{
	switch (role)
	{
		case SemanticRole.BUTTON:
			return SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_PRESS | SEMANTIC_ACTION_FOCUS;
		case SemanticRole.CHECKBOX:
		case SemanticRole.TOGGLE:
			return SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_PRESS | SEMANTIC_ACTION_TOGGLE | SEMANTIC_ACTION_FOCUS;
		case SemanticRole.LIST_ITEM:
			return SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_PRESS | SEMANTIC_ACTION_SELECT | SEMANTIC_ACTION_FOCUS;
		case SemanticRole.MENU_ITEM:
			return SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_PRESS | SEMANTIC_ACTION_SELECT | SEMANTIC_ACTION_FOCUS;
		case SemanticRole.TEXT_FIELD:
			return SEMANTIC_ACTION_FOCUS | SEMANTIC_ACTION_SET_VALUE | SEMANTIC_ACTION_PRESS;
		case SemanticRole.TAB:
			return SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_PRESS | SEMANTIC_ACTION_SELECT | SEMANTIC_ACTION_FOCUS;
		case SemanticRole.CARD:
		case SemanticRole.FOLDER:
			return SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_PRESS | SEMANTIC_ACTION_FOCUS;
		case SemanticRole.EDITOR:
			return SEMANTIC_ACTION_FOCUS | SEMANTIC_ACTION_COPY;
		case SemanticRole.DOCUMENT:
		case SemanticRole.TEXT:
			return SEMANTIC_ACTION_FOCUS | SEMANTIC_ACTION_COPY;
		default:
			return 0;
	}
}

fn SemanticRole semantic_component_role(ComponentKind kind)
{
	switch (kind)
	{
		case ComponentKind.BUTTON:
			return SemanticRole.BUTTON;
		case ComponentKind.CHIP:
			return SemanticRole.CHECKBOX;
		case ComponentKind.LIST_ROW:
		case ComponentKind.CHOOSER_ROW:
			return SemanticRole.LIST_ITEM;
		case ComponentKind.MENU_ITEM:
			return SemanticRole.MENU_ITEM;
		case ComponentKind.TEXT_FIELD:
			return SemanticRole.TEXT_FIELD;
		case ComponentKind.COUNT:
			return SemanticRole.NONE;
	}
}

fn uint semantic_component_actions(ComponentKind kind)
{
	switch (kind)
	{
		case ComponentKind.BUTTON:
			return SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_PRESS | SEMANTIC_ACTION_FOCUS;
		case ComponentKind.CHIP:
			return SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_PRESS | SEMANTIC_ACTION_TOGGLE | SEMANTIC_ACTION_FOCUS;
		case ComponentKind.LIST_ROW:
			return SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_PRESS | SEMANTIC_ACTION_SELECT | SEMANTIC_ACTION_FOCUS;
		case ComponentKind.CHOOSER_ROW:
			return SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_PRESS | SEMANTIC_ACTION_SELECT;
		case ComponentKind.MENU_ITEM:
			return SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_PRESS | SEMANTIC_ACTION_SELECT | SEMANTIC_ACTION_FOCUS;
		case ComponentKind.TEXT_FIELD:
			return SEMANTIC_ACTION_FOCUS | SEMANTIC_ACTION_SET_VALUE | SEMANTIC_ACTION_PRESS;
		case ComponentKind.COUNT:
			return 0;
	}
}