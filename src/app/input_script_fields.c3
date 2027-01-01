module yun;

import std::math;

fn bool input_script_equals_ci(String a, String b)
{
	return a.compare_to_ignore_case(b) == 0;
}

fn String input_script_trim(String value)
{
	return value.trim(" \t");
}

fn bool input_script_next_token(String line, usz* pos, String* token)
{
	while (*pos < line.len && (line[*pos] == ' ' || line[*pos] == '\t')) (*pos)++;
	if (*pos >= line.len) return false;
	usz start = *pos;
	while (*pos < line.len && line[*pos] != ' ' && line[*pos] != '\t') (*pos)++;
	*token = line[start:*pos - start];
	return true;
}

fn bool input_script_parse_bool(String text, bool* out)
{
	if (input_script_equals_ci(
		text,
		"on"
	) || input_script_equals_ci(
		text,
		"true"
	) || input_script_equals_ci(text, "1") || input_script_equals_ci(text, "yes"))
	{
		*out = true;
		return true;
	}
	if (input_script_equals_ci(
		text,
		"off"
	) || input_script_equals_ci(
		text,
		"false"
	) || input_script_equals_ci(text, "0") || input_script_equals_ci(text, "no"))
	{
		*out = false;
		return true;
	}
	return false;
}

fn bool input_script_mode_valid(String mode)
{
	return input_script_equals_ci(
		mode,
		"move"
	) || input_script_equals_ci(
		mode,
		"edit"
	) || input_script_equals_ci(
		mode,
		"topbar"
	) || input_script_equals_ci(
		mode,
		"console"
	) || input_script_equals_ci(
		mode,
		"source-control"
	) || input_script_equals_ci(
		mode,
		"diff"
	) || input_script_equals_ci(mode, "conflict") || input_script_equals_ci(mode, "history");
}

fn bool input_script_overlay_valid(String name)
{
	return input_script_equals_ci(
		name,
		"settings"
	) || input_script_equals_ci(
		name,
		"connections"
	) || input_script_equals_ci(
		name,
		"source-control"
	) || input_script_equals_ci(
		name,
		"source_control"
	) || input_script_equals_ci(
		name,
		"console"
	) || input_script_equals_ci(
		name,
		"problems"
	) || input_script_equals_ci(
		name,
		"search"
	) || input_script_equals_ci(
		name,
		"symbols"
	) || input_script_equals_ci(
		name,
		"palette"
	) || input_script_equals_ci(
		name,
		"browser"
	) || input_script_equals_ci(
		name,
		"context-menu"
	) || input_script_equals_ci(
		name,
		"context_menu"
	) || input_script_equals_ci(
		name,
		"image-picker"
	) || input_script_equals_ci(
		name,
		"image_picker"
	) || input_script_equals_ci(
		name,
		"ai-panel"
	) || input_script_equals_ci(
		name,
		"ai_panel"
	) || input_script_equals_ci(name, "vim-command") || input_script_equals_ci(name, "vim_command");
}

const String[] INPUT_STATE_KEYS_REST_TEXT = {
	"ai_ghost_text",
	"ai_model",
	"ai_variant",
	"ai_mode",
	"clipboard",
	"selection_text",
	"last_notification",
};

const String[] INPUT_STATE_KEYS_TEXT = {
	"mode",
	"ui_mode",
	"camera_mode",
	"camera",
	"theme",
	"topbar",
	"topbar_position",
	"selected_name",
	"focused_name",
	"find_query",
	"find_replace",
	"vim_mode",
	"vim_text",
	"vim_bar_mode",
	"vim_bar_pending",
	"vim_bar_prompt",
	"vim_bar_message",
	"focused_widget",
	"hovered_widget",
	"pressed_widget",
	"captured_widget",
	"press_origin_widget",
};

const String[] INPUT_STATE_KEYS_INT = {
	"selected",
	"selected_count",
	"focused",
	"cards",
	"folders",
	"notifications",
	"vim_cursor",
	"find_current",
	"find_total",
	"ai_ghost_cursor",
	"ai_sessions",
	"ai_active_session",
	"ai_entries",
	"ai_permissions",
	"ai_proposals",
	"selection_anchor",
	"selection_cursor",
	"selection_start",
	"selection_end",
	"palette_scroll",
	"palette_selected",
	"menu_selected",
	"settings_scroll",
	"settings_selected",
	"layer_depth",
	"target_count",
};

const String[] INPUT_STATE_KEYS_BOOL = {
	"focused_dirty",
	"findbar_open",
	"find_replace_field",
	"vim_bar_visible",
	"ai_ghost",
	"ai_streaming",
	"ai_diff",
	"ai_slash_open",
	"ai_chooser_open",
	"ai_context_menu_open",
	"ai_renaming",
	"pointer_valid",
	"pointer_consumed",
	"focus_scope",
	"clip_active",
	"menu_selected_enabled",
	"clipboard_empty",
};

const String[] INPUT_STATE_KEYS_FLOAT = {
	"zoom",
	"pointer_x",
	"pointer_y",
	"clip_x",
	"clip_y",
	"clip_width",
	"clip_height",
};

fn bool input_script_key_list_contains(String[] keys, String key)
{
	foreach (String candidate : keys)
	{
		if (input_script_equals_ci(candidate, key)) return true;
	}
	return false;
}

fn bool input_script_state_key_is_rest_text(String key)
{
	return input_script_key_list_contains(INPUT_STATE_KEYS_REST_TEXT, key);
}

fn bool input_script_state_key_valid(String key)
{
	return input_script_state_key_is_rest_text(
		key
	) || input_script_key_list_contains(
		INPUT_STATE_KEYS_TEXT,
		key
	) || input_script_state_key_is_int(
		key
	) || input_script_state_key_is_bool(key) || input_script_state_key_is_float(key);
}

fn bool input_script_state_key_is_int(String key)
{
	return input_script_key_list_contains(INPUT_STATE_KEYS_INT, key);
}

fn bool input_script_state_key_is_bool(String key)
{
	return input_script_key_list_contains(INPUT_STATE_KEYS_BOOL, key);
}

fn bool input_script_state_key_is_float(String key)
{
	return input_script_key_list_contains(INPUT_STATE_KEYS_FLOAT, key);
}

fn bool input_script_snapshot_name_valid(String name)
{
	if (name.len == 0 || name.len > 64) return false;
	if (input_script_equals_ci(name, ".") || input_script_equals_ci(name, "..")) return false;
	for (usz i = 0; i < name.len; i++)
	{
		char c     = name[i];
		bool alpha = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z');
		bool digit = c >= '0' && c <= '9';
		if (!alpha && !digit && c != '_' && c != '-' && c != '.') return false;
	}
	return true;
}

fn bool input_script_parse_text_value(Allocator allocator, String raw, String* out, String* error)
{
	String text = input_script_trim(raw);
	if (text.len == 0)
	{
		*error = "requires text";
		return false;
	}
	if (text[0] == '"')
	{
		if (text.len < 2 || text[^1] != '"')
		{
			*error = "unterminated quoted text";
			return false;
		}
		String decoded = "";
		if (!input_script_unescape(allocator, text[1:text.len - 2], &decoded, error)) return false;
		*out = decoded;
		return true;
	}
	*out = text.copy(allocator);
	return true;
}

fn bool input_script_parse_number_float(String text, float* out)
{
	float? parsed = text.to_float();
	if (catch err = parsed) return false;
	float value = parsed;
	if (!math::is_finite(value)) return false;
	*out = value;
	return true;
}

fn bool input_script_parse_number_int(String text, int* out)
{
	int? parsed = text.to_int();
	if (catch err = parsed) return false;
	*out = parsed;
	return true;
}