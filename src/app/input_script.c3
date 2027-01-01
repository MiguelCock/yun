module yun;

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

			String error = "";
			if (command.compare_to("wait") == 0)
			{
				error = input_script_parse_wait(&script, line, &pos, line_number);
			}
			else if (command.compare_to("key") == 0)
			{
				error = input_script_parse_key(&script, line, &pos, line_number);
			}
			else if (command.compare_to("mouse") == 0)
			{
				error = input_script_parse_mouse(allocator, &script, line, &pos, line_number);
			}
			else if (command.compare_to("clipboard") == 0)
			{
				error = input_script_parse_clipboard(allocator, &script, line, &pos, line_number);
			}
			else if (command.compare_to("wheel") == 0)
			{
				error = input_script_parse_wheel(&script, line, &pos, line_number);
			}
			else if (command.compare_to("type") == 0)
			{
				error = input_script_parse_type(allocator, &script, line, pos, line_number);
			}
			else if (command.compare_to("snapshot") == 0)
			{
				error = input_script_parse_snapshot(allocator, &script, line, &pos, line_number);
			}
			else if (command.compare_to("assert") == 0)
			{
				error = input_script_parse_assert(allocator, &script, line, &pos, line_number);
			}
			else if (command.compare_to("quit") == 0)
			{
				error = input_script_parse_quit(&script, line, &pos, line_number);
			}
			else
			{
				error = "unknown command";
			}
			if (error.len > 0)
			{
				return input_script_parse_fail(allocator, &script, line_number, error);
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