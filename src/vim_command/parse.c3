module yun::vim_command;

import std::core::mem::alloc;
import yun::vim;

fn String trim_spaces(String text)
{
	usz start = 0;
	usz end   = text.len;
	while (start < end && (text[start] == ' ' || text[start] == '\t')) start++;
	while (end > start && (text[end - 1] == ' ' || text[end - 1] == '\t')) end--;
	return text[start:end - start];
}

fn Command parse_command(String line, Allocator allocator)
{
	Command result = {
		.kind = Kind.NONE,
		.arg = "",
		.range = { },
		.pattern = "",
		.replacement = "",
		.global = false,
	};
	String text = trim_spaces(line);
	if (text.len == 0) return result;

	usz pos = 0;
	vim::ExRange range;
	if (!vim::ex_parse_range(text, &pos, &range))
	{
		result.kind = Kind.UNKNOWN;
		return result;
	}
	result.range = range;
	while (pos < text.len && (text[pos] == ' ' || text[pos] == '\t')) pos++;
	if (pos >= text.len)
	{
		result.kind = range.present ? Kind.UNKNOWN : Kind.NONE;
		return result;
	}
	String rest  = text[pos:text.len - pos];
	usz name_end = 0;
	while (name_end < rest.len && rest[name_end] >= 'a' && rest[name_end] <= 'z') name_end++;
	if (name_end < rest.len && rest[name_end] == '!') name_end++;
	String name = rest[0:name_end];
	if (name.len == 0)
	{
		result.kind = Kind.UNKNOWN;
		return result;
	}
	String tail = name_end < rest.len ? rest[name_end:rest.len - name_end] : "";
	String arg  = "";
	if (tail.len > 0)
	{
		if (tail[0] == ' ' || tail[0] == '\t')
		{
			arg = trim_spaces(tail);
		}
		else if (name.compare_to("s") == 0 || name.compare_to("substitute") == 0)
		{
			arg = tail;
		}
		else
		{
			arg = trim_spaces(tail);
		}
	}
	if (name.compare_to("w") == 0 || name.compare_to("write") == 0)
	{
		result.kind = Kind.WRITE;
		result.arg = arg.copy(allocator);
	}
	else if (name.compare_to("q") == 0 || name.compare_to("quit") == 0)
	{
		result.kind = Kind.QUIT;
		result.arg = arg.copy(allocator);
	}
	else if (name.compare_to("q!") == 0)
	{
		result.kind = Kind.QUIT_FORCE;
		result.arg = arg.copy(allocator);
	}
	else if (name.compare_to("wq") == 0 || name.compare_to("x") == 0 || name.compare_to("wq!") == 0)
	{
		result.kind = Kind.WRITE_QUIT;
		result.arg = arg.copy(allocator);
	}
	else if (name.compare_to("e") == 0 || name.compare_to("edit") == 0)
	{
		result.kind = Kind.EDIT;
		result.arg = arg.copy(allocator);
	}
	else if (name.compare_to("s") == 0 || name.compare_to("substitute") == 0)
	{
		vim::ExSubstitution sub;
		if (!vim::ex_parse_substitute(arg, allocator, &sub))
		{
			result.kind = Kind.UNKNOWN;
			result.arg = arg.copy(allocator);
			return result;
		}
		result.kind = Kind.SUBSTITUTE;
		result.pattern = sub.pattern;
		result.replacement = sub.replacement;
		result.global = sub.global;
		result.arg = arg.copy(allocator);
	}
	else
	{
		result.kind = Kind.UNKNOWN;
		result.arg = arg.copy(allocator);
	}
	return result;
}