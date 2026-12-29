module yun::commands;

const CommandDef[] GENERAL_COMMANDS = {
	{
		.id = CommandId.NEW_FILE,
		.description = "Create a new file card on the canvas.",
		.label = "New",
		.shortcut = "Ctrl+N",
		.in_top_bar = true,
		.contexts = CTX_GLOBAL
	},
	{
		.id = CommandId.NEW_FOLDER,
		.description = "Create a new folder in the project.",
		.label = "New Folder",
		.shortcut = "",
		.in_top_bar = false,
		.contexts = CTX_GLOBAL
	},
	{
		.id = CommandId.OPEN,
		.description = "Open a folder as the current project.",
		.label = "Open",
		.shortcut = "Ctrl+O",
		.in_top_bar = true,
		.contexts = CTX_GLOBAL
	},
	{
		.id = CommandId.SAVE,
		.description = "Save the focused file to disk.",
		.label = "Save",
		.shortcut = "Ctrl+S",
		.in_top_bar = true,
		.contexts = CTX_GLOBAL
	},
	{
		.id = CommandId.SHOW_PALETTE,
		.description = "Search and run any command.",
		.label = "Command Palette",
		.shortcut = "Ctrl+Shift+P",
		.in_top_bar = false,
		.contexts = CTX_GLOBAL
	},
	{
		.id = CommandId.FIND,
		.description = "Find text in the focused file.",
		.label = "Find",
		.shortcut = "Ctrl+F",
		.in_top_bar = false,
		.contexts = CTX_EDIT
	},
	{
		.id = CommandId.REPLACE,
		.description = "Find and replace text in the focused file.",
		.label = "Replace",
		.shortcut = "Ctrl+H",
		.in_top_bar = false,
		.contexts = CTX_EDIT
	},
	{
		.id = CommandId.COPY,
		.description = "Copy the selected text.",
		.label = "Copy",
		.shortcut = "Ctrl+C",
		.in_top_bar = false,
		.contexts = CTX_EDIT
	},
	{
		.id = CommandId.CUT,
		.description = "Cut the selected text.",
		.label = "Cut",
		.shortcut = "Ctrl+X",
		.in_top_bar = false,
		.contexts = CTX_EDIT
	},
	{
		.id = CommandId.PASTE,
		.description = "Paste clipboard text at the caret.",
		.label = "Paste",
		.shortcut = "Ctrl+V",
		.in_top_bar = false,
		.contexts = CTX_EDIT
	},
	{
		.id = CommandId.SELECT_ALL,
		.description = "Select the whole focused file.",
		.label = "Select All",
		.shortcut = "Ctrl+A",
		.in_top_bar = false,
		.contexts = CTX_EDIT
	},
	{
		.id = CommandId.PROBLEMS,
		.description = "Show workspace problems.",
		.label = "Problems",
		.shortcut = "Ctrl+Shift+M",
		.in_top_bar = false,
		.contexts = CTX_GLOBAL
	},
	{
		.id = CommandId.GO_TO_DEFINITION,
		.description = "Jump to the symbol under the caret.",
		.label = "Go to Definition",
		.shortcut = "F12",
		.in_top_bar = false,
		.contexts = CTX_GLOBAL
	},
	{
		.id = CommandId.COMPLETE,
		.description = "Request completion suggestions.",
		.label = "Complete",
		.shortcut = "Ctrl+Space",
		.in_top_bar = false,
		.contexts = CTX_GLOBAL
	},
	{
		.id = CommandId.FORMAT_DOCUMENT,
		.description = "Format the focused document.",
		.label = "Format Document",
		.shortcut = "Ctrl+Alt+F",
		.in_top_bar = false,
		.contexts = CTX_GLOBAL
	},
	{
		.id = CommandId.REFERENCES,
		.description = "List references to the symbol under the caret.",
		.label = "Find References",
		.shortcut = "Shift+F12",
		.in_top_bar = false,
		.contexts = CTX_EDIT
	},
	{
		.id = CommandId.RENAME_SYMBOL,
		.description = "Rename a symbol across the project.",
		.label = "Rename Symbol",
		.shortcut = "F2",
		.in_top_bar = false,
		.contexts = CTX_EDIT
	},
	{
		.id = CommandId.CODE_ACTIONS,
		.description = "Show available code actions.",
		.label = "Code Actions",
		.shortcut = "Ctrl+.",
		.in_top_bar = false,
		.contexts = CTX_EDIT
	},
	{
		.id = CommandId.SELECT_THEME,
		.description = "Choose the interface theme.",
		.label = "Theme",
		.shortcut = "Ctrl+Shift+T",
		.in_top_bar = false,
		.contexts = CTX_GLOBAL
	},
	{
		.id = CommandId.SEARCH_PROJECT,
		.description = "Search text across the project.",
		.label = "Search in Project",
		.shortcut = "Ctrl+Shift+F",
		.in_top_bar = false,
		.contexts = CTX_GLOBAL
	},
	{
		.id = CommandId.SEARCH_REPLACE_PROJECT,
		.description = "Search and replace text across the project.",
		.label = "Search and Replace in Project",
		.bar_label = "Search",
		.shortcut = "Ctrl+Shift+H",
		.in_top_bar = true,
		.contexts = CTX_GLOBAL
	},
	{
		.id = CommandId.SYMBOLS_PROJECT,
		.description = "Jump to a symbol in the project.",
		.label = "Go to Symbol",
		.shortcut = "Ctrl+Shift+O",
		.in_top_bar = false,
		.contexts = CTX_GLOBAL
	},
	{
		.id = CommandId.TOGGLE_SETTINGS,
		.description = "Open or close settings.",
		.label = "Settings",
		.shortcut = "Ctrl+,",
		.in_top_bar = true,
		.icon_only = true,
		.contexts = CTX_GLOBAL,
	},
};