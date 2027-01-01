module yun;

import std::math;

fn bool input_script_assert_string_field(
	Allocator allocator,
	String actual,
	String expected,
	String label,
	String* error
)
{
	if (actual.compare_to(expected) != 0)
	{
		*error = string::format(allocator, "%s expected '%s', got '%s'", label, expected, actual);
		return false;
	}
	return true;
}

fn bool input_script_assert_float_field(Allocator allocator, float actual, String expected, String label, String* error)
{
	float parsed = 0.0f;
	if (!input_script_parse_number_float(expected, &parsed))
	{
		*error = string::format(allocator, "%s expected finite number, got '%s'", label, expected);
		return false;
	}
	if (math::abs(actual - parsed) > 0.001f)
	{
		*error = string::format(allocator, "%s expected %.3f, got %.3f", label, (double)parsed, (double)actual);
		return false;
	}
	return true;
}

fn bool input_script_assert_state_interaction(
	Allocator allocator,
	VisualSnapshot* snap,
	InputScriptCommand* cmd,
	String* error,
	bool* matched
)
{
	*matched = true;
	if (input_script_equals_ci(cmd.name, "focused_widget"))
	{
		return input_script_assert_string_field(
			allocator,
			snap.focused_widget,
			cmd.value,
			"state focused_widget",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "hovered_widget"))
	{
		return input_script_assert_string_field(
			allocator,
			snap.hovered_widget,
			cmd.value,
			"state hovered_widget",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "pressed_widget"))
	{
		return input_script_assert_string_field(
			allocator,
			snap.pressed_widget,
			cmd.value,
			"state pressed_widget",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "captured_widget"))
	{
		return input_script_assert_string_field(
			allocator,
			snap.captured_widget,
			cmd.value,
			"state captured_widget",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "press_origin_widget"))
	{
		return input_script_assert_string_field(
			allocator,
			snap.press_origin_widget,
			cmd.value,
			"state press_origin_widget",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "pointer_valid"))
	{
		return input_script_assert_bool_value(allocator, snap.pointer_valid, cmd.value, "state pointer_valid", error);
	}
	if (input_script_equals_ci(cmd.name, "pointer_consumed"))
	{
		return input_script_assert_bool_value(
			allocator,
			snap.pointer_consumed,
			cmd.value,
			"state pointer_consumed",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "focus_scope"))
	{
		return input_script_assert_bool_value(
			allocator,
			snap.focus_scope_active,
			cmd.value,
			"state focus_scope",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "clip_active"))
	{
		return input_script_assert_bool_value(allocator, snap.clip_active, cmd.value, "state clip_active", error);
	}
	if (input_script_equals_ci(cmd.name, "menu_selected_enabled"))
	{
		return input_script_assert_bool_value(
			allocator,
			snap.menu_selected_enabled,
			cmd.value,
			"state menu_selected_enabled",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "clipboard_empty"))
	{
		bool empty = snap.clipboard.len == 0;
		return input_script_assert_bool_value(allocator, empty, cmd.value, "state clipboard_empty", error);
	}
	if (input_script_equals_ci(cmd.name, "pointer_x"))
	{
		return input_script_assert_float_field(allocator, snap.pointer_x, cmd.value, "state pointer_x", error);
	}
	if (input_script_equals_ci(cmd.name, "pointer_y"))
	{
		return input_script_assert_float_field(allocator, snap.pointer_y, cmd.value, "state pointer_y", error);
	}
	if (input_script_equals_ci(cmd.name, "clip_x"))
	{
		return input_script_assert_float_field(allocator, snap.clip_x, cmd.value, "state clip_x", error);
	}
	if (input_script_equals_ci(cmd.name, "clip_y"))
	{
		return input_script_assert_float_field(allocator, snap.clip_y, cmd.value, "state clip_y", error);
	}
	if (input_script_equals_ci(cmd.name, "clip_width"))
	{
		return input_script_assert_float_field(allocator, snap.clip_width, cmd.value, "state clip_width", error);
	}
	if (input_script_equals_ci(cmd.name, "clip_height"))
	{
		return input_script_assert_float_field(allocator, snap.clip_height, cmd.value, "state clip_height", error);
	}
	if (input_script_equals_ci(cmd.name, "selection_text"))
	{
		String actual = (String)snap.selection_text[0:(usz)snap.selection_text_len];
		return input_script_assert_string_field(allocator, actual, cmd.value, "state selection_text", error);
	}
	if (input_script_equals_ci(cmd.name, "clipboard"))
	{
		return input_script_assert_string_field(allocator, snap.clipboard, cmd.value, "state clipboard", error);
	}
	if (input_script_equals_ci(cmd.name, "last_notification"))
	{
		return input_script_assert_string_field(
			allocator,
			snap.last_notification,
			cmd.value,
			"state last_notification",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "selection_anchor"))
	{
		return input_script_assert_int_value(
			allocator,
			snap.selection_anchor,
			cmd.value,
			"state selection_anchor",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "selection_cursor"))
	{
		return input_script_assert_int_value(
			allocator,
			snap.selection_cursor,
			cmd.value,
			"state selection_cursor",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "selection_start"))
	{
		return input_script_assert_int_value(
			allocator,
			snap.selection_start,
			cmd.value,
			"state selection_start",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "selection_end"))
	{
		return input_script_assert_int_value(allocator, snap.selection_end, cmd.value, "state selection_end", error);
	}
	if (input_script_equals_ci(cmd.name, "palette_scroll"))
	{
		return input_script_assert_int_value(allocator, snap.palette_scroll, cmd.value, "state palette_scroll", error);
	}
	if (input_script_equals_ci(cmd.name, "palette_selected"))
	{
		return input_script_assert_int_value(
			allocator,
			snap.palette_selected,
			cmd.value,
			"state palette_selected",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "menu_selected"))
	{
		return input_script_assert_int_value(allocator, snap.menu_selected, cmd.value, "state menu_selected", error);
	}
	if (input_script_equals_ci(cmd.name, "settings_scroll"))
	{
		return input_script_assert_int_value(
			allocator,
			snap.settings_scroll,
			cmd.value,
			"state settings_scroll",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "settings_selected"))
	{
		return input_script_assert_int_value(
			allocator,
			snap.settings_selected,
			cmd.value,
			"state settings_selected",
			error
		);
	}
	if (input_script_equals_ci(cmd.name, "layer_depth"))
	{
		return input_script_assert_int_value(allocator, snap.layer_depth, cmd.value, "state layer_depth", error);
	}
	if (input_script_equals_ci(cmd.name, "target_count"))
	{
		return input_script_assert_int_value(allocator, snap.target_count, cmd.value, "state target_count", error);
	}
	*matched = false;
	return false;
}