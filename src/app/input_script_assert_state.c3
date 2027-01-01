module yun;

import std::math;

fn bool input_script_assert_state(Allocator allocator, VisualSnapshot* snap, InputScriptCommand* cmd, String* error)
{
	bool matched = false;
	bool ok      = input_script_assert_state_general(allocator, snap, cmd, error, &matched);
	if (matched) return ok;
	ok = input_script_assert_state_ai(allocator, snap, cmd, error, &matched);
	if (matched) return ok;
	ok = input_script_assert_state_details(allocator, snap, cmd, error, &matched);
	if (matched) return ok;
	ok = input_script_assert_state_ai_ghost(allocator, snap, cmd, error, &matched);
	if (matched) return ok;
	ok = input_script_assert_state_interaction(allocator, snap, cmd, error, &matched);
	if (matched) return ok;
	if (input_script_equals_ci(cmd.name, "zoom"))
	{
		float expected = 0.0f;
		if (!input_script_parse_number_float(cmd.value, &expected))
		{
			*error = string::format(allocator, "state zoom expected finite number, got '%s'", cmd.value);
			return false;
		}
		if (math::abs(snap.zoom - expected) > 0.0005f)
		{
			*error = string::format(
				allocator,
				"state zoom expected %.3f, got %.3f",
				(double)expected,
				(double)snap.zoom
			);
			return false;
		}
		return true;
	}
	*error = string::format(allocator, "unknown state key '%s'", cmd.name);
	return false;
}

fn bool input_script_assert_state_general(
	Allocator allocator,
	VisualSnapshot* snap,
	InputScriptCommand* cmd,
	String* error,
	bool* matched
)
{
	*matched = false;
	if (input_script_equals_ci(cmd.name, "mode") || input_script_equals_ci(cmd.name, "ui_mode"))
	{
		*matched = true;
		if (!input_script_equals_ci(snap.ui_mode, cmd.value))
		{
			*error = string::format(allocator, "state mode expected '%s', got '%s'", cmd.value, snap.ui_mode);
			return false;
		}
		return true;
	}
	if (input_script_equals_ci(cmd.name, "camera_mode") || input_script_equals_ci(cmd.name, "camera"))
	{
		*matched = true;
		if (!input_script_equals_ci(snap.camera_mode, cmd.value))
		{
			*error = string::format(
				allocator,
				"state camera_mode expected '%s', got '%s'",
				cmd.value,
				snap.camera_mode
			);
			return false;
		}
		return true;
	}
	if (input_script_equals_ci(cmd.name, "theme"))
	{
		*matched = true;
		if (snap.theme.compare_to(cmd.value) != 0)
		{
			*error = string::format(allocator, "state theme expected '%s', got '%s'", cmd.value, snap.theme);
			return false;
		}
		return true;
	}
	if (input_script_equals_ci(cmd.name, "topbar") || input_script_equals_ci(cmd.name, "topbar_position"))
	{
		*matched = true;
		if (snap.topbar_position.compare_to(cmd.value) != 0)
		{
			*error = string::format(
				allocator,
				"state topbar_position expected '%s', got '%s'",
				cmd.value,
				snap.topbar_position
			);
			return false;
		}
		return true;
	}
	if (input_script_equals_ci(cmd.name, "selected"))
	{
		*matched = true;
		return input_script_assert_int_value(allocator, snap.selected, cmd.value, "state selected", error);
	}
	if (input_script_equals_ci(cmd.name, "selected_count"))
	{
		*matched = true;
		return input_script_assert_int_value(allocator, snap.selected_count, cmd.value, "state selected_count", error);
	}
	if (input_script_equals_ci(cmd.name, "focused"))
	{
		*matched = true;
		return input_script_assert_int_value(allocator, snap.focused, cmd.value, "state focused", error);
	}
	if (input_script_equals_ci(cmd.name, "cards"))
	{
		*matched = true;
		return input_script_assert_int_value(allocator, snap.cards, cmd.value, "state cards", error);
	}
	if (input_script_equals_ci(cmd.name, "folders"))
	{
		*matched = true;
		return input_script_assert_int_value(allocator, snap.folders, cmd.value, "state folders", error);
	}
	if (input_script_equals_ci(cmd.name, "notifications"))
	{
		*matched = true;
		return input_script_assert_int_value(allocator, snap.notifications, cmd.value, "state notifications", error);
	}
	if (input_script_equals_ci(cmd.name, "focused_dirty"))
	{
		*matched = true;
		return input_script_assert_bool_value(allocator, snap.focused_dirty, cmd.value, "state focused_dirty", error);
	}
	if (input_script_equals_ci(cmd.name, "findbar_open"))
	{
		*matched = true;
		return input_script_assert_bool_value(allocator, snap.findbar_open, cmd.value, "state findbar_open", error);
	}
	if (input_script_equals_ci(cmd.name, "find_replace_field"))
	{
		*matched = true;
		return input_script_assert_bool_value(
			allocator,
			snap.find_replace_field,
			cmd.value,
			"state find_replace_field",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "find_query"))
	{
		*matched = true;
		if (snap.find_query.compare_to(cmd.value) != 0)
		{
			*error = string::format(allocator, "state find_query expected '%s', got '%s'", cmd.value, snap.find_query);
			return false;
		}
		return true;
	}
	if (input_script_equals_ci(cmd.name, "find_replace"))
	{
		*matched = true;
		if (snap.find_replace.compare_to(cmd.value) != 0)
		{
			*error = string::format(
				allocator,
				"state find_replace expected '%s', got '%s'",
				cmd.value,
				snap.find_replace
			);
			return false;
		}
		return true;
	}
	if (input_script_equals_ci(cmd.name, "find_current"))
	{
		*matched = true;
		return input_script_assert_int_value(allocator, snap.find_current, cmd.value, "state find_current", error);
	}
	if (input_script_equals_ci(cmd.name, "find_total"))
	{
		*matched = true;
		return input_script_assert_int_value(allocator, snap.find_total, cmd.value, "state find_total", error);
	}
	return false;
}

fn bool input_script_assert_state_details(
	Allocator allocator,
	VisualSnapshot* snap,
	InputScriptCommand* cmd,
	String* error,
	bool* matched
)
{
	*matched = false;
	if (input_script_equals_ci(cmd.name, "selected_name"))
	{
		*matched = true;
		if (snap.selected_name.compare_to(cmd.value) != 0)
		{
			*error = string::format(
				allocator,
				"state selected_name expected '%s', got '%s'",
				cmd.value,
				snap.selected_name
			);
			return false;
		}
		return true;
	}
	if (input_script_equals_ci(cmd.name, "focused_name"))
	{
		*matched = true;
		if (snap.focused_name.compare_to(cmd.value) != 0)
		{
			*error = string::format(
				allocator,
				"state focused_name expected '%s', got '%s'",
				cmd.value,
				snap.focused_name
			);
			return false;
		}
		return true;
	}
	if (input_script_equals_ci(cmd.name, "vim_mode"))
	{
		*matched = true;
		if (!input_script_equals_ci(snap.vim_mode, cmd.value))
		{
			*error = string::format(allocator, "state vim_mode expected '%s', got '%s'", cmd.value, snap.vim_mode);
			return false;
		}
		return true;
	}
	if (input_script_equals_ci(cmd.name, "vim_cursor"))
	{
		*matched = true;
		return input_script_assert_int_value(allocator, snap.vim_cursor, cmd.value, "state vim_cursor", error);
	}
	if (input_script_equals_ci(cmd.name, "vim_text"))
	{
		*matched = true;
		String actual_text = (String)snap.vim_text[0:snap.vim_text_len];
		if (actual_text.compare_to(cmd.value) != 0)
		{
			*error = string::format(allocator, "state vim_text expected '%s', got '%s'", cmd.value, actual_text);
			return false;
		}
		return true;
	}
	if (input_script_equals_ci(cmd.name, "vim_bar_visible"))
	{
		*matched = true;
		return input_script_assert_bool_value(
			allocator,
			snap.vim_bar_visible,
			cmd.value,
			"state vim_bar_visible",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "vim_bar_mode"))
	{
		*matched = true;
		return input_script_assert_text_value(
			allocator,
			&snap.vim_bar_mode[0],
			snap.vim_bar_mode_len,
			cmd.value,
			"state vim_bar_mode",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "vim_bar_pending"))
	{
		*matched = true;
		return input_script_assert_text_value(
			allocator,
			&snap.vim_bar_pending[0],
			snap.vim_bar_pending_len,
			cmd.value,
			"state vim_bar_pending",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "vim_bar_prompt"))
	{
		*matched = true;
		return input_script_assert_text_value(
			allocator,
			&snap.vim_bar_prompt[0],
			snap.vim_bar_prompt_len,
			cmd.value,
			"state vim_bar_prompt",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "vim_bar_message"))
	{
		*matched = true;
		return input_script_assert_text_value(
			allocator,
			&snap.vim_bar_message[0],
			snap.vim_bar_message_len,
			cmd.value,
			"state vim_bar_message",
			error
		);
	}
	return false;
}