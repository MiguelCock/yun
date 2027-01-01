module yun;

import raylib6::rl;
import yun::input;

fn String input_script_parse_wait(InputScript* script, String line, usz* pos, int line_number)
{
	String count_token;
	if (!input_script_next_token(line, pos, &count_token))
	{
		return "wait requires a frame count";
	}
	String extra;
	if (input_script_next_token(line, pos, &extra))
	{
		return "wait takes one argument";
	}
	int count = 0;
	if (!input_script_parse_number_int(count_token, &count) || count < 1)
	{
		return "wait count must be a positive integer";
	}
	input_script_push_wait(script, line_number, count);
	return "";
}

fn String input_script_parse_key(InputScript* script, String line, usz* pos, int line_number)
{
	String action;
	String key_spec;
	String extra;
	if (!input_script_next_token(line, pos, &action) || !input_script_next_token(line, pos, &key_spec))
	{
		return "key requires down, up, or press and a key";
	}
	if (input_script_next_token(line, pos, &extra))
	{
		return "key takes two arguments";
	}
	rl::RLKeyboardKey key = rl::RLKeyboardKey.NONE;
	uint mods             = 0;
	if (!input_script_key_spec_parse(key_spec, &key, &mods))
	{
		return "invalid key name";
	}
	if (!input::input_mods_valid(mods))
	{
		return "invalid key modifiers";
	}
	bool press = input_script_equals_ci(action, "press");
	InputScriptCommandKind kind;
	if (input_script_equals_ci(action, "down"))
	{
		kind = KEY_DOWN;
	}
	else if (input_script_equals_ci(action, "up"))
	{
		kind = KEY_UP;
	}
	else if (press)
	{
		kind = KEY_DOWN;
	}
	else
	{
		return "key action must be down, up, or press";
	}
	InputScriptCommand key_cmd = {
		.kind = kind,
		.line = line_number,
		.mods = mods,
		.key = key,
	};
	input_script_command_push(script, key_cmd);
	if (press)
	{
		InputScriptCommand release_cmd = {
			.kind = KEY_UP,
			.line = line_number,
			.mods = mods,
			.key = key,
		};
		input_script_push_wait(script, line_number, 1);
		input_script_command_push(script, release_cmd);
		input_script_push_wait(script, line_number, 1);
	}
	return "";
}

fn String input_script_parse_mouse(Allocator allocator, InputScript* script, String line, usz* pos, int line_number)
{
	String action;
	if (!input_script_next_token(line, pos, &action))
	{
		return "mouse requires move, down, up, or click";
	}
	if (input_script_equals_ci(action, "move"))
	{
		String x_token;
		if (!input_script_next_token(line, pos, &x_token))
		{
			return "mouse move requires x and y";
		}
		if (input_script_equals_ci(x_token, "widget"))
		{
			String widget_name;
			String extra;
			if (!input_script_next_token(line, pos, &widget_name))
			{
				return "mouse move widget requires a widget name";
			}
			if (input_script_next_token(line, pos, &extra))
			{
				return "mouse move widget takes one argument";
			}
			InputScriptCommand move_cmd = {
				.kind = MOUSE_MOVE_WIDGET,
				.line = line_number,
				.name = widget_name.copy(allocator),
			};
			input_script_command_push(script, move_cmd);
			return "";
		}
		String y_token;
		String extra;
		if (!input_script_next_token(line, pos, &y_token))
		{
			return "mouse move requires x and y";
		}
		if (input_script_next_token(line, pos, &extra))
		{
			return "mouse move takes two arguments";
		}
		float x = 0.0f;
		float y = 0.0f;
		if (!input_script_parse_number_float(x_token, &x) || !input_script_parse_number_float(y_token, &y))
		{
			return "mouse move requires finite numbers";
		}
		InputScriptCommand move_cmd = {
			.kind = MOUSE_MOVE,
			.line = line_number,
			.x = x,
			.y = y,
		};
		input_script_command_push(script, move_cmd);
	}
	else
	{
		String button_token;
		if (!input_script_next_token(line, pos, &button_token))
		{
			return "mouse button action requires a button";
		}
		bool widget_click = input_script_equals_ci(action, "click");
		if (widget_click && input_script_equals_ci(button_token, "widget"))
		{
			String widget_name;
			if (!input_script_next_token(line, pos, &widget_name))
			{
				return "mouse click widget requires a widget name";
			}
			rl::RLMouseButton button = rl::RLMouseButton.LEFT;
			String next_token;
			if (input_script_next_token(line, pos, &next_token))
			{
				if (!input_script_mouse_button_parse(next_token, &button))
				{
					return "mouse button must be left, right, or middle";
				}
				String extra;
				if (input_script_next_token(line, pos, &extra))
				{
					return "mouse click widget takes a widget name and optional button";
				}
			}
			InputScriptCommand move_cmd = {
				.kind = MOUSE_MOVE_WIDGET,
				.line = line_number,
				.name = widget_name.copy(allocator),
			};
			input_script_command_push(script, move_cmd);
			input_script_push_wait(script, line_number, 1);
			InputScriptCommand down_cmd = {
				.kind = MOUSE_DOWN,
				.line = line_number,
				.button = button,
			};
			InputScriptCommand up_cmd = {
				.kind = MOUSE_UP,
				.line = line_number,
				.button = button,
			};
			input_script_command_push(script, down_cmd);
			input_script_push_wait(script, line_number, 1);
			input_script_command_push(script, up_cmd);
			input_script_push_wait(script, line_number, 1);
			return "";
		}
		String extra;
		if (input_script_next_token(line, pos, &extra))
		{
			return "mouse button action takes one argument";
		}
		if (input_script_equals_ci(button_token, "widget"))
		{
			return "only mouse click supports widget targets";
		}
		rl::RLMouseButton button = rl::RLMouseButton.LEFT;
		if (!input_script_mouse_button_parse(button_token, &button))
		{
			return "mouse button must be left, right, or middle";
		}
		bool click = input_script_equals_ci(action, "click");
		InputScriptCommandKind kind;
		if (input_script_equals_ci(action, "down"))
		{
			kind = MOUSE_DOWN;
		}
		else if (input_script_equals_ci(action, "up"))
		{
			kind = MOUSE_UP;
		}
		else if (click)
		{
			kind = MOUSE_DOWN;
		}
		else
		{
			return "mouse action must be move, down, up, or click";
		}
		InputScriptCommand mouse_cmd = {
			.kind = kind,
			.line = line_number,
			.button = button,
		};
		input_script_command_push(script, mouse_cmd);
		if (click)
		{
			InputScriptCommand release_cmd = {
				.kind = MOUSE_UP,
				.line = line_number,
				.button = button,
			};
			input_script_push_wait(script, line_number, 1);
			input_script_command_push(script, release_cmd);
			input_script_push_wait(script, line_number, 1);
		}
	}
	return "";
}

fn String input_script_parse_clipboard(Allocator allocator, InputScript* script, String line, usz* pos, int line_number)
{
	String action;
	if (!input_script_next_token(line, pos, &action))
	{
		return "clipboard requires set or clear";
	}
	if (input_script_equals_ci(action, "clear"))
	{
		String extra;
		if (input_script_next_token(line, pos, &extra))
		{
			return "clipboard clear takes no arguments";
		}
		InputScriptCommand clear_cmd = {
			.kind = CLIPBOARD_CLEAR,
			.line = line_number,
		};
		input_script_command_push(script, clear_cmd);
		return "";
	}
	if (!input_script_equals_ci(action, "set"))
	{
		return "clipboard requires set or clear";
	}
	usz rest_start = *pos;
	while (rest_start < line.len && (line[rest_start] == ' ' || line[rest_start] == '\t')) rest_start++;
	String raw = input_script_trim(line[rest_start:line.len - rest_start]);
	if (raw.len == 0) return "clipboard set requires text";
	String text  = "";
	String error = "";
	if (!input_script_parse_text_value(allocator, raw, &text, &error)) return error;
	if (!input::input_text_validate(text, null))
	{
		if (text.len) text.free(allocator);
		return "clipboard text is not valid UTF-8";
	}
	InputScriptCommand set_cmd = {
		.kind = CLIPBOARD_SET,
		.line = line_number,
		.text = text,
	};
	input_script_command_push(script, set_cmd);
	return "";
}

fn String input_script_parse_wheel(InputScript* script, String line, usz* pos, int line_number)
{
	String first;
	String second;
	String extra;
	if (!input_script_next_token(line, pos, &first))
	{
		return "wheel requires a delta";
	}
	if (input_script_next_token(line, pos, &second))
	{
		if (input_script_next_token(line, pos, &extra))
		{
			return "wheel takes one or two arguments";
		}
		float x = 0.0f;
		float y = 0.0f;
		if (!input_script_parse_number_float(first, &x) || !input_script_parse_number_float(second, &y))
		{
			return "wheel requires finite numbers";
		}
		InputScriptCommand wheel_cmd = {
			.kind = WHEEL,
			.line = line_number,
			.x = x,
			.y = y,
		};
		input_script_command_push(script, wheel_cmd);
	}
	else
	{
		float y = 0.0f;
		if (!input_script_parse_number_float(first, &y))
		{
			return "wheel requires a finite number";
		}
		InputScriptCommand wheel_cmd = {
			.kind = WHEEL,
			.line = line_number,
			.y = y,
		};
		input_script_command_push(script, wheel_cmd);
	}
	return "";
}

fn String input_script_parse_type(Allocator allocator, InputScript* script, String line, usz pos, int line_number)
{
	usz rest_start = pos;
	while (rest_start < line.len && (line[rest_start] == ' ' || line[rest_start] == '\t')) rest_start++;
	String text  = "";
	String error = "";
	if (!input_script_parse_type_text(allocator, line[rest_start:line.len - rest_start], &text, &error))
	{
		return error;
	}
	InputScriptCommand type_cmd = {
		.kind = TYPE,
		.line = line_number,
		.text = text,
	};
	input_script_command_push(script, type_cmd);
	return "";
}

fn String input_script_parse_snapshot(Allocator allocator, InputScript* script, String line, usz* pos, int line_number)
{
	String name;
	String extra;
	if (!input_script_next_token(line, pos, &name))
	{
		return "snapshot requires a name";
	}
	if (input_script_next_token(line, pos, &extra))
	{
		return "snapshot takes one argument";
	}
	if (!input_script_snapshot_name_valid(name))
	{
		return "snapshot name must be 1-64 safe filename characters";
	}
	if (input_script_has_snapshot_name(script, name))
	{
		return "duplicate snapshot name";
	}
	InputScriptCommand snap_cmd = {
		.kind = SNAPSHOT,
		.line = line_number,
		.name = name.copy(allocator),
	};
	input_script_command_push(script, snap_cmd);
	return "";
}

fn String input_script_parse_quit(InputScript* script, String line, usz* pos, int line_number)
{
	String extra;
	if (input_script_next_token(line, pos, &extra))
	{
		return "quit takes no arguments";
	}
	InputScriptCommand quit_cmd = {
		.kind = QUIT,
		.line = line_number,
	};
	input_script_command_push(script, quit_cmd);
	return "";
}