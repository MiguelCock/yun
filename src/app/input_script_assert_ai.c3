module yun;

fn bool input_script_assert_state_ai(
	Allocator allocator,
	VisualSnapshot* snap,
	InputScriptCommand* cmd,
	String* error,
	bool* matched
)
{
	*matched = false;
	if (input_script_equals_ci(cmd.name, "ai_sessions"))
	{
		*matched = true;
		return input_script_assert_int_value(allocator, snap.ai_sessions, cmd.value, "state ai_sessions", error);
	}
	if (input_script_equals_ci(cmd.name, "ai_active_session"))
	{
		*matched = true;
		return input_script_assert_int_value(
			allocator,
			snap.ai_active_session,
			cmd.value,
			"state ai_active_session",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "ai_entries"))
	{
		*matched = true;
		return input_script_assert_int_value(allocator, snap.ai_entries, cmd.value, "state ai_entries", error);
	}
	if (input_script_equals_ci(cmd.name, "ai_streaming"))
	{
		*matched = true;
		return input_script_assert_bool_value(allocator, snap.ai_streaming, cmd.value, "state ai_streaming", error);
	}
	if (input_script_equals_ci(cmd.name, "ai_permissions"))
	{
		*matched = true;
		return input_script_assert_int_value(allocator, snap.ai_permissions, cmd.value, "state ai_permissions", error);
	}
	if (input_script_equals_ci(cmd.name, "ai_proposals"))
	{
		*matched = true;
		return input_script_assert_int_value(allocator, snap.ai_proposals, cmd.value, "state ai_proposals", error);
	}
	if (input_script_equals_ci(cmd.name, "ai_diff"))
	{
		*matched = true;
		return input_script_assert_bool_value(allocator, snap.ai_diff_open, cmd.value, "state ai_diff", error);
	}
	if (input_script_equals_ci(cmd.name, "ai_slash_open"))
	{
		*matched = true;
		return input_script_assert_bool_value(allocator, snap.ai_slash_open, cmd.value, "state ai_slash_open", error);
	}
	if (input_script_equals_ci(cmd.name, "ai_chooser_open"))
	{
		*matched = true;
		return input_script_assert_bool_value(
			allocator,
			snap.ai_chooser_open,
			cmd.value,
			"state ai_chooser_open",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "ai_context_menu_open"))
	{
		*matched = true;
		return input_script_assert_bool_value(
			allocator,
			snap.ai_context_menu_open,
			cmd.value,
			"state ai_context_menu_open",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "ai_renaming"))
	{
		*matched = true;
		return input_script_assert_bool_value(allocator, snap.ai_renaming, cmd.value, "state ai_renaming", error);
	}
	if (input_script_equals_ci(cmd.name, "ai_model"))
	{
		*matched = true;
		if (snap.ai_model.compare_to(cmd.value) != 0)
		{
			*error = string::format(allocator, "state ai_model expected '%s', got '%s'", cmd.value, snap.ai_model);
			return false;
		}
		return true;
	}
	if (input_script_equals_ci(cmd.name, "ai_variant"))
	{
		*matched = true;
		if (snap.ai_variant.compare_to(cmd.value) != 0)
		{
			*error = string::format(allocator, "state ai_variant expected '%s', got '%s'", cmd.value, snap.ai_variant);
			return false;
		}
		return true;
	}
	if (input_script_equals_ci(cmd.name, "ai_mode"))
	{
		*matched = true;
		if (snap.ai_mode.compare_to(cmd.value) != 0)
		{
			*error = string::format(allocator, "state ai_mode expected '%s', got '%s'", cmd.value, snap.ai_mode);
			return false;
		}
		return true;
	}
	return false;
}

fn bool input_script_assert_state_ai_ghost(
	Allocator allocator,
	VisualSnapshot* snap,
	InputScriptCommand* cmd,
	String* error,
	bool* matched
)
{
	*matched = false;
	if (input_script_equals_ci(cmd.name, "ai_ghost"))
	{
		*matched = true;
		return input_script_assert_bool_value(allocator, snap.ai_ghost_visible, cmd.value, "state ai_ghost", error);
	}
	if (input_script_equals_ci(cmd.name, "ai_ghost_cursor"))
	{
		*matched = true;
		return input_script_assert_int_value(
			allocator,
			snap.ai_ghost_cursor,
			cmd.value,
			"state ai_ghost_cursor",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "ai_ghost_text"))
	{
		*matched = true;
		String actual_ghost = (String)snap.ai_ghost_text[0:snap.ai_ghost_text_len];
		if (actual_ghost.compare_to(cmd.value) != 0)
		{
			*error = string::format(allocator, "state ai_ghost_text expected '%s', got '%s'", cmd.value, actual_ghost);
			return false;
		}
		return true;
	}
	return false;
}