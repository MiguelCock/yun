module yun;

import std::io;
import std::io::file;
import yun::accessibility;
import yun::ui;

fn bool semantics_write_dump_file(String path)
{
	bool ok = false;
	@pool()
	{
		String json = accessibility::accessibility_bridge_dump_json(tmem);
		if (catch err = file::save((Path)path, json.ptr[0:json.len]))
		{
			io::printfn("semantic inspector: could not write %s", path.zstr_tcopy());
		}
		else
		{
			ok = true;
		}
	};
	return ok;
}

fn bool semantics_write_snapshot_file(String dir, String name)
{
	String path = string::format(tmem, "%s/snapshots/%s.semantic.json", dir, name);
	return semantics_write_tree_file(path);
}

fn bool semantics_write_tree_file(String path)
{
	@pool()
	{
		String json = ui::semantic_dump_json(tmem);
		if (catch err = file::save((Path)path, json.ptr[0:json.len]))
		{
			input_script_fail(null, string::format(tmem, "could not write semantic snapshot '%s'", path));
			return false;
		}
	};
	return true;
}

fn bool input_script_run_assert_semantic(App* app, InputScriptCommand* cmd)
{
	bool ok = true;
	@pool()
	{
		String error = "";
		if (!semantics_assert_semantic_field(tmem, cmd, &error))
		{
			ok = false;
			input_script_fail_line(app, cmd.line, string::format(tmem, "assertion failed: %s", error));
		}
	};
	return ok;
}

fn bool semantics_assert_semantic_field(Allocator allocator, InputScriptCommand* cmd, String* error)
{
	*error = "";
	String key      = cmd.name;
	String field    = cmd.value;
	String expected = cmd.text;
	if (field.compare_to("count") == 0 || field.compare_to("actionable_count") == 0)
	{
		int expected_count = 0;
		if (!input_script_parse_number_int(expected, &expected_count))
		{
			*error = string::format(allocator, "semantic %s value must be an integer", field);
			return false;
		}
		int actual = field.compare_to("count") == 0 ? ui::semantic_count() : ui::semantic_actionable_count();
		if (actual != expected_count)
		{
			*error = string::format(
				allocator,
				"semantic %s expected %d, got %d",
				field,
				(long)expected_count,
				(long)actual
			);
			return false;
		}
		return true;
	}
	ui::SemanticNode node;
	bool found = ui::semantic_find_key(key, &node);
	if (!found)
	{
		if (field.compare_to("exists") == 0)
		{
			bool exists = false;
			if (!input_script_parse_bool(expected, &exists))
			{
				*error = "semantic exists value must be on or off";
				return false;
			}
			if (!exists) return true;
		}
		*error = string::format(allocator, "semantic node '%s' not found", key);
		return false;
	}
	if (field.compare_to("exists") == 0)
	{
		bool exists = true;
		if (!input_script_parse_bool(expected, &exists))
		{
			*error = "semantic exists value must be on or off";
			return false;
		}
		if (!exists)
		{
			*error = string::format(allocator, "semantic node '%s' exists", key);
			return false;
		}
		return true;
	}
	if (field.compare_to("role") == 0)
	{
		String actual = ui::semantic_role_name(node.role);
		if (actual.compare_to(expected) != 0)
		{
			*error = string::format(allocator, "semantic '%s' role expected '%s', got '%s'", key, expected, actual);
			return false;
		}
		return true;
	}
	if (field.compare_to("name") == 0)
	{
		String actual = ui::semantic_node_text(&node.name[0], node.name_len);
		if (actual.compare_to(expected) != 0)
		{
			*error = string::format(allocator, "semantic '%s' name expected '%s', got '%s'", key, expected, actual);
			return false;
		}
		return true;
	}
	if (field.compare_to("value") == 0)
	{
		String actual = ui::semantic_node_text(&node.value[0], node.value_len);
		if (actual.compare_to(expected) != 0)
		{
			*error = string::format(allocator, "semantic '%s' value expected '%s', got '%s'", key, expected, actual);
			return false;
		}
		return true;
	}
	if (field.compare_to("hint") == 0)
	{
		String actual = ui::semantic_node_text(&node.hint[0], node.hint_len);
		if (actual.compare_to(expected) != 0)
		{
			*error = string::format(allocator, "semantic '%s' hint expected '%s', got '%s'", key, expected, actual);
			return false;
		}
		return true;
	}
	if (field.compare_to(
		"focused"
	) == 0 || field.compare_to(
		"disabled"
	) == 0 || field.compare_to(
		"actionable"
	) == 0 || field.compare_to("selected") == 0 || field.compare_to("editable") == 0)
	{
		bool parsed = false;
		if (!input_script_parse_bool(expected, &parsed))
		{
			*error = string::format(allocator, "semantic %s value must be on or off", field);
			return false;
		}
		bool actual = false;
		if (field.compare_to("focused") == 0)
		{
			actual = (node.states & ui::SEMANTIC_STATE_FOCUSED) != 0;
		}
		else if (field.compare_to("disabled") == 0)
		{
			actual = (node.states & ui::SEMANTIC_STATE_DISABLED) != 0;
		}
		else if (field.compare_to("selected") == 0)
		{
			actual = (node.states & ui::SEMANTIC_STATE_SELECTED) != 0;
		}
		else if (field.compare_to("editable") == 0)
		{
			actual = (node.states & ui::SEMANTIC_STATE_EDITABLE) != 0;
		}
		else
		{
			actual = ui::semantic_node_actionable(&node);
		}
		if (actual != parsed)
		{
			*error = string::format(
				allocator,
				"semantic '%s' %s expected %s, got %s",
				key,
				field,
				parsed ? "on" : "off",
				actual ? "on" : "off"
			);
			return false;
		}
		return true;
	}
	if (field.compare_to("action") == 0)
	{
		uint action = ui::semantic_action_from_name(expected);
		if (action == 0)
		{
			*error = string::format(allocator, "unknown semantic action '%s'", expected);
			return false;
		}
		if ((node.actions & action) == 0)
		{
			*error = string::format(allocator, "semantic '%s' does not expose action '%s'", key, expected);
			return false;
		}
		return true;
	}
	*error = string::format(allocator, "unknown semantic field '%s'", field);
	return false;
}