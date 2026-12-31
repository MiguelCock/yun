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

fn bool input_script_state_key_valid(String key)
{
	return input_script_equals_ci(
		key,
		"mode"
	) || input_script_equals_ci(
		key,
		"ui_mode"
	) || input_script_equals_ci(
		key,
		"camera_mode"
	) || input_script_equals_ci(
		key,
		"camera"
	) || input_script_equals_ci(
		key,
		"theme"
	) || input_script_equals_ci(
		key,
		"topbar"
	) || input_script_equals_ci(
		key,
		"topbar_position"
	) || input_script_equals_ci(
		key,
		"selected"
	) || input_script_equals_ci(
		key,
		"selected_count"
	) || input_script_equals_ci(
		key,
		"focused"
	) || input_script_equals_ci(
		key,
		"selected_name"
	) || input_script_equals_ci(
		key,
		"focused_name"
	) || input_script_equals_ci(
		key,
		"cards"
	) || input_script_equals_ci(
		key,
		"folders"
	) || input_script_equals_ci(
		key,
		"notifications"
	) || input_script_equals_ci(
		key,
		"zoom"
	) || input_script_equals_ci(
		key,
		"focused_dirty"
	) || input_script_equals_ci(
		key,
		"findbar_open"
	) || input_script_equals_ci(
		key,
		"find_query"
	) || input_script_equals_ci(
		key,
		"find_replace"
	) || input_script_equals_ci(
		key,
		"find_replace_field"
	) || input_script_equals_ci(
		key,
		"find_current"
	) || input_script_equals_ci(
		key,
		"find_total"
	) || input_script_equals_ci(
		key,
		"vim_mode"
	) || input_script_equals_ci(
		key,
		"vim_cursor"
	) || input_script_equals_ci(
		key,
		"vim_text"
	) || input_script_equals_ci(
		key,
		"vim_bar_visible"
	) || input_script_equals_ci(
		key,
		"vim_bar_mode"
	) || input_script_equals_ci(
		key,
		"vim_bar_pending"
	) || input_script_equals_ci(
		key,
		"vim_bar_prompt"
	) || input_script_equals_ci(
		key,
		"vim_bar_message"
	) || input_script_equals_ci(
		key,
		"ai_ghost"
	) || input_script_equals_ci(
		key,
		"ai_ghost_text"
	) || input_script_equals_ci(
		key,
		"ai_ghost_cursor"
	) || input_script_equals_ci(
		key,
		"ai_sessions"
	) || input_script_equals_ci(
		key,
		"ai_active_session"
	) || input_script_equals_ci(
		key,
		"ai_entries"
	) || input_script_equals_ci(
		key,
		"ai_streaming"
	) || input_script_equals_ci(
		key,
		"ai_permissions"
	) || input_script_equals_ci(
		key,
		"ai_proposals"
	) || input_script_equals_ci(
		key,
		"ai_diff"
	) || input_script_equals_ci(
		key,
		"ai_slash_open"
	) || input_script_equals_ci(
		key,
		"ai_chooser_open"
	) || input_script_equals_ci(
		key,
		"ai_context_menu_open"
	) || input_script_equals_ci(
		key,
		"ai_renaming"
	) || input_script_equals_ci(
		key,
		"ai_model"
	) || input_script_equals_ci(key, "ai_variant") || input_script_equals_ci(key, "ai_mode");
}

fn bool input_script_state_key_is_int(String key)
{
	return input_script_equals_ci(
		key,
		"selected"
	) || input_script_equals_ci(
		key,
		"selected_count"
	) || input_script_equals_ci(
		key,
		"focused"
	) || input_script_equals_ci(
		key,
		"cards"
	) || input_script_equals_ci(
		key,
		"folders"
	) || input_script_equals_ci(
		key,
		"notifications"
	) || input_script_equals_ci(
		key,
		"vim_cursor"
	) || input_script_equals_ci(
		key,
		"find_current"
	) || input_script_equals_ci(
		key,
		"find_total"
	) || input_script_equals_ci(
		key,
		"ai_ghost_cursor"
	) || input_script_equals_ci(
		key,
		"ai_sessions"
	) || input_script_equals_ci(
		key,
		"ai_active_session"
	) || input_script_equals_ci(
		key,
		"ai_entries"
	) || input_script_equals_ci(key, "ai_permissions") || input_script_equals_ci(key, "ai_proposals");
}

fn bool input_script_state_key_is_bool(String key)
{
	return input_script_equals_ci(
		key,
		"focused_dirty"
	) || input_script_equals_ci(
		key,
		"findbar_open"
	) || input_script_equals_ci(
		key,
		"find_replace_field"
	) || input_script_equals_ci(
		key,
		"vim_bar_visible"
	) || input_script_equals_ci(
		key,
		"ai_ghost"
	) || input_script_equals_ci(
		key,
		"ai_streaming"
	) || input_script_equals_ci(
		key,
		"ai_diff"
	) || input_script_equals_ci(
		key,
		"ai_slash_open"
	) || input_script_equals_ci(
		key,
		"ai_chooser_open"
	) || input_script_equals_ci(key, "ai_context_menu_open") || input_script_equals_ci(key, "ai_renaming");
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