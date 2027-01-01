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
	CHIP,
	LIST_ROW,
	CHOOSER_ROW,
	MENU_ITEM,
	TEXT_FIELD,
	COUNT,
}

struct ComponentDescriptor
{
	ComponentKind kind;
	bool focusable;
	bool togglable;
	uint states;
}

const ComponentDescriptor[] COMPONENT_DESCRIPTORS = {
	{
		.kind = ComponentKind.BUTTON,
		.focusable = true,
		.togglable = true,
		.states = COMPONENT_STATES_ALL,
	},
	{
		.kind = ComponentKind.CHIP,
		.focusable = true,
		.togglable = true,
		.states = COMPONENT_STATES_ALL,
	},
	{
		.kind = ComponentKind.LIST_ROW,
		.focusable = true,
		.states = COMPONENT_STATES_BASE | COMPONENT_STATE_SELECTED | COMPONENT_STATE_DRAG | COMPONENT_STATE_ERROR
			| COMPONENT_STATE_LOADING,
	},
	{
		.kind = ComponentKind.CHOOSER_ROW,
		.states = COMPONENT_STATE_REST | COMPONENT_STATE_HOVER | COMPONENT_STATE_PRESSED | COMPONENT_STATE_SELECTED
			| COMPONENT_STATE_DISABLED
			| COMPONENT_STATE_ERROR
			| COMPONENT_STATE_LOADING,
	},
	{
		.kind = ComponentKind.MENU_ITEM,
		.focusable = true,
		.states = COMPONENT_STATES_BASE | COMPONENT_STATE_SELECTED,
	},
	{
		.kind = ComponentKind.TEXT_FIELD,
		.focusable = true,
		.states = COMPONENT_STATES_BASE,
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