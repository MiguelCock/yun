module yun::ui;

const uint COMPONENT_STATE_REST     = 1;
const uint COMPONENT_STATE_HOVER    = 2;
const uint COMPONENT_STATE_PRESSED  = 4;
const uint COMPONENT_STATE_FOCUSED  = 8;
const uint COMPONENT_STATE_SELECTED = 16;
const uint COMPONENT_STATE_TOGGLED  = 32;
const uint COMPONENT_STATE_DISABLED = 64;
const uint COMPONENT_STATE_DRAG     = 128;
const uint COMPONENT_STATE_ERROR    = 256;
const uint COMPONENT_STATE_LOADING  = 512;
const uint COMPONENT_STATES_BASE    = COMPONENT_STATE_REST | COMPONENT_STATE_HOVER | COMPONENT_STATE_PRESSED
	| COMPONENT_STATE_FOCUSED
	| COMPONENT_STATE_DISABLED;
const uint COMPONENT_STATES_ALL     = COMPONENT_STATES_BASE | COMPONENT_STATE_SELECTED | COMPONENT_STATE_TOGGLED
	| COMPONENT_STATE_DRAG
	| COMPONENT_STATE_ERROR
	| COMPONENT_STATE_LOADING;

enum ComponentKind : int
{
	BUTTON,
	ICON_BUTTON,
	CHIP,
	TOGGLE,
	LIST_ROW,
	TAB,
	CHOOSER_ROW,
	MENU_ITEM,
	TEXT_FIELD,
	TOOLTIP,
	SCROLL_AREA,
	EMPTY_STATE,
	LOADING_STATE,
	ERROR_STATE,
	DIALOG,
	COUNT,
}

struct ComponentDescriptor
{
	ComponentKind kind;
	String name;
	InteractionLayer layer;
	bool focusable;
	bool togglable;
	bool editable;
	bool scrollable;
	uint states;
	float min_height;
}

const ComponentDescriptor[] COMPONENT_DESCRIPTORS = {
	{
		.kind = ComponentKind.BUTTON,
		.name = "button",
		.layer = InteractionLayer.PANEL,
		.focusable = true,
		.states = COMPONENT_STATES_ALL,
		.min_height = 24.0f,
	},
	{
		.kind = ComponentKind.ICON_BUTTON,
		.name = "icon-button",
		.layer = InteractionLayer.PANEL,
		.focusable = true,
		.states = COMPONENT_STATES_ALL,
		.min_height = 24.0f,
	},
	{
		.kind = ComponentKind.CHIP,
		.name = "chip",
		.layer = InteractionLayer.PANEL,
		.focusable = true,
		.togglable = true,
		.states = COMPONENT_STATES_ALL,
		.min_height = 22.0f,
	},
	{
		.kind = ComponentKind.TOGGLE,
		.name = "toggle",
		.layer = InteractionLayer.PANEL,
		.focusable = true,
		.togglable = true,
		.states = COMPONENT_STATES_ALL,
		.min_height = 22.0f,
	},
	{
		.kind = ComponentKind.LIST_ROW,
		.name = "list-row",
		.layer = InteractionLayer.PANEL,
		.focusable = true,
		.states = COMPONENT_STATES_ALL,
		.min_height = 24.0f,
	},
	{
		.kind = ComponentKind.TAB,
		.name = "tab",
		.layer = InteractionLayer.PANEL,
		.focusable = true,
		.states = COMPONENT_STATES_ALL,
		.min_height = 24.0f,
	},
	{
		.kind = ComponentKind.CHOOSER_ROW,
		.name = "chooser-row",
		.layer = InteractionLayer.POPUP,
		.focusable = true,
		.editable = true,
		.states = COMPONENT_STATES_ALL,
		.min_height = 24.0f,
	},
	{
		.kind = ComponentKind.MENU_ITEM,
		.name = "menu-item",
		.layer = InteractionLayer.POPUP,
		.focusable = true,
		.states = COMPONENT_STATES_ALL,
		.min_height = 24.0f,
	},
	{
		.kind = ComponentKind.TEXT_FIELD,
		.name = "text-field",
		.layer = InteractionLayer.PANEL,
		.focusable = true,
		.editable = true,
		.states = COMPONENT_STATES_BASE | COMPONENT_STATE_SELECTED | COMPONENT_STATE_ERROR | COMPONENT_STATE_LOADING,
		.min_height = 28.0f,
	},
	{
		.kind = ComponentKind.TOOLTIP,
		.name = "tooltip",
		.layer = InteractionLayer.TOOLTIP,
		.states = COMPONENT_STATE_REST,
		.min_height = 20.0f,
	},
	{
		.kind = ComponentKind.SCROLL_AREA,
		.name = "scroll-area",
		.layer = InteractionLayer.PANEL,
		.scrollable = true,
		.states = COMPONENT_STATE_REST,
		.min_height = 0.0f,
	},
	{
		.kind = ComponentKind.EMPTY_STATE,
		.name = "empty-state",
		.layer = InteractionLayer.PANEL,
		.states = COMPONENT_STATE_REST,
		.min_height = 0.0f,
	},
	{
		.kind = ComponentKind.LOADING_STATE,
		.name = "loading-state",
		.layer = InteractionLayer.PANEL,
		.states = COMPONENT_STATE_LOADING,
		.min_height = 0.0f,
	},
	{
		.kind = ComponentKind.ERROR_STATE,
		.name = "error-state",
		.layer = InteractionLayer.PANEL,
		.states = COMPONENT_STATE_ERROR,
		.min_height = 0.0f,
	},
	{
		.kind = ComponentKind.DIALOG,
		.name = "dialog",
		.layer = InteractionLayer.OVERLAY,
		.focusable = true,
		.states = COMPONENT_STATE_REST,
		.min_height = 0.0f,
	},
};

fn ComponentDescriptor component_descriptor(ComponentKind kind)
{
	for (usz i = 0; i < COMPONENT_DESCRIPTORS.len; i++)
	{
		if (COMPONENT_DESCRIPTORS[i].kind == kind) return COMPONENT_DESCRIPTORS[i];
	}
	return COMPONENT_DESCRIPTORS[0];
}

fn bool component_kind_by_name(String name, ComponentKind* out_kind)
{
	for (usz i = 0; i < COMPONENT_DESCRIPTORS.len; i++)
	{
		if (COMPONENT_DESCRIPTORS[i].name.compare_to(name) == 0)
		{
			if (out_kind != null) *out_kind = COMPONENT_DESCRIPTORS[i].kind;
			return true;
		}
	}
	return false;
}

fn int component_descriptor_count()
{
	return (int)COMPONENT_DESCRIPTORS.len;
}