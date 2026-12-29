module yun;

fn bool input_script_snapshot_overlay(VisualSnapshot* snap, String name, bool* found)
{
	*found = true;
	if (input_script_equals_ci(name, "settings")) return snap.settings_open;
	if (input_script_equals_ci(name, "connections")) return snap.connections_open;
	if (input_script_equals_ci(name, "source-control") || input_script_equals_ci(name, "source_control"))
	{
		return snap.source_control_open;
	}
	if (input_script_equals_ci(name, "console")) return snap.console_open;
	if (input_script_equals_ci(name, "problems")) return snap.problems_open;
	if (input_script_equals_ci(name, "search")) return snap.search_open;
	if (input_script_equals_ci(name, "symbols")) return snap.symbols_open;
	if (input_script_equals_ci(name, "palette")) return snap.palette_open;
	if (input_script_equals_ci(name, "browser")) return snap.browser_open;
	if (input_script_equals_ci(name, "context-menu") || input_script_equals_ci(name, "context_menu"))
	{
		return snap.context_menu_open;
	}
	if (input_script_equals_ci(name, "image-picker") || input_script_equals_ci(name, "image_picker"))
	{
		return snap.image_picker_open;
	}
	if (input_script_equals_ci(name, "vim-command") || input_script_equals_ci(name, "vim_command"))
	{
		return snap.vim_command_open;
	}
	if (input_script_equals_ci(name, "ai-panel") || input_script_equals_ci(name, "ai_panel"))
	{
		return snap.ai_panel_open;
	}
	*found = false;
	return false;
}

fn bool input_script_assert_text_value(
	Allocator allocator,
	char* buffer,
	int len,
	String expected,
	String label,
	String* error
)
{
	String actual = (String)buffer[0:(usz)len];
	if (actual.compare_to(expected) != 0)
	{
		*error = string::format(allocator, "%s expected '%s', got '%s'", label, expected, actual);
		return false;
	}
	return true;
}

fn bool input_script_assert_int_value(Allocator allocator, int actual, String expected, String label, String* error)
{
	int parsed = 0;
	if (!input_script_parse_number_int(expected, &parsed))
	{
		*error = string::format(allocator, "%s expected integer '%s'", label, expected);
		return false;
	}
	if (parsed != actual)
	{
		*error = string::format(allocator, "%s expected %d, got %d", label, parsed, actual);
		return false;
	}
	return true;
}

fn bool input_script_assert_card_value(
	Allocator allocator,
	int actual_index,
	String actual_name,
	String expected,
	String label,
	String* error
)
{
	int parsed = 0;
	if (input_script_parse_number_int(expected, &parsed))
	{
		if (parsed != actual_index)
		{
			*error = string::format(
				allocator,
				"%s index expected %d, got %d ('%s')",
				label,
				parsed,
				actual_index,
				actual_name
			);
			return false;
		}
		return true;
	}
	if (actual_name.compare_to(expected) != 0)
	{
		*error = string::format(allocator, "%s name expected '%s', got '%s'", label, expected, actual_name);
		return false;
	}
	return true;
}

fn bool input_script_assert_bool_value(Allocator allocator, bool actual, String expected, String label, String* error)
{
	bool parsed = false;
	if (!input_script_parse_bool(expected, &parsed))
	{
		*error = string::format(allocator, "%s expected on or off, got '%s'", label, expected);
		return false;
	}
	if (parsed != actual)
	{
		*error = string::format(
			allocator,
			"%s expected %s, got %s",
			label,
			parsed ? "on" : "off",
			actual ? "on" : "off"
		);
		return false;
	}
	return true;
}