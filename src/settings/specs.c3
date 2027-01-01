module yun::settings;

enum SettingKind : int
{
	INT,
	FLOAT,
	BOOL,
	STRING,
	ENUM,
}

enum SettingLayer : int
{
	DEFAULT,
	GLOBAL,
	PROJECT,
}

enum SettingPage : int
{
	GENERAL,
	APPEARANCE,
	EDITOR,
	CANVAS,
	INTEGRATIONS,
	KEYS,
	CONSOLE,
	ADVANCED,
	SKIN,
	COUNT,
}

enum SettingId : int
{
	APP_THEME,
	APP_UI_FONT_FAMILY,
	APP_UI_FONT_SIZE,
	APP_UI_SCALE,
	APP_CORNER_RADIUS,
	APP_UI_ICON_THEME,
	APP_FILE_ICON_THEME,
	APP_NOTIFICATIONS_TTL,
	APP_NOTIFICATIONS_MAX,
	APP_NOTIFICATIONS_POSITION,
	APP_TOPBAR_POSITION,
	APP_ANIMATIONS,
	APP_JUMP_HIGHLIGHT_MS,
	APP_EXTERNAL_RELOAD,
	APP_RELOAD_POLL,
	APP_SLEEP_EDITORS,
	APP_SKIP_SUBMODULES,
	APP_UPDATES_ENABLED,
	APP_GLASS,
	EDITOR_FONT_SIZE,
	EDITOR_FONT_FAMILY,
	EDITOR_LINE_HEIGHT,
	EDITOR_PADDING_X,
	EDITOR_PADDING_Y,
	EDITOR_INDENT_STYLE,
	EDITOR_INDENT_WIDTH,
	EDITOR_AUTO_INDENT,
	EDITOR_AUTO_CLOSING_PAIRS,
	EDITOR_CARET_BLINK_MS,
	EDITOR_SCROLL_MARGIN_LINES,
	EDITOR_WHEEL_SCROLL_LINES,
	EDITOR_SHOW_LINE_NUMBERS,
	EDITOR_VIM_MODE,
	EDITOR_AUTOSAVE,
	EDITOR_AUTOSAVE_INTERVAL,
	EDITOR_UNDO_MB,
	EDITOR_DIAGNOSTIC_SEGMENTS,
	EDITOR_HIGHLIGHT_MAX_MB,
	CANVAS_ZOOM_MIN,
	CANVAS_ZOOM_MAX,
	CANVAS_ZOOM_STEP,
	CANVAS_KEY_PAN_STEP,
	CANVAS_PAN_SMOOTHING,
	CANVAS_ZOOM_SMOOTHING,
	CANVAS_SMOOTHING,
	CANVAS_FOLLOW_SELECTION,
	CANVAS_INERTIA_FRICTION,
	CANVAS_INERTIA_MIN_SPEED,
	CANVAS_DRAG_THRESHOLD,
	CANVAS_MAX_PAN_DELTA,
	CANVAS_GRID,
	CANVAS_GRID_CELL,
	CANVAS_GRID_LINE_WIDTH,
	CANVAS_GRID_DOT_RADIUS,
	CANVAS_GRID_CROSS_SIZE,
	CANVAS_GRID_MIN_PX,
	CANVAS_GRID_MAX_PX,
	CANVAS_GRID_STYLE,
	CANVAS_SNAP_TO_GRID,
	CANVAS_SNAP_STEP,
	CANVAS_JUMP_ZOOM_MIN,
	CANVAS_JUMP_ZOOM_TARGET,
	CANVAS_FIT_ON_OPEN,
	CANVAS_FIT_MIN_ZOOM,
	CANVAS_CARD_LAYOUT,
	MINIMAP_ENABLED,
	MINIMAP_SIZE,
	MINIMAP_ZOOM_THRESHOLD,
	ARROWS_ENABLED,
	ARROWS_RELATED_ONLY,
	ARROWS_DRAW_ON_TOP,
	ARROWS_MIN_ZOOM,
	ARROWS_LABELS,
	ARROWS_LINE_THICKNESS,
	ARROWS_HOVER_THICKNESS,
	ARROWS_ARROWHEAD_SIZE,
	ARROWS_HIT_TOLERANCE,
	ARROWS_RESCAN_DEBOUNCE,
	ARROWS_SCAN_WORKERS,
	ARROWS_INTERNAL_STYLE,
	ARROWS_DASH_LENGTH,
	ARROWS_DASH_GAP,
	SEARCH_MAX_FILE_MB,
	SEARCH_MAX_MATCHES_PER_FILE,
	SEARCH_MAX_RESULTS,
	SEARCH_WORKERS,
	SEARCH_DEBOUNCE_MS,
	SEARCH_PREVIEW_MAX,
	CONSOLE_MAX_LINES,
	CONSOLE_MAX_OUTPUT_KB,
	CONSOLE_HISTORY_SIZE,
	CONSOLE_PANEL_HEIGHT,
	CONSOLE_AUTO_SCROLL,
	CONSOLE_AUTOCOMPLETE,
	CONSOLE_WHEEL_LINES,
	CONSOLE_ANSI_COLORS,
	CONSOLE_SHOW_HEADERS,
	CONSOLE_CLEAR_ON_RUN,
	CONSOLE_KILL_ON_CLOSE,
	CONSOLE_NOTIFY,
	CONSOLE_PERSIST_HISTORY,
	CONSOLE_RESTORE_SESSIONS,
	CONSOLE_PTY,
	CONSOLE_SHELL,
	GIT_BINARY,
	GIT_AUTO_REFRESH,
	GIT_DEBOUNCE_MS,
	GIT_CONFIRM_DISCARD,
	GIT_DEFAULT_REMOTE,
	LSP_ENABLED,
	MODS_ENABLED,
	MODS_ALLOW_RENDER,
	MODS_ALLOW_INPUT,
	AI_ENABLED,
	AI_AGENT,
	AI_AGENT_COMMAND,
	AI_PROVIDER,
	AI_MODEL,
	AI_ENDPOINT,
	AI_SECRET_ENV,
	AI_INLINE_COMPLETION,
	AI_INLINE_DEBOUNCE_MS,
	AI_INLINE_MAX_TOKENS,
	AI_CHAT_MAX_TOKENS,
	AI_CONTEXT_OPEN_FILES,
	AI_CONTEXT_DIAGNOSTICS,
	AI_CONTEXT_IMPORTS,
	AI_AUTO_APPROVE_READS,
	AI_AUTO_APPROVE_WRITES,
	AI_AUTO_APPROVE_COMMANDS,
	AI_PERSIST_SESSIONS,
	AI_PANEL_FONT_SIZE,
	AI_PANEL_OPACITY,
	AI_PANEL_WIDTH,
	COUNT,
}

const int SETTING_COUNT = (int)SettingId.COUNT;

struct SettingValue
{
	long i;
	double f;
	bool b;
	String s;
}

struct SettingSpec
{
	String section;
	String key;
	String label;
	String description;
	SettingKind kind;
	SettingValue fallback;
	double min;
	double max;
	double step;
	String[] options;
}

const SettingSpec[] SETTINGS = APP_SPECS +++ CANVAS_SPECS +++ PANEL_SPECS +++ INTEGRATION_SPECS;

<* Returns true when a setting is restricted to global config and cannot be overridden per project. *>
fn bool setting_is_global_only(SettingId id)
{
	return id == SettingId.APP_UPDATES_ENABLED
		|| ((int)id >= (int)SettingId.AI_ENABLED && (int)id <= (int)SettingId.AI_PANEL_WIDTH);
}

<* Returns true when a name is a valid environment variable identifier, not a secret value. *>
fn bool env_var_name_valid(String name)
{
	if (name.len == 0) return false;
	char first = name[0];
	if (!((first >= 'A' && first <= 'Z') || (first >= 'a' && first <= 'z') || first == '_')) return false;
	for (usz i = 1; i < name.len; i++)
	{
		char c = name[i];
		if (!((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_'))
		{
			return false;
		}
	}
	return true;
}

fn SettingSpec spec(SettingId id)
{
	return SETTINGS[(int)id];
}

String[] g_font_options = { };

fn void reset()
{
	g_font_options = { };
}

fn void set_font_options(String[] options)
{
	g_font_options = options;
}

fn String[] setting_options(SettingId id)
{
	if ((id == SettingId.EDITOR_FONT_FAMILY || id == SettingId.APP_UI_FONT_FAMILY) && g_font_options.len > 0)
	{
		return g_font_options;
	}
	return spec(id).options;
}

fn SettingPage page_for(SettingId id)
{
	SettingSpec s = spec(id);
	if (s.section.compare_to("editor") == 0)
	{
		if (s.key.compare_to(
			"undo_mb"
		) == 0 || s.key.compare_to("diagnostic_segments") == 0) return SettingPage.ADVANCED;
		return SettingPage.EDITOR;
	}
	if (s.section.compare_to(
		"canvas"
	) == 0 || s.section.compare_to("minimap") == 0 || s.section.compare_to("arrows") == 0) return SettingPage.CANVAS;
	if (s.section.compare_to("search") == 0) return SettingPage.ADVANCED;
	if (s.section.compare_to("console") == 0) return SettingPage.CONSOLE;
	if (s.section.compare_to("git") == 0) return SettingPage.INTEGRATIONS;
	if (s.section.compare_to("lsp") == 0) return SettingPage.INTEGRATIONS;
	if (s.section.compare_to("ai") == 0) return SettingPage.INTEGRATIONS;
	if (s.section.compare_to("mods") == 0) return SettingPage.ADVANCED;
	if (s.section.compare_to("app") == 0)
	{
		if (s.key.compare_to("skip_submodules") == 0) return SettingPage.GENERAL;
		if (s.key.compare_to("updates_enabled") == 0) return SettingPage.GENERAL;
		if (s.key.compare_to(
			"external_reload"
		) == 0 || s.key.compare_to(
			"reload_poll"
		) == 0 || s.key.compare_to("sleep_editors") == 0) return SettingPage.INTEGRATIONS;
		return SettingPage.APPEARANCE;
	}
	return SettingPage.GENERAL;
}

fn String page_label(SettingPage page)
{
	switch (page)
	{
		case SettingPage.GENERAL:
			return "General";
		case SettingPage.APPEARANCE:
			return "Appearance";
		case SettingPage.EDITOR:
			return "Editor";
		case SettingPage.CANVAS:
			return "Canvas";
		case SettingPage.INTEGRATIONS:
			return "Integrations";
		case SettingPage.KEYS:
			return "Keys";
		case SettingPage.CONSOLE:
			return "Console";
		case SettingPage.ADVANCED:
			return "Advanced";
		case SettingPage.SKIN:
			return "Skin";
		case SettingPage.COUNT:
			return "";
	}
}

fn String group_for(SettingId id)
{
	SettingSpec s = spec(id);
	if (s.section.compare_to("app") == 0)
	{
		if (s.key.starts_with("notifications_")) return "Notifications";
		if (s.key.compare_to("animations") == 0 || s.key.compare_to("jump_highlight_ms") == 0) return "Behavior";
		if (s.key.compare_to(
			"external_reload"
		) == 0 || s.key.compare_to("reload_poll") == 0 || s.key.compare_to("sleep_editors") == 0) return "Files";
		if (s.key.compare_to("skip_submodules") == 0) return "Project";
		if (s.key.compare_to("updates_enabled") == 0) return "Updates";
		return "Interface";
	}
	if (s.section.compare_to("editor") == 0)
	{
		if (s.key.compare_to("autosave") == 0 || s.key.compare_to("autosave_interval") == 0) return "Files";
		if (s.key.compare_to("undo_mb") == 0 || s.key.compare_to("diagnostic_segments") == 0) return "Advanced";
		if (s.key.compare_to(
			"show_line_numbers"
		) == 0 || s.key.starts_with(
			"caret"
		) || s.key.starts_with("scroll") || s.key.starts_with("wheel")) return "Editing";
		return "Text";
	}
	if (s.section.compare_to("canvas") == 0)
	{
		if (s.key.starts_with("grid") || s.key.starts_with("snap")) return "Grid";
		return "Navigation";
	}
	if (s.section.compare_to("minimap") == 0) return "Minimap";
	if (s.section.compare_to("arrows") == 0) return "Imports";
	if (s.section.compare_to("search") == 0) return "Search limits";
	if (s.section.compare_to("console") == 0)
	{
		if (s.key.compare_to("max_lines") == 0 || s.key.compare_to("max_output_kb") == 0) return "Limits";
		if (s.key.compare_to("history_size") == 0 || s.key.compare_to("persist_history") == 0) return "History";
		if (s.key.compare_to("autocomplete") == 0) return "Completion";
		if (s.key.compare_to(
			"ansi_colors"
		) == 0 || s.key.compare_to(
			"show_command_headers"
		) == 0 || s.key.compare_to("clear_on_run") == 0) return "Behavior";
		if (s.key.compare_to("notify") == 0) return "Notifications";
		if (s.key.compare_to("restore_sessions") == 0) return "Sessions";
		if (s.key.compare_to("pty") == 0 || s.key.compare_to("shell") == 0) return "Terminal";
		return "Panel";
	}
	if (s.section.compare_to("git") == 0) return "Git";
	if (s.section.compare_to("lsp") == 0) return "Language servers";
	if (s.section.compare_to("ai") == 0)
	{
		if (s.key.compare_to("enabled") == 0) return "AI";
		if (s.key.compare_to("agent") == 0 || s.key.compare_to("agent_command") == 0) return "Agent (ACP)";
		if (s.key.compare_to(
			"provider"
		) == 0 || s.key.compare_to(
			"model"
		) == 0 || s.key.compare_to(
			"endpoint"
		) == 0 || s.key.compare_to("secret_env") == 0) return "Built-in model (optional)";
		if (s.key.starts_with("inline_") || s.key.compare_to("chat_max_tokens") == 0)
		{
			return "Inline completion and limits";
		}
		if (s.key.compare_to("persist_sessions") == 0) return "Sessions";
		if (s.key.starts_with("panel_")) return "Panel appearance";
		return "Context and permissions";
	}
	if (s.section.compare_to("mods") == 0) return "Mods";
	return "General";
}

fn bool is_advanced(SettingId id)
{
	return page_for(id) == SettingPage.ADVANCED;
}

fn bool is_section(String name)
{
	foreach (SettingSpec s : SETTINGS)
	{
		if (s.section.compare_to(name) == 0) return true;
	}
	return false;
}

fn bool section_has_key(String section, String key)
{
	foreach (SettingSpec s : SETTINGS)
	{
		if (s.section.compare_to(section) == 0 && s.key.compare_to(key) == 0) return true;
	}
	return false;
}

fn bool section_is_first(usz index)
{
	String section = SETTINGS[index].section;
	for (usz j = 0; j < index; j++)
	{
		if (SETTINGS[j].section.compare_to(section) == 0) return false;
	}
	return true;
}