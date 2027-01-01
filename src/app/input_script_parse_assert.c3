module yun;

fn String input_script_parse_assert(Allocator allocator, InputScript* script, String line, usz* pos, int line_number)
{
	String kind_token;
	if (!input_script_next_token(line, pos, &kind_token))
	{
		return "assert requires a kind";
	}
	if (input_script_equals_ci(kind_token, "mode"))
	{
		String value;
		String extra;
		if (!input_script_next_token(line, pos, &value))
		{
			return "assert mode requires a value";
		}
		if (input_script_next_token(line, pos, &extra))
		{
			return "assert mode takes one argument";
		}
		if (!input_script_mode_valid(value))
		{
			return "invalid ui mode";
		}
		InputScriptCommand assert_cmd = {
			.kind = ASSERT_MODE,
			.line = line_number,
			.value = value.copy(allocator),
		};
		input_script_command_push(script, assert_cmd);
	}
	else if (input_script_equals_ci(kind_token, "selected") || input_script_equals_ci(kind_token, "focused"))
	{
		String value;
		String extra;
		if (!input_script_next_token(line, pos, &value))
		{
			return "assert card requires a value";
		}
		if (input_script_next_token(line, pos, &extra))
		{
			return "assert card takes one argument";
		}
		InputScriptCommandKind kind = input_script_equals_ci(kind_token, "selected") ? ASSERT_SELECTED : ASSERT_FOCUSED;
		InputScriptCommand assert_cmd = {
			.kind = kind,
			.line = line_number,
			.value = value.copy(allocator),
		};
		input_script_command_push(script, assert_cmd);
	}
	else if (input_script_equals_ci(kind_token, "overlay"))
	{
		String name;
		String flag_token;
		String extra;
		if (!input_script_next_token(line, pos, &name) || !input_script_next_token(line, pos, &flag_token))
		{
			return "assert overlay requires a name and on/off";
		}
		if (input_script_next_token(line, pos, &extra))
		{
			return "assert overlay takes two arguments";
		}
		if (!input_script_overlay_valid(name))
		{
			return "unknown overlay name";
		}
		bool expected = false;
		if (!input_script_parse_bool(flag_token, &expected))
		{
			return "overlay expectation must be on or off";
		}
		InputScriptCommand assert_cmd = {
			.kind = ASSERT_OVERLAY,
			.line = line_number,
			.name = name.copy(allocator),
			.flag = expected,
		};
		input_script_command_push(script, assert_cmd);
	}
	else if (input_script_equals_ci(kind_token, "theme"))
	{
		String value;
		String extra;
		if (!input_script_next_token(line, pos, &value))
		{
			return "assert theme requires a value";
		}
		if (input_script_next_token(line, pos, &extra))
		{
			return "assert theme takes one argument";
		}
		InputScriptCommand assert_cmd = {
			.kind = ASSERT_THEME,
			.line = line_number,
			.value = value.copy(allocator),
		};
		input_script_command_push(script, assert_cmd);
	}
	else if (input_script_equals_ci(kind_token, "content"))
	{
		usz rest_start = *pos;
		while (rest_start < line.len && (line[rest_start] == ' ' || line[rest_start] == '\t')) rest_start++;
		String raw  = input_script_trim(line[rest_start:line.len - rest_start]);
		String text = "";
		if (raw.len == 0)
		{
			return "assert content requires text";
		}
		if (raw[0] == '"')
		{
			if (raw.len < 2 || raw[^1] != '"')
			{
				return "unterminated quoted content";
			}
			String error = "";
			if (!input_script_unescape(allocator, raw[1:raw.len - 2], &text, &error))
			{
				return error;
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
		input_script_command_push(script, assert_cmd);
	}
	else if (input_script_equals_ci(kind_token, "clipboard"))
	{
		usz rest_start = *pos;
		while (rest_start < line.len && (line[rest_start] == ' ' || line[rest_start] == '\t')) rest_start++;
		String raw = input_script_trim(line[rest_start:line.len - rest_start]);
		if (raw.len == 0) return "assert clipboard requires text";
		String text  = "";
		String error = "";
		if (!input_script_parse_text_value(allocator, raw, &text, &error)) return error;
		InputScriptCommand assert_cmd = {
			.kind = ASSERT_CLIPBOARD,
			.line = line_number,
			.text = text,
		};
		input_script_command_push(script, assert_cmd);
	}
	else if (input_script_equals_ci(kind_token, "semantic"))
	{
		String key;
		String field;
		if (!input_script_next_token(line, pos, &key) || !input_script_next_token(line, pos, &field))
		{
			return "assert semantic takes three arguments";
		}
		usz rest_start = *pos;
		while (rest_start < line.len && (line[rest_start] == ' ' || line[rest_start] == '\t')) rest_start++;
		if (rest_start >= line.len) return "assert semantic takes three arguments";
		String raw      = input_script_trim(line[rest_start:line.len - rest_start]);
		String expected = "";
		if (raw[0] == '"')
		{
			if (raw.len < 2 || raw[^1] != '"') return "unterminated quoted semantic value";
			String decode_error = "";
			if (!input_script_unescape(allocator, raw[1:raw.len - 2], &expected, &decode_error))
			{
				return decode_error;
			}
		}
		else
		{
			usz end = 0;
			while (end < raw.len && raw[end] != ' ' && raw[end] != '\t') end++;
			expected = raw[0:end].copy(allocator);
			String extra = raw[end:raw.len - end].trim(" \t");
			if (extra.len > 0) return "assert semantic takes three arguments";
		}
		*pos = line.len;
		InputScriptCommand assert_cmd = {
			.kind = ASSERT_SEMANTIC,
			.line = line_number,
			.name = key.copy(allocator),
			.value = field.copy(allocator),
			.text = expected,
		};
		input_script_command_push(script, assert_cmd);
	}
	else if (input_script_equals_ci(kind_token, "state"))
	{
		String key;
		String value;
		String extra;
		if (!input_script_next_token(line, pos, &key))
		{
			return "assert state requires a key and value";
		}
		if (!input_script_state_key_valid(key))
		{
			return "unknown state key";
		}
		if (input_script_state_key_is_rest_text(key))
		{
			usz rest_start = *pos;
			while (rest_start < line.len && (line[rest_start] == ' ' || line[rest_start] == '\t'))
			{
				rest_start++;
			}
			String raw = input_script_trim(line[rest_start:line.len - rest_start]);
			if (raw.len == 0)
			{
				return "assert state requires a key and value";
			}
			String text = "";
			if (raw[0] == '"')
			{
				if (raw.len < 2 || raw[^1] != '"')
				{
					return "unterminated quoted state text";
				}
				String decode_error = "";
				if (!input_script_unescape(allocator, raw[1:raw.len - 2], &text, &decode_error))
				{
					return decode_error;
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
			input_script_command_push(script, assert_cmd);
		}
		else
		{
			if (!input_script_next_token(line, pos, &value))
			{
				return "assert state requires a key and value";
			}
			if (input_script_next_token(line, pos, &extra))
			{
				return "assert state takes two arguments";
			}
			if (input_script_state_key_is_bool(key))
			{
				bool parsed = false;
				if (!input_script_parse_bool(value, &parsed))
				{
					return "state value must be on or off";
				}
			}
			else if (input_script_state_key_is_int(key))
			{
				int parsed = 0;
				if (!input_script_parse_number_int(value, &parsed))
				{
					return "state value must be an integer";
				}
			}
			else if (input_script_state_key_is_float(key))
			{
				float parsed = 0.0f;
				if (!input_script_parse_number_float(value, &parsed))
				{
					return "state value must be a finite number";
				}
			}
			InputScriptCommand assert_cmd = {
				.kind = ASSERT_STATE,
				.line = line_number,
				.name = key.copy(allocator),
				.value = value.copy(allocator),
			};
			input_script_command_push(script, assert_cmd);
		}
	}
	else
	{
		return "unknown assert kind";
	}
	return "";
}