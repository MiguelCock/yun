module yun;

fn bool input_script_assert_matches(Allocator allocator, VisualSnapshot* snap, InputScriptCommand* cmd, String* error)
{
	*error = "";
	switch (cmd.kind)
	{
		case ASSERT_MODE:
			if (!input_script_equals_ci(snap.ui_mode, cmd.value))
			{
				*error = string::format(allocator, "mode expected '%s', got '%s'", cmd.value, snap.ui_mode);
				return false;
			}
			return true;
		case ASSERT_THEME:
			if (snap.theme.compare_to(cmd.value) != 0)
			{
				*error = string::format(allocator, "theme expected '%s', got '%s'", cmd.value, snap.theme);
				return false;
			}
			return true;
		case ASSERT_CONTENT:
			if (!snap.has_focused_buffer || !snap.focused_buffer)
			{
				*error = "content requires a focused buffer";
				return false;
			}
			{
				String actual = snap.focused_buffer.slice(0, snap.focused_buffer.length(), allocator);
				if (actual.compare_to(cmd.text) != 0)
				{
					*error = string::format(allocator, "content expected '%s', got '%s'", cmd.text, actual);
					return false;
				}
			}
			return true;
		case ASSERT_SELECTED:
			return input_script_assert_card_value(
				allocator,
				snap.selected,
				snap.selected_name,
				cmd.value,
				"selected",
				error
			);
		case ASSERT_FOCUSED:
			return input_script_assert_card_value(
				allocator,
				snap.focused,
				snap.focused_name,
				cmd.value,
				"focused",
				error
			);
		case ASSERT_OVERLAY:
			bool found = false;
			bool actual = input_script_snapshot_overlay(snap, cmd.name, &found);
			if (!found)
			{
				*error = string::format(allocator, "unknown overlay '%s'", cmd.name);
				return false;
			}
			if (actual != cmd.flag)
			{
				*error = string::format(
					allocator,
					"overlay '%s' expected %s, got %s",
					cmd.name,
					cmd.flag ? "on" : "off",
					actual ? "on" : "off"
				);
				return false;
			}
			return true;
		case ASSERT_CLIPBOARD:
			if (snap.clipboard.compare_to(cmd.text) != 0)
			{
				*error = string::format(allocator, "clipboard expected '%s', got '%s'", cmd.text, snap.clipboard);
				return false;
			}
			return true;
		case ASSERT_STATE:
			return input_script_assert_state(allocator, snap, cmd, error);
		case ASSERT_SEMANTIC:
			return semantics_assert_semantic_field(allocator, cmd, error);
		default:
			*error = "not an assertion command";
			return false;
	}
}