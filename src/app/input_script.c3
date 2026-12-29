module yun;

import raylib6::rl;
import yun::input;

fn InputScriptParseResult input_script_parse(Allocator allocator, String source)
{
	InputScript script;
	script.init(allocator);
	usz line_start  = 0;
	int line_number = 0;
	while (line_start <= source.len)
	{
		usz line_end = line_start;
		while (line_end < source.len && source[line_end] != '\n') line_end++;
		String raw_line = source[line_start:line_end - line_start];
		if (raw_line.len > 0 && raw_line[^1] == '\r') raw_line = raw_line[0:raw_line.len - 1];
		line_number++;
		String line = input_script_trim(raw_line);
		if (line.len > 0 && line[0] != '#')
		{
			usz pos = 0;
			String command;
			if (!input_script_next_token(line, &pos, &command))
			{
				return input_script_parse_fail(allocator, &script, line_number, "missing command");
			}

			if (command.compare_to("wait") == 0)
			{
				String count_token;
				if (!input_script_next_token(line, &pos, &count_token))
				{
					return input_script_parse_fail(allocator, &script, line_number, "wait requires a frame count");
				}
				String extra;
				if (input_script_next_token(line, &pos, &extra))
				{
					return input_script_parse_fail(allocator, &script, line_number, "wait takes one argument");
				}
				int count = 0;
				if (!input_script_parse_number_int(count_token, &count) || count < 1)
				{
					return input_script_parse_fail(
						allocator,
						&script,
						line_number,
						"wait count must be a positive integer"
					);
				}
				input_script_push_wait(&script, line_number, count);
			}
			else if (command.compare_to("key") == 0)
			{
				String action;
				String key_spec;
				String extra;
				if (!input_script_next_token(line, &pos, &action) || !input_script_next_token(line, &pos, &key_spec))
				{
					return input_script_parse_fail(
						allocator,
						&script,
						line_number,
						"key requires down, up, or press and a key"
					);
				}
				if (input_script_next_token(line, &pos, &extra))
				{
					return input_script_parse_fail(allocator, &script, line_number, "key takes two arguments");
				}
				rl::RLKeyboardKey key = rl::RLKeyboardKey.NONE;
				uint mods             = 0;
				if (!input_script_key_spec_parse(key_spec, &key, &mods))
				{
					return input_script_parse_fail(allocator, &script, line_number, "invalid key name");
				}
				if (!input::input_mods_valid(mods))
				{
					return input_script_parse_fail(allocator, &script, line_number, "invalid key modifiers");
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
					return input_script_parse_fail(
						allocator,
						&script,
						line_number,
						"key action must be down, up, or press"
					);
				}
				InputScriptCommand key_cmd = {
					.kind = kind,
					.line = line_number,
					.mods = mods,
					.key = key,
				};
				input_script_command_push(&script, key_cmd);
				if (press)
				{
					InputScriptCommand release_cmd = {
						.kind = KEY_UP,
						.line = line_number,
						.mods = mods,
						.key = key,
					};
					input_script_push_wait(&script, line_number, 1);
					input_script_command_push(&script, release_cmd);
					input_script_push_wait(&script, line_number, 1);
				}
			}
			else if (command.compare_to("mouse") == 0)
			{
				String action;
				if (!input_script_next_token(line, &pos, &action))
				{
					return input_script_parse_fail(
						allocator,
						&script,
						line_number,
						"mouse requires move, down, up, or click"
					);
				}
				if (input_script_equals_ci(action, "move"))
				{
					String x_token;
					String y_token;
					String extra;
					if (!input_script_next_token(
						line,
						&pos,
						&x_token
					) || !input_script_next_token(line, &pos, &y_token))
					{
						return input_script_parse_fail(allocator, &script, line_number, "mouse move requires x and y");
					}
					if (input_script_next_token(line, &pos, &extra))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"mouse move takes two arguments"
						);
					}
					float x = 0.0f;
					float y = 0.0f;
					if (!input_script_parse_number_float(x_token, &x) || !input_script_parse_number_float(y_token, &y))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"mouse move requires finite numbers"
						);
					}
					InputScriptCommand move_cmd = {
						.kind = MOUSE_MOVE,
						.line = line_number,
						.x = x,
						.y = y,
					};
					input_script_command_push(&script, move_cmd);
				}
				else
				{
					String button_token;
					String extra;
					if (!input_script_next_token(line, &pos, &button_token))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"mouse button action requires a button"
						);
					}
					if (input_script_next_token(line, &pos, &extra))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"mouse button action takes one argument"
						);
					}
					rl::RLMouseButton button = rl::RLMouseButton.LEFT;
					if (!input_script_mouse_button_parse(button_token, &button))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"mouse button must be left, right, or middle"
						);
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
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"mouse action must be move, down, up, or click"
						);
					}
					InputScriptCommand mouse_cmd = {
						.kind = kind,
						.line = line_number,
						.button = button,
					};
					input_script_command_push(&script, mouse_cmd);
					if (click)
					{
						InputScriptCommand release_cmd = {
							.kind = MOUSE_UP,
							.line = line_number,
							.button = button,
						};
						input_script_push_wait(&script, line_number, 1);
						input_script_command_push(&script, release_cmd);
						input_script_push_wait(&script, line_number, 1);
					}
				}
			}
			else if (command.compare_to("wheel") == 0)
			{
				String first;
				String second;
				String extra;
				if (!input_script_next_token(line, &pos, &first))
				{
					return input_script_parse_fail(allocator, &script, line_number, "wheel requires a delta");
				}
				if (input_script_next_token(line, &pos, &second))
				{
					if (input_script_next_token(line, &pos, &extra))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"wheel takes one or two arguments"
						);
					}
					float x = 0.0f;
					float y = 0.0f;
					if (!input_script_parse_number_float(first, &x) || !input_script_parse_number_float(second, &y))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"wheel requires finite numbers"
						);
					}
					InputScriptCommand wheel_cmd = {
						.kind = WHEEL,
						.line = line_number,
						.x = x,
						.y = y,
					};
					input_script_command_push(&script, wheel_cmd);
				}
				else
				{
					float y = 0.0f;
					if (!input_script_parse_number_float(first, &y))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"wheel requires a finite number"
						);
					}
					InputScriptCommand wheel_cmd = {
						.kind = WHEEL,
						.line = line_number,
						.y = y,
					};
					input_script_command_push(&script, wheel_cmd);
				}
			}
			else if (command.compare_to("type") == 0)
			{
				usz rest_start = pos;
				while (rest_start < line.len && (line[rest_start] == ' ' || line[rest_start] == '\t')) rest_start++;
				String text  = "";
				String error = "";
				if (!input_script_parse_type_text(allocator, line[rest_start:line.len - rest_start], &text, &error))
				{
					return input_script_parse_fail(allocator, &script, line_number, error);
				}
				InputScriptCommand type_cmd = {
					.kind = TYPE,
					.line = line_number,
					.text = text,
				};
				input_script_command_push(&script, type_cmd);
			}
			else if (command.compare_to("snapshot") == 0)
			{
				String name;
				String extra;
				if (!input_script_next_token(line, &pos, &name))
				{
					return input_script_parse_fail(allocator, &script, line_number, "snapshot requires a name");
				}
				if (input_script_next_token(line, &pos, &extra))
				{
					return input_script_parse_fail(allocator, &script, line_number, "snapshot takes one argument");
				}
				if (!input_script_snapshot_name_valid(name))
				{
					return input_script_parse_fail(
						allocator,
						&script,
						line_number,
						"snapshot name must be 1-64 safe filename characters"
					);
				}
				if (input_script_has_snapshot_name(&script, name))
				{
					return input_script_parse_fail(allocator, &script, line_number, "duplicate snapshot name");
				}
				InputScriptCommand snap_cmd = {
					.kind = SNAPSHOT,
					.line = line_number,
					.name = name.copy(allocator),
				};
				input_script_command_push(&script, snap_cmd);
			}
			else if (command.compare_to("assert") == 0)
			{
				String kind_token;
				if (!input_script_next_token(line, &pos, &kind_token))
				{
					return input_script_parse_fail(allocator, &script, line_number, "assert requires a kind");
				}
				if (input_script_equals_ci(kind_token, "mode"))
				{
					String value;
					String extra;
					if (!input_script_next_token(line, &pos, &value))
					{
						return input_script_parse_fail(allocator, &script, line_number, "assert mode requires a value");
					}
					if (input_script_next_token(line, &pos, &extra))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"assert mode takes one argument"
						);
					}
					if (!input_script_mode_valid(value))
					{
						return input_script_parse_fail(allocator, &script, line_number, "invalid ui mode");
					}
					InputScriptCommand assert_cmd = {
						.kind = ASSERT_MODE,
						.line = line_number,
						.value = value.copy(allocator),
					};
					input_script_command_push(&script, assert_cmd);
				}
				else if (input_script_equals_ci(
					kind_token,
					"selected"
				) || input_script_equals_ci(kind_token, "focused"))
				{
					String value;
					String extra;
					if (!input_script_next_token(line, &pos, &value))
					{
						return input_script_parse_fail(allocator, &script, line_number, "assert card requires a value");
					}
					if (input_script_next_token(line, &pos, &extra))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"assert card takes one argument"
						);
					}
					InputScriptCommandKind kind = input_script_equals_ci(kind_token, "selected")
						? ASSERT_SELECTED
						: ASSERT_FOCUSED;
					InputScriptCommand assert_cmd = {
						.kind = kind,
						.line = line_number,
						.value = value.copy(allocator),
					};
					input_script_command_push(&script, assert_cmd);
				}
				else if (input_script_equals_ci(kind_token, "overlay"))
				{
					String name;
					String flag_token;
					String extra;
					if (!input_script_next_token(
						line,
						&pos,
						&name
					) || !input_script_next_token(line, &pos, &flag_token))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"assert overlay requires a name and on/off"
						);
					}
					if (input_script_next_token(line, &pos, &extra))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"assert overlay takes two arguments"
						);
					}
					if (!input_script_overlay_valid(name))
					{
						return input_script_parse_fail(allocator, &script, line_number, "unknown overlay name");
					}
					bool expected = false;
					if (!input_script_parse_bool(flag_token, &expected))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"overlay expectation must be on or off"
						);
					}
					InputScriptCommand assert_cmd = {
						.kind = ASSERT_OVERLAY,
						.line = line_number,
						.name = name.copy(allocator),
						.flag = expected,
					};
					input_script_command_push(&script, assert_cmd);
				}
				else if (input_script_equals_ci(kind_token, "theme"))
				{
					String value;
					String extra;
					if (!input_script_next_token(line, &pos, &value))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"assert theme requires a value"
						);
					}
					if (input_script_next_token(line, &pos, &extra))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"assert theme takes one argument"
						);
					}
					InputScriptCommand assert_cmd = {
						.kind = ASSERT_THEME,
						.line = line_number,
						.value = value.copy(allocator),
					};
					input_script_command_push(&script, assert_cmd);
				}
				else if (input_script_equals_ci(kind_token, "content"))
				{
					usz rest_start = pos;
					while (rest_start < line.len && (line[rest_start] == ' ' || line[rest_start] == '\t')) rest_start++;
					String raw  = input_script_trim(line[rest_start:line.len - rest_start]);
					String text = "";
					if (raw.len == 0)
					{
						return input_script_parse_fail(allocator, &script, line_number, "assert content requires text");
					}
					if (raw[0] == '"')
					{
						if (raw.len < 2 || raw[^1] != '"')
						{
							return input_script_parse_fail(
								allocator,
								&script,
								line_number,
								"unterminated quoted content"
							);
						}
						String error = "";
						if (!input_script_unescape(allocator, raw[1:raw.len - 2], &text, &error))
						{
							return input_script_parse_fail(allocator, &script, line_number, error);
						}
					}
					else
					{
						text = raw.copy(allocator);
					}
					InputScriptCommand assert_cmd = {
						.kind = ASSERT_CONTENT,
						.line = line_number,
						.text = text,
					};
					input_script_command_push(&script, assert_cmd);
				}
				else if (input_script_equals_ci(kind_token, "state"))
				{
					String key;
					String value;
					String extra;
					if (!input_script_next_token(line, &pos, &key))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"assert state requires a key and value"
						);
					}
					if (!input_script_state_key_valid(key))
					{
						return input_script_parse_fail(allocator, &script, line_number, "unknown state key");
					}
					if (input_script_equals_ci(
						key,
						"ai_ghost_text"
					) || input_script_equals_ci(key, "ai_model") || input_script_equals_ci(key, "ai_variant"))
					{
						usz rest_start = pos;
						while (rest_start < line.len && (line[rest_start] == ' ' || line[rest_start] == '\t'))
						{
							rest_start++;
						}
						String raw = input_script_trim(line[rest_start:line.len - rest_start]);
						if (raw.len == 0)
						{
							return input_script_parse_fail(
								allocator,
								&script,
								line_number,
								"assert state requires a key and value"
							);
						}
						String text = "";
						if (raw[0] == '"')
						{
							if (raw.len < 2 || raw[^1] != '"')
							{
								return input_script_parse_fail(
									allocator,
									&script,
									line_number,
									"unterminated quoted state text"
								);
							}
							String decode_error = "";
							if (!input_script_unescape(allocator, raw[1:raw.len - 2], &text, &decode_error))
							{
								return input_script_parse_fail(allocator, &script, line_number, decode_error);
							}
						}
						else
						{
							text = raw.copy(allocator);
						}
						InputScriptCommand assert_cmd = {
							.kind = ASSERT_STATE,
							.line = line_number,
							.name = key.copy(allocator),
							.value = text,
						};
						input_script_command_push(&script, assert_cmd);
					}
					else
					{
						if (!input_script_next_token(line, &pos, &value))
						{
							return input_script_parse_fail(
								allocator,
								&script,
								line_number,
								"assert state requires a key and value"
							);
						}
						if (input_script_next_token(line, &pos, &extra))
						{
							return input_script_parse_fail(
								allocator,
								&script,
								line_number,
								"assert state takes two arguments"
							);
						}
						if (input_script_state_key_is_bool(key))
						{
							bool parsed = false;
							if (!input_script_parse_bool(value, &parsed))
							{
								return input_script_parse_fail(
									allocator,
									&script,
									line_number,
									"state value must be on or off"
								);
							}
						}
						else if (input_script_state_key_is_int(key))
						{
							int parsed = 0;
							if (!input_script_parse_number_int(value, &parsed))
							{
								return input_script_parse_fail(
									allocator,
									&script,
									line_number,
									"state value must be an integer"
								);
							}
						}
						else if (input_script_equals_ci(key, "zoom"))
						{
							float parsed = 0.0f;
							if (!input_script_parse_number_float(value, &parsed))
							{
								return input_script_parse_fail(
									allocator,
									&script,
									line_number,
									"state value must be a finite number"
								);
							}
						}
						InputScriptCommand assert_cmd = {
							.kind = ASSERT_STATE,
							.line = line_number,
							.name = key.copy(allocator),
							.value = value.copy(allocator),
						};
						input_script_command_push(&script, assert_cmd);
					}
				}
				else
				{
					return input_script_parse_fail(allocator, &script, line_number, "unknown assert kind");
				}
			}
			else if (command.compare_to("quit") == 0)
			{
				String extra;
				if (input_script_next_token(line, &pos, &extra))
				{
					return input_script_parse_fail(allocator, &script, line_number, "quit takes no arguments");
				}
				InputScriptCommand quit_cmd = {
					.kind = QUIT,
					.line = line_number,
				};
				input_script_command_push(&script, quit_cmd);
			}
			else
			{
				return input_script_parse_fail(allocator, &script, line_number, "unknown command");
			}
		}
		if (line_end >= source.len) break;
		line_start = line_end + 1;
	}
	InputScriptParseResult result = { };
	result.ok = true;
	result.script = script;
	result.error = "";
	return result;
}